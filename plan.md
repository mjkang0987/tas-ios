# plan.md — tas-ios

> takeaseat(TAS) iOS 클라이언트의 태스크 소스오브트루스.
> 백엔드는 [`mjkang0987/tas`](https://github.com/mjkang0987/tas)(로컬 `/workspace/tas`). 구조는 `README.md`, 버전 규약은 `CLAUDE.md`.
>
> _상태_ ⬜ 예정 · 🟡 진행 · ✅ 완료 · 🔒 외부 준비 필요(키/설정)
> _작업 브랜치: 세션마다 지정되는 `claude/*` 브랜치(현재 `claude/customer-search-initial-consonant-lli2i9`).
> 머지된 PR 브랜치엔 이어붙이지 말고 머지된 default에서 새로 딴다._

---

## 🟡 로그인 버튼 모양 맞추기 (`fix/login-buttons`)
- 요구(2026-12-26): 로그인 화면에서 Apple 버튼만 모양이 다르다 → 첫 심사 전에 맞춘다.
- 원인: Apple 만 시스템 `SignInWithAppleButton` 이라 글자 크기를 시스템이 정하고 로고가 있다. 나머지 셋은 글자만 있는 직접 그린 버튼.
- 구현: 새 컴포넌트 없이 Apple 도 기존 `providerButton` 으로 그린다. Apple 지침상 로고는 뺄 수 없어 네 버튼 모두 왼쪽에 로고를 넣는다
  (Apple 은 SF Symbol `apple.logo`, 나머지는 SVG 에셋). 문구는 Apple 이 정한 'Apple로 로그인', 셋은 웹 라벨 그대로.
  로그인 요청은 SwiftUI `authorizationController` 로 보낸다. nonce·scope·서버 교환은 그대로.
- 영향 파일: `LoginView.swift`, `SessionStore.swift`(`signInApple`), `Assets.xcassets`(LoginGoogle·LoginKakao·LoginNaver), `README.md`.
- 예상 결과: 네 버튼의 높이·글꼴·로고 자리가 같다. Apple 로그인 동작은 그대로.
- 검증: `xcodebuild test` 356개 통과(글자 자리 여백을 넣기 전 코드로 실행, 그 뒤는 빌드·화면으로 확인). iPhone 18 Pro 시뮬레이터: 밝은·어두운 테마, 가장 큰 글자(로고와 안 겹침),
  Apple 버튼 → 시스템 창 → 닫기 → '로그인 오류' 창. 시뮬레이터에 Apple 계정이 없어 새 버튼으로 로그인 성공까지는 실기기에서 봐야 한다.
- 버전: 1.0.0 그대로(스토어 출시 전).

---

## ✅ 금액 칸을 비우면 마지막 숫자가 남는 문제 (`fix/empty-number-field`)
- 요구(2026-12-26): 결제에서 20,000을 다 지우고 저장하면 오류 없이 **2원으로 결제완료**가 된다(iPhone 18 Pro 시뮬레이터에서 재현).
- 원인: `TextField(value: Binding<Int>, format: .number)` 은 빈 글자를 숫자로 못 바꿔 값을 고치지 않는다. 지우는 동안 마지막으로 읽힌 "2"가 남는다.
- 구현: `Binding<Int>.emptyAsZero`(`Binding<Int?>` — 비우면 0, 0이면 빈 칸이라 안내 글자가 보인다)를 `FormField.swift` 에 두고, `Int` 를 쓰는 숫자 칸이 모두 쓴다.
  이미 `Int?` 인 적립금 충전·조정 시트는 그대로.
- 예약 설정 '최대 예약 가능 일수'는 최소 1이라, 지우는 순간 1로 바뀌면 "60"이 "160"이 된다 → 입력 중에는 위쪽만 막고, 비운 채 저장하면 오류로 알린다.
- 서비스 소요시간 안내 글자 "30" → "0": 비우면 0으로 저장되는데 30이 보이면 틀리게 읽힌다.
- 영향 파일: `FormField.swift`, `ReservationPaymentView`, `CustomersView`, `PointSettingsEditView`, `BookingSettingsEditView`, `MembershipFormView`, `CouponFormView`, `ServiceFormView`, `PointMathTests`, `README.md`.
- 검증: `xcodebuild test` 356개 통과(새 `testEmptyNumberFieldIsZero`). iPhone 18 Pro 시뮬레이터 게스트: 결제 금액 비움 → 합계 0원·오류로 막힘,
  이어서 15000 입력 → 15,000원 저장, 서비스 가격 비움 → 0원 저장. 쿠폰·회원권·예약 설정·적립 설정은 같은 코드라 화면으로는 안 봄(로그인 필요한 것 포함).
- 버전: 1.0.0 그대로(스토어 출시 전).

---

## ✅ 저장 오류 문구를 바닥 버튼 위에 (`fix/form-error-above-footer`)
- 요구(2026-12-26): 예약 추가에서 새 손님 연락처를 비우고 '저장'을 누르면 "연락처를 입력해주세요."가 폼 맨 아래, 키보드 뒤에 나와 버튼이 안 먹는 것처럼 보인다(iPhone 18 Pro 시뮬레이터에서 재현).
- 원인: 오류 문구가 스크롤 내용의 마지막 줄이라, 폼이 화면보다 길거나 키보드가 떠 있으면 안 보인다.
- 구현: 새 컴포넌트 없이 공용 `LayerFooter`에 `error: String? = nil` 을 받아 버튼 줄 바로 위에 보인다. 같은 모양인 다섯 폼이 자기 오류 줄을 지우고 이걸 쓴다.
- 영향 파일: `TAS/App/TabHeader.swift`, `ReservationCreateView`·`ReservationPaymentView`, `CustomerFormView`·`PointRechargeView`·`PointAdjustView`, `README.md`.
- 예상 결과: 스크롤 위치·키보드와 상관없이 오류가 '저장' 위에 보인다. 오류가 없을 때 모양은 그대로.
- 함께: 예약 추가에서 연락처를 고치면 오류를 지운다(다른 칸은 이미 그렇다).
- 검증: `xcodebuild test` 355개 통과. iPhone 18 Pro 시뮬레이터 게스트에서 예약 추가(키보드 뜬 채 연락처 비움 → 저장 위에 문구, 연락처 넣으면 사라짐)·고객 등록(이름 비움) 확인.
  결제·적립금 충전·조정은 같은 코드라 화면으로는 따로 안 봄.
- 범위 밖: `Form` 마지막 칸에 오류를 보이는 설정·쿠폰·회원권·담당자·서비스·공지 폼(바닥 줄이 없어 방식이 다르다), 회원탈퇴(입력칸 바로 아래에 이미 보임).
- 버전: 1.0.0 은 아직 스토어에 나가지 않아 그대로 둔다. 새 빌드는 빌드 번호로 구분된다.

---

## 🟡 Apple 로그인 + 개인정보 매니페스트 (`claude/apple-signin`, 0.48.0)
- 요구(PM 2026-12-18): 1.0.0 첫 제출 준비. 카카오·구글만 있으면 심사 규정 4.8 에 걸릴 수 있어 Apple 로그인을 넣고,
  앱 타깃에 `PrivacyInfo.xcprivacy` 가 없어 제출이 막힐 수 있어 함께 넣는다.
- 구현:
  - 로그인 화면 provider 목록 맨 위에 시스템 `SignInWithAppleButton`(높이 46·둥글기 8, 밝은 테마 검정·어두운 테마 흰색). 다른 버튼과 같은 폭·간격.
  - 흐름: 무작위 nonce(`SessionStore.makeNonce`) → SHA256 을 `request.nonce`, scope `.fullName, .email` →
    `POST /api/mobile-auth/apple` `{identityToken, authorizationCode, nonce, fullName?: {givenName?, familyName?}}` → 응답 `{accessToken, expiresAt}`(웹 exchange 와 같은 모양) →
    기존 토큰 저장·세션 로드·게스트 이관·동의 흐름 그대로. 취소는 조용히, 실패는 기존 '로그인 오류' 창.
  - 순수 로직은 `AppleSignIn`(nonce 해시·요청 본문). 단위 테스트 `AppleSignInTests`.
  - `TAS/TAS.entitlements`(`com.apple.developer.applesignin = [Default]`), `project.yml` `CODE_SIGN_ENTITLEMENTS` → xcodegen 으로 xcodeproj 재생성.
  - `TAS/PrivacyInfo.xcprivacy`: 추적 안 함·추적 도메인 없음, Required Reason API 는 UserDefaults `CA92.1` 만(grep: ReminderScheduler·RootView `@AppStorage`. 파일 타임스탬프·디스크 공간·부팅 시간·키보드 API 안 씀).
    수집 유형은 `store/app-store-listing.md`(PR #112) 라벨 답안과 같게: 이름·이메일·전화번호·사용자 ID·구입 내역·기타 사용자 콘텐츠, 모두 앱 기능·연결됨·추적 아님.
- 영향 파일: `TAS/Features/Login/LoginView.swift`·`AppleSignIn.swift`(새), `TAS/Core/Session/SessionStore.swift`, `TAS/Core/Networking/TASService.swift`,
  `TAS/TAS.entitlements`(새), `TAS/PrivacyInfo.xcprivacy`(새), `project.yml`, `TAS.xcodeproj`, `TASTests/AppleSignInTests.swift`(새), `README.md`.
- 오류 문구: 시스템 오류(Apple 계정 없는 기기에서 창을 닫으면 1000)는 'Apple 로그인에 실패했습니다', 서버 403(no_store)·401(토큰·no_account)은 웹 위임 로그인과 같은 문구.
- 외부 준비(🔒): Apple 개발자 사이트 App ID 에 'Sign in with Apple' 켜기(사용자), 웹 `POST /api/mobile-auth/apple` 배포(tas#376, 머지 전).
- 검증: `xcodebuild test` 355개 통과(새 `AppleSignInTests` 5개). 시뮬레이터 iPhone 17 Pro 밝은/어두운 로그인 화면 스크린샷(PM 노트 `ios-apple-signin-shots/`),
  Apple 버튼 → 시스템 창('Apple 계정에 로그인') → 닫기 → '로그인 오류' 창 확인. 실제 Apple 로그인 성공은 서버 대기.
  Release 아카이브에 `PrivacyInfo.xcprivacy` 포함 확인.
- TestFlight 권한: 워크플로가 서명 없이 아카이브해서 applesignin 권한이 빠졌다(로컬 `codesign -d` "not signed at all").
  `testflight.yml` 에 아카이브 뒤 `codesign --force --sign - --entitlements TAS/TAS.entitlements` 단계와 권한 확인(없으면 실패)을 더했다.
  로컬에서 같은 단계(Release 아카이브 → 임시 서명) 뒤 `codesign -d --entitlements -` 에 `com.apple.developer.applesignin = [Default]`, `--verify` 통과.
  앱 안에 따로 서명할 프레임워크·확장은 없다(SPM 리소스 번들만). export·업로드는 실행하지 않음(PM 지시).
- 알려진 한계: Apple 로그인은 초대코드를 보내지 않는다(이번 범위 밖).

---

## ✅ App Store iPhone 스크린샷 · 버전 표기 확인 (`claude/iphone-store-screenshots`)
- 요구(PM 2026-12-18): App Store 필수 칸 iPhone 6.9" 스크린샷 6장. iPad 와 같은 6화면·순서·'헤어살롱 봄' 견본 데이터.
- 결과: `store/iphone-screenshots/` 6장, 1320×2868(세로) PNG, 알파 없음. iPhone 17 Pro Max 시뮬레이터 실제 캡처(편집 없음).
  iPad 때 시드가 남지 않아 `store/make_store_seed.py`로 다시 만들고 저장소에 둠(다음엔 그대로 재현).
- 버전: `project.yml`과 `TAS.xcodeproj` 모두 `MARKETING_VERSION` 0.47.2 · `CURRENT_PROJECT_VERSION` 1 로 이미 같음(0.47.2 범프 커밋에서 맞춰짐). 바꿀 것 없음.
  빌드 번호는 TestFlight 워크플로가 `github.run_number`로 덮어쓴다.

## ✅ 서버 모드 받는 중·실패 표시 (`claude/fix-load-states-6eb886`, 0.47.2)
- 요구(PM 2026-12-17): 서버 모드에서 받는 중이거나 실패한 조회를 빈 화면·0·숨김으로 보이지 않는다(웹 #369·#370 과 같은 규칙).
  받는 중은 0.3초 뒤 스피너(`DelayedProgressView`), 실패는 오류 문구 + 네이티브 '다시 시도'. 게스트는 그대로.
- 원인·확인(`origin/main` 0441a48):
  1. 고객 탭 펼친 행: `CustomersViewModel.loadReservations` 가 처음 받기에 실패하면 `[]` 를 넣어 '등록된 데이터가 없습니다'.
  2. 예약 상세 '변경 이력 (n)': 단건 조회 실패(`fetched.failed`)를 무시해 칸이 사라지고, 받는 중에도 숨는다.
  3. 연 보기 12칸: 요약을 받는 동안 아무 표시가 없고, 실패하면 토스트 뒤 빈 칸 그대로, 다시 받을 길이 없다.
  4. 월·연 보기 아래 목록: 달을 못 받았거나 받는 중이어도 '예약이 없습니다'.
- 구현:
  - 공용 `RetryNotice`(문구 + '다시 시도', `LoadableView.swift`) 를 새로 둔다. 같은 줄이 다섯 자리에 필요해서다(사용자 승인 2026-12-17). `DetailStack.retryView` 는 높이 160 전체 화면용이라 모양이 달라져 그대로 둔다. List 행 안에서도 그 버튼만 눌리게 `.borderless`.
  - 고객: `reservationLoadFailed`(처음 실패한 고객). 펼친 행은 실패면 `RetryNotice`(다시 `loadReservations`). 이미 받은 목록은 실패로 지우지 않는다(그대로).
  - 예약 상세: `DetailSheet.Fetched.historyState`(받음 → 이력, 못 받음 → 실패, 아니면 받는 중). `ReservationDetailView.history` 를 `Loadable` 로,
    받는 중은 줄 자리에 지연 스피너, 실패는 '변경 이력' + `RetryNotice`(단건 다시 받기). 이력이 없으면 지금처럼 줄이 없다.
  - 캘린더: `failedMonths`·연 요약 실패 키, `monthStatus(_:)`·`yearSummaryStatus(year:assigneeId:)`(`loaded/loading/failed`), `retryVisibleMonths()`.
    빈 목록 자리는 받은 달일 때만 '예약이 없습니다', 받는 중은 스피너, 실패는 `RetryNotice`. 연 12칸은 받는 중 스피너, 실패는 칸 위에 `RetryNotice`.
    토스트(`monthLoadError`)는 그대로 둔다. 다시 불러오기(`load`·`reloadVisibleMonths`)는 실패 표시를 비운다.
- 영향 파일: `TAS/Core/UI/LoadableView.swift`, `TAS/Features/Customers/CustomersViewModel.swift`·`CustomersView.swift`,
  `TAS/Features/Detail/DetailStack.swift`, `TAS/Features/Calendar/ReservationDetailView.swift`·`CalendarViewModel.swift`·`CalendarView.swift`,
  테스트(`MonthLoadTests`·`CustomersViewModelTests`·`DetailStackTests`), 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 서버가 실패해도 '없습니다'·빈 칸이 보이지 않고, 그 자리에서 다시 받을 수 있다.
- 검증: `xcodebuild test` 350개 통과(새 테스트 6개: 달 실패·재시도, 재조회가 실패 표시를 비움, 연 요약 받는 중·실패·재시도, 게스트는 늘 받음,
  고객 펼친 행 실패·재시도·받은 목록 유지, 예약 이력 상태). 리뷰: 셀프 리뷰 + 별도 리뷰어(막을 버그 없음).
  시뮬레이터 iPhone 17e 를 127.0.0.1 목 서버(실패·지연 전환)에 붙여 실탭: 월 목록 실패 → 다시 시도(지연 중 스피너) → 예약, 연 12칸 실패 → 다시 시도 → '1건 20,000원',
  고객 펼친 행 실패 → 다시 시도(행은 안 접힘) → 목록, 예약 상세 이력 실패 → 다시 시도 → '변경 이력 (1)'. 스크린샷: PM 노트 폴더 `ios-load-states-shots/`.
- 못 본 것: 게스트 모드 실탭(코드·테스트로만), 실기기, 실서버, VoiceOver 실청취.
- 남은 것(경미, 리뷰 메모): 같은 연 요약을 두 요청이 겹쳐 받으면 먼저 실패한 쪽이 잠깐 '다시 시도'를 보일 수 있다(뒤 요청이 성공하면 바로 채워짐).
  앱 복귀 재조회 동안 빈 날 자리가 0.3초 뒤 스피너로 바뀐다(규칙대로, 위 '불러오는 중' 표시와 함께 보임).

---

## ✅ 게스트가 로그인으로 가는 길 · 이관 매장 이름 키 (`claude/fix-guest-login-entry`, 0.47.1)
- 요구(PM 2026-12-17): #108 작업 중 찾은 버그 두 개를 한 PR 로.
  1. 온보딩을 마친 게스트는 설정에 로그인으로 가는 길이 없고, 앱을 다시 켜도 게스트로 열려 게스트 데이터 이관(`migrate-local`)을 앱에서 시작할 수 없다.
  2. 이관 본문(`MigrateLocalBody`)이 매장 이름을 `storeName` 으로 보내는데 서버는 `shopName` 을 읽어 게스트 매장 이름이 안 옮겨진다.
- 원인·확인:
  1. 웹(`AsideGuestLogout`)·안드로이드(`GuestLogoutConfirm`)는 게스트 '로그아웃' 확인 창 안에 안내 "SNS 계정을 연동하면 지금 데이터를 계정에 보관하고 다른 기기에서도 쓸 수 있습니다."와
     'SNS 계정 연동하기'를 둔다. 안드로이드는 누르면 데이터를 두고 로그인 화면(`linkAccount`), 로그인하면 이관, '게스트로 사용하기'면 그대로 돌아온다. iOS 확인 창엔 이 줄이 없었다.
     다시 켜면 게스트로 여는 것은 안드로이드도 같다(`bootstrap`: 게스트 데이터가 있으면 게스트). 바꾸지 않는다.
  2. 서버 `server/api/migrate-local.ts` 는 `const {shopName, shopType, …} = req.body` 이고 `name` 이 있을 때만 `{name, shopType}` 을 쓴다.
     그래서 iOS 게스트는 매장 이름뿐 아니라 업종(`shopType`)도 안 옮겨졌다. 웹(`GuestMigrationLayer`)은 `shopName: snapshot.storeName ?? ''`, 안드로이드(`GuestMigration.kt`)는 `shopName = s.storeName.orEmpty()`.
- 구현:
  1. 설정(`SettingsView`)·넓은 화면 왼쪽 메뉴(`WebAside`)의 게스트 로그아웃 확인 창에 안내 문구와 'SNS 계정 연동하기' 버튼. 누르면 기존 `session.exitGuest()`(데이터 유지, 로그인 화면).
     로그인하면 기존 `migrateGuestDataIfNeeded`(동의 → 이관)로 이어지고, 취소하면 로그인 화면에 남아 '게스트로 사용하기'로 그대로 돌아온다.
  2. `MigrateLocalBody.encode` 가 `shopName`(= `storeName ?? ""`)을 더 싣는다. 스냅샷 평탄화는 그대로(서버는 모르는 키를 무시).
- 영향 파일: `TAS/Features/Settings/SettingsView.swift`, `TAS/App/WebAside.swift`, `TAS/Core/Networking/TASService.swift`, `TASTests/MigrateLocalBodyTests.swift`,
  버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 게스트가 설정 → 로그아웃 → 'SNS 계정 연동하기'로 로그인 화면에 가고, 로그인하면 이관(매장 이름·업종 포함), 취소하면 데이터 그대로.
- 검증: `xcodebuild test` 344개 통과(`MigrateLocalBodyTests`: 서버 키 `shopName` 에 매장 이름, 이름 없으면 빈 문자열).
  리뷰 3회: 셀프 리뷰, 별도 리뷰어(막을 버그 없음, 스냅샷 `storeName` 평탄화 검사 유지 제안 반영), 최종 diff 확인.
  시뮬레이터 iPhone Air 를 127.0.0.1 목 서버에 붙여 실탭: 게스트(샵 이름 '지우네 헤어', 헤어샵) → 설정 → 로그아웃 → 확인 창에 안내·'SNS 계정 연동하기' →
  로그인 화면. 카카오 → 시스템 창 '취소' → 오류 없이 로그인 화면, '게스트로 사용하기'로 같은 데이터(서비스 6·담당자 1) 그대로. 앱을 다시 켜면 게스트.
  다시 연동 → 카카오 로그인(목) → `POST /api/migrate-local` 본문 `shopName:"지우네 헤어"`, `shopType:"hair"` → 설정 머리 카드가 서버 매장 이름 '지우네 헤어'.
  처음엔 서명 없이 빌드한 앱으로 해 키체인에 토큰이 안 남아 역할을 못 읽고 이관을 건너뛰었다(테스트 환경 문제, 앱 코드 아님). 서명 빌드로 다시 확인.
  스크린샷: PM 노트 폴더 `ios-guest-login-entry-shots/`.
- 못 본 것: 넓은 화면(iPad) 왼쪽 메뉴의 같은 확인 창(설정과 같은 코드), 실서버.
- 남은 것(범위 밖, 참고): 연동하기로 로그인 화면에 있는 동안 게스트 예약 알림은 그대로 걸려 있다(안드로이드 `linkAccount` 도 같음, 로그인하면 캘린더 동기화가 지운다).

---

## ✅ 게스트 이전 알림 설정 · 401 이면 로그아웃 (`claude/guest-alerts-401`, 0.47.0)
- 요구(PM 2026-12-17): plan 에 남은 것 두 가지를 한 PR 로.
  1. 게스트에서 로그인할 때 안내 알림 설정(전날 `eve`·당일 `morning` 의 `enabled`·`time`)을 `POST /api/migrate-local` 에 같이 보낸다(웹 #366).
     서버는 매장 `noticeAlertsJson` 이 NULL 일 때만 채운다.
  2. Bearer 요청이 401 을 받으면(내보낸 직원·탈퇴한 사용자) 토큰을 지우고 로그인 화면으로, 이유를 보인다.
- 원인·확인:
  1. iOS 는 이미 보내고 있었다. `MigrateLocalBody` 가 `GuestSnapshot` 을 통째로 평탄화하고, 스냅샷에 `noticeAlerts`(웹 local-db 와 같은 키·모양)가 있다.
     게스트가 한 번도 안 바꿨으면 nil 이라 키가 빠진다(웹도 `snapshot.noticeAlerts` 가 undefined 면 빠짐, 서버는 그대로 NULL = 처음 값). 코드 변경 없이 테스트만 더한다.
     로그인 뒤 로컬 알림: 이관이 끝나면 `loadSession` 이 매장을 다시 받고, `MainTabView` 의 `onChange(of: currentStore?.noticeAlerts, initial: true)` 가 `setNoticeAlerts` 로 다시 건다.
  2. 401 은 `APIError.unauthorized` 로 던지기만 하고, 앱 시작 때 `loadSession` 만 로그아웃했다. 쓰는 중 401 은 화면마다 오류 문구로 끝나 로그인된 화면에 머물렀다.
- 구현(2):
  - `APIClient.perform` 이 응답 401 이고 Bearer 를 실어 보냈고 로그인 요청(`api/mobile-auth/*`)이 아니면 `.sessionUnauthorized` 알림(보낸 토큰 동봉). 판정은 `APIClient.reportsUnauthorized`.
  - `SessionStore` 가 알림을 받아 `expireSession(sentToken:)`: 로그인 상태이고 보낸 토큰이 지금 토큰과 같을 때만 `signOut()` + 로그인 화면 오류(`lastError` → '로그인 오류' 창, 안드로이드의 로그인 화면 오류 상자와 같은 자리, PM 지시).
    로그아웃이 토큰을 지우니 한꺼번에 온 401 도 한 번만, 다시 로그인한 뒤 늦게 온 옛 토큰 401 은 무시. 앱 시작·로그인 중(`loadSession`)은 지금처럼 말없이.
  - 게스트 데이터는 `signOut` 이 건드리지 않는다(동의 대기 중 401 이어도 기기에 남는다).
  - 문구: "로그인이 만료됐어요. 다시 로그인해 주세요." (웹엔 같은 상황 문구가 없어 앱 Gmail 만료 문구 '…만료됐어요. … 다시 연결해 주세요' 말투에 맞춤, 안드로이드와 같음)
  - 테스트용으로 `SessionStore` 에 토큰 보관소(`TokenStore` 프로토콜, 앱은 `KeychainTokenStore`)를 주입할 수 있게. CI 테스트는 서명 없이 돌아(`CODE_SIGNING_ALLOWED=NO`) 키체인에 못 써서, 테스트는 메모리 보관소를 쓴다(처음 키체인 항목으로 했다가 CI 에서 실패해 바꿈).
- 영향 파일: `TAS/Core/Networking/APIClient.swift`, `TAS/Core/Session/SessionStore.swift`·`KeychainTokenStore.swift`,
  `TASTests/MigrateLocalBodyTests.swift`·`SessionExpiryTests.swift`(새), 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 게스트 알림 설정이 빈 매장으로 옮겨지고 기기 알림이 그 값으로 다시 걸림. 401 이면 로그인 화면 + 안내 한 번.
- 리뷰에서 고친 것: 이관 확인 창이 떠 있는 중 401 로 나가면 로그인 화면에 확인 창이 남던 것(`signOut` 이 `pendingMigration` 도 내림),
  이관 뒤 다시 받기가 401 이면 만료 안내 뒤에 '이관했습니다'가 뜨던 것(`finishMigration` 이 로그아웃이면 멈춤),
  이관 뒤 다시 받기 401 이 알림보다 먼저 토큰을 지워 안내가 빠질 수 있던 것(`loadSession` 이 직접 `expireSession`).
- 검증: `xcodebuild build`·`test` 343개 통과(새 8개: `SessionExpiryTests` 6 · `MigrateLocalBodyTests` 2).
  시뮬레이터 iPhone 17e 를 127.0.0.1 목 서버에 붙여 실탭: 게스트로 전날 알림 끔 → 카카오 로그인(목) → `migrate-local` 본문에
  `noticeAlerts:{eve:{enabled:false,…}}`, 로그인 뒤 안내 메시지 화면이 서버 값(전날 꺼짐). 목을 401 로 바꾸고 고객 탭 → 401 4건이 한꺼번에 와도
  로그인 화면 + 안내 한 번, 그 뒤 Bearer 요청 없음(처음엔 토스트였다가 PM 지시로 로그인 화면 오류로 옮긴 뒤 다시 확인).
- 남은 것(이번 범위 밖): 온보딩을 마친 게스트는 앱에서 로그인 화면으로 갈 길이 없다(설정에 로그인 줄이 없고, 켤 때마다 게스트로 복귀).
  시뮬레이터 확인은 게스트 파일의 `onboarded` 를 꺼 온보딩 화면의 '로그인으로 돌아가기'로 들어갔다.
  또 iOS 이관 본문은 매장 이름을 `storeName` 으로 보내는데 서버는 `shopName` 을 읽어 게스트 매장 이름이 안 옮겨진다.

---

## ✅ 받기 전 스피너를 0.3초 늦게 (`claude/delayed-loading-spinner`, 0.46.2)
- 요구(PM 2026-12-16, 사용자 승인): #106 외부 리뷰 코멘트. 실제 망에서 0.1~0.2초 안에 응답이 오면 스피너가 번쩍여 새 깜빡임처럼 보인다.
  규칙(웹 #367·안드로이드 #73 공통): 받기 전 0.3초는 숫자·목록 자리를 비워 둔다(제목은 숫자 없이, 노쇼 값은 빈칸). 0.3초가 지나도 아직이면 스피너. 받으면 바로 값.
  비워 둔 자리는 스피너와 같은 높이를 유지해 아래 칸이 밀리지 않게.
- 구현: 공용 `DelayedProgressView`(`TAS/Core/UI/LoadableView.swift` 옆). `ProgressView` 를 그대로 그리되 0.3초 동안 투명·낭독 숨김, 지나면 보임.
  판정은 `DelayedSpinner`(@MainActor @Observable, 기다리기 주입): `wait()` 가 0.3초 뒤 아직 받는 중이면 보임, `finish()`(받아서 사라짐)는 바로 숨기고 늦은 `wait()` 도 막는다.
  높이는 같은 `ProgressView` 라 그대로. 새 공용 뷰는 PM 지시(공용 뷰 하나로 재사용)에 따른 것.
  #106 의 세 곳(고객 상세 예약 내역·노쇼, 고객 탭 펼친 행)의 `ProgressView()` 를 바꾼다.
- 경합(같은 코멘트 두 번째 지적): 고객을 빠르게 바꿔도 `.task(id:)` 가 이전 작업을 취소하고 `Task.isCancelled`·`revision` 확인으로 늦은 응답을 버린다. 코드 변경 없음.
- 영향 파일: `TAS/Core/UI/LoadableView.swift`, `TAS/Features/Customers/CustomerDetailView.swift`·`CustomersView.swift`, `TASTests/DelayedSpinnerTests.swift`, 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 빠른 응답은 빈자리 → 값(스피너 안 보임), 느린 응답은 빈자리 0.3초 → 스피너 → 값.
- 검증: `xcodebuild build`·`test` 335개 통과(새 `DelayedSpinnerTests` 4개: 0.3초 전 받음 → 안 보임, 0.3초 지나도 못 받음 → 보임(기다리는 시간 0.3초), 받으면 바로 숨음, 취소면 안 보임. `DetailStackTests` 그대로 통과). 시뮬레이터 iPhone 17 을 127.0.0.1 목 서버에 붙여 캘린더 → 예약 → 고객명을 실탭하고 화면 녹화(20fps)로 확인.
  - 느린 응답(2.5초): 시트가 올라오는 동안 노쇼·예약 내역 자리 빈칸(제목은 숫자 없음) → 스피너 → '(6)·2회'. 빈칸과 스피너 자리 높이 같음.
  - 빠른 응답(목 지연 0.05초, curl 약 0.12초): 빈칸 → 바로 '(6)·2회', 스피너 안 보임.
  - 목 지연 0.15초(목 자체 지연 포함 curl 약 0.24초)는 앱까지 합쳐 0.3초를 넘겨 스피너가 2프레임(약 0.1초) 보였다. 규칙대로의 동작.
  - 스크린샷: PM 노트 폴더 `ios-delayed-spinner-shots/`.
  - 고객 탭 펼친 행(2.5초): 빈칸(아래 행 위치 그대로) → 스피너 → 목록.
- 리뷰: 1회차 자체 리뷰. 2회차 시뮬레이터 녹화로 0.15초 목에서 스피너가 2프레임 보인 원인(목 자체 지연 + 앱 처리로 0.3초 넘김) 확인. 3회차 별도 리뷰: 버그 없음(접근성 라벨·controlSize 전달, 높이, 취소, iOS 17).
  테스트 요청 뒤 판정을 `DelayedSpinner` 로 빼고 시뮬레이터로 다시 확인.
- 못 본 것: 실기기·실제 망, VoiceOver 실청.
- README 의 '게스트는 바로 그린다' 문장을 #106 3회차 동작(게스트도 같은 길)에 맞춰 고침.

## ✅ 고객 상세 '예약 내역 (1)' 깜빡임 (`claude/fix-customer-count-flash-c72693`, 0.46.1)
- 요구(PM 2026-12-16): 고객 상세를 열면 잠깐 '(1)'이 보였다가 실제 값으로 바뀐다. 로드 전엔 개수를 숨긴다.
- 원인: 서버 모드에서 `DetailSheet` 가 `?customerId=` 응답을 받기 전에 탭이 받은 달(보이는 달 ±1)의 예약만으로
  고객 상세를 그렸다(`fetched.customerReservations ?? data.reservations(ofCustomer:)`). 그래서 예약 내역 개수·목록·노쇼 횟수가
  일부 값으로 먼저 보였다가 바뀐다. 병합 창 예약 건수도 고객 집계를 받기 전엔 탭의 일부 예약으로 셌다.
- 웹·안드로이드: 같은 화면이 받기 전엔 받은 달 예약을 겹쳐 먼저 그린다(웹 `useCustomerReservations`, 안드로이드 `rememberCustomerReservations`). 같은 깜빡임이 있다.
- 구현: 서버 모드는 받기 전 `reservations` 를 nil 로 넘기고, 고객 상세가 nil 이면 예약 내역 제목에 개수를 빼고 칸에 스피너,
  노쇼 칸도 스피너(기존 `DetailSheet.loadingView` 와 같은 `ProgressView`, 새 컴포넌트 없음). 게스트도 같은 길(고객 탭의 상세 데이터는 예약이 비어 있어 '(0)'이 한 프레임 비쳤다, 리뷰 2회차). 안 쓰게 된 `DetailData.reservations(ofCustomer:)` 삭제.
  병합 메뉴는 고객 집계를 받은 뒤에만 보인다(일부 예약으로 센 건수를 보이지 않게). 집계만 실패하면 메뉴가 숨는다(틀린 건수보다 낫다고 보고 그대로, 다시 열면 다시 받음).
  같은 원인의 다른 화면: 고객 탭 펼친 행이 그 고객 예약을 받기 전 빈 목록으로 그려 '등록된 데이터가 없습니다'가 잠깐 비쳤다 → 받기 전 스피너(`groups` nil). 실패는 전처럼 빈 문구.
- 영향 파일: `TAS/Features/Detail/DetailStack.swift`, `TAS/Features/Customers/CustomerDetailView.swift`·`CustomersView.swift`·`CustomersViewModel.swift`, 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 고객 상세를 열면 예약 내역은 스피너 → 실제 개수. 중간 값이 보이지 않는다.
- 검증: `xcodegen generate`(변경 없음) → `xcodebuild test` 331개 통과. 시뮬레이터 iPhone 17 을 127.0.0.1 목 서버(`?customerId=` 2.5초 지연, 고객 1 예약 6건 중 보이는 달 1건)에 붙여 실탭.
  - 전(origin/main): 캘린더 → 예약 → 고객명은 '예약 내역 (1)·노쇼 0회' → '(6)·2회'. 고객 탭 → 이름은 '(0)' → '(6)'. 펼친 행은 '등록된 데이터가 없습니다' → 목록.
  - 후: 세 곳 모두 스피너 → 실제 값. 병합 '…' 메뉴는 집계를 받은 뒤 나타남.
  - 서버를 끈 채: 고객 상세는 기존 '다시 시도', 처음 펼친 행은 빈 문구, 이미 받은 행은 목록 유지.
  - 스크린샷: PM 노트 폴더 `ios-customer-count-flash-shots/`.
- 리뷰: 1회차 펼친 행 같은 원인 발견해 함께 고침. 2회차(시뮬레이터 실패 경로) 다시 받기 실패가 받아 둔 목록을 빈 목록으로 덮던 것 고침.
  3회차(별도 리뷰) 게스트도 고객 탭에서 '(0)'이 한 프레임 비치던 것 고침, 멈추는 스피너 없음·다른 화면 같은 원인 없음 확인.
- 못 본 것: 게스트 모드 시뮬레이터 실탭(코드상 기기 스냅샷 조회라 바로 끝남), 운영 서버·실기기.
- 웹·안드로이드: 같은 깜빡임이 남아 있다(받기 전 받은 달 예약을 겹쳐 그림). 이 PR 범위 밖.

## ✅ 전날·당일 아침 안내 알림·목록 (`claude/notify11-eve-alert`, 0.46.0)
- 요구(PM 2026-12-15): 무료 예약 안내 **11단계**, 이어서 **12단계(당일 아침)** 도 같은 PR(사용자 승인). 웹 9단계(mjkang0987/tas#363, 0.78.0)와 같은 규칙·문구로 iOS 에 설정·목록·로컬 알림. 12단계(당일 아침)가 목록·설정을 재사용.
- 계약(웹, 읽기만): `GET/PATCH /api/store` 의 `noticeAlerts = {eve:{enabled,time:"HH:mm"}, morning:{…}}`. null·깨진 칸 = 처음 값(켜짐 18:00 / 09:00). PATCH 는 오너만·두 칸 모두 유효해야(통째로 덮어씀).
  대상 규칙 `remindList.ts`: 그 날 active · 전화번호 숫자 있음 · 네이버 아님 · 고객 있음·지운 고객 아님, 시작 시각→id 순. 보냄 = `noticeSent.remind`.
- 구현
  - 순수 규칙 `Core/RemindList.swift`: `NoticeAlert(s)`(처음 값·읽기·시각 검사) · `targets`·`progress`·`alertLabel`·`shouldAlert` · `eveItems`(다음 며칠 저녁 알림: 날마다 그 날 건수, 안 보낸 것 0건이면 안 검).
  - 매장 `Store.noticeAlerts`(읽을 때 칸마다 처음 값으로), `TASService.updateNoticeAlerts`(PATCH, 게스트는 `GuestSnapshot.noticeAlerts`).
  - 설정 > 안내 메시지 맨 위 "안내 알림" 카드: 전날 안내 알림 [켜기] 시각 [18:00] · 당일 아침 알림 [켜기] 시각 [09:00](당일 아침은 저장만, 동작은 12단계). 결과 토스트.
    알림 권한이 거절이면 "알림이 꺼져 있어요 [기기 설정 열기]".
  - 목록 `Features/Messages/NoticeListView`(날짜를 받음): 웹 `NoticeListLayer` 문구·차례. 줄마다 [문자][카톡] → 보내기 창과 같은 보내기 길(`MessageSend` 로 뽑아 둘이 같이 씀)로 `remind` 문구를 보내고 기록.
    "보냄 ✓ 12/15 18:42 [보냄 취소]"(확인 창 → DELETE → 토스트), "확정 안내도 안 보냄", 맨 위 "N건 중 M건 보냄"·문자 한도·스팸 안내. `.tasSheet`.
  - 알림 `ReminderScheduler`: 캘린더를 불러올 때(예약 알림과 같은 자리·같은 오늘~30일 예약)마다 내일부터 7일 치 저녁 알림을 그 날 건수로 다시 건다. 64개 한도: 예약 알림은 64 − 저녁 알림 수.
    보냄 표시가 바뀌면(`.reservationNoticeChanged`) 다시 센다. 설정 변경 때 다시 걸고, 로그아웃(clearAll) 때 지운다. 첫 알림(아직 한 번도 안 뜸)에 "설정에서 끌 수 있어요".
    누르면 캘린더 탭 → 그 날 목록. 권한 요청은 기존 `requestAuthorizationIfNeeded`(예약 알림 끔이어도 전날 알림이 켜져 있으면 묻는다).
  - 알림 종: 웹처럼 '전체' 칸 맨 위 "전날 안내" 줄("내일 예약 N건 (M건 보냄), 안내 보내기 ›", 설정 시각 이후·안 보낸 대상 있을 때). 달력 위 배너는 넣지 않음(앱은 기기 알림이 그 몫, 보고에 이유).
  - 12단계 당일 아침(웹 mjkang0987/tas#365 규칙): `RemindList.morningTargets`(그 날 대상 중 시작 시각 > 지금 'HH:mm', 보낸 줄은 남음) · N = 그중 안 보낸 수 ·
    `morningItems`(오늘부터 7일, 그 날 아침 설정 시각에 그때 시작 전·안 보낸 수, 0건 날 제외). 알림 "당일 아침 안내 / 오늘 예약 중 안내 안 한 N건, 안내 보내기".
    오늘 목록은 시작 전 예약만(제목 '오늘 예약 안내', 안내 줄에 '내일'→'오늘' 알림). 새 문구 종류 없음: 보냄 기록은 remind, 글은 오늘 예약이면 채우기 전 틀의 '내일'을 '오늘'로
    (`remindTextForDay`, 목록·보내기 창). 알림 종은 '당일 아침 안내' 칸이 '전날 안내' 위.
    64개 한도: 예약 알림 = 64 − (전날 + 아침). "설정에서 끌 수 있어요" 는 아직 안 봤으면 가장 먼저 울릴 안내 알림 하나에만.
- 영향 파일: 새 `Core/RemindList.swift`·`Features/Messages/NoticeListView.swift`·`TASTests/RemindListTests.swift`, `Models/Store.swift`, `Core/Networking/TASService.swift`, `Core/Storage/GuestStore.swift`·`GuestSnapshot.swift`,
  `Core/Notifications/ReminderScheduler.swift`, `Features/Messages/MessageTemplatesView.swift`·`ReservationMessageSheet.swift`, `Features/Calendar/CalendarView.swift`·`CalendarViewModel.swift`·`NotificationCenterView.swift`, `App/RootView.swift`, 버전, `README.md`.
- 예상 결과: 설정에서 켜고 시각을 바꾸면 서버(게스트는 기기)에 남고, 그 시각에 "내일 예약 N건" 알림이 뜨며, 누르면 목록에서 줄마다 보내고 보냄 표시가 남는다.
- 알고 둔 한계(기획 위험 5): 알림 건수는 등록 때 정해진다. 다른 기기에서 바뀐 예약·보냄은 다음 불러오기까지 건수가 틀릴 수 있다(목록을 열면 맞는 값). 시각은 매장(KST) 기준(웹은 기기 시각, 한국 매장이면 같음).
- 검증: `xcodebuild test` 331개 통과. 시뮬레이터(게스트): 설정 카드·권한 꺼짐 줄·시각 저장, 전날 알림·아침 알림이 그 시각에 실제로 뜸(건수 맞음),
  알림을 누르면(앱 꺼진 상태 포함) 그 날 목록, 문자 → 보냄 ✓, 보냄 취소 확인 창 → 토스트, 알림 종 '전날 안내' 줄. 로그인(서버) 모드 저장은 확인 못 함.
- 리뷰에서 고친 것: 알림 누르면 앱이 죽던 문제(async didReceive 가 메인 밖에서 끝남, main 의 예약 알림 누르기도 같은 문제였음),
  문구 저장이 안내 알림 설정을 낡은 매장 값으로 되돌리던 문제, 목록 불러오기 취소를 실패로 보던 문제, 그 밖에 1회차 목록(다시 걸기 경합·로그아웃 때 뜬 알림·낡은 매장 덮기·빈 네이버 번호).
- 웹 12단계 규칙 맞춤 확인(시뮬레이터): 알림 종 두 칸 순서, 오늘 목록에서 시작한 예약·번호 없음 빠짐·보낸 줄 남음, 문자 글이 "오늘 예약을 알려 드려요 … 오늘 뵐게요".
  한계(웹과 같음): 사장님이 고친 틀의 '내일모레' 같은 낱말도 바뀐다. iOS 는 매장(KST) 시각, 웹은 기기 시각.

## ✅ 시트 모서리 줄이기 (`claude/sheet-corner-radius-c003ca`, 0.45.1)
- 요구(PM 2026-12-15): iOS 기본 시트 모서리가 너무 둥글어 위쪽 제목·닫기 버튼 끝을 가린다. 모든 시트를 줄인다.
- 값 12pt: 웹 `--modal-radius-mobile: 12px`·안드로이드 `TasShapes.SheetTop` 12dp 와 같게. `Theme.swift` `SheetStyle.cornerRadius`.
- 방식: `.sheet` 대신 `.tasSheet(isPresented:|item:)`(Theme.swift) — 띄우는 내용에 `presentationCornerRadius` 를 붙인다. 앱의 `.sheet` 28곳을 모두 바꿈(새 시트도 이것으로).
- 확인(iOS 26.5 시뮬레이터, 게스트): 알림·예약 추가·고객 상세·예약 상세·안내 보내기·사용 안내 전후 비교. 로그인 전용(처리위탁 동의·회원 탈퇴) 시트는 못 열어 봄.

## ✅ 안내 보냄 표시 기록·표시·되돌리기 (`claude/notify-8-sent-marks-e157be`, 0.45.0)
- 요구(PM 2026-12-15): 무료 예약 안내 **8단계**. 웹 7단계(0.77.0, mjkang0987/tas#361, 운영 배포)와 같은 API·규칙으로 앱도 기록하고 보인다.
  9단계 이후 "내일 예약 목록"·전날 알림이 안 보낸 사람을 거르는 데 쓴다. 안드로이드도 같은 일(별도 세션).
- 계약(웹 `client/features/messages/noticeSent.ts`·`server/api/reservations-notice.ts`, 읽기만)
  - 예약 조회 응답의 `noticeSent?: {confirm|change|cancel|remind: {at: ISO, via: sms|kakao|copy}}`(없으면 키 없음).
  - `POST /api/reservations/notice {id, kind, via}` 기록 · `DELETE {id, kind}` 되돌리기 → `{noticeSent}`(남은 전체, 없으면 null). staff·자기 매장, 없으면 404.
  - 예약 PUT 은 `noticeSent` 를 쓰지 않는다(서버 매퍼가 읽기만) → 앱이 예약 본문에 실어 보내도 해 없음.
- 구현
  - 모델: `Models/NoticeSent.swift` — `NoticeVia`·`NoticeSentEntry`·`NoticeSent`(모르는 종류·틀린 값은 버리고 읽음, 웹 `parseNoticeSent`),
    `noticeLines`(웹 규칙: 기록된 종류는 모두, 다가오는 활성·비네이버 예약은 확정·전날 '아직 안 보냄'), 시각 "12/8 14:02"(KST, 올해 아니면 연도).
    `MessageKind.noticeLabel`(확정 안내·변경 안내·취소 안내·전날 안내). `Reservation.noticeSent`.
  - `TASService.setNoticeSent(id:kind:via:)`(via nil = 지우기). 게스트는 `GuestStore` 스냅샷에 같은 모양(기기 시각)으로. migrate-local 은 예약을 통째로 보내 따라감.
    성공하면 `.reservationNoticeChanged` 알림 → 캘린더·매출 뷰모델과 열린 상세(단건)가 그 예약의 `noticeSent` 만 응답값으로 바꾼다(전체 다시 읽기 없음).
  - 보내기 창: 복사(copy)·문자(sms, 문자 창 띄울 때·문자 앱 열릴 때·복사로 대신할 때는 copy)·카카오톡(kakao, 공유 완료 때. 실패해 복사하면 copy) 누르면 기록.
    토스트 문구에 " ○○ 안내 보냄 표시를 남겼어요." 덧붙임. 기록 실패는 "보냄 표시를 저장하지 못했어요. 다시 시도해 주세요." 빨간 토스트(보내기는 막지 않음).
  - 예약 상세: '손님에게 안내 보내기' 아래 줄 목록("확정 안내 보냄 12/8 14:02 [보냄 취소]", "전날 안내 아직 안 보냄"). 보냄 취소 → 확인 창
    "보냄 표시를 지울까요?"(○○ 안내 보냄 표시가 지워져요. 손님에게 간 글은 그대로예요.) → DELETE → "○○ 안내 보냄 표시를 지웠어요." 토스트.
  - 날짜·시간을 바꿔도 기존 표시는 그대로 둔다(PM 결정).
- 영향 파일: 새 `Models/NoticeSent.swift`, `Models/Reservation.swift`, `Core/Networking/TASService.swift`, `Core/Storage/GuestStore.swift`,
  `Features/Messages/ReservationMessageSheet.swift`, `Features/Calendar/ReservationDetailView.swift`·`CalendarViewModel.swift`, `Features/Revenue/RevenueView.swift`,
  `Features/Detail/DetailStack.swift`, 새 `TASTests/NoticeSentTests.swift`, 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 보내기 창 버튼을 누르면 서버(게스트는 기기)에 기록되고, 예약 상세에 보냄 줄이 보이며 되돌릴 수 있다. 웹에서 남긴 표시도 앱 상세에 보인다.
- 검증: `xcodebuild test` 321개 통과(`NoticeSentTests`·`testSetNoticeSentRecordsAndRemovesWithoutHistory` 추가).
  로컬 웹 서버(hair_reservations main, takeaseat_perf DB, 127.0.0.1)에 로그인한 시뮬레이터(Okche_iPhone)에서 실탭:
  '아직 안 보냄' 줄 → 복사(confirm/copy)·문자 앱 열기(remind/sms) 기록 → 상세 줄·보냄 취소 확인 창·DELETE·토스트 →
  다른 기기(curl)에서 남긴 표시가 상세를 다시 열면 보임 → 다크 모드·접근성 큰 글자 줄바꿈 → 고객 탭에서 연 상세. 게스트 모드에서 복사·문자·보냄 취소(서버 요청 없음).
  스크린샷: PM 노트 폴더 `ios-notice-sent-shots/`.
- 리뷰: 1회차 문자 앱으로 넘어갈 때 요청 유지(background task)·공유 창 '복사'는 copy·디코딩 보강·보냄 취소 누르는 영역 44pt.
  상세 단건이 받은 표시를 탭 데이터에도 맞춤(다른 기기 표시). 2회차 background task 만료 처리·문자 앱이 열렸을 때만 sms 기록. 3회차 받는 사이 이 기기에서 바뀐 표시를 낡은 단건이 덮지 않게(`data` 는 task 안에서 굳은 값이라 @State 횟수로 비교).
- 알고 둔 한계: 창을 닫은 뒤 기록이 실패하면 빨간 토스트가 안 보임(웹은 전역 토스트) · 다른 종류를 빠르게 연달아 누르면 늦게 온 응답이 이김(다시 불러오면 맞음) ·
  알림에 매장 구분 없음(기록 중 매장을 바꾸는 드문 경우 표시만 잠깐 틀림) · 시각은 KST 기준(웹과 같음).
- 못 본 것: 카카오톡 공유(시뮬레이터에 카카오톡 없음, 코드 경로는 공유 완료 콜백 하나), 앱 안 문자 창 '보냄'(시뮬레이터는 문자 창을 못 띄워 문자 앱 주소 경로만 봄).

## ✅ 안내 문구 새 종류 '전날 안내'(remind) (`feature/message-remind`, 0.44.0)
- 요구(PM 2026-12-14, 무료 예약 안내 6단계): 웹 0.75.0(mjkang0987/tas#357)과 같게 `remind` 종류 추가. 라벨 '전날 안내', 종류 목록 맨 끝, 기본 문구 웹과 글자 하나 다르지 않게.
  자동 제안 없음(새 예약·상태 변경·요청 수락 제안은 그대로 확정·변경·취소만). 보내기 창 종류 탭에서 고를 때만.
- 구현
  - `Core/MessageTemplate.swift`: `MessageKind.remind`(라벨·기본 문구). 이제 아는 종류라 `parse` 가 다른 종류처럼 정리(빈 글·기본과 같은 글 빼고 1000자). 그 밖의 모르는 키 보존은 그대로.
  - 설정 > 안내 메시지·보내기 창·서버 저장(`PATCH /api/store {messageTemplates}`)·게스트 저장은 `MessageKind.allCases`/`parse` 를 거쳐 코드 변경 없이 따라옴(새 컴포넌트 없음).
  - `ReservationMessageSheet`: 코드 변경 없음. 세그먼트 글자는 글자 크기 설정을 따라 커지지 않고(XXXL 확인) '예약 확정' 약 47pt 라
    iPhone SE 폭(칸당 약 86pt)·아이패드 좁은 창(약 72pt)에 잘림 없이 들어간다(가로 스크롤 분기를 넣었다가 쓰이지 않아 뺌).
  - 테스트: 모르는 키 보존 테스트의 예시 키를 remind → later 로, `testRemindKind` 추가.
- 영향 파일: `TAS/Core/MessageTemplate.swift`, `TAS/Features/Messages/MessageTemplatesView.swift`(주석), `TASTests/MessageTemplateTests.swift`, 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 설정에 '전날 안내' 카드, 보내기 창에 '전날 안내' 탭. 웹에서 고친 remind 문구가 앱에서도 보이고 앱에서 고쳐도 웹과 같은 키로 저장.
- 검증: `xcodebuild test` 310개 통과(`testRemindKind` 추가). 시뮬레이터 iPhone 17 Pro 게스트 모드(주소 127.0.0.1 확인)에서 실탭:
  설정 > 안내 메시지 전날 안내 카드 고쳐 저장 → 새 예약 저장 뒤 제안은 '예약 확정'으로 열림(전날 안내 자동 선택 없음) → 전날 안내 탭에 고친 글(빈 조회 링크 줄 빠짐) →
  앱 다시 켜도 남음(게스트 저장) → 기본 문구로 되돌리기. 큰 글자(XXXL)에서도 탭 4개 안 잘림. 스크린샷: PM 노트 폴더 `ios-remind-shots/`.
- 리뷰: 1회차 가로 스크롤 분기를 쓰이지 않아 뺌. 2회차 웹 main 과 기본 문구·라벨·순서 글자 단위 일치 확인. 3회차 자동 제안 경로(`kindForChange`·`kindForRequest`·새 예약 제안·상세 버튼)에 remind 없음 확인.
- 못 본 것: 로그인(서버) 모드 저장은 시뮬레이터로 안 봄(저장 코드는 종류와 무관한 기존 경로 그대로).

## ✅ 예약을 달 단위로 불러오기 (`claude/ios-resv-month`, 0.43.0)
- 요구(PM 2026-12-14): tas 예약 조회 개편 **10단계**. 앱이 `GET /api/reservations`(파라미터 없음, 예약 전부+이력 전부)를 쓰지 않게 웹 9단계(#355)와 같은 규칙으로.
  11단계(서버 무파라미터 응답 제거)가 이걸 전제로 한다. 게스트(기기 저장)는 지금처럼 전체.
- 서버 API(운영 배포됨): `?from=&to=`(기간, 이력 없음, to 생략=끝 없음, 400일 상한) · `?id=`(단건+이력, 없으면 404) · `?customerId=`(고객 전 기간) ·
  `/api/reservations/summary?year=[&assigneeId=]`(달별 건수·매출) · `?priorVisitsBefore=&to=&mode=[&assigneeId=]`(매출 신규/재방문용 이전 방문일) ·
  `/api/customers/summary`(고객별 건수·최근 시술) · `/api/customers` 의 `firstVisitDate` 는 서버 계산값.
- 구현
  - `TASService`: 무파라미터 `fetchReservations()` 삭제. 위 조회 함수 추가(게스트는 같은 결과를 스냅샷에서 계산). 게스트 전체는 `guestReservations`(서버 모드면 nil).
  - 달력(`CalendarViewModel`): 받은 달 집합 + `ensureMonths`. 보이는 달(일·월·연=그 달, 주·3일=걸친 달, 월 목록이 고른 이웃 달) ±1 + 오늘 달.
    받은 달은 다시 안 받고, 받은 달의 예약은 서버 값으로 통째로 갈아끼움. 재조회(저장 뒤·동기화 뒤·병합 뒤·당겨서 새로고침)는 받은 달을 비우고 보이는 달만.
    앱 복귀(scenePhase active)는 보이는 달만 다시. 연 보기 건수·매출은 서버 요약. 첫 방문일은 서버 값(게스트만 예약으로 다시 셈).
  - 겹침: 예약 추가·변경 폼이 고른 날짜의 달을 먼저 받고 겹침을 본다. 못 받으면 저장을 막고 알린다(안 받은 달을 빈 달로 보지 않음).
  - 상세(`DetailSheet`): 예약 상세는 열 때 단건 조회(이력 포함, 맵에 없는 예약도). 고객 상세는 고객별 조회, 병합 후보 건수는 고객 집계.
    알림·예약 알림에서 맵에 없는 예약도 단건 조회로 연다.
  - 고객 탭: 목록 건수·최근 시술은 고객 집계, 펼친 행의 예약은 펼칠 때 고객별 조회. 적립금 이력의 예약 링크도 서버 모드는 단건 조회로.
  - 병합 추천 창: 두 고객 예약을 고객별 조회로(건수·최근 예약).
  - 매출: 기간 조회 + 이전 방문일 요약으로 신규/재방문(`RevenueStats.customerVisits` 를 이전 방문일 맵으로).
  - 서비스 이름 변경 반영: `from=오늘` 조회. 예약 알림: `오늘~30일` 기간 조회.
  - 새 예약 결제완료 적립 이력의 관련 예약 번호를 서버가 돌려준 번호로(부분 맵의 max+1 이 서버에서 바뀌면 엉뚱한 예약을 가리키던 것).
- 영향 파일: `Core/Networking/TASService.swift`, `Models/Reservation.swift`, `Core/RevenueStats.swift`, `Features/Calendar/CalendarViewModel.swift`·`CalendarView.swift`·`ReservationCreateView.swift`,
  `Features/Detail/DetailStack.swift`, `Features/Customers/CustomersViewModel.swift`·`CustomersView.swift`, `Features/Settings/PointManageView.swift`,
  `Features/Revenue/RevenueView.swift`, `Features/Services/ServicesView.swift`, 테스트, 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 첫 로드가 예약 전부+이력 전부 대신 3달치. 화면 동작은 그대로.
- 검증: `xcodebuild test` 308개 통과(`MonthLoadTests` 추가). 시뮬레이터 iPhone 17 Pro를 로컬 웹 서버(hair_reservations main, DB `takeaseat_perf`, 예약 30,074건)에 붙여 실탭.
  - 첫 로드 예약 요청: 전 `GET /api/reservations` 원본 9,856,167B·gzip 291,024B·서버 약 1초 → 후 `?from=2026-11-01&to=2027-01-31` 원본 419,968B·gzip 14,387B·약 0.13초
    (+ 알림용 오늘~31일 gzip 1,469B).
  - 달 넘기기: 12월→1월은 2월만, 12월→10월은 10·9월만 요청. 10/14 33건·9/27 33건 DB와 같음. 주 9/27~10/3은 8월만 새로 요청, 두 달 칸 모두 그려짐.
  - 다른 달 겹침: 새 예약 날짜를 안 받은 5/12로 고르면 그 날만 조회하고 제인 10:00 겹침 경고 3건(저장 안 함).
  - 상세 `?id=` 단건, 고객 상세 `?customerId=` + 고객 집계(전 기간 10건 = DB). 고객 탭은 집계만, 펼친 행은 그 고객만.
  - 연 보기 `/summary?year=2026` 한 번. 매출 12/1~14 기간 조회 + 이전 방문일: 438건·13,140,000원·완료 7,530,000원 = DB.
  - 앱 복귀: 받은 달 비우고 보이는 달(9~12월)만 다시. 게스트: 캘린더·매출·고객 돌 때 요청 0건.
  - 스크린샷: PM 노트 폴더 `ios-resv-month-shots/`.
- 리뷰 1회차 고침: 알림 센터에서 받은 달 밖 예약 요청을 수락한 뒤 안내 창이 '찾지 못했어요'로 뜨던 것(단건 조회로 연다) ·
  달 받기 실패 시 위 스피너가 계속 돌던 것(받는 중일 때만) · 상세에서 네트워크 오류·취소가 '삭제된 예약'으로 보이던 것(404만, 그 밖은 다시 시도) ·
  매출 기간을 빠르게 바꿀 때 취소 오류가 새 기간 오류로 보이던 것 · 재조회가 끼면 `ensureMonths` 가 못 받은 달을 성공으로 돌려주던 것 ·
  고객 탭 다시 받을 때 펼친 행이 잠깐 비던 것.
- 리뷰 2회차: 1회차 고침 6건 확인. 연 보기 요약을 받는 중 해·보기를 바꾸면 취소가 실패 토스트로 뜨던 것 고침.
  새 예약 번호(받은 달만 보고 셈)가 안 받은 달 번호와 겹쳐도 서버가 빈 번호로 바꿔 만든다(`createWithFreeLegacyId`, 덮어쓰지 않음) — 앱은 돌려받은 번호를 쓴다.
- 리뷰 3회차: 취소·늦은 응답 버그 없음 확인. 병합 추천 창이 두 고객 예약을 못 받으면 0건으로 그리던 것(받은 뒤에만 그림, 실패면 다시 시도) ·
  고객 상세가 고객별 조회 실패 시 탭의 3달치로 통계를 그리던 것(다시 시도) · 앱 복귀 때 열린 상세가 다시 받지 않던 것 고침.
  그대로 둔 것: 고객 탭 펼친 행이 받기 실패 시 '등록된 데이터가 없습니다'(다시 펼치면 다시 받음).
  그대로 둔 것: 알림용 기간 조회 실패 시 알림을 안 맞춤(받은 달로 대신 맞추면 안 받은 다음 달 알림을 지운다. 다음 재조회 때 맞춰짐).

## ✅ 캘린더 위 네이버 예약 '지금 동기화' 버튼 (`feat/naver-sync-button`, 0.42.0)
- 요구(PM 2026-12-14, 사용자 결정): 앱엔 네이버 동기화가 없어 앱만 쓰면 네이버 예약이 안 들어온다. 캘린더 위 알림 종 옆에 수동 동기화 버튼.
  네이버 동기화가 연결된 매장에서만 보인다. 안드로이드도 같은 작업(별도 세션).
- 노출: 웹 `useNaverBookingSync` 의 `isActive` 와 같은 조건 = 오너 + `/api/store` 의 `naverBookingEnabled` + `GET /api/gmail/status` 의 `connected`.
  상태는 오너이고 `naverBookingEnabled` 일 때만 묻는다(게스트·멤버는 안 부름). 캘린더 진입·로그인 때 한 번 받아 `SessionStore` 에 둔다(로그아웃 때 지움).
- 누름: `POST /api/naver-booking-sync`(응답 `NaverSyncResult` = error?·synced[]·cancelled[]·skipped[]·errors[]). 도는 표시·중복 누름 막기 → 토스트 → 바뀐 게 있으면 예약 다시 읽기.
  토스트 문구(웹은 자동 동기화라 토스트가 없어 새로 정함): "새 예약 N건·취소 N건 받았어요" / "새 예약이 없어요" /
  `gmail_token_expired` "Gmail 연동이 만료됐어요. 웹 설정에서 다시 연결해 주세요" / `gmail_not_connected` 연결 끊김 안내 + 버튼 숨김 /
  메일 일부 못 읽음·네트워크 실패도 빨간 토스트.
- 구현: 판정·문구는 `Core/NaverSync.swift`(순수 함수, 단위 테스트), 요청은 `TASService`, 버튼은 `CalendarView.filterRow` 종 왼쪽(SF Symbol `arrow.triangle.2.circlepath`, 44pt, 라벨 "네이버 예약 동기화").
  새 공용 컴포넌트 없음(토스트·버튼 모양은 기존 것).
- 영향 파일: `Models/Store.swift`, `Core/Networking/TASService.swift`, `Core/Session/SessionStore.swift`, 새 `Core/NaverSync.swift`,
  `Features/Calendar/CalendarView.swift`, 새 `TASTests/NaverSyncTests.swift`, 버전(`project.yml`·`TAS.xcodeproj`), `README.md`.
- 예상 결과: 연결된 오너 매장에서만 종 옆에 버튼, 누르면 돌다가 결과 토스트. 게스트·멤버·미연결은 버튼 없음.
- 리뷰 고침(2회차): 기다리는 사이 로그아웃·다른 계정(매장) 로그인이 끼면 결과·연결 상태를 붙이지 않음(사용자 id+매장 id 로 확인).
  받은 예약이 있어도 못 읽은 메일이 있으면 함께 빨간 토스트("새 예약 1건 받았어요. 네이버 예약 메일 1건을 읽지 못했어요") — 못 읽은 게 취소 메일이면 예약이 남기 때문.
- 검증: `xcodebuild test` 297개 통과(`NaverSyncTests` 5개 추가). 시뮬레이터 iPhone 17 Pro, 로컬 목 서버(127.0.0.1, 오너 토큰·연결됨 흉내)로:
  종 옆 버튼 노출(라벨 "네이버 예약 동기화", 79pt 칸) → 누르면 돌고 버튼이 막힘("동기화 중") → "새 예약 1건 받았어요" 뒤 15:00 네이버 예약이 캘린더에 나타남 /
  "새 예약이 없어요" / Gmail 만료 / 서버 500 빨간 토스트. 게스트 캘린더엔 버튼 없음·Gmail 요청 없음. 스크린샷은 PM 노트 폴더 `ios-naver-sync-shots/`. 리뷰 3회.
- 이어서(PM 2026-12-14, 사용자 승인 "종 같은 버튼 이미지가 작다"): 머리 줄 아이콘을 본문 17 → 22pt(`Font.tasHeaderIcon` = `.title2`, 글자 크기 설정 따라감)로.
  종·돋보기(캘린더·탭 머리)·동기화, 넓은 화면 사이드 토글(18 → 22). 누를 칸 44 그대로, 종 숫자·점 배지는 아이콘 모서리에 그대로 붙음.
  이전·다음 화살표는 웹 `CalendarDirection` 의 32pt 테두리 원 안 글리프라 22pt 면 원을 넘쳐 그대로 둠. 하단 탭바 그대로.
  확인: 시뮬레이터 캘린더·고객·설정 머리 전후, 어두운 화면, 숫자 배지 3. 캡처 PM 노트 폴더 `ios-header-icon-shots/`. 아이패드 사이드 토글은 화면으로 못 봄.
- 이어서(PM 2026-12-14, 사용자 "알림 개수 배지 크기도 조정"): 종 숫자 배지(`CountBadge`, 종 전용) 글자 9 → 12 굵게·원 14 → 20, '9+'는 알약으로 늘어남(웹 규칙 그대로 10 이상 '9+').
  '곧 시작' 점 8 → 10. 자리는 종 오른쪽 위 모서리에 걸침, 누를 칸 44 그대로. 키우자 '9+'가 종 overlay 폭에 눌려 '…'로 잘려 `.fixedSize()` 로 고침.
  확인: 시뮬레이터 1·9+·점 전후, 어두운 화면. 캡처 PM 노트 폴더 `ios-bell-badge-shots/`.
- 못 본 것: 실제 서버·실제 Gmail(운영 쓰기 금지), 멤버 계정 화면(단위 테스트로 갈음), 연결 안 된 오너(단위 테스트로 갈음).
  서버가 Gmail 호출 제한으로 미룬 메일은 응답에 따로 표시되지 않아 앱은 "새 예약이 없어요"로 보인다(서버 쪽 한계).

## ✅ 안내 문구 틀이 모르는 종류를 지우지 않게 (`feat/message-template-preserve-unknown`, 0.41.1)
- 요구(PM 2026-12-11): 무료 예약 안내 계획(tas PR #338) **5단계**. 6단계에서 웹에 새 종류 `remind`(전날 안내)가 생기기 전에,
  앱이 모르는 종류를 보존하게 먼저 배포한다. 서버 PATCH /api/store `{messageTemplates}` 는 통째로 덮어써, 지금은 앱에서 저장하면 웹이 고친 `remind` 가 지워진다.
- 구현: `MessageTemplate.parse` 가 모르는 키를 값 그대로 남긴다(아는 종류는 기존 규칙: 빈 글·기본 문구와 같으면 뺌, 1000자).
  `Store` 디코딩·`GuestStore`·`TASService.updateMessageTemplates` 가 모두 `parse` 를 거치므로, 저장할 때 읽은 모르는 키가 그대로 다시 나간다.
  화면(`MessageTemplatesView`)·보내기 창은 `MessageKind` 로만 읽어 그대로 아는 종류만 보인다. 지금 서버는 모르는 키를 버리므로 보내도 해가 없다.
- 영향 파일: `Core/MessageTemplate.swift`, `TASTests/MessageTemplateTests.swift`·`GuestStoreTests.swift`, 버전(`project.yml`·`TAS.xcodeproj`).
- 예상 결과: `{"remind": "..."}` 가 든 매장에서 확정 문구를 저장하면 PATCH 본문에 `remind` 가 그대로 들어간다. 화면은 변화 없음.
- 검증: `xcodebuild test` 292개 통과(모르는 종류 보존 테스트 추가). 시뮬레이터 iPhone 17 Pro 게스트: 기기 데이터 파일에 `remind` 를 넣고
  설정 > 안내 메시지 → 화면엔 확정·변경·취소만, 확정 저장 뒤 파일에 `confirm`+`remind`, 기본 문구로 되돌리기 뒤 `remind` 만 남음. 스크린샷은 PM 노트 폴더 `ios-template-preserve-shots/`.
  리뷰 3회(1회차 지적: 이 영향 파일 목록 누락만 고침).
- 알려진 한계: 문자열이 아닌 모르는 값은 디코딩(`LossyString`)에서 빠진다(지금 서버 PATCH 가 문자열 아닌 값을 400 으로 막아 생기지 않음).
  통째로 덮어쓰는 PATCH 라, 앱이 읽은 뒤 웹에서 고친 `remind` 는 앱 저장이 읽은 시점 값으로 되돌린다(아는 종류도 같은 기존 한계, 삭제보다는 나음).
- 못 본 것: 로그인 매장의 실제 PATCH(운영 서버 쓰기 금지). 본문은 `parse` 결과 그대로라 단위 테스트로 갈음.

## ✅ 새 예약 저장 직후 '안내 보내기' 제안 (`claude/reverent-pare-95b325`, 0.41.0)
- 요구(PM 2026-12-11): 무료 예약 안내 계획(tas PR #338) **4단계**. 웹 #346(v0.70.0)·안드로이드 #65(v0.15.0)와 같은 규칙.
- 구현
  - 판정 `MessageTemplate.shouldOfferConfirmOnCreate` — 웹 `shouldOfferConfirmOnCreate` 이식: 확정 상태·네이버 예약 아님·오늘 이후 날짜(KST)·고객 번호(숫자) 있음.
    지운 고객은 기존 `Toast.messageOffer` 가 이미 뺀다.
  - `ReservationCreateView` 가 새 예약 저장 성공 뒤 서버가 돌려준 예약을 `onSaved` 로 넘긴다(변경 폼은 nil). 게스트는 로컬 저장 즉시.
  - `CalendarView` 가 다시 읽은 뒤 판정해 앱 맨 위 토스트 "예약을 저장했어요 [안내 보내기]" → 캘린더 시트 자리에 보내기 창(확정 종류)을 연다.
    `Toast.messageOffer` 에 문구 인자 추가(웹 `offerReservationMessage(id, kind, message)`). 새 창·새 설정·새 컴포넌트 없음.
- 영향 파일: `Core/MessageTemplate.swift`, `Features/Messages/ReservationMessageSheet.swift`, `Features/Calendar/ReservationCreateView.swift`·`CalendarView.swift`,
  `Features/Detail/DetailStack.swift`(onSaved 모양), `TASTests/MessageTemplateTests.swift`, 버전(`project.yml`·`TAS.xcodeproj`).
- 예상 결과: 번호 있는 고객으로 오늘 이후 예약을 저장하면 토스트가 뜨고, 버튼으로 확정 문구가 채워진 보내기 창이 열린다. 지난 날짜·번호 없음이면 안 뜬다.
- 리뷰 2회차 고침: 앱 맨 위 토스트는 시트 아래에 깔려, 저장 뒤 다시 읽으며 병합 추천 창이 뜨면 제안이 가려졌다 → 제안 토스트가 떠 있는 동안 병합 추천을 미룸.
  다른 탭으로 가면 제안 토스트를 닫음(보이지 않는 캘린더에 창이 걸리지 않게).
- 검증: `xcodebuild test` 291개 통과(판정 테스트 1건 추가). 시뮬레이터 게스트(고객·서비스는 기기 안 데이터 파일에 직접 넣음 — 붙여넣기 입력이 막혀서):
  번호 있는 고객 저장 → 토스트 → 보내기 창 확정 탭·문구 채워짐, 번호 없는 고객 → 토스트 없음. 스크린샷은 PM 노트 폴더 `ios-create-offer-shots/`.
- 못 본 것: 로그인 매장(서버 저장 뒤 id), 병합 추천과 겹치는 경우(로그인 전용), 토스트 8초 안에 탭 옮기기(도구 지연으로 시간 안에 못 누름).

## ✅ 불러오는 동안 머리 줄이 화면 가운데로 내려오던 것 (`fix/header-centered-while-loading`, 0.40.2)
- 요구(PM 2026-12-10): 실제 아이폰에서 "로드할 때 헤더가 중간에 나와 버린다". 다 불러오면 위로 올라감.
- 재현: 시뮬레이터 게스트, 불러오기를 20초 붙잡는 임시 코드(커밋 안 함). 고객·매출 탭에서 생김. 캘린더는 위에 그대로.
- 원인: 고객·매출·설정 탭 머리(`tabHeader`)는 `.safeAreaInset(edge: .top)` 으로 본문 위에 붙는다. 불러오는 중 본문 `LoadableView` 는
  `ProgressView` 크기만큼만 차지해, 머리 줄+로딩 표시 덩어리가 화면 세로 가운데에 놓였다. 캘린더는 `VStack` + `.frame(maxHeight: .infinity)` 라 괜찮았다.
- 구현: `LoadableView` 의 불러오는 중·실패 상태가 본문 자리를 다 채운다(`frame(maxWidth: .infinity, maxHeight: .infinity)`). 공용 한 곳이라 같은 모양의 다른 화면도 같이 낫는다. 다 불러온 뒤 내용은 그대로.
- 영향 파일: `Core/UI/LoadableView.swift`, 버전(`project.yml`·`TAS.xcodeproj`).
- 검증: `xcodebuild test` 290개 통과. 리뷰 3회(지적 없음, 쿠폰·회원권 화면 위 탭 고르기도 같이 위에 남게 됨). 시뮬레이터 Okche_iPhone 고치기 전·후, 불러오는 중·다 불러온 뒤·실패 캡처 `~/Desktop/TAS캡처/iOS-로딩-머리줄/`. 로그인 매장은 토큰을 만들 수 없어 못 봄(같은 코드 길).

## ✅ 병합 추천 창 높이를 내용에 맞춤 (`fix/merge-suggestion-sheet-height`, 0.40.1)
- 요구(PM 2026-12-10): 실제 아이폰에서 '같은 고객인가요?' 창이 화면을 꽉 채워 아래가 빔. 웹 `CustomerMergeSuggestionModal` 은 가운데 작은 창.
- 원인: `CustomerMergePicker` 추천 모드에 `presentationDetents` 가 없어 기본 `.large` 로 뜸.
- 구현: `ConsentDpaSheet` 와 같은 방식. 창이 본문·머리 줄(ScrollView 위 안쪽 여백 = `layerHeader`)·버튼 줄 높이를 `onGeometryChange` 로 재서
  `Suggestion.onHeight` 로 알리고, 캘린더가 그 값을 시트의 `.presentationDetents([.height(...)])` 로 쓴다.
  높이를 캘린더가 들고 있는 까닭: 병합 직후 다시 불러오는 사이 창 내용이 잠깐 `ProgressView` 로 바뀌어도 높이가 남아 전체로 커지지 않게(리뷰 1회차).
  아주 큰 글자면 시스템이 화면 높이에서 자르고 본문은 스크롤, 버튼 줄은 늘 보임. 수동 병합(목록·검색)은 그대로.
- 영향 파일: `Features/Customers/CustomerMergePicker.swift`, `Features/Calendar/CalendarView.swift`, 버전(`project.yml`·`TAS.xcodeproj`).
- 검증: 시뮬레이터 Okche_iPhone 에서 기본·아주 큰 글자(AX5) 스크린샷. 로그인 토큰을 만들 수 없어(서버 비밀값 접근 막힘) 커밋하지 않은 임시 화면으로 같은 창을 가짜 고객으로 띄워 확인. 띄운 뒤 다른 쌍으로 바뀌면 그 내용에 맞게 줄어드는 것도 확인. 캡처 `~/Desktop/TAS캡처/iOS-병합추천-높이/`.
- 남은 것: 아주 큰 글자에서 머리 제목이 '같은 고객인…' 으로 잘림(공용 `layerHeader` 의 한 줄 제한, 이번 범위 밖).

## ✅ 손님에게 안내 보내기 창 (`claude/ios-message-sheet-888af1`, 0.40.0)
- 요구(PM 2026-12-10): 무료 예약 안내 계획(tas PR #338 `plan.md` "무료 예약 안내") **1단계**. iOS 에만 보내기 기능이 없다.
  웹 `ReservationMessageLayer`·`MessageTemplateSection`·`features/messages/template.ts`, 안드로이드 `ReservationMessageSheet`·`MessageSend.kt` 와 같게. 생김새는 웹.
- 구현
  - `Core/MessageTemplate.swift` — 웹 `template.ts` 이식: 종류(확정·변경·취소)·기본 문구·변수 7개·채우기(값 없는 변수만 있는 줄 빼기)·
    읽기 정리(1000자·기본과 같으면 뺌)·날짜 '12월 5일(토)'·예약 조회 링크·상태 변경 → 종류·요청 수락/거절 → 종류. 단위 테스트.
  - 문구 틀 저장: `Store.messageTemplates`(GET /api/store), 저장은 `PATCH /api/store {messageTemplates}`, 게스트는 `GuestSnapshot.messageTemplates`.
  - 보내기 창 `Features/Messages/ReservationMessageSheet` — 머리 '안내 보내기'·고객·번호, 종류 탭, 고칠 수 있는 글, 안내 한 줄·'문구 틀 바꾸기'(오너·게스트),
    아래 복사하기·문자 보내기(`MFMessageComposeViewController`, 못 보내는 기기면 복사)·카카오톡으로 보내기(`UIActivityViewController` 공유).
  - 여는 곳: 예약 상세 '손님에게 안내 보내기'(지운 고객·확정대기 숨김, 취소 예약은 취소 종류로 연다).
  - 설정 > 안내 메시지(오너·게스트, 웹 메뉴 차례 공지사항 다음) — 종류별 카드·변수 넣기(커서 자리)·기본 문구로 되돌리기·저장.
  - 제안: 기존 `Toast` 에 버튼 하나(웹 `ToastAction`, 버튼 있으면 8초)를 더해 "예약을 바꿨어요 [안내 보내기]".
    예약 상세에서 변경·취소·확정·거절 뒤, 알림 종 요청 수락·거절 뒤. 지운 고객이면 권하지 않음.
- 하지 않음: 저장 직후 제안(4단계)·전날 안내 종류(6)·보냄 표시(7·8).
- 영향 파일: `Models/Store.swift`, `Core/Storage/GuestSnapshot.swift`·`GuestStore.swift`, `Core/Networking/TASService.swift`, `Core/UI/Toast.swift`,
  `Features/Calendar/ReservationDetailView.swift`·`NotificationCenterView.swift`, `Features/Settings/SettingsView.swift`, 새 `Core/MessageTemplate.swift`·`Features/Messages/*`, 테스트.
- 예상 결과: 상세에서 창이 열리고 문자·카톡 공유·복사가 되며, 상태를 바꾸면 토스트로 권한다. 설정에서 고친 문구가 창에 채워진다.
- 웹과 다른 점:
  - 취소·확정·거절 뒤 상세를 닫지 않고 그 상세 위 토스트로 권한다(앱 토스트는 화면마다 붙는다). 예약 변경은 변경 폼 저장 뒤에만 권한다.
  - 문자: 앱 안 문자 창(보냄·실패 결과를 앎). 문자 창을 못 쓰는 기기는 `sms:` 주소로 문자 앱을 열고, 번호가 없으면 글을 미리 복사(받는 사람 없는 주소는 글이 빠질 수 있다), 못 열면 복사.
  - 카카오톡: 늘 공유 창(안드로이드는 카카오톡을 바로 연다).
  - '문구 틀 바꾸기'는 창 안에서 설정 화면으로 넘어갔다 돌아오면 새 틀로 다시 채운다(웹은 창을 닫고 이동).
  - 변수 넣기는 iOS 18+ 만 커서 자리, iOS 17 은 끝에 붙인다. 글자 수는 저장과 같게 코드포인트로 센다.
  - 문구 카드 저장 중엔 다른 카드 저장을 막는다(저장이 틀 전체를 보내 겹치면 덮어씀).
- 검증: 관련 유닛 테스트, 시뮬레이터(iPhone 17 Pro)에서 3회 — 상세 열기·문자·카톡 공유·설정 문구 저장/되돌리기/커서 넣기·변경/취소 제안·지운 고객·번호 없는 고객.
- 남은 것(알려진 한계): 아이패드 여러 창에서 문자·공유 창이 다른 창에 뜰 수 있음, 알림 종 수락·거절 제안은 로그인 요청이 있어야 해 시뮬레이터에서 못 눌러 봄.

## ✅ 느린 곳 찾아 고치기 (`perf/ios-bottlenecks`)
- 요구(PM 2026-12-08): 세 플랫폼 실제 병목을 근거로 찾아 고치기. 이 브랜치는 iOS. 동작·디자인은 그대로.
- 측정: iPhone 17 시뮬레이터, Release 빌드, 게스트 데이터 고객 3,000·예약 8,000. Time Profiler(xctrace)로 캘린더 일~년·고객 목록·검색·고객/예약 상세·알림 종·노쇼 저장을 눌러 보고,
  같은 데이터로 함수 한 번 시간을 따로 잼(임시 측정 테스트, 커밋 안 함).
- 고친 것:
  - 고객 목록이 그릴 때마다(검색 글자마다) 3,000명을 한국어 규칙으로 다시 정렬 → 불러올 때 한 번(`CustomersViewModel.Data` init). 한 번 계산 33 → 0ms, 검색 47~53 → 8~13ms.
  - 예약 알림 등록(`ReservationReminder.upcoming`)이 지난 예약까지 8,000건 시각을 DateFormatter 로 읽음 → 날짜 칸으로 먼저 거름. 235 → 17ms. 캘린더를 다시 불러올 때(저장마다) 메인 스레드에서 돈다.
  - 앱 시작 때 게스트 파일을 세 번 읽어 디코딩(init·`hasOnboardedData`·`activate`) → 한 번. 한 번에 약 35ms.
- 안 고친 것(근거 약함·작음): 월 달력 칸마다 전체 예약 거르기(한 번 그리는 데 6ms), 종 표시용 예약 해시(1.3ms), 게스트 저장 때 스냅샷 전체 JSON 인코딩(28ms, 메인 스레드 — 저장 순서·유실 위험 때문에 그대로),
  고객 행 `WrapLayout`(배지 측정, 스크롤 때 보이는 행만).
- 검증: 관련 유닛 테스트(`CustomersViewModelTests`·`ReservationReminderTests` 경계 1건 추가·`GuestStoreTests`·`GuestSeedTests`·`NameSortTests`), 시뮬레이터에서 같은 순서로 다시 눌러 Time Profiler 비교.

## ✅ 고객 자동 병합 추천 (`feature/customer-merge-suggestion`)
- 요구(PM 2026-12-07): 네이버 예약이 들어오는 매장은 웹처럼 '같은 고객인가요?' 추천이 떠야 하는데 iOS 에 없다.
  웹 기준 `useCustomerMergeSuggestion.ts` + `features/customers/merge-suggestion.ts`, 머리에서 큐로 하나씩 `CustomerMergeSuggestionModal`.
- 규칙(`Core/MergeSuggestion.swift`, 단위 테스트): 이름에 `*` 있으면 마스킹. `*` 자리를 빼고 같으면 짝.
  마스킹 1명 : 실명 1명씩 따로 낸다. 마스킹끼리 안 묶고 이어서 합치지 않는다. 지운(익명) 고객과 서버에 건너뛴 쌍은 뺀다.
- 큐(`MergeSuggestionQueue`): 로그인(게스트 아님)·캘린더가 고객을 불러온 뒤, 고객 id·이름·연락처가 바뀔 때마다 다시 감지.
  건너뛴 쌍은 `GET /api/customer-merge-skip` 로 받고(못 받으면 안 띄움), 건너뛰기는 먼저 넘기고 `POST` 로 남김(실패하면 안내, 다음에 다시 뜸).
  병합은 `POST /api/customers/merge` 뒤 다시 불러옴, '병합 완료'. X 는 남은 큐를 비움. 서버는 이미 Bearer(staff) 를 받아 바꿀 것 없음.
- 화면: 기존 `CustomerMergePicker` 에 추천 모드를 더함(웹 문구 '같은 고객인가요?', 위 고객 → '병합 기준 고객', 안내 한 줄, 건너뛰기·병합).
- 범위 밖·웹과 다른 점:
  - 웹은 어느 화면에서나 뜨지만 앱은 캘린더(첫 탭, 늘 살아 있음)에서만 띄운다.
  - 웹은 공용 고객 목록을 봐서 어디서 고쳐도 다시 감지하지만, 앱은 캘린더가 다시 불러올 때만 감지한다(고객 탭에서 이름을 고치거나 직접 합친 건 그때 반영). 이미 합친 쌍이 큐에 남아 있으면 그 병합은 '병합 실패' 안내로 끝난다.
- 리뷰 1회차 고침: 병합 중 창 깜빡임(다시 불러오는 사이 닫힘), 건너뛰기 두 번 누름, 병합 중 X.
- 리뷰 3회차 고침: 창이 닫힐 때 '병합 완료' 안내를 앱 위로 옮김, 병합 중 X 비활성.
- 검증: 단위 테스트 12건(`MergeSuggestionTests`), 로컬 서버로 건너뛰기·병합·다시 켜도 건너뛴 쌍 안 뜸·병합/건너뛰기 실패 안내·다크 모드 `~/Desktop/TAS캡처/iOS-병합추천/`.

## ✅ SNS 연동 · 멤버 관리 · 별명 수정 (`feature/sns-member-nickname`, #88 머지 df6ab9d, v0.39.0)
- 요구(PM 2026-12-07): 웹에 있고 iOS 에 없던 세 기능을 웹과 같은 배치·문구·순서로. 서버는 tas PR #329(앱 Bearer 토큰으로 계정 API·SNS 연결).
- SNS 연동(`SNSLinkingView`, 웹 `/settings/sns`): Google·Kakao·Naver 줄, 연결됨 배지, 연결하기/연결 해제(확인 창), 마지막 하나는 해제 막고 안내.
  연결은 앱이 비밀값(verifier)과 해시(challenge)를 만들어 `/api/account/link` 로 시작 → 웹 인증창에서 SNS 로그인 →
  `link_result` → `/api/account/link-confirm`(Bearer + verifier)에서 붙인다. 인증창 안에서는 아무것도 붙지 않음(남이 보낸 연결 주소로 로그인 CSRF 막기).
  다른 계정에 이미 붙은 SNS 는 웹은 '계정 병합' 창, 앱은 안내만("이미 다른 계정에 연결된 SNS입니다.").
- 멤버 관리(`MembersView`, 웹 `/settings/member`, 오너만): 초대코드 생성(역할 선택) · 사용 가능한 초대코드(코드·링크 복사, 남은 시간, 취소) · 현재 멤버(역할 변경, 제거) · 사용/만료된 코드.
- 별명 수정(`AccountView`, 웹 `/mypage`): 2~20자(서버처럼 UTF-16 로 셈), 겹치면 추천 별명 칩.
- 메뉴: 휴대폰 설정 목록 담당자 관리 아래, iPad 왼쪽 메뉴는 웹 차례대로 고객 명단 다음. 둘 다 오너만(웹 `isSettingsMenuVisible`).
- 검증: 유닛 테스트(`AccountModelsTests`), 코드리뷰·검증 3회, 로컬 서버(tas PR #329 브랜치)로 시뮬레이터 확인 `~/Desktop/TAS캡처/iOS-빠진3기능/`.
  실제 네이버 로그인 끝까지는 로컬 주소가 네이버에 등록돼 있지 않아 못 함(인증창이 nid.naver.com 까지 가는 것과 취소만 확인). 연결 확인 API 는 curl 로 확인.

## ✅ 예약 삭제는 사장·매니저만 (`fix/reservation-delete-role`, #89 머지 936a013)
- 요구(PM 2026-12-07): iOS 는 예약 상세 '…' 삭제가 모든 역할에 보였는데 웹은 사장·매니저만(`ReservationDetail.tsx` `canDelete`). 서버 DELETE 도 manager 이상.
- 구현: `ReservationDetailView.canDelete` = 게스트 또는 owner·manager. 메뉴에 삭제뿐이라 못 지우면 '…' 메뉴째 숨김.
  웹 게스트는 세션이 없어 삭제 버튼이 없다 — 게스트는 혼자 쓰는 기기라 보이게 둔다(사용자 결정 2026-12-07).
- 검증: 로컬 서버로 멤버(없음)·매니저(있음) 확인 `~/Desktop/TAS캡처/iOS-예약삭제권한/`.

## ✅ iPad 왼쪽 메뉴 여백 다듬기 (`feat/ipad-aside-spacing`, v0.38.1)
- 요구(PM 2026-12-04, 사용자 "태블릿 메뉴 여백만 좀 더 손봐줘"): 고른 보라 칸이 메뉴 왼쪽 끝에 붙음, 왼쪽 시작선이 제각각, 줄 간격이 웹보다 성김, 구분선 끝 여백.
- 구현(`WebAside.swift`만): 메뉴 안쪽 좌우 10(`inset`) + 줄 안 8(`itemPad`) → 로고·매장명·게스트·큰 항목·고객센터 등·약관 링크가 한 시작선(18), 하위 항목만 20 들임(웹 `StyledSubNavLink`).
  로고 SVG 안쪽 빈자리 4 만큼 당김. 구분선 모두 좌우 10 안으로.
- 2차(사용자 요청 "줄 간격 더 줄이기"): 항목 높이를 웹 그대로 큰 항목 36·하위 32·사이 2, 누르는 자리도 같은 높이(iPad 메뉴만 44 안 지킴). 구분선 위아래 8, 첫 항목 위 8.
  세로 iPad Air 11 에서 약관 링크까지 스크롤 없이 들어옴, 가로는 로그아웃까지 들어오고 약관 링크는 스크롤.
- 검증: 유닛 테스트 259개, 코드리뷰·검증 3회, iPad Air 11 (M4) 가로·세로 고객 명단 전/후·후2 `~/Desktop/TAS캡처/iPad-메뉴여백/`.

## ✅ iPad 왼쪽 메뉴 웹 PC 맞춤 + '＋ 고객' 흰 글자 (`feat/ipad-web-aside`, v0.38.0)

- 요구(PM 2026-12-03, 사용자 요청): 넓은 화면(iPad 가로·세로)은 시스템 사이드바·위 떠 있는 탭 대신 웹 PC 왼쪽 메뉴(`Aside.tsx`·`StyledAside`·`LayoutComponent`)와 같게. 휴대폰은 아래 탭 그대로.
  '＋ 고객' 알약이 보라 위 진한 글자라 안 보임 → 웹처럼 흰 글자.
- 넓은 화면(`horizontalSizeClass == .regular`): 새 `WebAside`(200pt, #1c1c1e, 흰 글자) + 오른쪽에 캘린더·고객·매출·설정 하위 화면. 세 주 화면은 ZStack 으로 살려 두고 보이지 않는 쪽은 누르기·VoiceOver 막음.
  - 웹 순서: 로고·매장명·이름 → 예약관리(일별/3일/주별/월별/연별, 펼침) → 예약추가·고객추가 → 설정(펼침: 매출·매장 관리·적립금·회원권·쿠폰·고객 예약 설정·공지·서비스·담당자·고객 명단·계정 관리) → 고객센터·사용 안내·로그아웃 → 약관 링크. 보이는 조건(적립금 사용·직원·게스트)은 웹 `isSettingsMenuVisible` 그대로.
  - 고른 항목: 보라(#6526d9) 칸 + 흰 글자, 나머지 투명도 .8. 아이콘은 웹 SVG 를 에셋으로 옮김(`AsideIcons/`), 로고는 웹 `logo.svg`.
  - 접기: 머리 왼쪽 버튼(웹 `StyledAsideToggle` 아이콘), 상태는 `@AppStorage("aside-visible")` 로 다시 켜도 유지.
  - 웹 PC 처럼 넓은 화면에서는 '＋예약/＋고객' 알약과 일~년 탭을 숨김(메뉴에 있음). 메뉴 동작은 `HeaderHub.pending`(`calendarMode`·`createReservation`·`createCustomer`).
  - 웹과 다르게 둔 것: 행 높이 44(손가락, 고른 칸 모양은 웹 32), 앱에 없는 화면(안내 메시지·네이버·SNS·멤버)은 뺌, 예약 알림 설정을 위해 '앱 설정' 한 줄 추가. 상태 막대 띠는 메뉴 색을 칠하지 않음(상태 막대 글자가 검어 안 보여서).
- '＋ 고객' 글자: 탭 머리 `.foregroundStyle(textPrimary)` 가 알약 글자에 물려 내려온 것이 원인 → 알약 글자 흰색 고정. 같은 주 버튼을 쓰는 알림 '수락'도 흰색 고정(게스트 시작·동의 버튼은 영향 없음 확인).
- 검증: 유닛 테스트, 코드리뷰·검증 3회. iPad Pro 13 세로·가로 전/후, 메뉴 접힘, iPhone 17 Pro 밝은 모드 '＋ 고객': `~/Desktop/TAS캡처/iPad-웹PC맞춤/`.
  웹 PC 화면 캡처는 못 함(로컬 서버 실행 승인 대기·운영 게스트 시작은 약관 동의가 필요해 누르지 않음) → 코드 기준으로 맞춤.

## ✅ 넓은 화면 목록 폭 + 누르는 자리 44pt (`feat/ipad-list-width`, v0.37.2)

- 요구(PM 2026-12-03, 태블릿 점검 후속 A안): iPad 처럼 넓은 화면에서 목록을 가운데로 모으고 최대 폭 880pt(웹 고객 명단 `address.tsx`·설정 탭 `settings.tsx` 의 `max-width: 880px; margin: 0 auto` 와 같은 값, PM 정정 900→880). 아이폰은 그대로. 캘린더는 그대로.
  웹 설정 탭 안의 매출도 같은 880 칸이라 iOS 매출 화면(차트 포함)도 880 으로 맞춤(PM 지시).
  함께, 누르는 자리가 44pt 보다 작은 버튼을 겉모양 그대로 두고 누르는 자리만 44pt 로.
- 목록 폭: `Theme.swift` `readableWidth()`(최대 880 + 가운데). 고객 명단(검색칸·목록 함께)·설정·매출(본문과 아래 합계 줄) 화면에 붙임.
  안쪽 여백은 iOS 기존 값(설정 12·매출 16) 그대로라 웹(880 안 10)보다 글자 칸이 조금 좁다. 아이폰 모양이 바뀌어 맞추지 않음.
  고객 상세는 iPad 에서 폼 시트(약 580pt)로 떠 이미 880 보다 좁아 손대지 않음. 고객 명단 펼친 행의 예약 카드는 목록과 함께 880 안으로 들어옴.
  List 에 `contentMargins(.horizontal)` 를 써 봤으나 plain List 가 왼쪽 여백을 무시해(오른쪽만 줄어듦) 목록 전체를 880 칸으로 감쌈. 그래서 iPad 양옆 빈 곳을 끌면 스크롤되지 않음.
- 누르는 자리: `expandedTapArea`(label 안쪽, 겉 크기 그대로)에 한쪽만 더 넓히는 `EdgeInsets` 판 추가.
  고친 곳: 설정 약관 링크, 처리위탁 '보기', 네이버 '바로가기', 적립금 이력 '더보기'(명단·상세), 서비스 카테고리 '수정', 폼 행 '추가'·'중복 확인', 적립금 관리 고객명,
  쿠폰·회원권 작은 버튼(차감·복원·취소), 알림 센터 거절·수락, '＋ 예약/고객' 알약(테두리 버튼은 모양 여백 밖에서 글자 기준으로 넓혀야 해 위아래 14~15), 고르기 칸(`SelectMenu` 36→44), 토스트 닫기 ×, 메모 태그·서비스 색 동그라미(위아래로만),
  담당자 색 동그라미(간격 12 라 가로 6, 행 높이 그대로), 게스트 화면 글자 버튼 3개(위 버튼과 겹치지 않게 아래로 더), 캘린더 이전·다음(40→44).
- 못 한 것(결정 필요): 서비스 카테고리 머리 '수정'은 목록 머리 칸 밖이 눌리지 않아 약 30까지만(44로 하면 머리 칸이 커져 모양이 바뀜).
  캘린더 예약 블록·월 칸 이름표·년 보기 '자세히'·메모 태그 알약·매출 막대는 이웃과 붙어 있어 넓히면 다른 동작과 겹침 → 그대로.
- 검증: 유닛 테스트 259개 통과, 코드리뷰·검증 3회. iPad Pro 13 가로·세로 고치기 전/후(매출 포함), iPhone 17e 고객 명단 전/후(픽셀 같음): `~/Desktop/TAS캡처/목록폭-iOS/`.
  시뮬레이터에서 넓힌 자리 눌러 봄: 약관 링크(글자 18pt 아래), 메모 색(20pt 아래), '＋ 고객' 알약(가운데서 20pt 아래, 알약 밖).

## ✅ 게스트 이관 전에 처리위탁 동의 (`fix/guest-migrate-consent`, v0.37.1, tas #327 운영 배포됨 b8704f3)

- 문제: 게스트로 쓰다 로그인하면 처리위탁 동의 확인 없이 `migrate-local` 로 손님 데이터를 서버에 올렸다(앱 Bearer 를 서버 `consent` 가 안 받아서 못 했다).
- 고침(웹 `_app` + `ConsentDpaLayer`, 안드로이드 `GuestMigration` 과 같은 흐름):
  0. 사장님(owner) 계정만 이관한다(웹 `_app`·안드로이드) — 직원은 동의도 묻지 않고 건너뛴다(역할은 토큰에서).
  1. 이관 전에 `GET /api/account/me`(Bearer) — `agreedTermsVersion` 이 없거나 `currentTermsVersion` 과 다르면 '추가 동의 필요' 시트.
  2. 시트: 웹 문구 그대로(설명·'(필수) 개인정보 처리위탁 동의'·'보기'(웹 `/dpa`)·'동의 안 함'·'동의하고 계속', 체크해야 누를 수 있음, 실패 문구 빨간 상자).
  3. 동의 → `POST /api/consent`(Bearer) → 이관 → '이관했습니다' 토스트. 기록 실패면 이관하지 않고 시트에 오류.
  4. 동의 안 함 → 이관하지 않고 로그아웃(웹·안드로이드), 게스트 데이터는 그대로 + 토스트.
  5. 시트를 띄운 채 앱이 꺼지면 다음에 켤 때 다시 묻는다(`onlyIfConsentNeeded` — 이미 동의했으면 켤 때 이관은 안 함, 예전과 같음).
  6. 시트: 내용 높이만큼, 쓸어 내려 닫기 막음, 큰 글자는 본문 스크롤·버튼 줄 고정·자리가 모자라면 버튼 위아래로. 체크 행은 게스트 약관 화면 `ConsentRow` 재사용.
  - 이관 확인 뒤 '이관했습니다' 안내도 알럿 대신 토스트로 바꿨다.
- 파일: `TASService.swift`(AccountMe 필드·`agreeToTerms`), `SessionStore.swift`, `RootView.swift`(시트·토스트), 새 `Features/Guest/ConsentDpaSheet.swift`,
  `GuestConsentView.swift`(`ConsentRow` 공용화·선택 상태 낭독), 테스트 `AccountMeConsentTests.swift`.
- 검증: tas `fix/app-consent-bearer`(9111dcb)를 로컬(3100)로 띄워 iPhone 17e 시뮬레이터 — 거절(로그아웃·게스트 그대로·서버 0건), 동의(동의 기록·고객 5·예약 5 이관·토스트),
  이미 동의(시트 없이 이관 확인), 시트 중 앱 종료 후 재실행(다시 물음), 동의 뒤 409 알럿, 직원(시트 없음), 가장 큰 글자. 로그인은 로컬에서 OAuth 가 안 돼 임시 코드로 토큰을 넣었다(커밋 안 함).
- 출시 순서(2026-12-03 #327 운영 배포로 해소): 서버 #327 이 운영에 나가기 전에 이 앱이 나가면 동의 기록 요청이 401 이라 게스트 데이터가 있는 사장님은 이관을 못 한다(데이터는 기기에 남음).
- 웹과 다른 점: '보기'는 웹 레이어 대신 Safari 로 `/dpa` 를 연다(설정 화면 약관 링크와 같음).

## 🟡 iOS 화면을 웹에 다시 맞추기 (PM 2026-12-03 — "iOS가 웹이랑 UI가 많이 다르다")

- 방침: iOS 고유로 남기는 건 조작 규칙뿐(탭바·쓸어서 뒤로/닫기·시트·기본 날짜/시간 선택기·스위치·44pt·Dynamic Type·VoiceOver·다크 모드·안전 영역).
  모양·배치·밀도·문구·링크는 웹과 같게. 단계마다 `main`에서 브랜치 → 구현 → 리뷰·검증 3회 → 웹과 나란히 스크린샷 → PR → CI 그린 → 머지.
- 비교 방법(2026-12-03): 웹 `origin/main`(0d9f748)을 로컬로 띄워 headless 390×844, iOS 는 iPhone 17e 시뮬레이터 390×844.
  같은 게스트 데이터(예약 17·고객 8·담당자 2, 오늘 2026-12-03)를 양쪽에 심었다. 나란히 찍은 사진: 세션 scratchpad `shots/p-*.png`.
- 이미 같은 것: 고객 명단 행(세 줄·상태 수·화살표), 고객 상세 순서, 월 달력 칸·이름 태그·건수, 예약 카드(시간·칩·담당자·금액·상태), 매출 숫자 카드·일별 목록, 링크(고객명 → 고객 상세, 카드 → 예약 상세).

### 차이 목록 (웹 기준)

| 화면 | 항목 | 웹 | iOS 지금 | 단계 |
|---|---|---|---|---|
| 공통 머리(고객·매출·설정) | 배치·글자 단계 | 왼쪽 제목(18 굵게) + 오른쪽 종·검색(+ '＋고객') 한 줄, 아래 페이지 소개(영문 eyebrow 파랑 + 설명) | 큰 제목(34) 한 줄, 종·검색 없음, 소개 없음 | 1 |
| 공통 머리 | 종·검색 | 모든 탭 머리에 종(알림 센터)·돋보기(고객 검색 레이어) | 캘린더에만 종, 검색은 고객 탭 안에만 | 1 |
| 고객 명단 | 검색칸 | 테두리 사각 칸 '고객명, 연락처, 메모 검색' | 회색 알약 '이름 또는 전화번호' | 1 |
| 고객 명단 | 추가 버튼 | 머리 오른쪽 보라 알약 '＋ 고객' | 둥근 '+' 아이콘 | 1 |
| 설정 | 카드 모양 | 흰 바탕 + 회색 테두리 카드, 아이콘은 연보라 네모 안, 글자 굵게, 화면 바탕 흰색 | 시스템 그룹 목록(회색 바탕), 아이콘만 | 1 |
| 캘린더 머리 | 줄 차례 | ① 오늘·‹·›·날짜 제목(▾)·'＋예약' ② '전체보기' 고르기(테두리 칸)·종·검색 ③ 일~년 탭 | ① 툴바 오늘‹›날짜·종 ② 일~년 탭 ③ 전체보기·＋예약 | 2 |
| 캘린더 머리 | 날짜 제목 | '2026 / 12 / 3'(일), '2026 / 12'(3일·월), '2026 / 11 - 12'(주), '2026'(년) | 늘 '2026. 12. 3.'(기본 날짜 고르기) | 2 |
| 일 보기 | 요약 줄 | 없음 | '5건 · 매출 236,000원' 회색 줄 | 2 |
| 일·3일·주 | 밀도 | 1시간 100px | 1시간 56pt | 2 |
| 일·3일·주 | 카드 | 담당자 색 1px 테두리 + 왼쪽 굵은 띠 + 옅은 바탕 | 테두리 없음(띠 + 바탕) | 2 |
| 일 보기 | 짧은 카드 | 30분 카드에도 시간·이름·서비스 칩 | 30분 카드는 칩이 잘림 | 2 |
| 3일·주 | 날짜 머리 | 검정 굵게(오늘 보라), 지난 날 회색 | 오늘 외 회색 | 2 |
| 월 목록 | 카드 첫 줄 | 시간 / 이름 + 서비스 칩 한 줄 | 이름 아래 칩 줄(카드가 더 높음) | 2 |
| 월 목록 | 머리 | '12월 3일' 작게 + 건수·금액 + '＋'(그날 예약 추가) | '＋' 없음 | 2 |
| 년 보기 | 달 칸 | 숫자만('1'), 예약 없으면 빈칸, 고른 달은 보라 원, 건수·금액 보라/검정 | '1월' + '–', 고른 달은 칸 전체 테두리 | 2 |
| 년 보기 | 목록 묶음 | 머리 '2026년 12월', 날짜 머리 '2026-12-01 (2)' 테두리 알약 | '12월', '12월 1일 · 2건' | 2 |
| 넓은 월 보기 | 칸 이름 | (결정) 칸에 고객 이름 모두 | 1건만 이름, 2건부터 숫자 | 2 |
| 모든 카드 | 신규 배지 | 첫 방문일 = 예약일이면 '신규'(게스트는 예약에서 첫 방문일을 다시 셈 — 취소·노쇼 제외) | **게스트에서 첫 방문일을 안 세어 신규 배지가 안 나옴**(로그인은 서버 값) | 3 |
| 매출 | 칩·탭 모양 | 고른 담당자 칩 파랑 채움+흰 글자, 나머지 흰 바탕 테두리 / 보기 탭 검정 채움 / 기준 테두리(고른 것 파랑 테두리) | 보라 옅은 알약·점 | 4 |
| 매출 | 배치 | 보기 탭 + 기준이 한 줄, 날짜 두 칸은 테두리 사각 칸 | 두 줄, 회색 알약 날짜 | 4 |
| 예약 추가·변경 | 머리·버튼 | 왼쪽 제목 + 오른쪽 ×, 아래 오른쪽 '취소'(테두리)·'저장'(보라) | 위 툴바 취소·저장, 가운데 제목 | 5 |
| 예약 추가 | 서비스 칸 | 높이 고정 상자 안 스크롤, 카테고리 머리 회색 띠, '50,000원 1시간30분' | 상자가 다 펼쳐짐, '50,000원 · 90분' | 5 |
| 예약 추가 | 가격 기본 | 빈칸 | '0' | 5 |
| 상세(예약·고객) | 머리 | 왼쪽 제목 + 테두리 '수정'·'×' 네모 | 가운데 제목 + 알약 버튼 | 5 |
| 고객 상세 | 예약 행 | 시간 위·날짜 아래, 상태 '결제완료' | 날짜 위·시간 아래, 상태 '완료' | 5 |
| 로그인·게스트·빈 상태 | | 단계 6에서 비교(로그아웃하면 게스트 데이터가 지워져 마지막에) | | 6 |

### 단계
1. ✅ 탭 화면 머리·고객 검색·설정 카드 (`claude/web-tab-header`, v0.31.0)
   - 고객·매출·설정 머리를 웹 `Header` 처럼 화면 위에 그린다(`tabHeader` — 제목 18 굵게·종·돋보기, 아래 1px 선). 종은 캘린더 알림 센터, 돋보기는 고객 탭.
   - `PageHero`(CUSTOMER·REVENUE), 고객 검색칸 테두리 사각 칸 '고객명, 연락처, 메모 검색', '＋ 고객' 보라 알약(`AddPillButton`, 캘린더 '＋ 예약'과 공용).
   - 설정: 흰 바탕 테두리 카드·아이콘 연보라 네모·글자 굵게.
   - 남은 차이: 웹 돋보기는 고객 검색 레이어를 띄우고, 앱은 고객 탭으로 옮겨 명단 위 검색칸에 포커스를 준다(8단계).
2. ✅ 캘린더 머리·타임라인 밀도·카드·월/년 목록 + 넓은 월 칸 이름 모두 (`claude/web-calendar`, v0.32.0)
   - 머리: 툴바를 걷고 웹 차례 ① 오늘·‹·›·날짜 제목(▾ 기본 달력)·'＋ 예약' ② '전체보기'·종·돋보기 ③ 일~년 탭. 제목은 웹 글꼴('2026 / 11 - 12').
   - 타임라인 1시간 100pt, 블록 1px 테두리, 3일·주 날짜 머리 굵은 검정(오늘 보라·지난 날 회색), 일 요약 줄 없앰(휴무는 바탕 색).
   - 예약 카드 이름·칩 한 줄(좁으면 두 줄), 월 목록 머리 '＋', 연 칸 숫자만·고른 달 보라 원, 연 목록 '2026년 12월'·'2026-12-01 (2)' 알약.
   - 넓은 월 칸(641pt 이상)은 고객 이름을 모두 쓴다.
   - 후속 (`claude/web-calendar-2`, v0.32.2, PM 2026-12-03 지적): 일·3일·주를 열면 지금 시각으로 스크롤(웹 Timeline, 선이 위 72pt 아래),
     3일·주 날짜 머리 고정(웹 sticky), 세그먼트 고른 칸 보라·굵게, 좁은 옆 칼럼 칩 줄바꿈, 주·일 타임라인 취소·노쇼 이름 취소선.
     빗금 확인: 취소 회색·노쇼 빨강 + 취소선(웹과 같음).
   - 남은 차이: 웹 주 칼럼이 더 좁음(앱은 겹친 예약을 접지 않고 칼럼을 넓힌다 — 의도).
3. ✅ 신규 배지 — 첫 방문일 다시 세기 (`claude/first-visit-sync`, v0.32.1)
   - 확인: 웹 `calendarStore` 는 예약을 불러올 때마다(로그인·게스트 모두) `syncCustomerFirstVisitDates` 로 고객 첫 방문일을 덮고,
     안드로이드도 그릴 때 `firstVisitDates`(취소·노쇼 제외 가장 이른 예약일)로 센다. 판정은 둘 다 `isNewCustomerVisit`(같은 날이면 신규).
   - 앱: `Customer.syncFirstVisitDates` 를 캘린더·고객·매출이 불러올 때 적용(저장값 대신). 게스트에서 '신규'가 웹과 같은 예약에 붙는다.
4. ✅ 매출 칩·탭·날짜 칸·내려받기 (`claude/web-revenue-controls`, v0.33.0)
   - 칩: 기간 알약(r13), 담당자 '담당자 전체'·이름(고르면 청록 채움·아니면 흰 바탕 회색 테두리, 색 점 없음), 보기 탭 '전체·매출 일별목록' 검정 채움,
     기준 '예약완료매출·예약매출' 고르면 연파랑 바탕 테두리, 'i' 동그라미. 날짜는 테두리 칸 'yyyy. MM. dd.' + 달력(누르면 기본 달력).
   - 합계 줄(건수·금액)은 탭바 위로 붙여 비치지 않게(safeAreaInset). 기준 설명은 회색 상자 + 아래 선.
   - '다운로드': 웹 xlsx 대신 같은 칸(날짜·요일·시간·고객명·서비스·담당자·금액·결제수단·상태·예약경로)의 CSV 를 공유 시트로(PM 승인).
     수식 주입 막기('=+-@' 앞에 '), 날짜 내림차순. 충전 매출은 웹처럼 빠진다.
   - 남은 차이: 웹은 xlsx 파일, 앱은 CSV.
5. ✅ 상세·등록 레이어 머리·버튼·서비스 상자·문구 (`claude/web-layers`, v0.34.0)
   - 머리: `layerHeader`(TabHeader.swift) — 왼쪽 제목 16 굵게 · 오른쪽 테두리 버튼 · 테두리 ×, 아래 1px 선. 예약 상세(… 삭제 메뉴 유지)·
     고객 상세(수정, … 합치기)·예약 추가/변경·고객 등록/수정. 시트 머리 높이는 이 줄 기준(46, 글자 크기 따라)으로 다시 재 내용만큼 딱 맞는다.
   - 바닥: `LayerFooter` — 예약 추가·고객 등록의 취소·저장(고객 등록은 '추가')을 웹처럼 오른쪽 정렬 바닥 줄로.
   - 서비스 상자: 최대 200 높이 스크롤 + 카테고리 머리 고정(11 반굵게), 행은 가격(0이면 생략)·소요시간, 위 합계 '1시간30분 / 50,000원'.
     소요시간 표기는 웹 `formatDuration` 이식('1시간30분'). 가격 칸은 0이면 빈칸·오른쪽 정렬.
   - 예약 행(`ReservationInfoCard`): 날짜를 시간 아래로(웹 차례). 고객 상세 배지는 웹 `displayState`(결제완료·예약·취소·노쇼·신청).
   - 남은 차이: 없음(결제·적립금 조정·충전 시트 머리와 고객 목록 펼침 배지는 8단계에서 맞춤).
6. ✅ 로그인·설정 메뉴·빈 상태 (`claude/web-settings-login`, v0.35.0)
   - PM(2026-12-03): 설정 메뉴 구성 웹대로 — 매장 / 적립금 / 서비스 / 담당자 / 계정 관리, 고객센터 / 사용 안내 / 로그아웃.
     '영업시간·휴무'는 웹 위치(매장 관리 안인지) 확인해 같게, 게스트일 때 웹 모양도 확인. 예약 알림·사이트 줄은 iOS 전용이라 남기되 웹 카드 규칙대로.
   - 설정: 웹 `settingsMenu.ts` 차례와 같다(게스트: 매장·적립금·서비스·담당자 / 고객센터·로그아웃). '영업시간·휴무'는 웹처럼 매장 관리 안으로(시트 안에서 엶),
     시트 제목 '매장 관리'. 게스트 로그아웃 확인은 웹 문구('로그아웃할까요?' · 예약·서비스·담당자·고객명단 삭제, 되돌릴 수 없음).
   - 로그인: 웹 로고 svg(브랜드 보라, 높이 88)·'SNS 계정으로 로그인' 14 회색·초대코드 칸 흰 바탕 테두리·버튼 16 굵게 둥글기 8·'또는' 13·게스트 버튼 연회색 테두리.
   - 빈 상태: 이미 웹과 같음('등록된 데이터가 없습니다', 'M월 D일 예약이 없습니다.', '오늘 남은 예약이 없습니다').
   - 남은 차이: 웹에만 있는 메뉴(네이버예약 연동·SNS 연동·멤버 관리)는 앱에 화면이 없어 뺀 그대로(계정 관리·사용 안내는 7단계에서 추가).
     웹 게스트 로그아웃 창의 'SNS 계정 연동하기' 링크도 없음(앱에 SNS 연동 화면이 없음).
   - 발견(고치지 않음): `GuestStoreTests` 가 `GuestStore.shared.reset()` 으로 시뮬레이터의 게스트 데이터를 지운다 — 같은 시뮬레이터에서
     테스트 뒤 앱을 열면 로그인 화면. 앱 동작과는 무관.
7. ✅ 계정 관리(회원탈퇴)·사용 안내 (`claude/account-guide`, v0.36.0, PM 2026-12-03)
   - 계정 관리(로그인한 사람만, 웹 `/mypage`): '사용 상태'(세션 상태·별명·이메일·권한 오너/멤버) · '로그인 계정'(로그아웃·회원탈퇴).
     메뉴 첫 묶음 맨 끝, 멤버(오너 아님)는 이 줄만 본다(웹 settingsMenu). 게스트는 계정이 없어 숨김.
   - 회원탈퇴(App Store 5.1.1(v)): 웹 `AccountDeleteModal` 문구 그대로 — 오너/멤버별 빨간 경고, '탈퇴' 입력해야 버튼 켜짐, '처리 중...',
     실패 문구('탈퇴 처리에 실패했습니다.'·'네트워크 오류가 발생했습니다.'), 성공하면 로그아웃. `DELETE /api/account/delete`.
   - 사용 안내: 웹은 캘린더 말풍선 투어(MAIN_TOUR_STEPS, 외부 링크 아님) → 앱은 같은 6단계를 한 장 목록으로. 앱에 없는 것(빈 칸 눌러 등록·멤버·네이버·쿠폰 알림)은 문구에서 뺌.
   - 백엔드: 운영 `delete.ts` 는 쿠키 세션만 읽어 앱 Bearer 는 401(앱은 실패 문구를 띄우고 로그인 유지).
     tas #324(Authorization 헤더면 `getApiSession`)를 로컬 Postgres·로컬 시크릿·테스트 계정으로 띄워 확인:
     앱에서 오너 탈퇴 → 200, 매장·고객·멤버십·오너 삭제, 로그인 화면으로. API 로 멤버 탈퇴 → 계정만 삭제·매장 유지, 잘못된 토큰 401.
     운영 반영은 tas #323·#324 배포 뒤.
   - 별명·이메일: 앱 토큰엔 없어 tas #324 `GET /api/account/me` 로 로그인 직후(기다리지 않고 따로)와 계정 관리 열 때 채운다.
     설정 머리 카드도 같은 값(웹 세션 `user.name` = 별명). 실패하면 '-'. 로컬 #324 로 확인(DB 별명을 바꾸고 다시 열면 바뀐 값).
   - 남은 차이: 별명 수정·연결된 SNS 줄 없음(이번 범위 밖), 회원탈퇴·사용 안내 시트는 웹 레이어처럼 `layerHeader` + `LayerFooter`(#78 머지 뒤 맞춤).
8. ✅ 시트 머리·고객 목록 배지·돋보기 포커스 (`claude/web-parity-8`, v0.37.0, PM 2026-12-03)
   - 결제·적립금 조정·적립금 충전 시트: iOS 툴바 → `layerHeader`(제목·×) + `LayerFooter`(취소·저장/충전) + 흰 바탕. 쓰는 곳이 없어진 `primaryToolbarButton` 삭제.
   - 고객 목록 펼침 배지(버그): 묶음 제목은 웹 `getEffectiveStatus`(지난 예약 = 완료)지만 카드 배지는 웹 `getReservationState`
     (취소·노쇼·신청·결제완료·예약)다. 앱은 카드까지 묶음 상태로 덮어 '완료' 묶음의 미결제 카드에 '완료', 결제 카드에 '완료'를 그렸다 →
     `statusOverride` 를 없애 `displayState` 그대로. 같은 시드(지난 미결제 예약 1건 추가)로 웹과 나란히 확인: '완료' 묶음에 '예약'·'결제완료'.
   - 돋보기 포커스: 탭을 옮긴 뒤 검색칸에 `@FocusState`. 원인 확인 — 고객 탭을 **처음** 열 때는 칸이 막 생겨 iOS 가 처음 몇 번의 포커스를 버리고
     (로그로 확인: 대입 직후·300ms 뒤 모두 false), 두 번째부터는 바로 받는다. 그래서 칸이 나타나면 250ms 간격으로 받을 때까지(최대 8번) 다시 준다.
     처음 열 때 약 1초, 그 뒤는 0.25초. 예전 메모 '지연을 줘도 같음'은 시뮬레이터 화면 키보드가 꺼져 있어 포커스를 눈으로 못 본 탓도 있었다.

## ✅ iPad 큰 화면 점검 (`claude/ipad-layout-check`, v0.30.2)
- 요구(PM 2026-12-03): 태블릿 매장이 많을 것 — iPad (A16)·iPad Pro 13 세로·가로·좁은 창에서 캘린더(일~년)·예약 상세·추가·고객·매출·설정·게스트 시작을
  점검하고 깨진 곳은 고친다. 디자인 방향을 바꿔야 하는 것은 고치지 않고 '결정 필요'로 보고. 웹·안드로이드 점검 세션과 동시 진행.
- 고친 것:
  1. **캘린더 이전·다음·날짜가 iPad 에서 안 보임** — 툴바 왼쪽 자리를 넓은 창에선 위쪽 탭 막대가, 좁은 창(창 크기 조절·Split View)에선 창 조절 단추가 먹어
     ⋯ 로 접히고, 그 메뉴엔 '오늘'만 남는다(큰 글자에서 이미 겪은 것과 같은 현상). iPad 는 창 폭과 관계없이 툴바 대신 화면 안에 둔다:
     넓은 창은 '전체보기 · + 예약' 줄 맨 앞(웹 데스크톱 헤더처럼, 줄을 더 쓰지 않음), 좁은 창·큰 글자는 그 위 한 줄(안 들어가면 날짜만 아랫줄). 누르는 자리 44pt.
     iPhone 보통 글자는 그대로 툴바.
  2. **약관 동의 화면이 iPad 전체 폭으로 늘어남** — 로그인·온보딩은 폭을 묶어 두었는데 동의만 빠졌다. 온보딩과 같은 460pt.
  3. **연 보기 달 카드 높이가 줄마다 어긋남** — 예약 없는 달(1줄)과 있는 달(2줄)이 같은 줄이면 짧은 카드가 가운데 떠 보인다. 빈 달도 같은 줄 수로.
  4. **매출 추이 차트 x축** — 칸 번호(1~N)를 연속 축으로 그려 기간 밖 날(0번, 예: 11/30)에 눈금이 서고 마지막 막대가 오른쪽 끝에 붙어 날짜가 안 보였다.
     축 범위를 0.5~N+0.5, 눈금은 1번부터 고르게, 날짜 글자는 막대 밑 가운데로(기본은 눈금 오른쪽에 붙음).
     양 끝 글자는 반 칸 폭밖에 없어 iPhone 30일에서 '…'로 잘렸다 → 글자가 제 폭을 지키게(`fixedSize`).
  5. **(사용자 요청) 넓은 화면 월·연 보기 예약 목록을 달력 오른쪽 기둥으로** — "가로모드일때 예약내역 PC처럼 우측으로", "공간소비가 심하네".
     웹 `ReservationListSection` 641px 이상과 같은 규칙: 콘텐츠 폭 641pt 이상이면 오른쪽 기둥(폭 30%, 200~280pt, 왼쪽 구분선, 따로 스크롤),
     그 아래는 지금처럼 달력 밑. iPhone 세로는 그대로, iPhone 가로는 기둥(좁아 담당자 이름이 줄고 칩이 잘림 — 칩 nowrap 은 웹과 같은 규칙).
  6. **(PM) 넓은 화면 월 보기 달력이 위쪽 절반만 쓰고 아래가 빔** — 기둥이 있을 때 달력 줄이 남은 높이를 똑같이 나눠 채운다(웹·안드로이드 `1fr`).
     칸이 길어져도 고객명 태그는 날짜 바로 밑. 휴대폰 세로는 44pt 그대로.
  7. **(PM) 넓은 화면 매출에서 30일이면 추이 차트가 일별 목록 밑에 깔려 첫 화면에 안 보임** — 641pt 이상은 웹 데스크톱·안드로이드 태블릿처럼
     숫자 카드 → 차트·담당자별 → 일별 목록. 휴대폰 세로는 그대로(웹 휴대폰 차례).
- 결정 필요(고치지 않음): 넓은 iPad 에서 주·3일 블록이 이름만 보임 / 매출 추이 막대가 가늘다(숫자 축이라 `.ratio` 폭은 막대가 사라짐) /
  목록 카드(고객 상세 예약 등)가 화면 끝까지 늘어나 금액이 멀리 떨어짐 /
  좁은 오른쪽 기둥·iPhone 가로에서 칩이 잘리고 담당자 이름이 줄어듦(줄바꿈할지).
- 영향 파일: `CalendarView.swift`, `GuestConsentView.swift`, `RevenueView.swift`(차트 축·넓은 화면 차례), 버전(`project.yml`·`TAS.xcodeproj`).
- 확인: 시뮬레이터 iPad (A16)·iPad Pro 13 세로·가로·좁은 창 전/후 스크린샷(세션 scratchpad `shots/before`·`shots/after`) · 유닛 테스트 전체.

## ✅ 세 플랫폼 공통 UX 세 가지 (`claude/ux-three-fixes`, v0.30.1)
- Play 스토어 캡처에서 찾은 공통 문제를 웹·안드로이드와 같은 기준으로 동시에 고쳤다(2026-12-03).
- **고객 상세 예약 내역 최신 순** — 오래된 순(`sortedChronologically`)이라 최근 방문을 보려면 더보기를 여러 번 눌러야 했다.
  날짜 내림·같은 날 시작시각 내림(`CustomerStats.sortedFutureFirst`, 기존 테스트 있음)으로. 5건씩 더보기는 그대로.
  이 목록 순서에 기대는 곳은 없다(적립금 이력의 예약 찾기는 id 로 찾음).
- **매출 담당자 칩 '전체' → '담당자 전체'** — 보기 탭 '전체'(전체·매출 일별목록)와 이름이 겹쳤다. 보기 탭은 그대로.
- **타임라인 카드 내용 늘 위에서** — 60pt(약 1시간) 이하 블록은 내용을 세로 가운데에 뒀다(`centerContentMaxHeight`).
  1시간 카드의 시작시각 글자가 눈금에서 떠 보여 일·3일·주 모두 위 정렬로 통일하고 상수를 지웠다. 긴 블록은 원래 위였다.
- 확인: 시뮬레이터(17e 게스트, 시드 + 같은 고객 지난 예약 6건 임시 주입) — 예약 내역 12-03 → 11-20 → 10-15 14:00 → 10-15 10:00 → 09-10,
  더보기 → 08-01·07-01 · 매출 '담당자 전체'·담당자 칩 거르기 · 일/주 보기 1시간 카드 이름이 위에 붙음.

## ✅ App Store iPad 스크린샷 (`claude/ipad-store-screenshots`)
- 요구(PM 2026-12-03): iPad 13" 칸 스크린샷 6장. Android 폰 캡처 1~6(일 캘린더·예약 상세·고객 목록·고객 상세·매출(그래프)·어두운 월 보기)과 같은 구성,
  지어낸 예시 데이터, 매출 화면에 '신규 고객 수 0명'이 나오지 않게.
- 결과: `store/ipad-screenshots/` 6장, 2752×2064(가로) PNG, 알파 없음. 크기는 Apple 'Screenshot specifications'의 13" 칸 허용값.
  iPad Pro 13-inch (M5) 시뮬레이터 실제 캡처(편집 없음). 앱은 iPad 점검 PR(#71) 화면 기준이라 그 PR 이 먼저 들어가야 실제 앱과 같다.
- iPhone App Store 스크린샷은 저장소에 없다(`ios-screenshot.yml` 은 CI 확인용 캡처만).

## ✅ 게스트 이관 뒤 같은 이름 담당자 병합 (`claude/migration-assignee-merge`, v0.30.0)
- 지시자 2026-10-28 "맞춰줘" — 웹 `GuestMigrationLayer` 'assignee-merge' 단계를 iOS 이관에 넣었다. 안드로이드는 로그인·이관 자체가 없어 해당 없음.
- 웹: `/api/migrate-local` 응답 `newAssigneeLegacyIds` → `/api/assignees` 를 받아 새 담당자 중 기존과 이름이 같은 쌍을 찾고, 쌍마다 '병합'(기본)/'따로 유지' → 병합은 `/api/assignees/merge`(source=새, target=기존).
- iOS: `MigrateOutcome.migrated(newAssigneeIds:)` · `AssigneeMergePair.pairs` · `SessionStore.resolveAssigneeMerge` · `RootView` 알럿. 웹은 한 창에 쌍을 모아 보이지만
  iOS 는 새 화면 없이 시스템 알럿을 쌍마다 하나씩('병합'이 기본 버튼). 문구는 업종 용어에 조사가 틀리지 않게 `josa(.iGa)`.
- 웹과 다른 점(의도): 게스트 데이터는 병합 확인 **전에** 지운다 — 묻는 도중 앱이 꺼져도 다시 이관돼 겹치지 않게(웹은 끝나고 지워서 새로고침하면 겹칠 수 있다).
  병합 실패면 남은 쌍은 묻지 않고 '같은 이름 담당자가 따로 남아 있어요' 안내(담당자 수동 합치기는 v0.29.3 에서 뺐다).
- 끝나면 `dataEpoch` 를 올려 로그인 `MainTabView` 를 새로 만든다(웹 `clearLocalAndReload`) — 원래 이관 결과도 화면에 바로 안 보이던 것까지 같이 고쳐진다.
- 받아들인 위험: 로그인 직후 이관·목록 요청이 도는 짧은 사이에 시트를 열어 입력하던 중이면 `dataEpoch` 로 화면이 새로 만들어져 입력이 사라질 수 있다(서버 데이터는 그대로).
  요청 사이 로그아웃·계정이 바뀌면 묻거나 병합하지 않는다(`user == account`).
- 확인: 단위 테스트 245 통과(쌍 찾기·응답 해석 추가) · 시뮬레이터(임시로 쌍 2개 주입, 커밋 안 함) — 17e: 따로 유지→다음 쌍, 병합 실패 안내, 따로 유지×2 → '이관했습니다';
  iPad 게스트 메인 위에서도 같은 흐름. 실제 계정 이관·서버 병합은 로그인이 필요해 확인 못 함.

## ✅ 담당자 합치기 삭제 (`claude/remove-assignee-merge`, v0.29.3)
- 설정 > 담당자 목록 왼쪽 밀기 '합치기'(07-23 #16 에 iOS 만 생김)를 지시자 2026-10-27 "응 빼줘"로 뺐다. 웹·안드로이드엔 담당자 합치기 화면이 없다
  (웹 서버 `/api/assignees/merge` 는 게스트 데이터 이관에만 씀). 시트·뷰모델·`TASService`/`GuestStore.mergeAssignees`·테스트 삭제, 밀기엔 '삭제'만 남음.
- 확인: 단위 테스트 통과 · 시뮬레이터(17e 게스트) 담당자 행 왼쪽 밀기에 '삭제'만 보임.
- 남은 것이던 '이관 뒤 같은 이름 담당자 병합'은 위 v0.30.0 에서 넣었다.

## ✅ 웹 동작 맞추기 — 게스트 합치기 숨김·방문 통계 삭제·글자 링크 누르는 자리 (`claude/guest-merge-hide-tap-area`, v0.29.2)
- **게스트 합치기 숨김** — 지시자 2026-10-21 "게스트는 병합 숨김"(웹 tas #303·안드로이드 10-4)이 iOS 엔 안 들어가 있었다(합치기는 07-23 #16 에 게스트 로컬로 먼저 생김).
  2026-10-27 "둘 다 웹이랑 동작 맞춰줘" — 게스트면 고객 상세 '…'(다른 고객과 합치기)를 그리지 않는다(`DetailStack` 이 후보를 비워 넘김). 로그인은 그대로.
- **방문 통계 줄 삭제** — 고객 상세 연락처·적립금·노쇼 아래 '예약 n · 완료 n · 취소 n · 노쇼 n · 첫 방문' 줄(10-23 iOS 만)은 웹에 없어 뺐다(지시자 2026-10-27).
- **글자 링크 누르는 자리** — 지시자 2026-10-27 "iOS 클릭영역이 엄청 작네, 특히 고객이름". 고객 명단 이름·예약 상세 고객명·연락처(`TelLink`)·예약 카드 고객명이
  글자 크기만큼만 눌렸다. 공용 `expandedTapArea()`(위아래 14·좌우 4, 보이는 배치는 그대로)를 label 안쪽에 붙인다. 목록 행 안에선 행 경계까지만 넓어진다.
- 확인: 시뮬레이터(17e 게스트) — 고객 상세에 '…'·방문 통계 줄 없음 · 명단 이름 글자 위 바깥(약 4pt)을 눌러도 상세가 열림.
- 담당자 합치기는 위 v0.29.3 에서 뺐다.

## ✅ iOS 안드로이드 수준 2단계: 버그 (`claude/guest-cancel-refund`, PR #40 머지)
- **게스트 취소·삭제 적립금 환원** — 결제한 예약을 취소·삭제해도 고객 적립금이 그대로였다. 웹 `refundPointsOnCancel`·안드로이드
  `changeReservationStatus` 와 같게: 결제에 쓴 적립금 반환 − 그 결제로 준 적립 회수(`PointMath.refundOnCancel`, 이력 `payment_adjust`),
  취소면 결제를 비운다(예약전환 뒤 다시 취소할 때 또 돌려주지 않게). 노쇼는 그대로(웹과 같다). 잔액은 0 아래로 안 내려간다.
- **충전 결제수단** — 충전이 받은 돈인데 결제수단·받은 금액이 없어 매출에 안 잡혔다. 웹 `AddressCustomerRecharge` 처럼 결제수단
  (`PaymentMethod.received` = 웹 `RECEIVED_PAYMENT_METHODS`) 고르고, 이력에 `paidAmount`(규칙이면 기준금액, 보너스 제외)·`paymentMethod`.
- **로그인 모드 고객 저장(발견)** — 서버 `POST /api/customers` 가 2026-10-16(tas `0e6eb3c`)부터 **생성 전용**이 됐는데 앱은 수정·적립금 조정·
  충전·결제 적립도 POST 로 보내 **서버에 안 남았다**(이름·연락처를 바꾸면 새 고객이 생겼다). 수정은 `PUT {customers:[…]}`(웹과 같은 경로),
  등록은 POST 후 서버가 정한 번호를 받아 예약에 건다(메모 태그는 이어서 PUT, 실패해도 등록은 성공으로 — 다시 눌러 중복이 생기지 않게).
- 확인: 유닛 202건(게스트 환원 4·환원 산식 1·고객 저장 3 추가). 시뮬레이터(게스트): 결제(카드 17,000 + 적립금 3,000, 적립 170) 예약 삭제 →
  3,000 → **5,830**·이력 '예약 취소 — 결제에 쓴 적립금 반환 +2,830'. 충전 50,000+5,000 규칙·카드 → 60,830, 이력 `paidAmount 50000`·`카드`.
  로그인 모드 PUT/POST 는 스텁 유닛으로만(로그인 기기 없음).
## 🟡 진행 — iOS 를 안드로이드 수준으로 (지시자 2026-10-23)

> "웹처럼 이름이나 다른 부분들 링크가 연결 안 되어 있어서 너무 불편" → **iOS 를 안드로이드와 작업 수준 동일하게 맞춘 다음, 안드로이드 + iOS 기능 개발을 같이.**
> 이 결정으로 아래 P5 의 "디자인: 네이티브 골격 + 웹 시각언어 유지 확정" 방침은 **대체**된다 — iOS 도 안드로이드처럼 웹 화면 구성·동선을 따른다.
> 애플 HIG 위반 아님. 지킬 것: 터치 44pt · Dynamic Type · 시트 쓸어 닫기·안전 영역 · 다크 모드 · VoiceOver.
> 기준: 안드로이드 `origin/claude/android-app-icon`(1~16단계). iOS 에만 있는 것(로그인·쿠폰·회원권·공지·온라인예약·고객 합치기·담당자 필터·
> 겹침 '그래도 저장'·등록 시 결제완료·매출 차트·방문 통계·검색 하이라이트·다크 모드)은 유지.

순서(지시자 확인):
1. ✅ **링크·상세 쌓기** (`claude/detail-links`, PR #39 머지 v0.10.0) — 아래.
2. ✅ 버그: 게스트 취소·삭제 적립금 환원 · 충전 결제수단 · (발견) 로그인 고객 수정 저장 — `claude/guest-cancel-refund`(PR #40).
3. ✅ 용어 (`claude/terms-like-web`): 적립금 P→원(`formatWon` — 목록·상세·결제·충전·조정·병합·매출·설정) · 예약 메모→요청사항 ·
   시간 '–'→'~' · 최근 시술→최근 서비스 · **주 시작 월→일**(`KST.calendar.firstWeekday = 1`, 달력 머리 `calendarWeekdayLabels`;
   근무시간·정기휴무 칸은 데이터 순서라 월요일 시작 그대로 — 요일 판정은 모두 절대 요일(1=일)이라 영향 없음).
   덤(발견): 월 달력 1·2(·3)일이 안 보였다 — 앞 빈칸 `ForEach(0..<n)` 과 날짜 `ForEach(1...)` 가 같은 id 를 써 SwiftUI 가 겹친 날을 버렸다 → 빈칸 음수 id.
   확인: 유닛 205건 · 시뮬레이터 월 달력(일~토, 1·2·3일 보임) · 예약 상세 '3,000원'·'14:00 ~ 14:30'.
4. ✅ **예약 상세 웹 모양** (`claude/reservation-detail-web`, PR #42 머지 v0.11.0) — 시안 확인(지시자 2026-10-23 '추천대로').
   제목 = 고객명 · 오른쪽 × · 왼쪽 "…" 메뉴(삭제) · 웹 `ReservationViewSection` 순서 한 목록(상태·날짜·시간·서비스·가격·결제·고객명(링크색)·
   연락처·고객 메모 태그·요청사항·적립금·담당자·예약경로 — 네이버면 배지·예약번호·바로가기·스마트플레이스 안내, 예약금 줄) ·
   아래 고정 버튼 줄(웹 `ReservationDetailFooterActions`, 오른쪽 정렬, 안 들어가면 가로 스크롤). 새 공용: `ActionButtonStyle` · `MemoTagPill`.
   덤(다크 모드 대비): AccentColor 어두운 모드 #A57BFF(보라 글자), 흰 글자 채움은 `Color.brandFill`(#6526D9) — 주 버튼·선택한 날·
   `.borderedProminent` 에 `.tint(.brandFill)`. 위험 글자 `dangerText`, 링크 `linkText`, 네이버 배지 `forWhiteText`.
   확인: 유닛 통과 · 시뮬레이터 밝은/어두운 모드 예약 상세·네이버 정보·… 삭제 메뉴·월 달력.
   ✅ 4b(→ 20단계): 수정 전→후 확인 · 과거 시간 경고 · 가격 미입력 시 서비스 합계 대체.
5. ✅ **고객 상세 웹 모양** (`claude/customer-detail-web`, PR #43 머지 v0.12.0) — 웹 `overlays/CustomerDetail`·안드로이드 `CustomerDetailSheet` 순서:
   연락처·적립금·노쇼 n회(있으면 노쇼 색 굵게) · 방문 통계/첫 방문(iOS 정보, 작게) / 고객 메모 태그 / 적립금 이력(n) 최근 1건 + 더보기(전체 목록,
   예약에서 생긴 이력은 누르면 그 예약) · 적립금 조정·충전 / 예약 내역(n) 최신 순 5건씩 더보기(v0.30.1 에서 오래된 순 → 최신 순). 머리: 고객명 · 수정 · × · "…"(합치기).
   메모 태그 추가·삭제는 웹·안드로이드처럼 "수정"에서. 이력 시각은 `KST.timestampLabel`(예약 변경 이력과 공용).
   정리: 안 쓰게 된 `CustomerStats.groups`·`sortedFutureFirst`(+테스트 2) 삭제 — 정렬은 `RevenueStats.sortedChronologically` 재사용.
   확인: 유닛 203건 · 시뮬레이터 예약 상세 → 고객명 → 고객 상세, … 메뉴.
   ✅ 5b **고객 명단 행 펼치기** (`claude/customer-list-expand`, PR #44 머지 v0.13.0) — 웹 `AddressCustomerRow`·안드로이드 `CustomersScreen`:
   이름(링크색) → 고객 상세, 행의 나머지·오른쪽 화살표(44pt, 낭독기 '펼침/접힘') → 펼침(여럿 동시). 펼친 행: 메모 태그(없으면 '메모 없음') +
   '추가/수정'(고객 수정 폼) · 적립금·충전 켠 매장은 현재 잔액 + '적립금 충전' · 상태별 예약(예약/완료/취소/노쇼, 미래 → 과거) → 예약 상세.
   펼친 행은 위아래 구분선을 진하게. `CustomerStats.groups` 되살림(5단계에서 지웠던 것).
   확인: 유닛 205건 · 시뮬레이터 펼침·이름 → 상세·카드 → 예약 상세.
   ✅ 덤(발견) **적립금 이력 순서** (`claude/point-history-order`, v0.13.1) — 웹(`appendPointHistories`)·안드로이드는 이력을 **끝에** 붙이고
   화면에서 뒤집는데, iOS 는 충전·조정·취소 환원·결제 적립/사용을 **앞에** 넣어 서버 이력 순서가 웹과 섞였다(5단계부터 상세가 웹처럼 뒤집어
   보여 iOS 가 쓴 이력이 가장 오래된 것처럼 보였다). 다섯 곳 모두 끝에 붙이게. 이미 앞에 들어간 옛 이력은 그대로(순서만, 금액·잔액 영향 없음).
   ✅ 5c **펼친 행에서 바로 고치기** (`claude/customer-row-inline-edit`, PR #46 머지 v0.14.0, 지시자 승인 2026-10-23) — 웹 `AddressCustomerTags`·`AddressCustomerRecharge`:
   메모 '추가/수정' → 그 자리에서 태그 ✕ 삭제·색 8개·입력 + 추가(엔터)·완료, 바꿀 때마다 바로 저장. 적립금·충전 켠 매장은 충전 칸
   (규칙 '기준 + 보너스'/직접입력 · 결제수단 · 충전) + 최근 적립금 이력 1건(예약 이력은 누르면 예약 상세; 전체는 고객 상세).
   새 공용: `MemoTagEditor`(고객 수정 폼도 이걸로 — 색 고르기가 낭독기로 안 골라지던 것 같이 고침) · `PointRecharge`(충전 화면과 공용 산식).
   목록 다시 읽기는 기존 목록을 둔 채(첫 로드만 '불러오는 중') — 저장할 때마다 깜빡이지 않게.
   확인: 유닛 210건(충전 2·태그 3 추가) · 시뮬레이터(게스트) 충전 50,000+5,000 카드 → 3,000 → 58,000·이력, 태그 추가·삭제·완료, 수정 폼.
6. ✅ **캘린더** (`claude/calendar-like-android`, PR #47 머지 v0.15.0) — 안드로이드 `CalendarHeader`·`CalendarTimeline`·`MonthView`·`YearView`(= 웹 `CalendarDirection`·`Timeline`·`Days`·`Year`):
   '오늘' 버튼(헤더 맨 앞, 늘 누를 수 있다 — 어느 뷰든 오늘이 든 칸으로) · **현재 시각 선**(주황 #FF7300 2pt + 왼쪽 10pt 점, 일·3일·주의 오늘 칸에만,
   30초마다, 시간축 밖이면 안 그림 — 공용 `TimelineNowLine`) · **월 칸**: 1일이 든 주 일요일 ~ 말일이 든 주 토요일(앞뒤 달은 'M/D' 흐린 글자,
   누르면 아래 목록만 그날로 — 달력은 그대로), 예약 1건이면 고객명 태그(담당자 색, 취소·노쇼는 회색·빗금·가로줄, 누르면 예약 상세), 2건 이상은 건수 ·
   **연 '자세히'**: 달 카드마다 → 그 달 월 뷰(오늘이 그 달이면 오늘, 아니면 1일). 취소 빗금은 타임라인·목록 카드에 이미 있어 월 태그에만 더했다.
   덤(발견): 캘린더 합계(일 머리줄·월 목록·연 카드)가 **확정대기**를 매출에 넣었다 — 웹 `getDailyRevenue(…,'booked')` 처럼 취소·노쇼·확정대기 제외.
   확인: 유닛 214건(월 칸 3·합계 1 추가) · 시뮬레이터 일(시각 선 11:50)·주(오늘 칸만)·월(9/27~ 앞 달, 9/28 누르면 목록만, 13일 태그 → 상세)·연(12월 자세히 → 12월 1일)·오늘.
   다른 점: 시각 선으로 자동 스크롤·예약 없는 날 빈 타임라인은 안 함(일 뷰는 '예약 없음' 그대로).
7. ✅ **매출** (`claude/revenue-like-android`, PR #48 머지 v0.16.0) — 안드로이드 `domain/Revenue.kt`·`RevenueScreen`(= 웹 `utils/revenue.ts`·`features/sales`·`RevenueFilters`·`RevenueDailyList`):
   기간에 '기간'(빠른 선택 오늘·7일·30일 + 시작일·종료일, 최대 365일, 기본 이번 달 1일 ~ 오늘, 앞뒤 이동) 추가 — 월·년은 그대로(iOS 차트 유지) ·
   담당자 필터(전체·담당자, 고르면 첫 방문 판정도 그 담당자 기준·충전 매출 빠짐) · 일별 목록(최신 날짜부터 건수·금액, 누르면 그날 예약·충전 목록) ·
   충전 매출(고객 적립금 이력 `recharge` 의 `paidAmount`, 날짜는 KST — 총 매출·차트·일별·결제완료(결제수단 있는 것)에 포함, 건수·신규/재방문엔 안 셈,
   총 매출 아래 '회원권·충전 n원 포함').
   덤(발견): ① 매출이 할인·적립금·회원권 결제분을 안 뺐다(웹 `resolveRevenue`) ② 결제완료 합계가 그 결제분까지 더했다
   ③ 가격 없는 예약을 서비스 문자열 통째로 찾아 여러 서비스면 0원(웹 `sumPrice`) ④ 결제수단에 '회원권'이 없어 회원권으로 결제한 예약이
   하나라도 있으면 예약 목록 해석이 실패할 수 있었다.
   확인: 유닛 221건(매출·충전·기간 7 추가, 결제완료 기대값을 웹 규칙으로 고침) · 시뮬레이터(게스트, 10/13 카드 70,000+할인 10,000 · 10/20 충전 50,000 카드):
   총 매출 160,000('회원권·충전 50,000원 포함')·결제완료 120,000, 일별 23·20·13일, 20일 → 적립금 충전 김민지 카드, 원장 필터 → 110,000/70,000,
   기간 7일 → 10/16~10/23 40,000·재방문 1.
   다른 점: 웹·안드로이드는 일별 행을 그 자리에서 펼치는데 iOS 는 기존 드릴다운 시트로 연다(차트 막대와 같은 목록).
8. ✅ **설정** — 세 PR 로(지시자 2026-10-23 승인, 토스트 새 공용 부품 승인):
   8a ✅ **적립금 관리** (`claude/point-manage`, PR #49 머지 v0.17.0) — 안드로이드 `PointManageScreen`(= 웹 `PointManage`): 설정의 '적립금 설정'을 '적립금 관리' 화면으로 —
   탭 내역(잔액 있는 고객만 잔액 많은 순, 고객마다 이력 최신부터, 이름 → 고객 상세·예약 이력 → 예약 상세) · 적립(고객명·연락처 검색, 이름 순 전체,
   금액 + 적립/차감 — 차감은 잔액까지만) · 설정(적립 방식·충전 기준 — 기존 편집 화면) + 머리 '전체 잔액'. 수동 조정 산식은 `PointAdjust` 하나로(조정 화면과 공용).
   확인: 유닛 222건(조정 1 추가) · 시뮬레이터(게스트) 이서준 적립 1,000 → 1,010 · 차감 5,000 → 0(잔액까지만) · 내역에 수동 적립 이력.
   덤: 금액 칸은 숫자 서식 칸이 입력을 늦게 반영해(버튼이 '10' 만 읽음) 숫자만 받는 글자 칸으로.
   8b ✅ **서비스 이름 바꾸기·카테고리** (`claude/service-rename`, PR #50 머지 v0.18.0) — 웹 `updateService`·`buildServiceCatalogReservationUpdates`:
   서비스 수정에서 이름도 고친다(같은 이름 중복 막음) · 이름·가격·시간을 바꾸면 **오늘 이후·예약 상태·결제 전** 예약에 반영(손댄 가격·시간은 유지),
   서버 일괄 `PUT /api/reservations {updates}` 한 번(한 트랜잭션·이력)·게스트는 로컬 일괄 · 카테고리 머리 '수정' → 이름·색(8색) — 그 카테고리 서비스를 옮기고
   색 키도 옮긴다(예약은 그대로, 안드로이드와 같다) · **토스트**(공용 `Toast` — 위쪽 3초·× 닫기·낭독기 알림): '서비스가 추가/저장되었습니다',
   '… 예정된 예약 n건에 반영했습니다', 삭제는 안내색. 예약 반영 실패는 오류 토스트('새로고침 후 다시 확인').
   확인: 유닛 225건(반영 규칙 4 추가) · 시뮬레이터(게스트) 커트 → 커트ㅁ 이름 변경 → 오늘 예약 2건 서비스명 바뀜·이력 2건·토스트, 펌 카테고리 색 초록.
   8c ✅ **매장 저장 알림·휴업일 중복·약관 링크** (`claude/store-manage`, PR #51 머지 v0.19.0) — 매장 카드 5개(매장 정보·영업시간·정기 휴무·휴업일·기능 사용)의
   **기능**은 iOS 에 이미 있다(편집 화면 둘). 빠진 것만: 저장 토스트('매장 정보가 저장되었습니다'·'영업시간·휴무가 저장되었습니다' — 시트가 닫혀도 설정 화면에 보이게
   결과 문구를 위로 넘긴다) · 같은 휴업일을 또 넣으면 '이미 등록된 휴업일입니다.'(전엔 조용히 무시) · 설정 맨 아래 이용약관·개인정보처리방침 링크(웹 `/terms`·`/privacy`).
   카드 5개 모양으로 다시 그리기는 10단계(디자인)로.
   확인: 유닛 226건 · 시뮬레이터(게스트) 휴업일 10-24 추가 → 또 추가 시 오류 · 저장 → 토스트 · 링크 2개 보임(열기는 확인 안 함).
9. ✅ **업종별 용어** (`claude/store-labels`, PR #52 머지 v0.20.0) — 웹 `getStoreLabels`·안드로이드 `domain/Labels.kt`: 업종 분류에 따라 '담당자'·'서비스' 자리를
   테이블·메뉴(음식) · 담당의·진료(의료) · 강사·수업(피트니스) · 선생님·수업(교육) · 기사·작업(정비) · 룸·이용(공간) · 상담사·상담(상담)으로. 뷰티·반려·기타는 그대로.
   `StoreLabels.of(shopType:)`(콤마로 이은 여러 업종이면 첫 유효 업종) · `session.labels`. 바꾼 곳: 설정 메뉴·서비스/담당자 관리(제목·빈 화면·폼·오류·토스트)·
   예약 상세·예약 등록(겹침 경고·필수 오류)·변경 이력·고객 명단 '최근 서비스'·매출 '담당자별'·온라인예약 설정.
   덤: 한국어 조사(`Josa` — 이/가·은/는·을/를·으로/로)를 받침으로 고른다. 웹은 '가'·'는'을 고정으로 붙여 '수업가'·'테이블를'처럼 틀린다(웹은 그대로).
   확인: 유닛 228건(용어 1·조사 1 추가) · 시뮬레이터(게스트, 업종 음식점) 설정 '메뉴'·'테이블', 예약 상세 '메뉴'·'테이블'.
10. ✅ **디자인 맞추기(iOS 먼저)** (`claude/design-theme`, PR #53 머지 v0.21.0 — 웹 tas#310·안드로이드 #28 도 머지) — 지시자 2026-10-24: 세 플랫폼 일관성, 밝은/어두운 두 벌을 **시스템 테마 따라**(웹·안드로이드도 뒤에 넣는다).
   새 공용 `Core/UI/Theme.swift`(시안 승인): 글자색 textPrimary/Secondary/Tertiary(웹 --black·--dark-gray·--dark-gray2) · 선 · 의미 색(성공·경고·안내·주의·파랑·위험 채움·네이버·신규)
   · 글자 단계 tasTitle 18 / tasLarge 16 / tasBody 14 / tasMedium 13 / tasSmall 12 / tasXSmall 11(웹 px = pt, Dynamic Type 따라 커짐 — 시스템 글꼴엔 relativeTo 가 없어 `.custom`)
   · tintText/tintFill(사장님이 고른 색을 어두운 화면에서 밝혀 읽히게). 앱 전체 `.secondary`·`.subheadline`·`.red` 등 → 공용 이름(약 220곳), 루트 기본 글자 14.
   상태 배지 7개에 어두운 색 — 글자 7:1 이상·배지 바탕이 카드와 구분(시험으로 고정). 서비스 칩·신규 배지도 어두운 화면 대응.
   배지 모양은 이미 웹과 같았다(담당자·메모 = 색 채움 + 흰 글자 알약, 상태 = 둥근 4) — 바꾸지 않음.
   확인: 유닛 229건(어두운 배지 대비 1 추가 — 처음 값 예약 6.9·완료 6.5 를 시험이 잡아 고침) · 시뮬레이터 밝은/어두운 예약 상세·월 달력, 큰 글자(XXL)에서 커짐.
   ✅ 웹 어두운 모드(tas#310 v0.66.0) · 안드로이드 어두운 모드(#28 → #29 묶음) 모두 머지 — 같은 값. (TestFlight #101 0.21.0 업로드 완료)
11. ✅ **화면 배치·링크를 웹 그대로** (`claude/web-layout` PR #54 v0.22.0 · `claude/revenue-web` PR #55 v0.23.0 머지, TestFlight #104) — 지시자 2026-10-24: "웹 쓰다가 iOS 테스트하니까 링크 안 걸린 거랑 화면이 한 눈에
   다 안 보이는 게 너무 불편" → "UI iOS에서 어긋나는 거 아니면 웹으로 맞춰줘". 4·5단계가 내용·순서만 맞추고 iOS 목록 골격(큰 칸·넓은 여백)을 남긴 게 원인.
   iOS 고유로 남기는 것: 탭바 · 쓸어서 뒤로/닫기 · 시트 · 기본 날짜/시간 선택기·스위치 · 44pt · Dynamic Type(큰 글자에선 줄바꿈) · VoiceOver.
   지시자 2026-10-24 추가: "작업 진행할 거 정해두고 쭉 진행해줘 묻지 말고" — 아래 순서대로 단계마다 PR·CI 그린·머지까지 이어 간다.
   웹·iOS 같은 게스트 데이터(예약 10·고객 8·담당자 2)로 390pt 폭 나란히 비교(2026-10-24):
   - 캘린더 일: 타임라인 밀도는 iOS 가 더 촘촘(웹 100px/시간, iOS 56pt). 다른 점 — 머리 날짜가 기기 언어를 따라 'Oct 24, 2026'(웹 '2026 / 10 / 24'),
     '+ 예약' 버튼이 아이콘만, 담당자 칩 줄(웹은 '전체보기' 고르기 + 종·검색 아이콘). 예약 카드에 '신규' 배지 없음.
   - 예약 상세: 내용·순서 같음. 웹은 화면 반쯤 올라오는 시트, iOS 는 전체 높이.
   - 고객 명단: 웹 6명/화면, iOS 5명 — 큰 제목·넓은 행. 웹은 이름 검정 굵게, 적립금이 상태 수 줄 왼쪽.
   - 매출: 가장 다르다. iOS 는 설정 화면 모양(17pt 행, 세그먼트 셋) / 웹은 오늘·7일·30일 + 날짜 두 칸 + 담당자 칩 + 2열 숫자 카드 + 일별 접기 목록.
   순서:
   11a. ✅ 링크 대조 — 웹에서 누를 수 있는 이름·항목 전부를 iOS 와 표로 비교, 빠진 곳 연결(`DetailSheet` 경로 재사용).
        연결: 예약 카드 고객명 → 고객 상세(캘린더 목록·매출 목록, 카드 나머지는 예약 상세, VoiceOver 는 '고객 상세 열기' 동작) ·
        주/3일 날짜 머리 → 그날 일 뷰 · 예약 요청 항목 → 예약 상세(요청함 닫고) · 고객 명단 연락처·적립 탭 연락처 → 전화 ·
        명단 펼친 행 적립금 이력 '더보기'(전체 → 예약). 명단 이름은 웹처럼 굵은 검정. 카드 고객명 취소선(취소·노쇼).
        안 함(웹 휴대폰에도 없음): 타임라인 빈 칸 → 예약 추가(웹 `!isTouchDevice`), 월 칸 '+'.
        뒤로 미룸: 알림 센터(안드로이드와 같이 — 별도 기능) · 매출 차트 칸 누르기(11c) · 신규/재방문 목록 연락처(행 전체가 버튼).
        확인: 시뮬레이터 — 월 목록 고객명 → 고객 상세, 카드 → 예약 상세, 주 머리 10.22 → 일 뷰, 명단 더보기 → 전체 → 결제 적립 → 예약 상세.
        예약 요청은 로그인 매장 전용이라 빌드만.
   11b. ✅ 공용 — 앱 언어를 한국어로 고정(날짜 고르기가 기기 언어 따라 영어로 나옴) · 화면 머리를 웹처럼(왼쪽 제목 + 오른쪽 동작, 큰 제목 없음).
   11c. ✅ 매출 — 웹 `settings/revenue` 휴대폰 배치(`claude/revenue-web`). 설정 화면 모양(17pt 행·세그먼트 셋) → 웹 차례:
        오늘·7일·30일 + ‹ 시작일 ~ 종료일 › · 담당자 칩 · 보기(전체/매출 일별목록) + 기준(예약완료매출/예약매출 + ⓘ 집계기준 설명) ·
        숫자 카드 2열(누르면 근거 목록) · 일별 목록(날 머리 누르면 그 자리에서 펼침 — 예약 카드(고객명 링크)·충전, 아래 합계).
        웹 기본처럼 '예약매출', 이번 달 1일 ~ 오늘. 월·년 보기는 웹에 없어 화면에서 뺌(집계 코드는 시험용으로 남김 — 시험은 달 단위).
        웹은 휴대폰에서 차트를 숨기지만 앱은 막대 → 그날 길이 있어 맨 아래(추이·담당자별)에 남김. 엑셀 받기는 안 함.
        덤(발견): 보통 버튼(적립금 조정·충전·변경 등) 글자가 시스템 회색이라 흰 바탕 3.4:1 → `textSecondary`(7:1 이상).
        확인: 유닛 229 · 시뮬레이터 값이 웹과 같음(330,000원·7건·6명·0명·100,000원), 10월 24일 펼침 → 김민지 → 고객 상세.
   11d. ✅ 고객 명단 — 웹 `AddressCustomerSummary` 배치: 왼쪽 세 줄(이름·연락처 / 최근 서비스 / 적립금 · 상태 수), 화살표는 오른쪽 가운데,
        적립금은 첫 줄 오른쪽 → 셋째 줄 왼쪽(굵은 검정), 행 여백 위아래 10. 좁은 폭·큰 글자면 적립금·상태 수를 두 줄로.
        확인: 시뮬레이터 한 화면 5명 → 7명(웹 6명).
   11e. ✅ 캘린더 머리·예약 카드 — 담당자 칩 줄 → 웹 '전체보기' 고르기(네이티브 메뉴) · '+ 예약' 보라 채움 버튼(같은 줄 오른쪽 —
        툴바엔 오늘·이전·다음·날짜로 자리가 없어 ⋯ 안으로 숨었다) · 일 타임라인 블록에 '신규' 배지. 날짜 표시는 기본 날짜 고르기('2026. 10. 24.').
        확인: 시뮬레이터 전체보기 → 민실장 3건·120,000원.
   11f. ✅ 예약·고객 상세 — 웹 레이어처럼 화면 6할 높이로 올라와 뒤가 보인다(끌어 올리면 전체, 수정 폼은 처음부터 전체) — `DetailSheet` 한 곳.
        iOS 26 낮은 시트는 유리처럼 비쳐 뒤 글자가 겹쳐 불투명 바탕. 예약 상세 줄 간격 12 → 8(웹 dl gap 8px).
   11g. ✅ 설정 — 웹 `/menu`: 머리 카드(매장 이름·사용자/게스트·이메일) / 메뉴(웹 `SETTINGS_SUBMENU` 차례·이름 — 매장 관리 ·
        영업시간·휴무(앱은 편집이 둘이라 바로 아래) · 적립금 · 회원권 · 쿠폰 · 고객 예약 설정 · 공지사항 관리 · 서비스 관리 · 담당자 관리) /
        고객센터 · 로그아웃 / 예약 알림(앱 전용) / 약관 링크 줄. 노출 조건도 웹과 같게: 로그인한 직원(오너 아님)은 관리 메뉴 없음,
        공지는 온라인예약 켠 로그인 매장만(전엔 게스트에도 보였다). 아이콘 보라·글자 검정 통일, 카드 사이 좁게.
        덤(발견): 게스트 로그아웃이 묻지 않고 바로 이 기기 데이터를 지웠다 → 웹처럼 한 번 묻는다.
        안 함: '사용 안내'(웹 둘러보기 — 앱에 없음) · '계정 관리'(마이페이지 — 앱에 없음, 머리 카드에 이름·이메일).

### 1. 링크·상세 쌓기 (`claude/detail-links`)
- 안드로이드 `ui/DetailStack.kt` 와 같은 동선: 예약 상세 **고객명 → 고객 상세**, 고객 상세 **예약 → 예약 상세**, 서로 끝없이 쌓인다.
  바로 아래 레이어와 같은 것을 열면 새로 쌓지 않고 그 레이어로 돌아간다(닫기).
- 연락처 탭 → 전화(`tel:`) — 예약 상세·고객 상세.
- 어디서 열든 같은 예약 상세(변경·이력 포함) — 지금은 고객 상세·매출에서 연 예약 상세에 변경·이력이 빠져 있다.
- 구현: `Features/Detail/DetailStack.swift` — 세 탭(캘린더·고객·매출)이 똑같이 불러오는 예약·고객·담당자·서비스를 `DetailData` 하나로 넘기고,
  `DetailSheet(route:)` 가 경로(예약/고객/예약 변경/고객 수정)를 그려 다음 레이어를 시트로 쌓는다. 화면 모양은 이번에 안 바꾼다(4·5단계).
- 영향: `CalendarView` · `CustomersView` · `CustomersViewModel` · `RevenueView`(RevenueDetailListView) · `ReservationDetailView` · `CustomerDetailView`.
- 검증: 유닛(경로·같은 레이어 판정) · 시뮬레이터에서 캘린더→예약→고객→예약→고객(돌아감)·전화 링크·고객 탭·매출 드릴다운.
- 결과(2026-10-23): 유닛 2건 + 전체 196건 통과. 시뮬레이터(iPhone 17e, 게스트 데이터 주입):
  캘린더 예약 → 고객명(링크) → 고객 상세가 위에 쌓임 → 같은 예약 누르면 쌓지 않고 돌아감 → 다른(지난) 예약 → 3겹,
  쌓인 예약에도 **변경**이 생김(전엔 고객 상세에서 연 예약에 없었다) → 변경 폼이 위에 쌓임. 고객 탭 → 고객 → 예약 → 고객명 → 돌아감.
  3겹째에서 결제완료 저장 → **상세가 그대로** 남고 결제완료·카드 80,000원·변경 이력(1)로 다시 그려짐. 연락처는 링크(tel:).
- 리뷰 3회: ① 지우거나 합친 뒤 닫히는 동안 '삭제된 …입니다'가 비침 → 먼저 닫고 다시 읽음 · 안 쓰는 이력 함수·중복 색 계산 정리 · README ·
  시트 값을 id 로 ② 결제·적립금 조정 뒤 상세가 닫혀 쌓인 자리를 잃음 → 닫지 않음(다시 읽은 값으로 그림) ③ 새 지적 없음(쌓인 상세 새로 그림은 손 검증만).
- 미확인: 매출 드릴다운에서 쌓기(코드 경로는 같은 `DetailSheet`). 지난 예약의 상태 배지가 '예약'으로 보이는 건 기존 동작(4단계 예약 상세 때 웹 규칙으로).
- 신규 컴포넌트: `DetailSheet`(안드로이드 `DetailStack` 대응)·`TelLink`(전화 링크 공용) — 사후 보고(지시자 승인 필요).

12. ✅ **넓은 화면 사이드바 — 펼친 iPhone Duo·iPad** (`claude/wide-sidebar`) — 지시자 2026-10-26 "폴드랑 듀오" → "아이폰 듀오"(2026-10-23 출시, 접는 iPhone).
   웹은 641px 이상이면 아래 탭바 대신 왼쪽 메뉴(Aside), 안드로이드는 같은 메뉴를 그대로 옮겼다(tas-android #29).
   iOS 는 직접 그리지 않고 **iOS 기본 사이드바**(`TabView` `.sidebarAdaptable`, iOS 18+) — 넓으면 왼쪽 사이드바, 좁으면 아래 탭바(지시자: iOS 에서 어긋나지 않는 선에서 웹처럼).
   항목은 탭과 같은 넷(캘린더·고객·매출·설정). 웹 메뉴의 보기(일~년)·예약추가는 화면 안에 이미 있어 사이드바에 다시 두지 않음. iOS 17 은 지금처럼 탭바.
   확인: iPad mini(744pt, 펼친 Duo 와 비슷한 폭) — 위쪽 탭 + 사이드바 버튼 → 왼쪽 사이드바, iPhone 은 그대로 · 유닛 229.
   ⚠️ iPhone Duo 시뮬레이터는 이 Xcode(26.6)에 없어 실제 Duo 화면은 못 봄.

13. ✅ **상세 레이어 높이·버튼 크기** (`claude/sheet-fit-buttons`) — 지시자 2026-10-26(실기기 TestFlight): "레이어가 아래가 많이 남아, 버튼도 정사각형이야, 위아래 여백이 커서".
   - 상세(예약·고객)가 화면 6할 고정 → **내용 높이만큼** 올라온다(넘치면 화면 끝까지, 끌어 올리면 전체). SwiftUI `presentationDetents` 는 띄운 뒤 바뀐 높이를
     반영하지 않아(iOS 26 실측 — 상태·body 는 바뀌는데 시트가 안 움직임) UIKit 시트(`sheetPresentationController`)에 내용 높이 칸을 직접 넣는다(`SheetFitter`).
     높이 = 본문 + 아래 버튼 줄 + 머리 70(실측). 홈 표시줄 자리는 UIKit 칸이 이미 뺀 값이라 더하지 않는다.
   - 레이어 버튼 `ActionButtonStyle` — 보이는 크기를 웹처럼 높이 32·글자 13·둥글기 8·좌우 12(짧은 글자도 가로로 긴 버튼), 누르는 자리는 44 그대로(위아래 6 안 보이는 여백).
     버튼 줄 여백도 웹 footer 처럼 줄임.
   - 확인: 시뮬레이터 — 예약 상세(버튼 줄 있음)·고객 상세(없음) 내용에 딱 맞게, 버튼 모양 · 유닛 229.

14. ✅ **3일 보기 꽉 차게** (PR #58, v0.24.2) — 지시자 2026-10-26 "ios 3일보기에서 꽉차게". 세 날이 화면에 들어가면 폭을 나눠 채우고,
   한 날에 겹친 예약이 많으면 남는 폭을 칸 수로 나눈다(넘치면 예전처럼 64 고정 + 가로 스크롤).

15. ✅ **고객 상세·수정 웹 모양** (PR #59, v0.25.0) — 지시자 "고객정보 레이어도 바꿔도 되나?" → 섹션 여백·글자 단계·예약 행(`ReservationInfoCard`)을 웹 크기로,
   고객 수정은 Form 대신 이름 붙은 입력칸(웹 CustomerDetail 편집) + 메모 태그 순서 웹대로(입력·추가 → 색 → 태그). 수정 레이어도 내용 높이만큼.

16. ✅ **남은 입력 레이어 웹 모양 — 예약 추가·변경, 결제, 적립금 조정·충전** (`claude/reservation-form-web`, v0.26.0) — 지시자 "1번 웹모양으로 바꾸는게 나을까?" → 추천(배치는 웹, 날짜·시간·메뉴는 iOS 부품) "응 진행해줘".
   - 공용으로 뺌: `FormField`(웹 formControl — 이름 위 테두리 칸, 이름 없이도) · `SelectMenu`(웹 select — 칸 전체가 눌리고 값 왼쪽·화살표 오른쪽, 목록은 iOS 메뉴). 고객 수정 폼의 비공개 helper를 옮긴 것.
   - 예약: 고객명(추천 목록은 칸 아래 테두리 상자) · 연락처 · 서비스(테두리 상자 안 카테고리별 체크, 줄 44) · 가격(원) · 담당자 · 날짜 · 시작/종료 나란히(큰 글자면 위아래) · 겹침 경고 상자 · 결제완료 등록 · 요청사항. 저장은 보라 채움.
   - 결제: 안내 + 보유 적립금 · 서비스 금액 · [결제종류 | 금액 | 삭제] 줄 · 결제수단 추가 · 적립 적용(끄면 칸 잠김).
   - 적립금 조정: 현재 잔액 · 적립/차감 · 금액 · 사유. 충전: 충전 금액을 웹처럼 고르기("기준 + 보너스" / 직접입력) · 결제수단.
   - 덤(발견·수정): 예약 폼에서 **추천 고객을 고르면 곧바로 신규 고객으로 풀리던 버그**(이름 변경 처리가 고른 고객 번호·연락처를 지움, 예전 Form 때부터) ·
     레이어 버튼(`ActionButtonStyle`)이 **못 누르는 상태에서도 그대로 보이던 것** → 흐리게.
   - 확인: 시뮬레이터 — 추천 고객 고르기, 서비스 체크 → 가격·종료 자동, 결제완료 등록(카드·200원 적립), 같은 시각 겹침 경고, 변경 저장, 결제 줄 추가·삭제, 충전 규칙 고르기 → 58,200원, 큰 글자 · 유닛 229.
   - 코드리뷰 3회(지시자 "코드리뷰 + 검증 3회"):
     - 1차: 결제 줄을 지울 때 포커스 풀린 칸이 지운 자리에 값을 쓰면 Index out of range → 범위 밖 쓰기는 버리는 바인딩 · 결제 화면 '보유 적립금'(고객 잔액)과
       아래 '사용 가능'(잔액 + 이 예약이 이미 쓴 적립금)을 다른 이름으로 · 합계 줄의 예약가 중복 제거 · 적립금 조정·충전 금액 칸은 빈 칸(안내 글자 보이게) ·
       가격·연락처·금액 칸의 VoiceOver 이름을 칸 이름으로(안내 글자는 prompt) · 추천 고객 목록 한 번만 계산.
     - 2차: '삭제' 연타 시 범위 밖 remove 방어 · 충전은 웹처럼 첫 규칙이 골라진 채로 · 큰 글자에서 결제 줄 위아래 · 퇴사한 담당자 예약 변경 시 '기존 담당자 유지'.
     - 3차: 고른 고객 유지 규칙을 `keepsSelectedCustomer` 로 빼 유닛 테스트 3건 · 큰 글자에서 적립금 조정·충전 버튼 위아래 ·
       검증 중 발견: **큰 글자에서 고객 상세 전체가 화면 밖으로 밀리던 문제**(예약 행의 한 줄 시술 칩 `ServiceChipList(wraps: false)` 가
       `fixedSize` 폭보다 좁아지지 못해 위 화면까지 넓힘) → 칸 폭에 맞추고 넘치는 칩은 잘라냄 + 예약 행에서 금액·상태가 칩보다 먼저 남게.
     - 남김: 결제 줄을 인덱스로 구분하는 구조(줄마다 id 를 두는 게 근본) — 범위 검사로 막아 두었고 바꾸려면 PaymentEntry 를 감싸는 별도 작업.
     - 묶음(#58·#59·#60) 코드리뷰 3회(지시자 2026-10-26, v0.26.1 `claude/batch-review-fixes`):
       3일 꽉 채우기 폭 계산을 `TimelineLayout.fillLaneWidths` 로 빼고 세 갈래 테스트 · 메모 태그 입력칸도 FormField · 큰 글자에서 태그 입력줄 위아래 ·
       적립금 이력 잔액 글자 단계 · **어두운 화면에서 툴바 보라 저장 버튼 글자가 검게 칠해지던 문제**(iOS 26 툴바가 foregroundStyle 도 무시,
       대비 약 2:1) → `primaryToolbarButton()`(이 버튼만 밝은 화면으로 그려 흰 글자) 한 곳으로 5개 폼.
     - 남김: 새 공용 컴포넌트(FormField·SelectMenu)는 사전 브리핑 규칙 대신 '묻지 말고 진행' 지시로 만들고 PR 에 알림.

17. ✅ **예약 폼 예약경로 칸** (`claude/reservation-channel`, v0.27.0) — 웹·안드로이드엔 있는데 iOS 예약 추가·변경에만 없어 늘 '전화예약'으로 저장되던 것(16단계 검증 중 발견, 지시자 "응 해줘").
   - 웹 `ReservationFormFields` 와 같이 시작·종료 아래 `SelectMenu` — 전화예약·현장방문·네이버예약, 기본 전화예약. 경로가 없던 옛 예약은 전화예약으로 본다.
     온라인 신청으로 들어온 예약(온라인예약)을 변경할 때는 그 값도 목록에 남겨 보여 준다(웹 select 는 첫 칸처럼 보였다).
   - 덤(발견·수정): 변경 이력에 **요청사항·예약경로가 빠져** 바꿔도 안 남던 것 → 웹 `reservationDetailUtils` 와 같은 두 칸 추가(옛 예약 경로 없음 = 전화예약 비교).
   - 확인: 시뮬레이터 — 예약 변경에서 현장방문 → 상세 '현장방문', 변경 이력 '예약경로 전화예약 → 현장방문' · 유닛 236.

18. ✅ **알림 벨** (`claude/notification-bell`, v0.28.0) — 지시자 "알림 벨도 그대로 진행해줘"(2026-10-27, 안드로이드와 같이).
   - 웹 `NotificationCenter`(헤더 종) 중 앱에서 지금 쓸 수 있는 칸만: **곧 시작하는 예약**(게스트 포함) + **고객 예약 요청**(로그인·온라인예약).
     쿠폰·회원권 만료 임박은 로그인 확인 뒤, 네이버 알림은 앱에 연동이 없어 뺀다.
   - 툴바의 요청함(트레이) 버튼을 종으로 바꾼다 — 처리할 일(대기 요청)은 빨간 숫자, 곧 시작만 있으면 보라 점(웹 `bellIndicator`). 늘 보인다.
   - 시트 '알림' — 칸이 둘을 넘으면(전체·요청·곧 시작) 위에 세그먼트 탭. 전체에선 요청 칸 + 곧 시작 칸, 곧 시작은 1시간 안 최대 3건, 없으면 오늘 다음 예약 하나('다음 예약'),
     그것도 없으면 '오늘 남은 예약이 없습니다'. 줄: '20분 후' 태그 · 시작 시각 · 고객 · 서비스 · 담당자. 누르면 시트를 닫고 그 예약 상세.
   - 계산은 웹 `features/notifications/upcoming.ts` 이식 `Core/UpcomingReservations.swift`(매장 KST 기준, 1분마다 다시) + 유닛 테스트.
   - 확인: 시뮬레이터 — 게스트 오늘 예약 3건(23·43·128분 후) → 종 보라 점, 시트 '곧 시작하는 예약' 두 줄(1시간 밖 하나는 빠짐), 줄 → 그 예약 상세. 어두운 화면 점 밝게 · 유닛 239.
     못 본 것: 요청 칸(로그인 필요) — 로직은 기존 요청함 그대로 옮김.
   - 남김: 글자를 아주 크게(접근성 크기) 하면 툴바가 ⋯ 로 접히고 그 메뉴에 '오늘'만 보여 이전·다음·날짜·종에 못 닿는다 — 이번 전부터 있던 것, P7 점검(3번)에서 툴바째 고친다.
   - 덤: 불러온 뒤 들어온 요청을 누르면 예약을 다시 읽고 연다(웹 openRequestReservation).
   - 파일: `Features/Calendar/BookingRequestsView.swift → NotificationCenterView.swift`(버튼·시트 → 알림), `CalendarView.swift`(종 자리·게이트), `Core/UpcomingReservations.swift`, `TASTests/UpcomingReservationsTests.swift`.

19. ✅ **P7 접근성·다크모드·큰 글자 점검** (`claude/a11y-pass`, v0.28.1) — 지시자 "1, 2, 3 순으로 진행해주고"(2026-10-27).
   시뮬레이터에서 접근성 크기(AX XL)·어두운 화면으로 네 탭과 설정 하위 화면을 훑었다. 고친 것:
   - a. **캘린더 툴바** — 큰 글자면 ⋯ 로 접히고 그 메뉴엔 '오늘'만 남아 이전·다음·날짜에 못 닿았다 → 접근성 크기에선 화면 맨 위 줄(오늘·‹·› / 날짜)로 내린다. 종은 툴바에 남는다.
   - d. **일·3일·주 타임라인** — 시각 칸·블록 높이·레인 폭이 고정이라 큰 글자에서 시각·이름이 블록 밖으로 잘렸다 → `@ScaledMetric`(caption2 기준, 보통 크기에선 값 그대로).
     시각 칸 폭만 고정(숫자를 줄여 넣는다 — 키우면 예약 폭을 먹는다). 칩 표시 임계값 54pt 도 같이 늘어난다.
   - e1. **고객 명단** — 상태 배지 넷이 고정 한 줄이라 행이 화면보다 넓어져 왼쪽이 잘렸다 → `WrapLayout`(원래 그 설명대로).
   - e2. **매출** — 기간 칩·날짜 줄·보기/기준 탭이 고정 한 줄이라 화면 전체가 옆으로 넘쳤다 → 칩은 `WrapLayout`, 날짜는 접근성 크기에서 위아래, 숫자 카드 1열, 일별 목록 행은 날짜 윗줄·건수/금액 아랫줄.
   - e3. **대비** — 담당자 '재직·휴직'이 시스템 초록·주황(흰 바탕 2.2:1) → 웹 tone 과 같은 `successText`·`warningText`. 예약 요청 종류 배지가 고정 hex 라 어두운 화면에서 묻힘 → `BadgeTone` 글자색.
   - 확인만: b. 매출 차트 드릴다운 — 지금은 일별 목록이 있어 VoiceOver 도 같은 날 예약에 닿는다(주석 갱신). c. 서비스 칩 어두운 화면 — 10-24 테마 때 `tintFill` 로 이미 해결.
   - 유닛 239 · 보통 크기 화면은 그대로(고객·매출·캘린더 다시 봄).
   - 남김: 3일·주 보기는 큰 글자에서 칸이 넓어져 한 화면에 하루씩 — 옆으로 밀어 본다(원래 설계). iPad·실기기 VoiceOver 는 못 봄.

20. ✅ **예약 변경 확인·과거 경고·가격 없는 예약** (`claude/reservation-edit-confirm`, v0.29.0) — 4단계에서 남긴 4b. 지시자 "1번부터 진행해줘"(2026-10-27).
   - **변경 확인** — 예약 변경 저장 시 바뀌는 칸을 '항목: 전 → 후'로 보여 주고 확인받는다(웹 `confirming`, '수정하시겠습니까?'). 바뀐 게 없으면 저장 없이 닫는다.
     시작이 지금보다 앞이면 '현재 시간보다 과거입니다. 변경하시겠습니까?'(웹 `pastConfirm`). 담당자 겹침은 같은 확인 창에 적고 버튼이 '그래도 변경'.
     고객은 앱만 바꿀 수 있어 '고객명' 줄을 따로 넣는다. 비교는 변경 이력과 같은 `Core/ReservationDiff.swift`(이력 화면에서 옮김).
   - **가격 없는 예약** — 옛 데이터·게스트 예약은 `price` 가 비어 상세·결제 기본값·캘린더 합계가 0원이었다 → 불러올 때 서비스 합계로 채운다
     (`RevenueStats.withResolvedPrices`, 캘린더·고객·매출 뷰모델). 매출 탭은 원래 웹처럼 대체하고 있었다. 서버 생성 경로(앱·온라인·네이버)는 늘 가격을 넣는다.
   - **캘린더 합계 = 매출 탭** — 일·월·년 합계가 할인·적립금·회원권으로 낸 돈까지 더했다 → 웹 `getDailyRevenue(booked)`=`resolveRevenue` 처럼 뺀다.
   - **변경 폼 가격** — 가격이 서비스 합계와 같으면 서비스를 바꿀 때 따라간다(웹은 늘 따라감). 따로 넣은 가격만 지킨다(`ServiceRename` 과 같은 판정).
   - 안드로이드는 셋 다 이미 웹대로(`ReservationEdit.kt` isPastStart·changedFields, `servicePriceTotal`, `reservationRevenue`) — 손대지 않음.
   - 확인: 유닛 243 · 시뮬레이터 — 가격 없는 오늘 예약 3건: 합계 0원 → 60,000원, 상세 가격 20,000원 · 13:30 예약에 클리닉 추가 → 가격 60,000원 따라감,
     '과거입니다' 확인(종료시간·서비스·가격 세 줄) → 저장·이력 · 되돌려 저장하면 창 없이 닫힘.

## ✅ 완료 (#37 머지) — 예약 알림(기기 알림) (`claude/reservation-reminder`)

### 요구 (지시자 2026-10-22 — "iOS도 푸시알림 같이 만들어야해")
- 안드로이드(tas-android 15-1, #25)와 같은 기능: 예약 시각 N분 전 알림. **웹에 없는 기능**이라 동작은 지시자 결정(안드로이드 때)을 따른다:
  설정에서 끔·10분·30분·1시간 전 중 고름(기본 30분), 정확한 시각.
- 서버 푸시(새 예약 요청 등)는 로그인·APNs 키·tas 서버 작업이 필요해 다음 단계(계획만).

### 구현
- `Core/ReservationReminder.swift` — 알릴 예약(진행 중만: 취소·노쇼·완료·확정대기 제외)·울릴 시각(매장 시간 KST)·제목/내용. 안드로이드 `domain/Reminder.kt` 와 같은 규칙.
- `Core/Notifications/ReminderScheduler.swift` — `UNUserNotificationCenter` 로 예약별 알림 등록/삭제. iOS 는 앱당 대기 알림 **64개 제한**이라
  가까운 60건까지, 30일 안. 캘린더가 예약을 불러올 때마다(추가·변경·취소 뒤 reload 포함) 다시 맞춘다. 로컬 알림은 OS 가 정확히 울린다(별도 권한 없음).
- 알림 권한: 처음 켜져 있을 때 한 번 묻고, 설정에서 켤 때 거절 상태면 안내.
- 알림 누름 → 캘린더 탭에서 그 예약 상세. 앱이 앞에 있을 때도 배너로 보인다.
- 설정 화면에 '알림' 섹션 — `Picker`(네이티브).

### 검증
- 유닛 테스트(고르기·시각·제외·한도) · 시뮬레이터에서 가까운 시각 예약으로 실제 알림 · 알림 눌러 상세.
- 결과(2026-10-22): 유닛 4건 + 전체 188건 통과. 시뮬레이터(iPhone 17 Pro, iOS 26.5) — 처음 실행 권한 허용, 31분 뒤 예약을 넣자
  14:30:00 정각 배너 "예약 30분 전 / 15:00 고객 · 남성커트"(앱이 앞에 있어도 보임), 배너 누름 → 예약 상세. 설정 '알림 › 예약 알림 30분 전'.
  게스트 데이터는 백업으로 되돌림(cmp 일치). 알림 속 이름 대체값은 캘린더와 같은 "고객 #id" 로 맞춤.
- 발견: 프로젝트가 파일을 하나씩 등록하는 방식이라 새 파일은 `xcodegen generate` 로 넣어야 한다(README 의 "자동 포함" 설명을 고침).
- 한계: 로컬 알림은 울릴 때 다시 확인할 수 없다 — 로그인 모드에서 웹·다른 기기로 취소·변경한 예약은 이 기기가 캘린더를 다시 불러올 때까지
  옛 알림이 남는다(서버 푸시가 붙으면 해결). 30일 밖 예약은 앱을 열 때 채운다.

### 리뷰 3회 · 기능검증 (2026-10-22)
- 1회: 로그아웃(게스트 데이터 삭제 포함)해도 알림이 남음 → `clearAll` · 겹친 다시 걸기가 새 설정을 덮음 → 세대 번호 ·
  선택 칸이 옛 값을 잠깐 보임 → 값은 바로 바꾸고 알림만 뒤에서 · 저장 키 문자열 중복. 위 한계는 코드·plan 에 적음.
- 2회: 로그아웃 때 이미 뜬 알림도 알림 센터에서 지움(나간 계정의 고객 이름이 잠금 화면에 남지 않게).
- 3회: README 테스트 목록·plan 한계 반영.
- 기능: 게스트 로그아웃 → 2분 뒤 울릴 알림이 울리지 않음(14:47 확인). 로그아웃 안 했을 땐 같은 조건에서 14:45 정각에 울림.
- 주의: `xcodebuild test` 가 시뮬레이터 앱을 다시 설치하며 앱 데이터 폴더가 새로 만들어져 게스트 데이터가 비었다 — 처음 백업(14:26)으로 되돌렸다.

---

## ✅ 완료 (#36 머지) — 방문 간격 라벨 주석을 웹에 맞춘다 (`claude/visit-gap-comment`)

> 웹 `mjkang0987/tas` v0.64.10(PR #304)이 `formatVisitGap` 28~29일을 `Math.max(floor(days/30), 1)`로 고쳐
> "0달전"이 사라졌다. 앱은 원래 최소 1달이라 동작은 같고, "웹과 다르다"는 주석만 낡았다.

- `TAS/Core/RevenueStats.swift` `visitGapLabel` 문서 주석, `TASTests/RevenueStatsTests.swift` 28일 케이스 주석 — 주석만 수정, 코드 변경 없음.
## ✅ 완료 — 담당자 뱃지 흰 글자 대비 (`claude/badge-contrast`, 웹·안드로이드 함께, 2026-10-19)
- 담당자 색이 밝으면(노랑 #FBBC04 위 흰 글자 1.6:1) 같은 색을 진하게 깐다 — `HexColor.backgroundForWhiteText`(색상·채도 유지, 밝기만 내림,
  웹 `features/colors/contrast.ts` 와 같은 값 — `BadgeContrastTests` 가 웹 결과와 맞춘다). 메모 태그는 iOS 가 색 점 + 글자라 해당 없음.
- 웹 `--blue-color`·`--warning-color` 대비 수정은 iOS 가 그 토큰을 안 써서(시스템 색) 해당 없음.

---
## ✅ 완료 (#34 머지) — 공지 '노출' 체크 하나로 (`claude/notice-single-visible`)

> 웹 같은 작업: `mjkang0987/tas` PR #272 (release/2026-10-batch 묶음). 웹이 '공개'·'상단 고정' 두 체크를
> **'노출' 하나(= `visible`, 최대 3개)**로 합쳤다. 앱도 같은 규칙으로 맞춘다.

### 서버 규칙 (웹 #272)
- '노출' = `visible`. 고객 예약 페이지는 `visible` 최신 3개만.
- 한도 3은 **숨김 → 노출 전환 때만** 409 `visible_limit`(한도 도입 전 4개 이상 노출 중인 매장의 기존 공지 수정은 통과).
- `pinned`는 웹 미사용. 서버는 앱 호환용으로 계속 받고 돌려준다 → 앱 모델의 `pinned` 필드는 **디코드 호환을 위해 남기고**
  저장 시 기존 값을 그대로 돌려보낸다(새 공지는 false).

### 구현
- `Models/Notice.swift` — `maxPinned` → `maxVisible`, 순수 판정 `canShow(wasVisible:otherVisibleCount:)`(서버 규칙 이식).
- `NoticeFormView` — 토글 2개 → '노출' 하나. 한도면 비활성 + 새 공지는 꺼진 채 시작. 저장 전 같은 판정.
- `NoticesView` — 정렬 고정 우선 제거(최신순, 웹 목록과 동일), 행의 핀 아이콘 제거(숨김 아이콘은 유지).
- 테스트: `NoticeTests` — `canShow` 경계.

### 검증 (완료)
- `xcodegen generate` → `xcodebuild test` **188 통과**(신규 `NoticeTests` 4).
- 시뮬레이터(iPhone 17 Pro, **게스트 모드** — 앱 기본 API가 운영이라 서버에 쓰지 않으려고 게스트로 확인):
  폼에 '노출' 토글 하나 + 안내 문구, 3개 추가 후 목록 최신순, **4번째 추가 폼은 토글이 꺼진 채 비활성 — 눌러도 안 켜짐.**
- **배포 순서 무관**: 구 서버(웹 #272 배포 전)에도 앱은 `visible`·받은 `pinned`를 그대로 보내므로 깨지지 않는다.
  한도 3은 앱이 먼저 막는다.

## ✅ 완료 — 예약 카드·타임라인을 웹에 맞춘다 (`claude/card-parity-with-web`)

웹 시안에 맞춰 예약 카드를 박스로 바꾸고, 타임라인의 상태 표기·정렬을 정리했다.
(웹 쪽 같은 작업: `mjkang0987/tas` PR — 두 저장소를 같이 움직였다.)

### 한 일
- **예약 카드를 웹 박스 디자인으로** — 담당자 색 띠 + 세로 그라데이션 + 테두리. 연 뷰 목록도
  손으로 그린 행 대신 공용 카드를 쓴다. 날짜 sticky 머리줄도 웹과 같게.
- **캘린더 제목·기간 머리줄을 걷고** 좌우 이동을 맨 위 날짜 옆으로(웹 헤더와 같은 자리).
- **타임라인 블록 겉모양을 한 벌로**(`TimelineBlockChrome`) — 일 뷰와 주·3일 뷰가 각자 들고
  있어 한쪽만 고쳐지는 일이 반복됐다.
- **겹치면 좁히지 말고 가로로 스크롤** — 4겹이면 레인이 82pt 까지 줄어 시술 칩이 `여…` 처럼
  아무것도 못 읽는 말줄임이 됐다. 주·3일이 쓰던 방식(최소 폭 + 가로 스크롤)을 일 뷰에도.
- **상태 표기**: 취소=회색 빗금, **노쇼=붉은 빗금**, 확정대기=딤 + 배지. 결제완료는 표시 안 함.

### 막혔던 지점
- **주·3일 블록이 제 칸보다 컸다.** 프레임을 패딩보다 **먼저** 잡아 패딩이 칸 밖에 얹혔고,
  가로 7pt·세로 4pt 커져 옆 레인을 침범했다. 일 뷰는 원래 순서가 맞아 이 버그가 없었다 —
  겉모양을 한 벌로 모으면서 함께 해소됐다.
- **배지를 직접 만들어 혼자 겉돌았다.** 이 앱의 배지는 전부 `연한 배경 + 진한 글자`인데
  혼자 `진한 배경 + 흰 글자`였다. `ToneBadge(tone: .requested)` 로 갈아끼웠다 — 색은
  `BadgeTone` 에 이미 정의돼 있었다.
- **확정대기 배지가 좁은 칸에서 고객명을 덮었다.** 내용을 위로 붙여 해결. 배지 위치는
  지시자 판단으로 세로 가운데 유지(눌러서 상세로 들어가면 이름이 보인다).
- **테스트가 게스트 DB를 지운다.** `xcodebuild test` 를 돌리면 `GuestStoreTests` 가 같은 로컬
  저장소를 비워, 그 뒤 앱을 띄우면 로그인 화면부터 시작한다. 앱의 게스트 복원 로직은 멀쩡하다
  (토큰 없고 `hasOnboardedData` 면 자동 복귀) — **테스트 후에는 시드를 다시 심어야** 한다.

### 상태 판정은 모델 한 곳에
`Reservation.isInactive` / `.isNoshow` / `.isPending` — 카드·일 블록·주3일 블록이 같은 판정을
써야 네 자리가 어긋나지 않는다. 처음엔 호출부마다 `displayState == .noshow` 를 적었다가 모았다.

---

## ✅ 완료 — 고객 검색: 초성 검색 + 매치 하이라이트 + 메모 검색·노출 (`claude/customer-search-initial-consonant-lli2i9`)

> 웹(tas)에 이미 들어간 같은 기능을 앱에도 이식해 달라는 요청(대화 중 추가 요청 "앱도 초성검색 기능
> 필요해" / "하이라이트도" / "메모 검색도 가능한거면 노출도" / "다 앱도 마찬가지야"). 웹 쪽 소스오브트루스:
> tas `client/features/customers/{chosung,search-highlight}.ts` + `pages/address.tsx`.

### 대상
앱의 고객 검색은 화면 하나뿐이다(`CustomersView.swift`의 `.searchable`) — 웹의 "고객명단"에 대응.
웹의 "고객 검색 레이어"(헤더 돋보기 모달)에 대응하는 화면은 앱에 없다.

### 구현 방침
- `TAS/Core/Chosung.swift` **(신규, 순수)** — 웹 `chosung.ts` 1:1 이식. `extract(_:)`(음절→초성,
  비한글 통과) · `isQuery(_:)` · `matches(_:_:)`. `NameSort.swift`·`ReservationOverlap.swift`와 같은
  `TAS/Core/` 순수 유틸 자리.
- `TAS/Core/SearchHighlight.swift` **(신규, 순수)** — 웹 `search-highlight.ts` 1:1 이식.
  `matchRange(in:query:caseInsensitive:)` — 일반 부분일치 우선, 없으면 초성 부분일치.
  `Chosung.extract`가 문자 수를 보존하는 성질을 이용해, 초성열에서 찾은 문자 오프셋
  (`distance(from:to:)`)을 `text.index(_:offsetBy:limitedBy:)`로 원문 `String.Index`로 그대로 옮긴다.
- `CustomersViewModel.filterResult`(구 `filtered`) — 이름 매칭에 `Chosung.matches` 추가, 메모 태그
  매칭 추가(원래 이름·전화만 검색됐다 — 메모는 검색 대상이 아니었다). 웹 `address.tsx`
  `filteredCustomers`와 동일 규칙. 필터링과 "검색어로 걸린 메모 태그" 산출을 **한 번에** 해서
  `FilterResult{customers, matchedMemoTags: [Int:[CustomerMemoTag]]}`로 낸다 — 행마다 같은 매칭
  규칙을 다시 구현하지 않는다(코드리뷰 지적, 웹에서도 같은 클래스 문제를 같은 방식으로 고쳤다).
- `CustomersView.swift`의 `CustomerRow` — 이름에 매치 하이라이트, 메모로 걸린 경우에만 매치된 메모
  태그를 행에 노출(기존 `CustomerDetailView.FlowTags`의 `ColorDot` 패턴 재사용 — 신규 컴포넌트 아님).
- **신규 컴포넌트 통제**: 하이라이트 텍스트 렌더링은 별도 View가 아니라 `Text`를 만들어 주는 순수
  헬퍼 `highlightedText(_:range:)`(`Formatting.swift`의 `formatWon`과 같은 자리)로 뒀다 — 사용처가
  `CustomerRow` 한 곳뿐이라 재사용 컴포넌트로 승격할 근거가 없다(웹은 2곳이라 컴포넌트였다).
  구현은 `AttributedString` + `String.Index → AttributedString.Index` 변환 + SwiftUI `backgroundColor`
  속성(iOS 15+, 이 앱 타깃 17+에서 문제없음).

### 코드리뷰에서 고친 것 (opus 정적 리뷰 — 이 컨테이너는 Xcode가 없어 컴파일 확인 불가하므로 특히 꼼꼼히)
- 컴파일을 막을 문법 오류는 없다고 확인(문자열 API·`AttributedString` 변환·기존 코드베이스의
  동일 패턴 대조 포함). 손검산으로 초성 인덱스 계산도 재검증(예: "이김민수"+`ㄱㅁㅅ` → "김민수").
- **메모 매치 계산이 필터와 행 두 곳에 있었다.** 처음 구현은 `matchedMemoTags(for:)`를 `filtered`
  안에서도, `CustomerRow`를 만드는 자리에서도 각각 불렀다 — 위 `filterResult`로 합쳐 해결.
- **로케일 불일치.** 필터는 `localizedCaseInsensitiveContains`(로케일 인식)를 쓰는데
  `SearchHighlight.matchRange`는 로케일 없는 `.caseInsensitive`만 썼다 — 필터엔 걸리는데 하이라이트만
  안 뜨는 로케일 의존 문자가 있을 수 있어 `range(of:options:locale:)`로 로케일을 맞췄다.
- NFD 분해 한글(자모가 분리 저장된 경우)은 초성 변환을 건너뛴다 — 웹 `chosung.ts`도 같은 한계
  (`charCodeAt` 기반)이고, 서버가 주는 데이터는 실무상 NFC라 영향 없음. **스킵**.

### 2라운드 코드리뷰에서 고친 것 (사용자 요청으로 리뷰 사이클 재실행, opus 정적 리뷰)
- **매치된 메모 태그 행이 `HStack`이라 줄바꿈이 안 됐다.** 태그 2개 이상이거나 텍스트가 길면 압축·
  잘림 — 바로 아래 상태 배지가 쓰는 `WrapLayout`으로 교체(웹의 `flex-wrap: wrap`에 대응하는 기존
  공용 레이아웃, 신규 컴포넌트 아님).
- **`CustomersViewModel.filtered`가 죽은 코드였다.** `filterResult`로 옮긴 뒤 아무도 안 부르는데
  편의상 남겨뒀다 — 실제로 호출부가 0곳임을 재확인하고 삭제.
- `SearchHighlight.swift`의 주석이 이름이 바뀐 `CustomersViewModel.filtered`를 그대로 가리키고
  있었다 — `filterResult`로 정정.
- **테스트 공백**: `CustomersViewModel`(뷰모델) 테스트가 아예 없었다 — 이번에 바뀐 로직(이름/전화/
  초성/메모 OR 결합, 매치된 메모 태그 산출) 중 유일하게 미검증이던 부분이라 `RevenueViewModelTests`와
  같은 패턴(`state`를 직접 주입, 네트워크 없음)으로 `TASTests/CustomersViewModelTests.swift` 신설.
- **스킵(근거 남김)**: `filterResult`가 SwiftUI body 재평가마다(시트 열고닫을 때도) 매번
  `sortedByName()`부터 다시 계산한다는 지적 — 이건 이번에 새로 생긴 문제가 아니라 원래
  `filtered`도 같은 특성이었다(회귀 아님). 게스트/실 매장 모두 고객 수가 수십~수백 규모라 매
  재평가가 무시 가능한 비용이고, 진짜 캐싱하려면 `searchText`/`state` 변경만 추적하는 별도
  캐시 인프라가 필요해 지금 규모엔 과하다.

### 검증
- `TASTests/ChosungTests.swift`·`TASTests/SearchHighlightTests.swift`(웹 테스트 케이스 이식, 15케이스)
  + `TASTests/CustomersViewModelTests.swift`(신규, 7케이스). 이 컨테이너엔 Xcode가 없어 로컬
  빌드·렌더 확인이 불가 — **푸시 후 CI green이 검증**(작업 규약).
- 1라운드 결과: `ios-build.yml`·`ios-test.yml`·`ios-screenshot.yml` **전부 success**(커밋 `a1e5ed5`).
- 2라운드 결과: 동일 3워크플로 **전부 success**(커밋 `87cc0e3`, `CustomersViewModelTests` 9케이스 포함).
- 3라운드(최종): 요구사항 3가지(초성검색·하이라이트·메모 노출)가 실제 코드 경로로 연결돼 있는지
  처음부터 재확인, 테스트 신뢰성(손검산)도 재검증. 실질적인 남은 문제 없음 — 사이클 종료.

### 영향 파일
`TAS/Core/Chosung.swift`(신규)·`TAS/Core/SearchHighlight.swift`(신규)·`TASTests/ChosungTests.swift`(신규)·
`TASTests/SearchHighlightTests.swift`(신규)·`TAS/Features/Customers/CustomersViewModel.swift`·
`TAS/Features/Customers/CustomersView.swift`·`TAS/Core/UI/Formatting.swift`.

---

## 0. 현재 상태 (완료 ✅ · 게스트 기반 운영 기능은 사실상 완성)

**진입**
- ✅ 로그인 화면(웹 기반 리디자인) → **약관 동의** → 온보딩(업종 선택·기본 서비스 시드) → 메인
- ✅ 게스트 모드: 오프라인 로컬 스냅샷(`GuestStore`/`GuestSnapshot`), 로그아웃 시 데이터 삭제
- ✅ 탭: 캘린더 · 고객 · 설정 (서비스는 설정 하위로 이관)

**캘린더/예약**
- ✅ 일(**시간축 타임라인**, 겹침 클러스터)/주/월/년, 담당자 필터, 월·년 하단 예약 리스트
- ✅ 예약 생성·수정·취소·노쇼·예약전환·삭제
- ✅ 결제(결제완료/결제수단/예약완료) + **결제 시 적립률 자동 적립**(고객 크레딧+이력)
- ✅ 예약 변경 이력(before→after diff)

**고객/담당자/서비스**
- ✅ 고객 등록·수정·적립금 조정·**병합**
- ✅ 고객 상세의 예약 이력을 누르면 **예약 상세**로(웹 `/address` `onReservationClick`)
- ✅ 담당자 추가·수정·삭제·근무시간 (병합은 v0.29.3 에서 삭제)
- ✅ 서비스 카탈로그 CRUD

**매장/설정**
- ✅ 매장 이름·업종·기능토글·영업시간/휴무·적립률/충전 설정
- ✅ 설정>관리: 서비스·담당자·**공지**·**쿠폰(상품)**·**회원권(상품)**·매출
- ✅ **매출 드릴다운**(PR #24) — KPI 5종(총 매출·건수·신규 고객·재방문 고객·결제완료) ·
  KPI/추세 차트 막대/담당자별 행을 누르면 근거 예약·고객 목록(`RevenueDetailListView`) →
  예약 상세 / 고객 상세. 판정·집계는 `RevenueStats`(웹 `utils/revenue.ts` 이식)
- ✅ **Store 디코딩 버그 수정**(로그인 대비): `storeName→name`, `id` 누락 허용

**인프라**
- ✅ `TASService`가 게스트(로컬)↔로그인(API Bearer) 자동 분기
- ✅ CI: `ios-build.yml`(빌드 검증) + `testflight.yml`(`[tf]` 커밋 시 업로드)

---

## P0 — 로그인 (구글 먼저) 🔒 최우선

> 앱엔 **웹 위임(ASWebAuthenticationSession)** 로그인이 이미 구현돼 있음:
> `signIn(provider)` → 웹 `/login?nonce&provider`(NextAuth OAuth) → `tasios://auth/callback?code` → `/api/mobile-auth/exchange` → Bearer→Keychain.
> iOS 소셜 SDK 없이도 **웹 NextAuth에 provider만 켜지면** 로그인 가능. **2026-10-27 확인: 웹 운영에 구글·카카오·네이버 키가 실제 값으로 켜져 있다**(로그인 시작 → 각 제공자 인증 페이지로 정상 이동). 남은 건 실계정 로그인 확인(지시자) — 비밀번호 입력은 Claude 가 하지 않는다.

**👤 사용자 준비 — 구글**
1. Google Cloud Console → OAuth 동의 화면(승인 도메인 `takeaseat.co.kr`)
2. OAuth 2.0 클라이언트 ID **"웹 애플리케이션"** → 리디렉션 URI `https://takeaseat.co.kr/api/auth/callback/google` (+dev 도메인)
3. tas 웹 env: `AUTH_GOOGLE_ID`, `AUTH_GOOGLE_SECRET`
4. 웹 재배포
- (카카오/네이버 동일: `…/callback/{kakao,naver}` + `AUTH_KAKAO_ID/SECRET`, `AUTH_NAVER_ID/SECRET`)

**🤖 Claude 작업**
- ⬜ 웹 `/login` 모바일 콜백(`nonce`/`provider`→`tasios://…?code`) 지원 확인·보완(`/api/mobile-auth/*` 브리지 존재)
- ⬜ 구글 로그인 E2E 검증(로그인→매장 로드→게스트 종료)
- 🟡 **네이티브 Google SDK — iOS 구현 완료**(`GoogleSignIn` SPM + `GoogleSignInManager` + `signInGoogle` 폴백 + Info.plist 키/스킴). 셋업·계약: `docs/GOOGLE_SIGNIN.md`.
  - 🔒 남은 준비: (사용자) Google Cloud **iOS 클라이언트 ID** 발급 → `GIDClientID`·리버스 스킴 교체 / (백엔드) `POST /api/mobile-auth/google`(id_token→Bearer) 신설.
  - 키 미설정 동안엔 Google 버튼이 자동으로 **웹 위임 로그인**으로 폴백(무회귀).

## P1 — 게스트→로그인 데이터 이관 🔒(로그인 의존)

- 🟡 **로직 구현 완료**(E2E 검증만 로그인 후): 로그인 직후 게스트 데이터가 있으면 `POST /api/migrate-local`로 이관.
  - `TASService.migrateLocal(snapshot:confirm:)` — body는 `MigrateLocalBody`가 스냅샷 필드를 최상위로 평탄화 + `confirm`. 409(`ALREADY_SETUP`)→`.alreadySetup`.
  - `SessionStore.migrateGuestDataIfNeeded()` — signIn/signInGoogle 성공 후 자동 호출. 403(owner 아님) 조용히 스킵, 409면 `pendingMigration`→RootView 확인 알럿→`confirmMigration()`(confirm:true). 성공 시 `GuestStore.reset()/deactivate()` + 매장 재로드.
  - 이관 실패는 로그인을 막지 않음(로컬 데이터 보존). 평탄화 인코딩은 `MigrateLocalBodyTests`로 검증.
  - 로그인이 실제로 켜지기 전까지 이 경로는 트리거되지 않아 **기존 동작 무회귀**.

## P2 — 로그인 전용 연동 🔒

- ✅ SNS 계정 연동 `/api/account/link` → `link-confirm`(위 "SNS 연동 · 멤버 관리 · 별명 수정")
- ✅ 멤버 관리·초대코드 `/api/members`·`/api/invites` (로그인 owner)
- ⬜ 네이버 예약 동기화 — **Gmail OAuth**(`AUTH_GOOGLE_ID/SECRET`+Gmail 범위) + `/api/gmail/*`·`/api/naver-booking-sync`
  - ⚠️ **전 매장 공개 기능이 아니다.** 웹은 허용 매장에만 노출하도록 게이트를 걸었다(tas `server/naver-access.ts` —
    허용 슬러그 목록 **또는** 기존 `GmailConnection` 보유). 이식할 땐 **`GET /api/store`의 `naverBookingEnabled`가
    true인 매장에서만** 메뉴·화면을 띄운다(`Store` 모델에 필드 추가부터). 이 값을 안 보고 화면을 붙이면
    비대상 매장 오너에게 노출되고, 연동 버튼은 `/api/gmail/connect`가 **403**을 주므로 눌러도 실패한다.
- 🟡 **온라인 예약 설정 — iOS 이식 완료(E2E만 로그인 후).** `BookingSettingsEditView`가 웹
  `BookingManageSection`과 같은 범위를 편집: 영문 매장명(슬러그, 형식검증 + `?checkSlug=` 중복 확인) ·
  **매장 연락처(필수)** · 예약 간격(10/15/20/30/60) · 최소 사전 예약 시간 · 최대 예약 가능 일수 ·
  담당자 선택 허용 · 안내문구 4종(기본 문구 채움) · 노출 서비스 화이트리스트(전체 선택=전체 노출).
  저장은 `PATCH /api/store`(`bookingSlug`+`bookingSettings`), 모델은 `BookingSettings`.
  공개 예약 페이지 자체는 웹 전용 유지 → **게스트는 로그인 게이트**. 다국어(i18n) 입력은 제외(우선순위 낮음).
- ⬜ 마이페이지/계정 — 닉네임 `/api/user/nickname`, 탈퇴 `/api/account/delete`, 문의 `/api/inquiry`

## P3 — 기능 완성도 갭 (일부 게스트에서도 가능)

- ✅ **예약 생성 폼 고도화**: 담당자 **가용성/중복 예약 체크**(겹침 경고 + 저장 전 확인, `ReservationOverlap`) + **예약 시점 결제완료 등록**(단일 결제수단 + 적립률 자동 적립, `PointLedger.apply` 재사용). (적립금 *사용* 결제는 상세의 결제 화면에서.)
- ✅ **적립금(포인트) 사용 결제** — 결제수단 `적립금` 사용분을 고객 잔액에서 차감(`paymentUse` 이력) + 보유 잔액 표시·초과 검증. 수정 시 차액만 반영.
- ✅ **적립금 충전(선불) 실행** — 설정의 충전 규칙을 실제로 쓰는 화면이 없어 규칙이 사장돼 있었다.
  고객 상세 > **적립금 충전**(`PointRechargeView`, 웹 `AddressCustomerRecharge` 이식): 규칙(기준금액+보너스)
  선택 또는 직접 입력 → `recharge` 이력. 매장 설정에서 선불 충전이 켜진 경우에만 노출.
- ✅ **기능 토글 ↔ 설정 진입 일치** — 매장 정보 편집에 **쿠폰 토글 추가**(그동안 앱에선 쿠폰 기능을 켤 수
  없어 웹에서만 가능했다). 설정 화면의 읽기 전용 토글 섹션은 제거하고, 켠 기능마다 **그 기능의 설정
  화면으로 바로 들어가는** 항목을 노출(적립금 설정 · 쿠폰 관리 · 회원권 관리 · 온라인예약 설정).
- 🟡 **온라인 예약 신청(requested) 처리** — ✅ 상세에서 예약확정(→active)/거절(→cancelled)/삭제 UI(기존 setReservationStatus 재사용).
  ✅ 대기 목록은 P3.6 **온라인 예약 요청함**(`/api/book-requests`)이 담당 — 신규 신청뿐 아니라 변경·취소 요청까지 한 곳에서 처리한다.
  ⬜ 온라인 예약 유입 경로 자체는 🔒 온라인예약 연계 대기.
- ⬜ **다국어 이름(i18n)** — `nameI18n`/`storeNameI18n`/`titleI18n` 편집(공개 예약 페이지용, 우선순위 낮음)
- ✅ **매출 확장** — 기간 필터(월/년) + 추세 막대 차트(Swift Charts, 일별/월별). 합계·담당자별은 선택 기간 기준으로 집계.
  KPI는 웹 `RevenueKpiGrid`와 같은 5종이고, 집계된 숫자를 누르면 근거 목록이 열린다(PR #24).

## P3.5 — tas 백엔드/웹 변경 동기화 (2026-07-28 확인)

> tas main 기준으로 이 저장소가 뒤처졌던 항목. **아래 ✅는 이번 세션에서 iOS에 반영 완료.**

- ✅ **고객 메모 3종 제거**(tas #168, 마이그레이션 `0018`) — `Customer.allergyNote/claimNote/preferenceNote`
  컬럼이 운영에서 드롭됐다(참조 0건 확인). 입력 UI 없이 표시만 하던 임포트 레거시라 iOS도
  모델·상세 "노트" 섹션 배선을 제거. 서버가 안 주는 필드라 남겨두면 항상 빈 섹션.
- ✅ **사람 진료 업종 제외**(tas #168/#167) — 병원·의원/치과/한의원을 업종 선택 목록에서 제외.
  진료 내용은 건강정보(민감정보)라 개인정보보호법 §23의 별도 동의·안전조치가 필요한데
  예약 메모 등 자유 입력 경로가 열려 있어 현 구조로 감당하지 않는다. **동물병원은 유지.**
  - 웹은 `sanitizeShopType`이 목록 밖 값을 `null`로 만들지만, iOS는 **게스트 로컬 스냅샷이
    사용자 데이터**라 조용히 지우지 않는다 → `ShopCatalog.retiredIndustries`(표시 전용)로
    라벨은 계속 해석하고, 편집 화면 Picker엔 현재 값일 때만 끼워 넣는다(`industryGroups(including:)`).
    검증: `ShopCatalogTests`.
- ✅ **고객 병합 대상 선택에 판단 근거**(tas 병합 미리보기 이식) — 후보 행에 **예약 건수 · 적립금**.
  이름·연락처만으로는 동명이인·마스킹 이름(네이버 유입 `*`)을 구분할 수 없고, 잘못 고르면
  기준 고객의 잘못된 연락처가 남는다. 이미 받아둔 `reservationsByCustomer`·`points`로 충족(API 무변경).
- ✅ **예약 저장 연속 클릭 중복 고객 생성**(tas 운영 사고 수정) — iOS는 이미 `isSaving` 가드 +
  저장 버튼 disabled이고 신규 고객 id가 시트 생성 시점 `nextCustomerId` 고정값이라 재시도해도
  upsert된다. 회귀 방지용으로 근거를 주석화(무동작 변경).
- ✅ **매장 연락처(`bookingSettings.contactTel`)**(tas #169, 마이그레이션 `0019`) — 온라인 예약 사용 시
  **필수**(미입력 시 `PATCH /api/store` 400 `contactTel required`). P2 예약 설정 화면에 포함.
  숫자만 정규화하지 않고 **입력 원문 그대로** 저장(02·1588 등 자릿수 제각각) — 서버 규칙과 동일.
  - ⚠️ 서버 가드는 요청에 `bookingSettings`가 있을 때만 돈다. 기능 토글만 바꾸면(앱·웹 모두)
    연락처 없이 온라인예약이 켜진 상태가 만들어진다 → 설정 목록에 **"설정 필요"** 배지로 노출.
- ✅ **공개 예약 페이지 도메인 이전**(tas #160) — `takeaseat.co.kr/book/[slug]` → `book.takeaseat.co.kr/[slug]`
  (구 경로는 307). 예약 설정 화면의 공개 주소 미리보기가 `AppConfig.bookingPublicURL`로 새 호스트를 쓴다
  (운영 도메인이 아니면 dev·local엔 예약 서브도메인이 없어 구 경로 `/book/{slug}` 폴백).
- 확인만: 공지(`pinned`/카테고리)·쿠폰 `oncePerCustomer`·회원권 모델은 웹과 **이미 일치**. 그 밖의
  tas 변경(모바일 하단탭·설정 UI 공통화·매출 기간선택 iOS Safari 겹침 등)은 웹 전용이라 이식 대상 아님.

## P3.6 — tas 백엔드/웹 변경 동기화 (2026-08-10 확인)

> tas `main`(12538e2, 2026-08-02)까지 훑었다. 7/28 이후 `server/` 변경은 전부 네이버싱크·Gmail
> 내부(P2 로그인 전용 백엔드)라 **iOS API 계약 변경은 없다.** 이식 대상은 아래 3건.

- 🟡 **온라인 예약 요청함 — `/api/book-requests` 이식** (tas #76·#115·#142, 백엔드 2026-07-16부터 존재)
  - **왜 지금 나왔나:** tas `index.md`가 "확인/변경/취소(1d, Phase 2) **미구현**"이라고 잘못 적어 두었고
    7/28 동기화가 그 문장을 믿고 건너뛰었다. tas가 `59eb02c`로 **오표기를 정정**하면서 드러났다.
  - **실제 갭:** 고객이 공개 예약 페이지(`book.takeaseat.co.kr/{slug}/r/{token}`)에서 보낸 **변경·취소
    요청**은 즉시 반영이 아니라 `pendingAction`으로 대기하고, 오너가 수락해야 반영된다. 이 대기 항목을
    **앱에서 볼 방법이 전혀 없다** — 웹 헤더 벨(`BookingRequestNotification`)에만 있다. 앱만 쓰는
    오너는 고객 요청을 영영 못 본다.
  - **계약**(`server/api/book-requests.ts`): `GET` → `{requests: [{id, legacyId, kind, customerName,
    assigneeName, requestedAt, current{date,startTime,endTime,serviceSummary}, requestedChange|null}]}`.
    `kind`는 `new`(status=requested) · `change` · `cancel`. `POST {id, decision:'approve'|'reject', reason?}`
    → `{ok, applied}`. 수락 시: new→active, cancel→cancelled, change→저장된 payload 적용.
    거절 시: new→cancelled, change/cancel→요청만 폐기(예약 유지). 대기 없으면 409 `no_pending`.
  - **iOS:** `BookingRequest` 모델 + `TASService.fetchBookingRequests()/decideBookingRequest()`(게스트 차단)
    + `BookingRequestsView`(캘린더 툴바 벨 → 시트). 온라인예약 ON + 로그인일 때만 노출(웹 게이트와 동일).
  - **iOS 이식 완료**(모델+서비스+UI). ⬜ E2E는 🔒 로그인 후 — 그때까지 호출 경로가 열리지 않아 무회귀.
- ✅ **이름 정렬 규칙 이식** (tas #175 `compareCustomerName` · 기존 `compareAssigneeName`)
  - iOS는 `$0.name < $1.name`(코드포인트 비교)이라 `Z`가 `apple`보다 앞서고 `고객10`이 `고객9`보다 앞선다.
  - 고객: `Intl.Collator('ko', {numeric:true})` → `compare(options:.numeric, locale: ko_KR)`, 동명이인은 id로 안정화.
  - 담당자: 웹은 **영문 → 한글 → 기타** 그룹 후 `localeCompare('ko')`. iOS엔 이 그룹 규칙이 없었다.
  - 적용처: 예약 추가 고객 추천 목록(웹이 고친 자리) · 고객 명단 · 담당자 목록.
- ✅ **근무시간 요약 `summarizeSchedule` 이식** (tas #183) — **기존 표시가 틀렸다.**
  - iOS `AssigneeRow`는 근무 요일을 전부 `·`로 잇고 **첫 요일의 시간만** 붙인다. 월~금 10–20 / 토 10–18이면
    `월·화·수·목·금·토 10:00–20:00`으로 **토요일 시간이 틀리게** 나온다.
  - 웹처럼 같은 근무시간끼리 구간으로 묶는다: `월~금 10:00~20:00 · 토 10:00~18:00 · 일 휴무`.
  - 7일 미만 스케줄은 모자란 요일을 휴무로 채운다(웹 동작 동일). 검증: `AssigneeScheduleTests`.
- ✅ **요일 라벨 공용화** — `["월"…"일"]`이 5곳(캘린더 월/주, 영업시간, 담당자 폼/목록)에 복붙돼 있었다.
  `KST.weekdayLabels` 하나로 모은다(CLAUDE.md 공통 영역 재사용 규칙).
- 확인만: 7/28 이후 tas `server/` 변경은 네이버싱크 복원력(재시도·페이지네이션·워터마크)·Gmail 토큰 버퍼로
  **전부 백엔드 내부**. 워크플로/버전/테스트 도입 커밋은 웹 저장소 운영 규약이라 이식 대상 아님.

## P3.7 — tas 백엔드/웹 변경 동기화 (2026-08-11 확인)

> tas #193(네이버예약 연동 노출 제한 + 미구축 "통합 예약 관리" 문구 제거) 반영 확인.

- **iOS 코드 변경 없음.** 웹은 네이버예약 연동을 허용 매장에만 노출하도록 게이트를 걸었지만,
  iOS엔 감출 대상이 **아직 없다** — 연동 UI가 미구현이다(P2 항목). 근거: 앱이 호출하는 API에
  `/api/gmail/*`·`/api/naver-booking-*`이 없고(`TAS` 전수), 설정 화면에 연동 항목이 없다.
  앱의 네이버 언급은 **SNS 로그인 provider**·**결제수단(네이버페이·네이버 예약금)**·**예약 경로 라벨**뿐인데,
  이 셋은 웹에서도 게이트 대상이 아니라 그대로 두는 것이 웹과 일치하는 상태다.
- **이식할 때 지킬 것** → P2 "네이버 예약 동기화" 항목의 ⚠️ 참조(`naverBookingEnabled` 확인 없이 화면을 붙이면
  비대상 매장에 노출되고 `/api/gmail/connect`가 403).
- 웹이 함께 정리한 "네이버·당근 등 통합 예약 관리" 마케팅 문구는 **이 저장소에 없다**(전수 확인).
  단, **App Store Connect의 앱 이름·부제·설명은 저장소 밖**이라 같은 문구가 남아 있는지는 콘솔에서 확인 필요.

## P3.8 — 휴무(임시 휴업일·정기 휴무) 캘린더 표시 ✅ (실기기 확인만 남음)

> 웹(tas)이 캘린더에 휴무를 표시하도록 바뀌었다. iOS도 데이터(`Store.closedDates`/`closedWeekdays`)는
> 이미 갖고 있으면서 화면에 그리지 않는다.

- ✅ **판정 이식 완료** — `Store.closedKind(on:)`(`TAS/Models/Store.swift`) + `StoreClosedKind`.
  웹 `getStoreClosedKind`와 같은 규칙: 임시 휴업일이 정기 휴무보다 우선, 요일 인덱스는
  앱 공통 `0=월 … 6=일`(`Calendar.weekday` 는 `1=일` 이라 `(weekday+5)%7`).
- ✅ **단위 테스트** `TASTests/StoreClosedKindTests.swift` 6케이스(요일 전수·일요일 경계·우선순위·깨진 날짜).
  `TASTests` 는 `PBXFileSystemSynchronizedRootGroup` 이라 파일만 추가하면 CI 가 컴파일한다.
- ✅ **화면 표시 완료** — `TAS/Core/UI/StoreClosedStyle.swift` **(신규 공용 modifier)**.
  `.storeClosed(kind, cornerRadius:)` 하나로 틴트 + 테두리 + `accessibilityLabel` 이 함께 붙는다.
  임시=적색(`FF3B30`) 계열, 정기=회색 계열. 글자(배지)는 쓰지 않는다 — 웹에서 모바일 좁은 열에
  글자가 안 들어가 한 글자씩 세로로 쪼개져 결국 걷어냈고, 앱 월 셀은 그보다 더 좁다.
  - **왜 View 가 아니라 modifier 인가** — 붙는 세 곳(월 셀 44pt 정사각 / 일 헤더 가로 바 /
    주 섹션 헤더)의 크기·모서리가 제각각이라 감싸면 기존 여백·정렬이 틀어진다. 장식만 입힌다.
  - **왜 색 함수 공유가 아닌가** — 색만 공유하면 접근성 라벨을 호출부가 빠뜨려도 아무도 모른다.
    modifier 를 쓰는 것만으로 라벨이 따라오게 묶었다.
  - 연결부: `CalendarView.closedKind(_:)` → 월 셀(`:214`) · 일 헤더(`:437`) · 주 섹션 헤더(`:525`).
- ✅ **막지 않는다** — 웹과 동일하게 표시 전용. 휴무일에도 예약 생성은 그대로.
- ⬜ **실기기/시뮬레이터 확인** — 이 컨테이너에 Xcode 가 없어 빌드·렌더 확인을 못 한다.
  CI 그린까지가 여기서의 검증이고, 색 농도·다크모드 대비는 화면으로 봐야 한다.

## P4 — 쿠폰·회원권 발급/차감

> tas 원본 스펙 확인 결과(2026-07-28 갱신): **회원권·쿠폰 모두 발급/취소 API가 실재**
> (`/api/membership-issue`·`/api/membership-use`·`/api/coupon-issue`, staff, **로그인 전용** — 게스트 local-db 미지원).
> 결제수단 자동 차감(`PaymentMethod.membership/coupon`)은 양쪽 다 Phase 3 미구현.

- 🟡 **회원권 발급/차감(로그인 전용)** — iOS 이식 완료(데이터+서비스+UI), E2E만 로그인 후:
  `CustomerMembership` 모델 + `MembershipsResponse.memberships` + `TASService.issueMembership/cancelMembership/useMembership`(게스트는 "로그인 후 이용" 차단).
  회원권 화면에 **상품/발급 탭** — 발급 탭(로그인 시): 고객+상품 선택 발급 시트, 발급 내역에 차감/복원/취소. 게스트는 잠금 안내.
- 🟡 **쿠폰 발급(직접, Phase 2)** — iOS 이식 완료 + **백엔드 머지·배포 완료**(로그인 E2E만 남음).
  **tas #156**(`coupon-issue.ts`, 보관·코드형 차단) → 머지 `0862f73`. **tas #159**(상품별 '고객당 1장'
  `oncePerCustomer` + 미사용 보유 시 재발급 400, 마이그레이션 `0017`) → 머지 `3bd3034`.
  머지본 계약이 iOS 구현과 일치함을 2026-07-28 재대조 확인. 계약 문서: `docs/COUPON_ISSUE_BACKEND.md`.
  ⬜ 코드형 발급·결제 차감(Phase 3)은 후속.
- ✅ **발급 가드 일치** — **tas #157** 머지(`89c87d0`): 회원권 발급도 보관 상품 차단(쿠폰과 동일 규칙).
  iOS는 양쪽 모두 발급 목록에서 보관(쿠폰은 코드형도) 제외로 이미 일치.
- ✅ **게스트에겐 쿠폰·회원권·온라인예약 자체를 노출하지 않는다** — 매장 정보 편집의 기능 토글에서도
  빼고(적립금만 남김), 설정 목록의 진입 항목에서도 뺀다. 켤 수는 있는데 못 쓰는 토글은 두지 않는다는
  규칙. (웹은 토글을 노출하지만, 앱은 이 규칙을 우선한다.)
- ✅ **쿠폰·회원권은 화면 전체가 로그인 전용**(웹 `isLocal` 게이트와 일치). 예전엔 상품 CRUD만 게스트에서
  됐는데, 발급을 못 할 뿐 아니라 **`POST /api/migrate-local`이 받는 건 `services·assignees·customers·
  reservations`뿐**이라 게스트가 만든 쿠폰·회원권 상품은 로그인해도 계정으로 넘어가지 않는 막다른
  데이터였다. 설정 목록의 해당 항목엔 게스트일 때 "로그인 필요" 표기.
  (기존 게스트 스냅샷의 상품 데이터는 지우지 않는다 — 화면에서만 감춘다.)
- ⬜ **이관 대상 확대 검토(백엔드)** — `migrate-local`이 공지·쿠폰 상품·회원권 상품·매장설정
  (영업시간·적립 설정)을 받지 않는다. 게스트가 준비한 설정을 로그인 후 그대로 쓰려면 tas 쪽 확장 필요.
- ⬜ **결제 연동 차감**(예약 결제수단으로 회원권/쿠폰 차감) — 백엔드 Phase 3(`PaymentMethod` enum 확장) 선행 필요.

## P5 — 캘린더·디자인 마감

- 🟡 **하단 탭바에 매출 추가 — 웹과 동일하게 4탭** (#28)
  - **문제:** 앱과 웹을 같은 시드로 나란히 띄워 비교하니, 둘 다 하단 탭바를 쓰는데 항목이 달랐다.
    웹은 캘린더·고객·**매출**·설정 4개(`client/components/layout/MobileTabBar.tsx:20-23`),
    앱은 캘린더·고객·설정 3개. 앱에서 매출은 `설정 > 관리 > 매출`로 두 단계 안쪽이라
    웹에서 한 번에 닿던 사용자가 찾지 못한다. 조작 관용구(하단 탭바) 자체는 양쪽이 이미 같으므로
    네이티브 골격 예외가 아니라 **정보구조 차이**다.
  - **구현:** `MainTabView`에 매출 탭 추가(`wonsign.circle` — 앱이 이미 매출에 쓰던 심볼).
    `RevenueView`는 설정에서 push 되던 화면이라 `.navigationTitle`만 있고 자기 스택이 없었다 →
    `body`를 `NavigationStack { content }`로 감싸고 기존 본문을 `content`로 내린다
    (다른 탭 루트 `CalendarView`·`CustomersView`·`SettingsView`와 같은 형태).
    `SettingsView`의 `관리 > 매출`은 제거 — 웹도 탭바에 올린 항목을 설정 목록에서 뺀다
    (`client/pages/menu.tsx`의 `HIDDEN_IN_MENU`).
  - **범위:** `App/RootView.swift` · `Features/Revenue/RevenueView.swift` ·
    `Features/Settings/SettingsView.swift`. 데이터·API·매출 화면 내부 무변경.
  - **코드리뷰에서 잡은 회귀 — `.refreshable` 부재.** 설정에서 push 되던 시절엔 들어갈 때마다
    뷰가 새로 생성돼 `.task` 가 다시 돌았다(실패해도 나갔다 들어오면 재시도). 탭 루트가 되면서
    `@State` 뷰모델이 앱 수명 내내 살아, 첫 로드가 실패하면 `LoadableView` 의 실패 화면에
    재시도 수단이 없어 **앱을 껐다 켜야** 복구된다. 다른 탭 루트 둘
    (`CustomersView:100`·`CalendarView:532`)은 이미 `.refreshable` 을 갖고 있었다 — 매출만 없었다.
  - **`.task` 위치를 다른 탭 루트와 맞춤.** 스택 안쪽에 붙였다가 바깥으로 옮겼다. 지금은 push
    목적지가 없어(드릴다운이 전부 시트) 차이가 없지만, 나중에 `NavigationLink` 를 더하면
    루트가 사라질 때 task 가 취소되는 함정에 이 화면만 노출된다.
  - **심볼 구분.** 탭 아이콘을 `wonsign.circle` → `wonsign` 으로. 웹은 `revenue`(원 없는 통화 획)와
    `point`(원 안의 ₩)를 구분하는데, 앱이 가져다 쓴 `wonsign.circle` 은 웹에서 **적립금** 쪽 모양이고
    실제로 같은 앱의 "적립금 설정"이 그 심볼을 쓰고 있었다.
  - **검증(시뮬레이터 실구동):** 매출 탭 노출·제목 정상, 기준 세그먼트 전환 시 KPI 가
    0원/0건 → 268,000원/5건 으로 즉시 갱신(= `@Bindable` 을 computed property 로 옮겨도
    뷰 갱신 추적이 유지됨을 확인), 드릴다운 시트 5건 상세·합계 일치, 차트 정상.


- ✅ **주(Week) 뷰 진입 시 현재 요일로 스크롤**
  - **문제:** 주 뷰는 월~일 7개 섹션 리스트인데 진입하면 항상 **맨 위(월요일)** 였다. 주 후반(목~일)엔
    오늘을 보려고 매번 손으로 스크롤해야 했고, 일 뷰에서 주 뷰로 넘어올 때마다 반복됐다.
  - **구현:** `weekList`를 `ScrollViewReader`로 감싸고 각 `Section`에 날짜 키(`YYYY-MM-DD`)를 `.id`로
    준 뒤, 진입(`onAppear`) 시 **선택 날짜(기본값 = 오늘)** 섹션으로 `scrollTo(anchor: .top)`.
    상단 DatePicker로 날짜를 옮기면(`onChange(of: dateKey)`) 그 요일로 따라간다(이때만 애니메이션).
    선택 날짜는 항상 표시 중인 주 안에 있다(`weekDayKeys`가 선택 날짜의 주에서 파생).
  - **주의:** `onAppear` 시점엔 List가 아직 셀을 만들기 전이라 바로 부르면 스크롤이 먹지 않는다
    → `Task { @MainActor in … }`로 다음 런루프에 호출.
  - **범위:** `TAS/Features/Calendar/CalendarView.swift`의 주 뷰 한정. 다른 모드(일/월/년)·데이터 로직 무변경.
    같이 정리: P7에 적어둔 `CalendarView.swift` 빈 줄 잔재 제거.
- ✅ **시술(서비스) 배지 웹 일치** — 이식 누락 복구
  - **문제:** "네이티브 골격" 예외가 아니라 웹 정의 이식이 빠진 것. tas 저장소 대조로 3건 확인.
    1. **색이 서비스별이 아니라 카테고리별.** 웹 `client/features/services/model.ts:126` `buildServiceColorMap`은
       카테고리 기본색에 `SHADE_STEPS = [0,14,-14,26,-26,36,-36,46,-46]`을 `adjustHexColor`로 얹어
       **같은 카테고리 안에서 서비스마다 농도**를 준다(남성/여성/주니어커트가 서로 다른 파랑).
       iOS `CalendarViewModel.swift:148`은 `ServiceColor.categoryColor(item.category)`를 그대로 써서
       **커트 3종이 전부 같은 `#2D7FF9`.** `adjustHexColor`·`SHADE_STEPS`·`LEGACY_NAME_MAP` 미이식.
    2. **배지가 아니라 점+회색 글씨.** 웹 `ServiceChip.tsx`는 알약 칩(`radius 999`, `padding 3/7`,
       배경 `${color}18`≈9% 틴트, **글자색이 서비스색**, 11px/600). iOS는 `ColorDot`+회색 텍스트이거나
       (`CalendarView:588`, `ReservationDetailView:69`) 색이 아예 없다(`CalendarView:368`,
       `DayTimelineView:72`, `CustomerDetailView:135`).
    3. **복수 시술이 안 쪼개짐.** 웹은 `parseServiceString`으로 `+`를 분리(이름에 `+`가 든 서비스는
       greedy 보존)해 칩 하나씩. iOS는 `"커트+펌"`이 통짜 한 줄.
  - **구현:** `Core/UI/ServiceColor.swift`에 `adjustHex`·`shadeDelta`·`legacyNameMap`·
    `buildServiceColorMap`·`serviceHex`·`parseServiceString` 이식. `Core/UI/ServiceChip.swift`
    **신규 공용 컴포넌트**(`ServiceChipList`/`ServiceChip` + 넘칠 때 흐르는 `Layout`) — 표시 지점이
    6곳이라 화면마다 칩 마크업을 복붙하면 CLAUDE.md가 금지한 웹의 하드코딩 반복을 그대로 옮기게 된다.
    `CalendarViewModel`은 `[String: Color]` 대신 웹과 같은 **hex 맵**(`serviceColorMap`)을 들고 있는다.
  - **웹과 의도적으로 다른 점:** 리스트 행은 `wraps: false`(1줄 말줄임) — 웹도 목록에선
    `nowrap`+ellipsis로 행 높이가 터지는 걸 막는다(`AddressCustomerSummary.tsx:197` 주석). 상세는 흐름 배치.
  - **주의:** 웹 `FALLBACK_COLOR`가 3자리 `#999`라 `Color(hex:)`에 3자리 지원을 더해야 한다(기존 6자리 무영향).
    `serviceHex`의 부분 문자열 폴백은 웹이 길이 내림차순·동률은 카탈로그 순서인데 Swift `Dictionary`는
    순서가 없어 **동률은 이름 오름차순**으로 결정론적 고정(카탈로그에 없는 이름에서만 타는 경로).
  - **범위:** `Core/UI/{ServiceColor,ServiceChip,Color+Hex}.swift` · `CalendarViewModel` ·
    `CalendarView`·`DayTimelineView`·`ReservationDetailView`·`CustomerDetailView`·`ReservationCreateView`.
    데이터·API 무변경.
- ✅ **스크린샷 CI가 로그인 화면 대신 캘린더를 찍도록** (시술 배지 확인용)
  - **문제:** `ios-screenshot.yml`은 앱을 띄우고 10초 뒤 캡처만 해서 **로그인 화면**만 올라왔다.
    칩·색이 실제로 어떻게 보이는지 확인할 수단이 없었다.
  - **구현:** 설치 직후 `xcrun simctl get_app_container … data`로 Documents를 찾아
    `TASTests/Fixtures/guest-seed.json`(날짜 토큰 `__TODAY__`를 KST 오늘로 치환)을
    `takeaseat.local-db.v1.json`으로 심는다. `SessionStore.bootstrap`이 `hasOnboardedData`를 보고
    로그인·약관·온보딩을 건너뛰고 캘린더(일 타임라인)로 바로 들어간다.
  - **주의(핵심):** `LocalStore.load`는 디코딩 실패를 **조용히 삼킨다**(nil → 로그인 화면).
    시드가 스키마와 어긋나도 워크플로는 초록으로 끝나고 엉뚱한 화면을 올린다. 그래서
    `GuestSeedTests`가 같은 파일을 `#filePath`로 읽어 디코딩·진입 조건·칩 노출 조건을 검증한다.
    (실제로 이걸 쓰다가 `paymentMethod: "card"`를 잡았다 — raw value는 `"카드"`.)
  - **조용한 실패를 막는 장치 3개** (코드리뷰에서 나머지 2개 추가):
    1. `GuestSeedTests`가 시드를 `GuestSnapshot`으로 디코딩 — 스키마 어긋남을 잡는다.
    2. 같은 테스트가 워크플로 YAML을 읽어 `LocalStore.fileName`과 시드 경로가 들어있는지 대조 —
       파일명이 갈리면(v2 마이그레이션 등) 앱은 로그인 화면인데 CI는 초록으로 끝난다.
    3. 캡처 직전 KST 날짜를 다시 계산해 시드 시점과 다르면 실패 — 실행 중 자정이 넘어가면
       예약 없는 화면이 찍힌다.
  - **시드 설계:** 커트 3종으로 같은 카테고리 안 농도 차이를, `"여성커트+일반펌"`·`"디자인펌+크리닉"`으로
    칩 분리를 드러낸다. 전 예약 60분 이상 — 일 타임라인은 블록이 54pt를 넘어야 칩을 그린다.
- ✅ **고객 화면 정보 노출을 웹과 일치** (`/address` 대조)
  - **문제:** 목록 행이 이름·연락처·적립금(0 초과일 때만)뿐이었다. 웹 `AddressCustomerSummary`는
    접힌 상태에서도 **최근 시술 칩 · 적립금(항상) · 예약/취소/완료/노쇼 건수 배지**를 보여준다.
  - **더 큰 문제 — 집계 기준이 달랐다.** iOS는 방문/취소/노쇼 3버킷에 `requested`를 제외했는데,
    웹은 예약/취소/완료/노쇼 4버킷이고 **상태 없는 지난 예약을 '완료'로 친다**(`getEffectiveStatus`).
    웹은 예약을 끝내도 status를 바꾸지 않는 경우가 많아, 이 규칙이 없으면 지난 예약이 전부
    '예약'으로 남아 숫자가 실제와 어긋난다.
  - **구현:** `Core/CustomerStats.swift`에 `effectiveStatus`·`summarize`·`groups`·`byCustomer` 이식.
    목록 행은 `statsByCustomer`로 한 번에 집계해 행마다 다시 훑지 않는다.
    상세의 '방문 통계'도 같은 4버킷으로, '최근 예약'은 웹처럼 상태 그룹 + 건수로 나눈다.
  - **배지 색 정리(같이 해결):** 웹은 단일 상태 배지와 카운트 배지를 **같은 스타일 맵**으로 그리는데
    iOS는 `StatusBadge` 안에 switch로 박혀 있어 카운트 배지를 그릴 수 없었고 `completed` 톤
    (`#E6F4EA`/`#34A853`)은 이식조차 안 돼 있었다. `BadgeTone`(웹 `RESERVATION_STATUS_BADGE_STYLES`)
    + `ToneBadge`로 내리고 `StatusBadge`·`StatusCountBadge`가 그걸 쓴다 → P7 색상값 중복 부채도 해소.
- ✅ **주(week) 타임라인** (#30) — 세로 리스트를 7칼럼 타임라인으로 교체. 웹 `/week`과 같은 정보구조.
  - **보류를 뒤집은 이유:** 미뤘던 사유는 "모바일에서 7칼럼이 좁다"였는데, 웹이 그 사이에
    칸을 화면에 맞추는 대신 **넓히고 가로로 스크롤**하는 방식으로 풀었다(tas #234). 전제가 바뀌었다.
  - **겹침을 접지 않는다 — 웹과 의도적으로 다르다.** 웹은 칸 폭이 `64px × 7` 고정이라
    `N건예약`으로 접고 누르면 목록 모달이 뜬다. 앱은 가로 스크롤이 폭을 흡수하므로
    **그 날 칼럼만 겹친 수만큼 넓혀** 전부 보여준다(칼럼 폭 = 레인 64pt × 최대 겹침).
    접기·클러스터 블록·목록 시트가 전부 필요 없어졌다.
    대가는 **칼럼 폭이 날마다 다른 것** — 바쁜 날이 넓다.
  - `TimelineLayout`(신규, `TAS/Core/`) — 겹침 클러스터·그리디 레인 배치를 `DayTimelineView`에서
    빼 공용으로. 일/주가 같은 규칙을 쓴다. pt 환산은 각 뷰가 한다(일은 화면 폭을 나누고,
    주는 레인 수만큼 칼럼을 넓히므로 좌표계가 다르다). `TimelineLayoutTests` 7건.
  - 블록은 **고객명만**(웹 모바일 주 뷰와 동일). 시술·담당자는 색이 말한다.
  - 열 때 오늘 칼럼을 가운데로(`ScrollViewReader`). 시간축은 가로 스크롤 밖에 둬 고정된다.
  - **남은 것:** 날짜 헤더가 세로 스크롤과 함께 밀린다. 영업시간 전체가 대체로 한 화면
    (12시간 × 56pt)에 들어와 실제로 밀리는 일이 드물어 고정하지 않았다(`ponytail:` 주석).
    영업시간이 긴 매장에서 문제가 되면 헤더 고정으로 바꾼다.
- ⬜ 일 타임라인 담당자별 칼럼 분리(담당자 수 적을 때 옵션)
- 디자인: 네이티브 골격 + 웹 시각언어 유지 확정. 픽셀 매칭 비권장. 거슬리는 화면만 폴리시.

## P6 — 출시 준비 (App Store / TestFlight)

- ✅ 버전 규약(`MARKETING_VERSION` 0.1.0/`CURRENT_PROJECT_VERSION` CI run_number), 아이콘(보라 의자), `ITSAppUsesNonExemptEncryption=false`
- ✅ **업로드 차단 해소** — Google 로그인 작업(PR #10) 때 들어간 플레이스홀더 URL 스킴
  (`com.googleusercontent.apps.REPLACE_WITH_REVERSED_CLIENT_ID`)이 App Store 업로드를 거부시켰다
  (altool **90158**, 언더스코어 불가). 실제 리버스 클라이언트 ID를 받을 때까지 주석 처리.
  키를 받으면 주석을 풀 것 — `docs/GOOGLE_SIGNIN.md`.
  ⚠️ TestFlight는 **`main` push + 커밋 메시지 `[tf]`** 둘 다 만족해야 돈다. `[tf]` 없이 머지하면
  워크플로가 `skipped`로 넘어가 기기 빌드가 조용히 낡는다(7/24~7/29 실제로 그랬음).
- ✅ **`testflight.yml`이 죽은 브랜치를 올리던 문제 수정**(PR #20 머지 후 발행하려다 발견)
  - **문제:** 트리거(`push.branches`)와 **체크아웃 `ref`** 둘 다 `claude/tas-service-ios-stlzh4`로
    박혀 있었다. 그 브랜치는 PR #15에서 멈춰 `main`보다 **29커밋 뒤**다. 즉
    (1) `main`에 `[tf]`를 달아 머지해도 워크플로가 아예 돌지 않고,
    (2) 수동 실행(`workflow_dispatch`)은 **돌긴 하는데 29커밋 전 코드를 올린다.**
    (2)가 더 나쁘다 — 초록으로 끝나고 무엇이 올라갔는지 화면에 안 나온다.
  - **원인:** PR #15가 워크플로 기준을 `develop` → `main`으로 옮길 때 이 파일의 브랜치만
    당시 작업 브랜치로 남겨뒀다. 이 문서의 "기본 브랜치 push" 설명도 실제와 달랐다.
  - **수정:** `push.branches: [main]`, 체크아웃의 `ref:` 고정 제거(기본값 = 트리거한 커밋 /
    수동 실행 시 고른 브랜치 HEAD). 업로드 로그에 `ref_name`·`sha`를 찍어 무엇이 올라가는지 남긴다.
  - **배포 시점은 계속 수동(`[tf]` 옵트인) — 지시자 결정.** 자동화(경로 필터·`[skip tf]` 반전 등)를
    제안했으나 배포 시점을 손으로 통제하는 쪽을 택했다. 다음 세션은 다시 제안하지 말 것.
    대신 **`main` 머지 때 `[tf]`를 빠뜨리면 기기 빌드가 조용히 낡는다**는 걸 항상 확인할 것 —
    이 방식으로 이미 두 번(7/24~7/29, 7/29~8/22) 낡았다.
- ⬜ App Store Connect 앱 등록(`kr.co.takeaseat.app`)·SKU·카테고리
- ⬜ 스크린샷(iPad 13"·iPhone 6.9" ✅)·앱 설명·키워드
- ⬜ 개인정보 처리방침 URL(웹 `/privacy`·`/terms` 연결) · App Privacy 라벨
- ⬜ 심사 제출(정식 릴리스 전까진 TestFlight 반복)

## P7 — 품질

- ✅ 자동 테스트: 유닛 테스트 타깃(TASTests) + `ios-test.yml` CI. 커버: 겹침(ReservationOverlap)·Store 디코딩·고객/예약 헬퍼·매출 집계/추세·**매출 판정·신규/재방문·방문 간격**(RevenueStats)·**드릴다운 목록 재계산**(RevenueViewModel)·**게스트 CRUD/병합**(GuestStore)·**적립 계산·잔액 원장**(PointMath·PointLedger)·이관 인코딩(MigrateLocalBody). (추가 회귀 케이스는 필요 시 확장.)
- ✅ 접근성/다크모드/다이내믹 타입 재점검 — 2026-10-27 19단계(위) 참고. 아래 세 항목은 그때 처리·확인함.
  - **매출 추세 차트의 드릴다운이 VoiceOver로 도달 불가**(PR #24 리뷰에서 확인). 막대에 label/value는
    붙여 값은 읽히지만, 목록을 여는 것은 `chartOverlay` 탭 제스처뿐이라 활성화할 방법이 없다.
    앱엔 웹의 일자별 목록(`RevenueDailyList`)이 없어 **그 날짜의 예약으로 내려가는 다른 경로도 없다** —
    일자별 목록을 붙이거나 차트에 접근성 액션을 준다.
  - 시술 칩 틴트가 웹 값 그대로 9%(`${color}18`)다. 웹은 라이트 전용이라 다크모드에서 흐릴 수 있다.
  - 일 타임라인의 칩 표시 임계값(`DayTimelineView`의 `p.height > 54`)은 **손으로 잰 픽셀 상수**다.
    다이내믹 타입이 커지면 어긋난다. 더 깊은 수정은 `ViewThatFits(in: .vertical)`로 레이아웃이
    스스로 정하게 하는 것 — 이 타임라인은 원래 전부 고정 수치(`hourHeight`·`minBlockHeight`)라
    다이내믹 타입 대응은 화면 전체를 함께 봐야 해서 여기 묶어둔다.
- ⬜ **스크린샷 시드 계약을 Swift로**(리팩토링 리뷰 지적) — 지금은 `GuestSeedTests`가 워크플로 YAML을
  문자열 매칭해 파일명을 대조한다. 파일명 드리프트만 잡고, 번들 ID·컨테이너 경로·런타임 디코딩 실패는
  여전히 초록으로 지나간다. 더 깊은 수정은 DEBUG 전용 실행 인자(`-seedSnapshotPath`)로 앱이 직접 읽고
  실패 시 크게 죽는 것. **"YAML에 X가 있는가" 단언이 하나 더 늘어나는 순간** 그때 하는 게 신호다.
- ⬜ 푸시 알림(없음) — APNs 키·등록·백엔드 발송(로그인 기반)
- ⬜ 로그인 후 다기기 동기화/충돌 처리(웹 `conflict-resolution` 미반영)
- ✅ **시술 문자열을 쓰는 기존 계산 2곳 정리** (`claude/catalog-legacy-alias`, v0.29.1 — 2026-10-27) — 옛 이름도 현재 서비스로 찾는 `ServiceColor.buildCatalogMap`(웹 이식)을
  예약 폼·서비스 변경 반영·가격 대체·매출 가격 맵에 씀. 두 번째(조합 문자열 원문 조회)는 그 전에 `RevenueStats.price`(parseServiceString 합산)로 이미 고쳐져 있었다. 원래 기록 —
  둘 다 이식 전부터 있던 버그고, 이제 `ServiceColor`에 도구가 생겨 고치기 쉬워졌다.
  - `ReservationCreateView.catalogMap`에 레거시 별칭이 없다(웹 `buildCatalogMap`은 넣는다).
    옛 이름으로 저장된 예약을 편집하면 소요시간·가격이 0으로 잡힌다.
  - `RevenueViewModel.amount(_:)`가 `servicePriceByName[r.service]`로 **조합 문자열 원문**을 찾는다.
    "커트+펌"은 맵에 없어 0원 처리 → 웹은 `sumPrice(parseServiceString(...))`로 합산한다.
    PR #24 에서 KPI·드릴다운이 전부 이 `amount()`를 쓰게 됐으므로 **화면 안에서는 일관되지만
    웹과의 금액 차이는 그대로다.** 고치면 매출 숫자가 바뀌므로 단독 변경으로 다룬다.
- ⬜ **알약 배지 통합**(PR #17 리뷰 지적 + 리팩토링 리뷰, 출시 전까지 보류) —
  색상값 중복의 절반은 해소됐다: `Core/UI/Badges.swift`의 하드코딩은 `BadgeTone`(웹
  `RESERVATION_STATUS_BADGE_STYLES` 이식)으로 모았다. 남은 건
  `Calendar/BookingRequestsView.swift`의 `BookingRequestKindBadge`로, `A88417`·`6526D9`·`EA4335`를
  자체 switch로 갖고 있었다 → #64(v0.28.1, 지금 `NotificationCenterView.swift`)에서 `BadgeTone` 글자색으로 바꿈.
  덧붙여 `BookingRequestKindBadge`는 이제 `Core/UI/ServiceChip.swift`의 `ServiceChip`과 **구조가 같다**
  (Text → caption2 semibold → 캡슐 틴트 배경 → 틴트 글자). 상수만 다르다(8/3·0.12 vs 7/3·0.094).
  같이 묶으면 CLAUDE.md의 "공통 영역 컴포넌트화"를 만족하지만, 지금 묶으면 요청함 화면의 픽셀이
  바뀌므로 색 토큰 정리와 **한 번에** 한다.
  정리안: `Core/UI/Color+Hex.swift`에 토큰 3개(`.tasWarning`/`.tasPurple`/`.tasDanger`)를 두고 양쪽이 참조
  (값 동일 → 화면 변화 0). 배지가 더 늘기 전에 하는 게 싸다.
  (`CalendarView.swift`의 빈 줄 잔재는 P5 주 뷰 스크롤 작업 때 함께 제거 — 색상 토큰만 남았다.)

---

## 작업 규약

- **세션 지정 `claude/*` 브랜치**에 커밋·푸시. 머지된 PR 브랜치엔 이어붙이지 말고 머지된 default에서 새로 딴다.
- **로컬 빌드 불가 → 푸시 후 CI green으로 검증.** 푸시 전 수동 점검:
  - 심볼 참조(다른 타입 static/메서드 오참조 주의 — 예: `ShopIndustry.defaultSchedule`(실제 `ShopCatalog`))
  - 괄호/중괄호/대괄호 균형, 색 삼항은 `Color.x : Color.y`(ShapeStyle 혼용 금지)
  - **탭 아닌 push 화면은 자체 `NavigationStack` 금지**(중첩). 탭 루트만 자체 NavigationStack.
- 테스트용 빌드는 커밋 메시지에 `[tf]` → TestFlight.
- 색·라벨·판정 로직은 하드코딩 말고 웹(`/workspace/tas`)에서 이식.
- 버전 범프는 `CLAUDE.md` 규약(`TAS.xcodeproj` + `project.yml` 양쪽).

## 핵심 파일

- 라우팅/탭 `TAS/App/RootView.swift` · 세션/로그인 `TAS/Core/Session/SessionStore.swift`·`TAS/Features/Login/*`·`TAS/Core/Config/AppConfig.swift`
- 데이터 분기/저장 `TAS/Core/Networking/TASService.swift`·`TAS/Core/Storage/{GuestStore,GuestSnapshot}.swift`
- 캘린더 `TAS/Features/Calendar/*`(CalendarView, DayTimelineView, ReservationDetail/Create/Payment/HistoryView)
- 설정/관리 `TAS/Features/{Settings,Services,Assignees,Notices,Coupons,Memberships,Revenue}/*` · 모델 `TAS/Models/*`

## 다음 세션 첫 스텝
1. (사용자) TestFlight 앱에서 실계정 로그인 확인 — 웹 키는 이미 켜짐(2026-10-27 확인).
   로그인이 켜져야 P0 E2E·P1 이관·P4 쿠폰/회원권 발급(백엔드는 이미 배포됨)이 한꺼번에 검증된다.
2. (Claude) 로그인 후 E2E 3종 한 번에: 구글 로그인 → 게스트 데이터 이관 → 쿠폰·회원권 발급/차감.
3. (Claude) 로그인 후 온라인 예약 설정 E2E — 슬러그 중복 확인·저장, 연락처 400 가드, 공개 페이지 반영.
4. (사용자/Claude) P6 App Store Connect 등록·스크린샷·개인정보 처리방침 URL.
5. (Claude) P7 접근성/다크모드/다이내믹 타입 점검 — 로그인 없이 진행 가능한 잔여 작업.

## tas 저장소 동기화 방법

`plan.md`가 참조하는 백엔드는 [`mjkang0987/tas`](https://github.com/mjkang0987/tas)다. 세션에서
`add_repo` 후 `/workspace/tas`로 클론해 `git log`로 마지막 동기화 이후 변경을 훑는다. 판단 기준:

- **모델·엔드포인트·정책 변경** → 반드시 이식(예: 고객 메모 제거, 업종 목록 축소, 발급 가드).
- **판단 근거·라벨·산식** → 이식(예: 병합 미리보기 예약 건수·적립금).
- **웹 전용 레이아웃/스타일**(styled-components, 미디어쿼리, 하단 탭바 등) → 이식 대상 아님.
