-- ============================================================================
--  입시·진로 정보 — 정보 게시판(사진·문서 첨부) + 잠금 토큰 Supabase 설정 SQL
--  (여러 번 실행해도 안전 · 기존 family-calendar/bookshelf/photo-board 는 건드리지 않음)
--
--  프로젝트: https://tuejokazctxejnpjmwwt.supabase.co  (기존 가족 앱과 같은 프로젝트)
--
--  사용법
--   1) Supabase 대시보드 > SQL Editor 에 이 파일 전체를 붙여넣고 RUN.
--      (family-calendar 의 supabase-setup.sql 이 이미 적용된 프로젝트여야 합니다.
--       잠금 비밀번호 해시가 private.family_secrets 에 들어 있기 때문입니다.)
--   2) 끝입니다. 비밀번호를 새로 정하거나 적어 넣을 곳은 없습니다.
--      이미 쓰는 가족 비밀번호(달력·독서기록과 같은 비밀번호)를 그대로 검증합니다.
--
--  만드는 것
--   · public.admission_posts        — 게시글 (제목·카테고리·본문·중요·작성일)
--   · public.admission_files        — 첨부 파일 정보 (이름·형식·크기·썸네일)
--   · public.admission_file_chunks  — 첨부 파일 내용(압축 base64 를 조각으로 나눠 저장, 10MB까지)
--   · private.admission_sessions    — 잠금 해제 토큰(해시만) 보관
--   · RPC: admission_status / admission_unlock / admission_lock /
--          admission_list_board / admission_save_post / admission_set_fav /
--          admission_delete_post / admission_add_file / admission_put_chunk /
--          admission_get_file / admission_delete_file
--
--  보안 구조
--   · 세 표 모두 RLS 켜짐 + 정책 없음 + anon 권한 회수 → anon 키로 직접 읽고 쓰기 불가.
--   · 모든 조회·저장은 아래 RPC 로만 하고, RPC 는 잠금 해제 토큰을 먼저 확인합니다.
--   · 잠금 비밀번호는 private.check_passcode('family', …) (family-calendar) 로 검증합니다.
--   · 앱에는 비밀번호가 아니라 토큰만 저장되고, 서버에는 그 토큰의 sha256 해시만 남습니다.
-- ============================================================================

-- 0) 선행 조건 확인 ----------------------------------------------------------
do $$
begin
  if to_regprocedure('private.check_passcode(text,text)') is null then
    raise exception '먼저 family-calendar 의 supabase-setup.sql 을 실행해 주세요. (가족 비밀번호 구조를 함께 씁니다)';
  end if;
end $$;

-- 1) 표 ----------------------------------------------------------------------
create table if not exists public.admission_posts (
  id         uuid primary key default gen_random_uuid(),
  title      text not null check (char_length(btrim(title)) between 1 and 120),
  category   text not null default '기타' check (char_length(btrim(category)) between 1 and 30),
  body       text not null default '' check (char_length(body) <= 4000),
  fav        boolean not null default false,
  posted_on  date not null default (now() at time zone 'Asia/Seoul')::date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists admission_posts_order_idx
  on public.admission_posts (fav desc, posted_on desc, created_at desc);

create table if not exists public.admission_files (
  id           uuid primary key default gen_random_uuid(),
  post_id      uuid not null references public.admission_posts(id) on delete cascade,
  file_name    text not null check (char_length(file_name) between 1 and 200),
  mime         text not null default 'application/octet-stream' check (char_length(mime) <= 120),
  kind         text not null check (kind in ('image', 'doc')),
  size_bytes   bigint not null check (size_bytes >= 0 and size_bytes <= 10485760),
  thumb_data   text check (thumb_data is null or (thumb_data like 'data:image/%' and char_length(thumb_data) <= 120000)),
  total_chunks integer not null default 1 check (total_chunks between 1 and 40),
  created_at   timestamptz not null default now()
);

create index if not exists admission_files_post_idx
  on public.admission_files (post_id, created_at);

create table if not exists public.admission_file_chunks (
  file_id uuid not null references public.admission_files(id) on delete cascade,
  seq     integer not null check (seq between 0 and 39),
  chunk   text not null check (char_length(chunk) <= 1000000),
  primary key (file_id, seq)
);

comment on table public.admission_posts       is '입시·진로 정보 — 게시판 글';
comment on table public.admission_files       is '입시·진로 정보 — 글에 붙은 사진·문서 정보(내용은 admission_file_chunks)';
comment on table public.admission_file_chunks is '입시·진로 정보 — 첨부 파일 내용을 base64 로 나눠 담은 조각';

-- 2) RLS · 권한 --------------------------------------------------------------
alter table public.admission_posts       enable row level security;
alter table public.admission_files       enable row level security;
alter table public.admission_file_chunks enable row level security;

revoke all on table public.admission_posts       from public, anon, authenticated;
revoke all on table public.admission_files       from public, anon, authenticated;
revoke all on table public.admission_file_chunks from public, anon, authenticated;

-- 3) 잠금 해제 세션 (private) -------------------------------------------------
create schema if not exists private;

create table if not exists private.admission_sessions (
  token_hash text primary key,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);
revoke all on table private.admission_sessions from public, anon, authenticated;

-- 토큰 → sha256 해시
create or replace function private.admission_hash_token(p_token text)
returns text
language sql
immutable
set search_path = extensions, pg_catalog
as $$
  select encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex');
$$;
revoke all on function private.admission_hash_token(text) from public, anon, authenticated;

-- 토큰이 아직 유효한지 확인 (내부용)
create or replace function private.admission_check_token(p_token text)
returns boolean
language sql
stable
security definer
set search_path = private, extensions, pg_catalog
as $$
  select p_token is not null
     and char_length(p_token) between 20 and 100
     and exists (
       select 1
         from private.admission_sessions s
        where s.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex')
          and s.expires_at > now()
     );
$$;
revoke all on function private.admission_check_token(text) from public, anon, authenticated;

-- 4) 앱이 부르는 함수 ---------------------------------------------------------

-- 4-0) 서버 설정 확인 (토큰 없이) — 앱이 SQL 실행 여부를 볼 때
create or replace function public.admission_status()
returns jsonb
language sql
stable
security definer
set search_path = private, public, pg_catalog
as $$
  select jsonb_build_object(
    'ready', true,
    'schema', 1,
    'max_file_bytes', 10485760,
    'max_chunk_chars', 1000000
  );
$$;

-- 4-1) 잠금 해제 — 비밀번호가 맞으면 토큰(30일)을 돌려줍니다. 틀리면 null.
create or replace function public.admission_unlock(p_pass text)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
declare
  v_token   text;
  v_expires timestamptz;
begin
  if not private.check_passcode('family', p_pass) then
    return null;
  end if;

  delete from private.admission_sessions where expires_at < now();

  -- 무작위 64자리 16진수 토큰
  v_token := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  v_expires := now() + interval '30 days';

  insert into private.admission_sessions (token_hash, expires_at)
  values (private.admission_hash_token(v_token), v_expires);

  return jsonb_build_object('token', v_token, 'expires_at', v_expires);
end;
$$;

-- 4-2) 잠금 — 이 토큰 지우기
create or replace function public.admission_lock(p_token text)
returns boolean
language plpgsql
security definer
set search_path = private, extensions, pg_catalog
as $$
begin
  if p_token is null or char_length(p_token) < 20 then
    return false;
  end if;

  delete from private.admission_sessions
   where token_hash = private.admission_hash_token(p_token);
  return found;
end;
$$;

-- 4-3) 게시판 글 목록 (첨부는 정보·썸네일만 — 파일 내용은 admission_get_file 로 하나씩)
create or replace function public.admission_list_board(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
declare
  v_posts jsonb;
  v_total bigint;
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  select coalesce(jsonb_agg(
           jsonb_build_object(
             'id',         p.id,
             'title',      p.title,
             'category',   p.category,
             'body',       p.body,
             'fav',        p.fav,
             'posted_on',  p.posted_on,
             'created_at', p.created_at,
             'updated_at', p.updated_at,
             'files', coalesce((
               select jsonb_agg(
                        jsonb_build_object(
                          'id',         f.id,
                          'file_name',  f.file_name,
                          'mime',       f.mime,
                          'kind',       f.kind,
                          'size_bytes', f.size_bytes,
                          'thumb_data', f.thumb_data
                        ) order by f.created_at, f.id
                      )
                 from public.admission_files f
                where f.post_id = p.id
             ), '[]'::jsonb)
           ) order by p.fav desc, p.posted_on desc, p.created_at desc
         ), '[]'::jsonb)
    into v_posts
    from public.admission_posts p;

  select coalesce(sum(size_bytes), 0) into v_total from public.admission_files;

  return jsonb_build_object('posts', v_posts, 'total_bytes', v_total);
end;
$$;

-- 4-4) 글 저장 (새 글 / 수정)
create or replace function public.admission_save_post(
  p_token     text,
  p_id        uuid,
  p_title     text,
  p_category  text,
  p_body      text,
  p_posted_on date    default null,
  p_fav       boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
declare
  v_row   public.admission_posts;
  v_title text := btrim(regexp_replace(coalesce(p_title, ''), '[[:space:]]+', ' ', 'g'));
  v_cat   text := btrim(coalesce(p_category, ''));
  v_body  text := coalesce(p_body, '');
  v_date  date := coalesce(p_posted_on, (now() at time zone 'Asia/Seoul')::date);
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  if char_length(v_title) < 1 or char_length(v_title) > 120 then
    raise exception '제목은 1~120자로 입력해 주세요.' using errcode = '22023';
  end if;
  if char_length(v_cat) < 1 or char_length(v_cat) > 30 then
    raise exception '카테고리를 선택해 주세요.' using errcode = '22023';
  end if;
  if char_length(v_body) > 4000 then
    raise exception '본문은 4000자까지 쓸 수 있어요.' using errcode = '22023';
  end if;

  if p_id is null then
    insert into public.admission_posts (title, category, body, fav, posted_on)
    values (v_title, v_cat, v_body, coalesce(p_fav, false), v_date)
    returning * into v_row;
  else
    update public.admission_posts p
       set title      = v_title,
           category   = v_cat,
           body       = v_body,
           fav        = coalesce(p_fav, false),
           posted_on  = v_date,
           updated_at = now()
     where p.id = p_id
    returning * into v_row;

    if not found then
      raise exception '수정할 글을 찾지 못했어요.' using errcode = 'P0002';
    end if;
  end if;

  return to_jsonb(v_row);
end;
$$;

-- 4-5) 중요(즐겨찾기) 표시 바꾸기
create or replace function public.admission_set_fav(
  p_token text,
  p_id    uuid,
  p_fav   boolean
)
returns boolean
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  update public.admission_posts
     set fav        = coalesce(p_fav, false),
         updated_at = now()
   where id = p_id;

  return found;
end;
$$;

-- 4-6) 글 삭제 (첨부·조각도 함께 지워짐)
create or replace function public.admission_delete_post(p_token text, p_id uuid)
returns boolean
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  delete from public.admission_posts where id = p_id;
  return found;
end;
$$;

-- 4-7) 첨부 파일 자리 만들기 (내용 조각은 admission_put_chunk 로 나눠 올림)
create or replace function public.admission_add_file(
  p_token        text,
  p_post_id      uuid,
  p_file_name    text,
  p_mime         text,
  p_kind         text,
  p_size_bytes   bigint,
  p_total_chunks integer,
  p_thumb_data   text default null
)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
declare
  v_row   public.admission_files;
  v_name  text := btrim(coalesce(p_file_name, ''));
  v_mime  text := coalesce(nullif(btrim(coalesce(p_mime, '')), ''), 'application/octet-stream');
  v_thumb text := nullif(btrim(coalesce(p_thumb_data, '')), '');
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  if not exists (select 1 from public.admission_posts where id = p_post_id) then
    raise exception '글을 찾지 못했어요.' using errcode = 'P0002';
  end if;
  if char_length(v_name) < 1 or char_length(v_name) > 200 then
    raise exception '파일 이름이 올바르지 않아요.' using errcode = '22023';
  end if;
  if p_kind is null or p_kind not in ('image', 'doc') then
    raise exception '파일 종류가 올바르지 않아요.' using errcode = '22023';
  end if;
  if p_size_bytes is null or p_size_bytes < 0 or p_size_bytes > 10485760 then
    raise exception '한 파일은 10MB까지 올릴 수 있어요.' using errcode = '22023';
  end if;
  if p_total_chunks is null or p_total_chunks < 1 or p_total_chunks > 40 then
    raise exception '파일 조각 수가 올바르지 않아요.' using errcode = '22023';
  end if;
  if char_length(v_mime) > 120 then
    v_mime := 'application/octet-stream';
  end if;
  if v_thumb is not null and (v_thumb not like 'data:image/%' or char_length(v_thumb) > 120000) then
    raise exception '썸네일 형식이 올바르지 않아요.' using errcode = '22023';
  end if;

  insert into public.admission_files (post_id, file_name, mime, kind, size_bytes, thumb_data, total_chunks)
  values (p_post_id, v_name, v_mime, p_kind, p_size_bytes, v_thumb, p_total_chunks)
  returning * into v_row;

  return jsonb_build_object('id', v_row.id, 'file_name', v_row.file_name, 'kind', v_row.kind, 'size_bytes', v_row.size_bytes);
end;
$$;

-- 4-8) 파일 내용 조각 올리기 (한 조각 최대 100만 자)
create or replace function public.admission_put_chunk(
  p_token   text,
  p_file_id uuid,
  p_seq     integer,
  p_chunk   text
)
returns boolean
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
declare
  v_total integer;
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  select total_chunks into v_total from public.admission_files where id = p_file_id;
  if not found then
    raise exception '파일을 찾지 못했어요.' using errcode = 'P0002';
  end if;
  if p_seq is null or p_seq < 0 or p_seq >= v_total then
    raise exception '파일 조각 번호가 올바르지 않아요.' using errcode = '22023';
  end if;
  if p_chunk is null or char_length(p_chunk) < 1 or char_length(p_chunk) > 1000000 then
    raise exception '파일 조각 길이가 올바르지 않아요.' using errcode = '22023';
  end if;

  insert into public.admission_file_chunks (file_id, seq, chunk)
  values (p_file_id, p_seq, p_chunk)
  on conflict (file_id, seq) do update set chunk = excluded.chunk;

  return true;
end;
$$;

-- 4-9) 파일 내용 받기 (p_part 를 주면 그 조각만, 없으면 전체)
create or replace function public.admission_get_file(
  p_token   text,
  p_file_id uuid,
  p_part    integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
declare
  v_file public.admission_files;
  v_data text;
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  select * into v_file from public.admission_files where id = p_file_id;
  if not found then
    raise exception '파일을 찾지 못했어요.' using errcode = 'P0002';
  end if;

  if p_part is null then
    select coalesce(string_agg(c.chunk, '' order by c.seq), '') into v_data
      from public.admission_file_chunks c
     where c.file_id = p_file_id;

    return jsonb_build_object(
      'id', v_file.id, 'file_name', v_file.file_name, 'mime', v_file.mime, 'kind', v_file.kind,
      'size_bytes', v_file.size_bytes, 'part', 0, 'parts', 1, 'data', v_data
    );
  end if;

  if p_part < 0 or p_part >= v_file.total_chunks then
    raise exception '파일 조각 번호가 올바르지 않아요.' using errcode = '22023';
  end if;

  select c.chunk into v_data
    from public.admission_file_chunks c
   where c.file_id = p_file_id and c.seq = p_part;

  return jsonb_build_object(
    'id', v_file.id, 'file_name', v_file.file_name, 'mime', v_file.mime, 'kind', v_file.kind,
    'size_bytes', v_file.size_bytes, 'part', p_part, 'parts', v_file.total_chunks,
    'data', coalesce(v_data, '')
  );
end;
$$;

-- 4-10) 첨부 하나 빼기
create or replace function public.admission_delete_file(p_token text, p_file_id uuid)
returns boolean
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog
as $$
begin
  if not private.admission_check_token(p_token) then
    raise exception '잠금이 풀렸어요. 비밀번호를 다시 입력해 주세요.' using errcode = '28000';
  end if;

  delete from public.admission_files where id = p_file_id;
  return found;
end;
$$;

-- 5) 함수 실행 권한 (anon 키로는 아래 RPC 만 호출 가능) --------------------------
revoke all on function public.admission_status() from public;
revoke all on function public.admission_unlock(text) from public;
revoke all on function public.admission_lock(text) from public;
revoke all on function public.admission_list_board(text) from public;
revoke all on function public.admission_save_post(text, uuid, text, text, text, date, boolean) from public;
revoke all on function public.admission_set_fav(text, uuid, boolean) from public;
revoke all on function public.admission_delete_post(text, uuid) from public;
revoke all on function public.admission_add_file(text, uuid, text, text, text, bigint, integer, text) from public;
revoke all on function public.admission_put_chunk(text, uuid, integer, text) from public;
revoke all on function public.admission_get_file(text, uuid, integer) from public;
revoke all on function public.admission_delete_file(text, uuid) from public;

grant execute on function public.admission_status() to anon, authenticated;
grant execute on function public.admission_unlock(text) to anon, authenticated;
grant execute on function public.admission_lock(text) to anon, authenticated;
grant execute on function public.admission_list_board(text) to anon, authenticated;
grant execute on function public.admission_save_post(text, uuid, text, text, text, date, boolean) to anon, authenticated;
grant execute on function public.admission_set_fav(text, uuid, boolean) to anon, authenticated;
grant execute on function public.admission_delete_post(text, uuid) to anon, authenticated;
grant execute on function public.admission_add_file(text, uuid, text, text, text, bigint, integer, text) to anon, authenticated;
grant execute on function public.admission_put_chunk(text, uuid, integer, text) to anon, authenticated;
grant execute on function public.admission_get_file(text, uuid, integer) to anon, authenticated;
grant execute on function public.admission_delete_file(text, uuid) to anon, authenticated;

notify pgrst, 'reload schema';

-- ============================================================================
--  확인용 (선택)
--   select public.admission_status();                            -- ready: true 면 정상
--   select public.admission_unlock('가족비밀번호');                -- token 이 나오면 정상
--   select public.admission_list_board('위에서 나온 token');        -- posts: [] 면 정상
--  ※ 확인용 문장에도 비밀번호를 적어 두지 말고 그때그때 입력하세요.
-- ============================================================================
