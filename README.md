# 📚 입시·진로 정보

아이의 입시·진로 자료를 한곳에 모으는 가족 공유 웹앱입니다.

1. **🔗 사이트 모음** — 관련 사이트 22곳을 기본으로 넣어 두고 직접 **추가·수정·삭제**하며 **카테고리**도 관리하는 링크 모음 (이 기기 브라우저에 저장)
2. **📋 정보 게시판** — 제목·카테고리·본문에 **사진과 문서 파일**을 여러 개 붙여 올리는 게시판 (가족 Supabase 서버에 저장 → 폰·PC에서 함께 보임)

- **주소**: https://taetae9595.github.io/admission-links/
- **SQL 복사 페이지**: https://taetae9595.github.io/admission-links/copy-sql.html
- **저장소**: https://github.com/taetae9595/admission-links

## 🔒 잠금

- 앱을 열면 **비밀번호 입력 화면**이 먼저 나옵니다. 비밀번호는 코드에 들어 있지 않고 가족 Supabase 서버가 확인합니다(가족 달력·독서기록과 같은 가족 비밀번호).
- **이 기기에서 기억하기**를 켜면 비밀번호 대신 서버가 발급한 **잠금 해제 토큰**만 이 브라우저에 저장돼, 다음부터는 잠금 화면 없이 바로 열립니다. (토큰은 30일 유효, 끄면 탭을 닫을 때까지)
- 상단 `🔒 잠금`을 누르면 즉시 다시 잠기고 이 기기의 토큰도 지워집니다.
- 게시판 서버 설정(SQL) 전에도 잠금 화면에서 비밀번호를 확인한 뒤 **사이트 모음은 그대로 사용**할 수 있습니다.

## 📋 정보 게시판 (사진·문서 첨부)

- 상단 탭 **`🔗 사이트 모음` | `📋 정보 게시판`** 으로 화면을 오갑니다.
- 카테고리 필터(`전체 · ⭐중요 · 고입 · 대입 · 주제탐구 · 수행평가 · 독서활동 · 기타`), 검색(제목·본문·파일명), 정렬(`⭐중요 우선` · `최신순` · `오래된순`)
- **글쓰기 / 수정 / 삭제**: 제목, 카테고리, 작성일, 본문·메모, `★ 중요`(상단 고정), 첨부 파일 여러 개
  - `🖼️ 사진 여러 장`으로 사진을 **한 번에 여러 장 골라** 누적 첨부(`📎 파일 고르기`는 사진·문서를 함께 선택), 이미 붙인 파일은 건너뜀
  - 첨부 미리보기는 **작은 그리드 타일**로 보이고, 모달 본문만 스크롤되어 `취소`·`올리기` 버튼은 화면 아래에 항상 보임
  - 올리는 동안 `올리는 중… 1/10` 진행 표시, 실패한 파일은 `↻ 다시`를 누르면 이어서 다시 올림
- **사진** (`jpg · jpeg · jfif · png · webp · gif · bmp · avif · heic · heif`)
  - 올릴 때 **최대 1600px로 줄이기(권장)** 또는 **원본 그대로** 선택
  - 목록에는 가벼운 **썸네일**만 보이고, 누르면 **크게 보기**(라이트박스) + 다운로드
- **문서** (`pdf · hwp · hwpx · doc · docx · xls · xlsx · ppt · pptx · txt · zip · csv · md`)
  - 파일명·확장자 배지·용량 표시, 누르면 바로 다운로드 (PDF는 `👁` 새 창 보기)
- **한 파일 최대 10MB**, 무료 저장 공간은 약 500MB — 게시판 상단에 `저장 ○MB / 500MB`가 표시됩니다.
- 목록을 불러올 때는 파일 내용을 내려받지 않고, **하나를 누를 때만** 서버에서 조각으로 나눠 받습니다(`admission_get_file`).
- 다른 기기(폰·PC)에서 올린 글은 게시판 상단 **`🔄 새로고침`**을 누르면 보입니다.

## 처음 한 번: Supabase 설정 (SQL 실행)

게시판은 기존 가족 앱과 같은 Supabase 프로젝트(`tuejokazctxejnpjmwwt`)를 쓰며, 기존 표·함수는 건드리지 않습니다.

1. 핸드폰에서 **https://taetae9595.github.io/admission-links/copy-sql.html** 열기
2. **`📋 SQL 한 번에 복사하기`** 누르기
3. **`🚀 Supabase SQL Editor 열기`** 누르기 → 로그인돼 있으면 바로 열림
4. SQL Editor의 기존 글자를 모두 지우고 **붙여넣기** → 오른쪽 위 초록색 **`Run`** 누르기
   - `Potential issues detected` 창이 뜨면 맨 위 초록색 **`Run and enable RLS`** 누르기
5. 끝입니다. 비밀번호를 새로 정할 필요 없고, 다시 실행해도 안전합니다.

설정 전에는 앱 상단에 노란 안내 띠와 게시판 안내가 뜨며, 사이트 모음은 그대로 동작합니다.

### 직접 SQL Editor에서 실행하려면

- 파일: [`supabase-setup.sql`](supabase-setup.sql) 전체를 [SQL Editor](https://supabase.com/dashboard/project/tuejokazctxejnpjmwwt/sql/new)에 붙여넣고 `Run`
- 만드는 것: `admission_posts`(글), `admission_files`(첨부 정보), `admission_file_chunks`(첨부 내용 조각), `admission_sessions`(잠금 토큰 해시)과 `admission_*` RPC 함수들
- 세 표는 RLS 켜짐 + 정책 없음 + anon 권한 회수 → anon 키로는 RPC를 통해서만 접근하며, 모든 RPC가 잠금 해제 토큰을 확인합니다.

## 🔗 사이트 모음

- 기본 카테고리(순서 고정, 웹에서 추가·이름 변경·순서 변경·삭제 가능): **고입 · 대입 · 주제탐구 · 수행평가 · 독서활동 · 기타**
- 사이트 추가·수정·삭제: `＋ 사이트 추가` 또는 카드의 `✏️ 수정` / `🗑 삭제` — 이름, 주소(`https://` 자동 보정), 카테고리, 한 줄 메모, 태그(쉼표 구분), ★ 즐겨찾기
- 카테고리 관리: 상단 `🏷️ 카테고리 관리` — 추가, 이름 변경(✏️), 순서 변경(▲ ▼), 삭제(삭제한 카테고리의 사이트는 `기타`로 이동)
- 탭: `전체` · `⭐ 즐겨찾기` · 카테고리별 (개수 표시) / 검색: 이름·주소·메모·태그 / 정렬: `⭐ 즐겨찾기 우선`(기본) · `최근 추가순` · `이름순`
- 백업·복원: `💾 백업·복원` — JSON 내보내기(`admission-links-backup-YYYYMMDD.json`), JSON 가져오기(교체 전 확인), 기본 목록으로 초기화

### 기본 내장 사이트 (22곳)

| 카테고리 | 이름 | 주소 |
|---|---|---|
| 고입 | 대구광역시교육청 | https://www.dge.go.kr |
| 고입 | 학교알리미 | https://www.schoolinfo.go.kr |
| 고입 | 고입정보포털 | https://www.hischool.go.kr |
| 고입 | 수성구 입시 설명회 정리 | https://taetae9595.github.io/suseong-briefing/ |
| 대입 | 대입정보포털 어디가 | https://www.adiga.kr |
| 대입 | 한국대학교육협의회 | https://www.kcue.or.kr |
| 대입 | EBSi | https://www.ebsi.co.kr |
| 대입 | 대학알리미 | https://www.academyinfo.go.kr |
| 주제탐구 | 사이언스올 | https://www.scienceall.com |
| 주제탐구 | 국립중앙과학관 | https://www.science.go.kr |
| 주제탐구 | KCI 한국학술지인용색인 | https://www.kci.go.kr |
| 주제탐구 | RISS | https://www.riss.kr |
| 수행평가 | 에듀넷 티-클리어 | https://www.edunet.net |
| 수행평가 | 국가법령정보센터 | https://www.law.go.kr |
| 수행평가 | 통계청 KOSIS | https://kosis.kr |
| 수행평가 | 공공데이터포털 | https://www.data.go.kr |
| 독서활동 | 독서로 | https://read365.edunet.net |
| 독서활동 | 국립어린이청소년도서관 | https://www.nlcy.go.kr |
| 독서활동 | 도서관 정보나루 | https://www.data4library.kr |
| 독서활동 | 우리동네 책찾기 | https://winterbear1230.github.io/books/ |
| 기타 | 커리어넷 | https://www.career.go.kr |
| 기타 | 나이스 학생·학부모서비스 | https://www.neis.go.kr |

## 저장 방식과 주의

- **사이트 모음**은 그 브라우저의 `localStorage`(키 `admission-links:v1`)에만 저장됩니다. 다른 기기로 옮기려면 `💾 백업·복원 → JSON 내보내기` 후 새 기기에서 가져오세요.
- **정보 게시판**(글·사진·문서)은 가족 Supabase 서버에 저장돼 같은 비밀번호를 아는 기기끼리 함께 보입니다.
- 브라우저의 '사이트 데이터 삭제'를 하면 사이트 모음 목록과 기억하기 토큰이 사라지니, 정리 전에 JSON 백업을 해 두세요.
- 개인 정보(이름·전화번호·주소 등)는 코드와 기본 목록 어디에도 들어 있지 않습니다.

## 파일 구성

| 파일 | 설명 |
|---|---|
| `index.html` | 앱 전체 (잠금 화면 · 사이트 모음 · 정보 게시판 · 사진 여러 장 첨부 모달) |
| `copy-sql.html` | SQL 한 번에 복사 → Supabase SQL Editor로 이동하는 안내 페이지 |
| `supabase-setup.sql` | Supabase SQL Editor에 한 번 실행하는 설정 SQL |
| `README.md` | 이 문서 |

## 실행 방법

- 배포 주소를 브라우저로 열면 바로 사용할 수 있습니다.
- 로컬에서 열려면 `index.html`을 브라우저로 열거나, 폴더에서 `python3 -m http.server 8000` 실행 후 `http://localhost:8000/` 접속.
- 외부 라이브러리·CDN·폰트 요청이 없어 인터넷이 느려도 화면이 그대로 뜹니다 (시스템 글꼴 사용).
