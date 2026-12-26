# TAS iOS

Native **SwiftUI** iOS client for **takeaseat (TAS)** — a salon
reservation / customer / revenue management service. This repository is the
iOS counterpart to the web service in [`mjkang0987/tas`](https://github.com/mjkang0987/tas);
its models and networking mirror that backend's `/api/*` surface
(`client/features/*/model.ts`).

The app runs in two modes behind one UI:

- **게스트(오프라인) 모드** — 로그인 없이 로컬 스냅샷(`GuestStore`)에 데이터를 저장하며 사용.
  예약·고객·담당자·서비스·매출·적립금은 전부 동작하고, 서버가 있어야 하는 **쿠폰·회원권·온라인예약
  설정만 로그인 전용**(웹 `shouldUseLocalDb()` 게이트와 동일).
- **로그인 모드** — 소셜 로그인으로 받은 Bearer 토큰으로 백엔드 `/api/*`를 사용.

`TASService`가 이 둘을 자동 분기하므로 화면 코드는 모드를 몰라도 된다.

## Requirements

- Xcode 16+
- iOS 17.0+ deployment target

## Getting started

```bash
open TAS.xcodeproj
```

**TAS** 스킴을 선택해 시뮬레이터에서 실행. 시작 시 저장된 토큰이 있으면 세션을 복원하고,
없으면 로그인 화면(게스트로 시작 가능)을 보여준다.

### Point at your backend

The API base URL resolves in this order (`Core/Config/AppConfig.swift`):

1. `TAS_API_BASE_URL` in Info.plist (set per build configuration), else
2. the default `https://takeaseat.co.kr` (production).

| Env    | URL                            |
|--------|--------------------------------|
| prod   | `https://takeaseat.co.kr`      |
| dev    | `https://dev.takeaseat.co.kr`  |
| local  | `http://localhost:3000`        |

To target dev/local set `TAS_API_BASE_URL` (e.g. a Debug-only
`INFOPLIST_KEY_TAS_API_BASE_URL` build setting) — no code change needed. For
local HTTP, add an ATS exception (or run the backend over HTTPS).

## Project layout

```
TAS/
  App/                 앱 진입점 · 루트 라우팅 (로그인/게스트 → 온보딩 → 탭) ·
                       TabHeader(고객·매출·설정 탭 머리 — 웹 Header: 제목·종·돋보기, HeaderHub 로 종은 캘린더 알림·돋보기는 고객 탭 검색칸 포커스) · layerHeader(시트 머리 — 웹 Layer: 왼쪽 제목·작은 회색 부제·테두리 버튼·×) · LayerFooter(시트 바닥 취소·저장 줄, `error` 를 주면 버튼 위에 오류 문구) · AddPillButton(머리 '＋ 예약'·'＋ 고객' 보라 알약) ·
                       WebAside(iPad 등 넓은 화면의 웹 PC 왼쪽 메뉴 — 200pt 어두운 메뉴·접기 버튼 AsideToggleButton, 휴대폰은 아래 탭)
  Core/
    Config/            AppConfig — API base URL · Google 클라이언트 ID
    Networking/        APIClient · TASService · Loadable · APIError
    Session/           SessionStore · KeychainTokenStore · MobileToken
    Storage/           GuestStore · GuestSnapshot · LocalStore (오프라인 로컬 DB)
    Notifications/     ReminderScheduler — 예약 알림(로컬 알림 등록·알림 누르면 상세) · 안내 알림(전날 저녁: 내일부터 7일 · 당일 아침: 오늘부터 7일, 그 날 건수, 누르면 그 날 목록, 64개 한도를 나눠 씀)
    RemindList         전날 안내 대상·진행·알림 문구·저녁/아침 알림 시각·아침 대상(웹 remindList.ts 이식) · 매장 안내 알림 설정 `NoticeAlerts`
    ReservationReminder 예약 알림 대상·시각·내용(웹에 없는 앱 기능, 안드로이드와 같은 규칙)
    UI/                LoadableView(불러오는 중·실패는 본문 자리를 다 채움 — 탭 머리가 가운데로 안 내려오게) · RetryNotice(자리 안 오류 문구 + '다시 시도') · PageHero(웹 PageHero — 영문 eyebrow·설명, 고객·매출 화면 위) · Badges(BadgeTone·StatusBadge·StatusCountBadge) ·
                       ServiceChip(시술 배지) · FilterChip · ColorAccents ·
                       ReservationInfoCard(예약 목록 공용 행 — 캘린더·고객 상세·매출 드릴다운) ·
                       Theme(공용 디자인 값 — 글자색·의미 색·글자 단계 tas*·어두운 화면·시트 모서리 12pt `.tasSheet`, 웹·안드로이드와 같은 값) · TelLink(연락처 → 전화) · Toast(저장·삭제 결과 — `.toast($toast)`, 버튼 하나 붙이면 8초 — 웹 ToastAction) · TimelineNowLine(현재 시각 선 — 일·3일·주 오늘 칸) · ActionButtonStyle(레이어 아래 버튼 줄 — 주·위험 테두리·보통) ·
                       MemoTagPill(고객 메모 태그) · MemoTagEditor(태그 ✕ 삭제·색 8개·입력 — 고객 수정 폼·명단 펼친 행 공용) · Binding.emptyAsZero(숫자 칸 — 비우면 0. `Int` 를 바로 묶으면 마지막 숫자가 남는다) · FormField·SelectMenu(웹 formControl·select — 이름 붙은 테두리 칸, 칸 전체가 눌리는 메뉴 · 예약·고객·결제·적립금 폼 공용) · Color+Hex(adaptive · dangerText · linkText · brandFill=흰 글자 채움) ·
                       ServiceColor(서비스별 색) · Formatting · StoreClosedStyle
    KST.swift          매장 기준(Asia/Seoul) 날짜 유틸(주는 일요일 시작) · 요일 라벨(weekdayLabels 월~일 데이터 순서 · calendarWeekdayLabels 일~토 달력 머리)
    ReservationOverlap 담당자 중복 예약(겹침) 판정 공용 유틸
    ServiceRename      서비스 이름·가격·시간 변경을 앞으로의 미결제 예약에 반영(웹 buildServiceCatalogReservationUpdates)
    PointMath          적립금 산식(적립/사용·취소 환원 · PointRecharge 충전 · PointAdjust 수동 적립/차감 — 화면들이 공용) 공용 유틸
    NameSort           이름 정렬 규칙(고객 가나다순 · 담당자 영문→한글→기타)
    CustomerStats      고객 예약 집계(예약/완료/취소/노쇼 · 최근 시술) — 지난 예약은 완료로 판정
    RevenueStats       매출 대상·결제완료·신규/재방문 고객 판정(웹 revenue.ts 이식) · 가격 없는 예약을 서비스 합계로(불러올 때)
    MessageTemplate    손님 안내 문구(웹 messages/template.ts 이식) — 종류·기본 문구·변수 채우기(빈 줄 빼기)·상태 변경/요청 결정 → 종류·모르는 종류 보존
    ReservationDiff    예약 필드 변경(전 → 후)·과거 시작 판정 — 변경 이력과 예약 변경 확인 공용(웹 getChangedFields·isPastTime)
    Chosung            한글 초성 검색(웹 chosung.ts 이식) · SearchHighlight 검색 매치 하이라이트 구간(웹 search-highlight.ts 이식)
  Models/              Reservation · Customer · Assignee · Service · Store · Notice ·
                       Coupon · Membership · BookingRequest · Common (웹 model.ts 미러링)
  Features/
    Login/             소셜 로그인(웹 위임 + 네이티브 Google + Apple) · 게스트 시작
    Guest/             약관 동의 · 온보딩
    Detail/            DetailStack — 상세 끝없이 쌓기(예약 ↔ 고객, 안드로이드 DetailStack 과 같은 동선).
                       캘린더·고객·매출 탭이 같은 DetailSheet 로 예약·고객 상세(변경·수정 포함)를 연다
                       웹과 같은 링크: 예약 카드 고객명 → 고객 · 주/3일 날짜 머리 → 일 · 예약 요청 → 예약 · 연락처 → 전화
    Calendar/          일(타임라인)/주/월/년 · 예약 생성·수정·결제·이력 · 알림 종(곧 시작하는 예약·온라인 예약 요청) ·
                       종 왼쪽 네이버 예약 '지금 동기화'(오너·연동 허용 매장·Gmail 연결일 때만, 결과는 토스트 — 판정·문구 `Core/NaverSync`)
    Customers/         고객 CRUD · 병합 · 적립금 조정
    Assignees/         담당자 CRUD · 근무시간
    Services/          서비스 카탈로그
    Messages/          손님에게 안내 보내기 창(종류 탭 확정·변경·취소·전날 안내 · 글 고치기·복사·문자·카카오톡 공유) · 설정 > 안내 메시지 문구 틀 ·
                       상태 변경·새 예약 저장 뒤 '안내 보내기' 토스트 제안(새 예약은 확정·네이버 아님·오늘 이후·번호 있음일 때만, 전날 안내는 권하지 않음)
                       복사·문자·카카오톡을 누르면 '보냄 표시'를 남김(`POST /api/reservations/notice`, 게스트는 기기) → 예약 상세 안내 버튼 아래
                       "확정 안내 보냄 12/8 14:02 [보냄 취소]" 줄(웹 noticeLines 규칙, 모델·판정 `Models/NoticeSent`), 변경은 `.reservationNoticeChanged` 알림으로 탭에 반영
                       보내는 길(복사·문자·카카오톡·보냄 표시)은 `MessageSend` 하나로 보내기 창·목록이 같이 씀
                       `NoticeListView` 안내 목록(날짜를 받음 — 알림·알림 종 '당일 아침 안내'·'전날 안내' 줄에서 열림, 오늘이면 시작 전 예약만·글의 '내일'은 '오늘'로, 줄마다 문자·카톡·보냄 취소) ·
                       설정 > 안내 메시지 맨 위 '안내 알림' 카드(전날·당일 아침 켜기·시각, 권한 꺼짐이면 기기 설정 열기)
    Notices/ Coupons/ Memberships/   설정 하위 관리 화면
    Revenue/           매출(웹 휴대폰 배치 — 오늘·7일·30일·기간 · 담당자 · 예약완료/예약매출 · 숫자 카드 2열 · 일별 목록 펼치기 · 아래 추이·담당자별) — 숫자 카드를 누르면 근거 목록(RevenueDetailListView)
                       칩은 웹 RevenueFilters 모양(FilterChip .fill/.inverse/.outline), 날짜 칸은 테두리 사각 칸 + 기본 달력, 합계 줄은 탭바 위에 붙음,
                       '다운로드'는 웹 exportRevenueToExcel 과 같은 칸의 CSV 를 공유 시트로(RevenueExport — 예약만, 충전 매출은 웹처럼 빠짐)
    Settings/          웹 /menu 모양 — 머리 카드 · 매장 관리(안에서 영업시간·휴무) · 적립금 · 회원권 · 쿠폰 · 고객 예약 설정 · 공지 · 서비스 · 담당자 · 계정 관리(로그인 · 별명 수정 · 회원탈퇴) · SNS 연동 · 멤버 관리(오너만) · 고객센터 · 사용 안내 · 로그아웃(게스트는 확인 · 'SNS 계정 연동하기'로 로그인 화면) · 예약 알림
  Resources/           Assets.xcassets (AppIcon, AccentColor)
  PrivacyInfo.xcprivacy 개인정보 매니페스트 — 추적 안 함, UserDefaults CA92.1, 수집 유형은 App Store 개인정보 라벨 답안과 같게
  TAS.entitlements     Sign in with Apple
TASTests/              유닛 테스트 (XCTest, @testable import TAS)
```

## Architecture

- **MVVM** with `@Observable` view models / stores.
- `APIClient` — thin async/await HTTP layer. 로그인 시 Keychain의 **Bearer 토큰**을
  `Authorization` 헤더로 붙인다(서버 `getApiSession`이 쿠키 대신 인식). 401 시 토큰 폐기.
  쓰는 중 Bearer 요청이 401(내보낸 직원·탈퇴)이면 `.sessionUnauthorized` 알림 → `SessionStore.expireSession` 이 한 번만 로그아웃하고
  로그인 화면 오류(`lastError`, '로그인 오류' 창)로 '로그인이 만료됐어요. 다시 로그인해 주세요.'(로그인 요청 `api/mobile-auth/*`·옛 토큰·앱 시작 중은 제외, 게스트 데이터는 그대로).
- `TASService` — 타입 지정 엔드포인트. 게스트 모드면 `GuestStore` 로컬 스냅샷을,
  로그인 모드면 API를 읽고 쓴다(웹 `shouldUseLocalDb()`와 동일 분기).
- `Loadable<Value>` drives idle / loading / loaded / failed UI states.
- 예약은 달 단위로 받는다(`CalendarViewModel`, 웹 `calendarStore` 이식): 보이는 달 ±1 + 오늘 달만 받고, 받은 달은 다시 받지 않는다.
  주·3일은 걸친 달을 모두 받는다. 다른 달 옮기기·새 예약 날짜는 그 달/날을 먼저 받은 뒤 겹침을 본다.
  재조회(앱 복귀·동기화·병합 뒤)는 받은 달을 비우고 보이는 달만 다시 받는다. 고객 상세는 고객별 조회, 매출은 기간 조회 + 이전 방문일, 연 보기는 서버 요약, 상세 이력은 단건 조회.
  고객 상세·고객 탭 펼친 행은 고객별 조회를 받기 전엔 예약 개수·노쇼를 그리지 않고 스피너(받은 달 일부로 그리면 '(1)'처럼 깜빡인다). 게스트도 같은 길(기기 스냅샷 조회라 바로 끝난다).
  받는 중 표시는 공용 `DelayedProgressView`: 처음 0.3초는 같은 높이로 자리만 비우고, 그래도 안 끝나면 스피너(빠른 응답에서 스피너가 번쩍이지 않게, 웹·안드로이드 공통 규칙).
  받는 중이거나 못 받은 것은 빈 목록·0건·숨김으로 보이지 않는다(웹 #369): 못 받으면 그 자리에 공용 `RetryNotice`(문구 + '다시 시도').
  고객 탭 펼친 행, 예약 상세 '변경 이력', 연 보기 12칸(`yearSummaryStatus`), 월·연 아래 목록(`monthStatus`: 받은 달만 '예약이 없습니다')이 이 규칙을 따른다.
- 색·라벨·판정·산식은 하드코딩하지 않고 웹 정의를 이식(`ReservationOverlap`,
  `PointMath`, `ServiceColor` 등 공용화). 자세한 컨벤션은 `CLAUDE.md`.
- 캘린더 머리는 툴바 대신 화면 위에 그린다(웹 `CalendarHeader` 차례): ① 오늘·‹·›·날짜 제목(▾, 기본 달력 팝오버)·'＋ 예약'
  ② '전체보기' 고르기·종·돋보기 ③ 일~년 탭. 넓은 창(641pt 이상)은 ①②가 한 줄, 큰 글자는 '＋ 예약'을 맨 위로 올리고 제목을 따로 한 줄.
  제목 글자는 `CalendarView.headingLabel`(웹 '2026 / 12 / 3', '2026 / 11 - 12'). 첫 화면 폭은 묶는다(로그인 380pt, 동의·온보딩 460pt).
- 타임라인은 웹처럼 1시간 100pt, 블록은 담당자 색 1px 테두리. 휴무는 일 타임라인 바탕을 칠한다(요약 줄 없음).
  오늘을 열면 지금 시각 선이 화면 위 72pt 아래에 오게 스크롤(웹 scroll-margin-top, `scrollsToNow`), 3일·주 날짜 머리는 위에 붙는다(웹 sticky).
  취소·노쇼 이름은 취소선. 일~년 탭 등 세그먼트는 고른 칸 글자가 보라·굵게(`TASApp.styleSegmentedControls`).
  신규 배지: 첫 방문일은 서버가 계산해 `/api/customers`에 담아 준다. 게스트만 로컬 예약에서 다시 센다(`Customer.syncFirstVisitDates` = 웹 `syncCustomerFirstVisitDates`).
  월·연 목록 머리는 `listHeader`(날짜·건수·금액, 월 목록은 '＋'로 그날 예약 추가).
- 넓은 화면(콘텐츠 641pt 이상, 웹 `ReservationListSection` 과 같은 기준): 월·연 보기 예약 목록은 달력 오른쪽 기둥(30%, 200~280pt)이고 월 달력 줄은 남은 높이를 나눠 채운다.
  매출은 차트가 일별 목록 위(웹 데스크톱 차례).

## Authentication

로그인은 **모바일 인증 브리지**로 동작한다(웹 NextAuth 쿠키 세션에 앱을 붙이지 않고 Bearer 토큰 사용):

- **웹 위임(기본)** — `ASWebAuthenticationSession`(진짜 Safari)으로 웹 `/login`을 열어
  소셜 로그인 → `tasios://auth/callback?code=` → `/api/mobile-auth/exchange`로 Bearer 교환.
  Google/Kakao/Naver 3사 지원. 계약: [`docs/auth-mobile-bridge.md`](docs/auth-mobile-bridge.md).
- **네이티브 Google(선택)** — `GoogleSignIn` SDK로 직접 로그인해 id_token을 받아
  `/api/mobile-auth/google`에서 Bearer 교환. `Info.plist`의 `GIDClientID`가 설정되면 활성화,
  없으면 자동으로 웹 위임으로 폴백. 셋업·백엔드 계약: [`docs/GOOGLE_SIGNIN.md`](docs/GOOGLE_SIGNIN.md).
- **Apple 로그인** — 다른 셋과 같은 모양의 버튼(provider 목록 맨 위, 밝은 테마 검정·어두운 테마 흰색, 네 버튼 모두 왼쪽 로고). 원래 nonce 의 SHA256 을
  `request.nonce` 로 싣고(scope 이름·이메일), 성공하면 `POST /api/mobile-auth/apple` `{identityToken, authorizationCode, nonce, fullName?}` 로
  Bearer 교환(응답은 `/exchange` 와 같은 모양) → 다른 로그인과 같은 뒤처리. 취소는 조용히, 실패는 '로그인 오류' 창.
  권한은 `TAS/TAS.entitlements`(`com.apple.developer.applesignin`). 순수 로직은 `AppleSignIn`.
- **게스트 데이터 이관** — 로그인 직후 로컬 게스트 데이터가 있고 사장님 계정이면, 계정에 처리위탁 동의(`/api/account/me` 약관 버전)가 없을 때
  먼저 '추가 동의 필요' 시트(`ConsentDpaSheet`, 웹 `ConsentDpaLayer`)로 받아 `/api/consent` 에 적고(동의 안 하면 로그아웃, 게스트 데이터는 그대로), `/api/migrate-local`로
  계정에 이관(이미 매장이 있으면 확인 후 진행). 이관으로 생긴 담당자가 기존 담당자와 이름이 같으면
  쌍마다 병합/따로 유지를 묻는다(웹 `GuestMigrationLayer`). 게스트가 바꾼 안내 알림 설정(`noticeAlerts`)도 같이 보내
  서버는 매장 값이 비어 있을 때만 채운다(웹 #366). 이관 뒤 매장을 다시 받아 기기 안내 알림을 그 값으로 다시 건다.
  매장 이름은 서버 키 `shopName` 으로 보낸다(스냅샷 키는 `storeName`, 웹·안드로이드와 같음).
  게스트가 로그인으로 가는 길: 설정(넓은 화면은 왼쪽 메뉴) '로그아웃' 확인 창의 'SNS 계정 연동하기'(웹 `AsideGuestLogout`·안드로이드와 같은 자리·문구).
  데이터를 두고 로그인 화면으로 가며, 로그인하면 이관, '게스트로 사용하기'면 그대로 돌아온다.

- **SNS 추가 연결** — 앱이 비밀값(verifier)과 그 해시(challenge)를 만들어 `/api/account/link`(Bearer)로 시작 →
  웹 인증창에서 그 SNS 로그인 → `tasios://auth/callback?link_result=` → `/api/account/link-confirm`(Bearer + verifier)에서 붙인다.
  인증창 안에서는 아무것도 붙지 않아서, 남이 만든 연결 주소를 열어도 그 사람 계정에 붙지 않는다.

> ⚠️ **백엔드/키 의존**: 웹 위임은 `tas`의 `/api/mobile-auth/*`가, 네이티브 Google은
> iOS OAuth 클라이언트 ID + `/api/mobile-auth/google`가 준비되어야 실제 로그인이 된다.
> Apple 로그인은 App ID 의 'Sign in with Apple' 기능 + `/api/mobile-auth/apple` 배포가 필요하다.
> 커스텀 스킴 `tasios`(+ Google 리버스 클라이언트 ID)는 `TAS/Info.plist`에 등록.

## Backend endpoints used

| 도메인 | 엔드포인트 | 메서드 |
|--------|-----------|--------|
| 예약   | `/api/reservations` | GET · POST · PUT · PATCH · DELETE |
| 예약 조회 | `/api/reservations?from=&to=`(달 단위) · `?id=`(단건+이력) · `?customerId=` · `/api/reservations/summary?year=`(연 요약) · `?priorVisitsBefore=`(이전 방문일), `/api/customers/summary`(고객 집계). 무파라미터 전체 조회는 쓰지 않는다(게스트만 로컬 전체) | GET |
| 고객   | `/api/customers`, `/api/customers/merge` | GET · POST |
| 담당자 | `/api/assignees`, `/api/assignees/merge`(이관 뒤 같은 이름 병합, 로그인 전용) | GET · PUT · DELETE · POST |
| 서비스 | `/api/services` | GET · PUT |
| 공지·쿠폰·회원권 | `/api/{notices,coupons,memberships}` | GET · POST · PUT · DELETE |
| 쿠폰·회원권 발급 | `/api/{coupon-issue,membership-issue}`, `/api/membership-use` | POST · DELETE (로그인 전용) |
| 매장   | `/api/store`(`?checkSlug=`·`bookingSettings`·`messageTemplates`·`noticeAlerts` 포함), `/api/user/stores` | GET · PATCH · PUT |
| 예약 요청 | `/api/book-requests`(신청·변경·취소 승인 대기) | GET · POST (로그인 전용) |
| 인증   | `/api/mobile-auth/{exchange,google}`, `/api/migrate-local`, `/api/consent` | POST |
| 계정·SNS | `/api/account/{linked,unlink,link,link-confirm}`(연결 목록·해제·연결 시작·연결 확인), `/api/user/nickname`(별명) | GET · DELETE · POST · PATCH (로그인 전용) |
| 멤버·초대 | `/api/members`, `/api/invites`(오너 전용) | GET · POST · PATCH · DELETE |
| 네이버 예약 | `/api/gmail/status`(연결 여부), `/api/naver-booking-sync`(지금 동기화) — 오너 전용 | GET · POST |

## Testing

유닛 테스트는 `TASTests`(호스티드, `@testable import TAS`)에 있고, 순수 로직 위주로 커버한다:
겹침 판정(`ReservationOverlap`) · Store 디코딩 · 고객/예약 헬퍼 · 매출 집계·추세 ·
게스트 스냅샷 CRUD/병합(`GuestStore`) · 적립 산식(`PointMath`) · 이관 인코딩(`MigrateLocalBody`, 안내 알림 포함) · 401 로그아웃 판정(`SessionExpiryTests`) ·
매출 판정·신규/재방문·방문 간격(`RevenueStats`)과 드릴다운 목록 구성(`RevenueViewModel`) ·
업종 카탈로그(`ShopCatalog` — 목록에서 내린 업종의 라벨 해석·Picker 노출) ·
예약 설정 검증·디코딩(`BookingSettings` — 슬러그·연락처 형식, 기본 안내문구, 부분 응답 폴백) ·
서비스 색·시술 문자열(`ServiceColor` — 서비스별 농도, 레거시 이름, `+` greedy 분리) ·
고객 집계(`CustomerStats` — 지난 예약 완료 판정, 최근 시술, 상태 그룹) ·
근무시간 요약(`DaySchedule.summarize` — 구간 묶기·결손 스케줄) · 이름 정렬(`NameSort`) ·
한글 초성 검색(`Chosung`) · 검색 매치 하이라이트 구간(`SearchHighlight`) ·
고객 검색 필터·매치된 메모 태그 산출(`CustomersViewModel.filterResult`) ·
예약 알림 대상·시각·내용·한도(`ReservationReminder`) ·
전날 안내 대상·진행·저녁 알림 시각, 당일 아침 대상·알림, 안내 알림 설정 읽기(`RemindListTests`) ·
초대코드 남은 시간·멤버 디코딩·SNS 연결 콜백과 challenge(`AccountModelsTests`) ·
네이버 예약 동기화 버튼 노출 조건·결과 토스트 문구(`NaverSyncTests`) ·
달 단위 불러오기(`MonthLoadTests` — 불러올 달 계산·이어진 달 묶음·받은 달 갈아끼우기, 무파라미터 조회 없음, 받은 달 재조회 없음, 게스트 스냅샷 보호).

```bash
xcodebuild test -project TAS.xcodeproj -scheme TAS \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## CI

- `ios-build.yml` — 시뮬레이터 대상 빌드 검증(서명 불필요).
- `ios-test.yml` — 시뮬레이터에서 유닛 테스트 실행.
- `testflight.yml` — 커밋 메시지에 `[tf]`가 있으면 TestFlight 업로드(설정: `docs/TESTFLIGHT.md`).

## Roadmap

진행 상황·다음 작업의 소스오브트루스는 [`plan.md`](plan.md). 요약:

- 🔒 로그인 활성화: iOS OAuth 클라이언트 ID + 백엔드 `/api/mobile-auth/*` 배포
- ✅ 네이버 예약 수동 동기화(캘린더 종 옆, **허용 매장 한정** — `/api/store`의 `naverBookingEnabled`). 자동(정시) 동기화는 웹·서버 몫
- 🔒 백엔드 신설: 쿠폰·회원권 발급/차감, 온라인 예약 유입
- 출시 준비(App Store Connect), 접근성/다크모드 재점검

## Regenerating the project

`TAS.xcodeproj` is committed and lists source files explicitly, so **new files
must be added by regenerating** with the `project.yml`
([XcodeGen](https://github.com/yonaskolb/XcodeGen)) — otherwise the build can't see them
(2026-10-22 확인: 새 파일이 빌드에서 빠졌다 — 예전 설명의 "synchronized folder groups"는 지금 프로젝트와 다르다):

```bash
brew install xcodegen && xcodegen generate
```
