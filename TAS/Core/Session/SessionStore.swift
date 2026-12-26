import Foundation
import Observation
import AuthenticationServices
import SwiftUI // ASAuthorizationResult

/// 인증 + 현재 매장 컨텍스트.
///
/// clipnote-ios(Supabase Bearer + ASWebAuthenticationSession)와 동일한 앱 구조를
/// tas의 NextAuth 백엔드에 맞춘 모바일 브리지로 구현한다:
/// 웹 `/login`을 ASWebAuth로 열어 로그인 → `tasios://auth/callback?code=` 수신 →
/// `/api/mobile-auth/exchange`로 Bearer 토큰 교환 → Keychain 보관.
@MainActor
@Observable
final class SessionStore {
    enum State: Equatable {
        case loading
        case signedOut
        case guest
        case signedIn(SessionUser)
    }

    var state: State = .loading
    var currentStore: Store?
    /// 마지막 로그인 실패 메시지(유저 취소는 제외). LoginView가 표시.
    var lastError: String?
    /// 게스트 데이터 이관 확인 대기(이미 매장이 있어 사용자 확인 필요). RootView가 알럿 표시.
    var pendingMigration = false
    /// 계정에 처리위탁 동의가 없어 이관 전에 받는 중(웹 `ConsentDpaLayer`). RootView가 시트 표시.
    var pendingConsent = false
    /// 동의 기록 요청 중 — 버튼을 막는다.
    private(set) var isSubmittingConsent = false
    /// 동의 기록 실패 문구 — 시트 안 빨간 상자.
    var consentError: String?
    /// 결과 한 줄(토스트). RootView가 표시.
    var toast: Toast?
    /// 매장 Gmail(네이버 예약 메일) 연결 여부 — 캘린더 동기화 버튼 노출용. nil = 아직 모름. 로그인마다 한 번 받는다.
    var gmailConnected: Bool?
    /// 이관 관련 안내/오류 메시지(비차단). RootView가 알럿 표시.
    var migrationMessage: String?
    /// 이관 뒤 기존 담당자와 이름이 같은 새 담당자 쌍 — 맨 앞 쌍부터 RootView 알럿으로 병합/따로 유지를 묻는다.
    var assigneeMergePairs: [AssigneeMergePair] = []
    /// 병합 요청 중 — 끝날 때까지 다음 쌍 알럿을 띄우지 않는다.
    private(set) var isMergingAssignee = false
    /// 쌍을 다 물은 뒤 '이관했습니다' 안내를 띄울지(알럿이 겹치지 않게 미룬다).
    private var announceAfterAssigneeMerge = false
    /// 이관·병합이 끝날 때마다 올린다 — RootView 가 메인 화면을 새로 만들어 서버 데이터를 다시 받게(웹은 페이지 새로고침).
    private(set) var dataEpoch = 0

    private let service: TASService
    private let keychain: any TokenStore
    private let webAuth = WebAuthSession()
    private let googleSignIn = GoogleSignInManager()

    /// 쓰는 중 401 로 로그아웃할 때 로그인 화면 오류(`lastError`) — 안드로이드와 같은 문구·자리.
    static let sessionExpiredMessage = "로그인이 만료됐어요. 다시 로그인해 주세요."

    init(service: TASService = TASService(), keychain: any TokenStore = KeychainTokenStore.shared) {
        self.service = service
        self.keychain = keychain
        NotificationCenter.default.addObserver(forName: .sessionUnauthorized, object: nil, queue: .main) { [weak self] note in
            guard let token = note.userInfo?["token"] as? String else { return }
            MainActor.assumeIsolated { self?.expireSession(sentToken: token) }
        }
    }

    /// 로그인된 요청이 401(내보낸 직원·탈퇴한 사용자) — 토큰을 지우고 로그인 화면으로, 이유를 로그인 화면 오류로.
    /// 로그아웃이 토큰을 지우니 한꺼번에 온 401 도 한 번만, 다시 로그인한 뒤 늦게 온 옛 토큰의 401 은 무시한다.
    /// 앱 시작·로그인 중(`loadSession`)의 401 은 아직 로그인 전이라 여기서 하지 않는다. 게스트 데이터는 `signOut` 이 건드리지 않는다.
    func expireSession(sentToken: String) {
        guard isSignedIn, keychain.token == sentToken else { return }
        signOut()
        lastError = Self.sessionExpiredMessage
    }

    var user: SessionUser? {
        if case let .signedIn(user) = state { return user }
        return nil
    }

    var isSignedIn: Bool { user != nil }

    /// 앱 시작 시: 저장된 토큰이 있으면 검증(매장 조회)해 세션 복원.
    /// 토큰이 없어도 게스트 데이터(온보딩 완료)가 있으면 게스트 모드로 복귀.
    func bootstrap() async {
        state = .loading
        if keychain.token != nil {
            await loadSession()
            // 동의 시트를 띄운 채 앱이 꺼졌으면 다시 묻는다 — 동의 없이 로그인으로 남지 않게(웹은 매번 확인)
            await migrateGuestDataIfNeeded(onlyIfConsentNeeded: true)
            return
        }
        if GuestStore.shared.hasOnboardedData {
            enterGuest()
            return
        }
        state = .signedOut
    }

    // MARK: - Guest (게스트 · 오프라인 로컬)

    /// 게스트 모드 진입: 로컬 스냅샷 활성화. 온보딩 여부는 RootView가 분기.
    func enterGuest() {
        GuestStore.shared.activate()
        currentStore = GuestStore.shared.syntheticStore
        state = .guest
    }

    /// 게스트 모드 종료(로컬 데이터는 유지) → 로그인 화면으로.
    /// (온보딩의 "로그인으로 돌아가기"용 — 데이터 보존)
    func exitGuest() {
        GuestStore.shared.deactivate()
        currentStore = nil
        state = .signedOut
    }

    /// 현재 게스트 모드인지.
    var isGuest: Bool { state == .guest }

    /// 게스트 로그아웃 — 로컬 데이터를 전부 삭제하고 로그인 화면으로.
    /// (게스트는 계정이 없어 데이터가 기기에만 있으므로 로그아웃 = 삭제)
    func logoutGuest() {
        ReminderScheduler.shared.clearAll() // 지운 데이터의 예약 알림이 울리지 않게
        GuestStore.shared.reset()
        GuestStore.shared.deactivate()
        currentStore = nil
        state = .signedOut
    }

    /// 소셜 로그인: 웹 `/login`을 ASWebAuth로 열고 code 교환 → 토큰 저장 → 세션 로드.
    ///
    /// - Parameters:
    ///   - provider: 탭한 소셜 provider(`google`/`kakao`/`naver`). nil이면 웹에서 직접 선택.
    ///   - invite: 신규 등록용 초대코드(선택).
    func signIn(provider: String? = nil, invite: String? = nil) async {
        lastError = nil
        let nonce = Self.makeNonce()
        guard let startURL = AppConfig.mobileLoginURL(nonce: nonce, provider: provider, invite: invite) else {
            lastError = "로그인 주소 구성에 실패했습니다."
            return
        }

        do {
            let callback = try await webAuth.start(url: startURL, callbackScheme: AuthDeepLink.scheme)
            switch AuthDeepLink.parse(callback) {
            case let .code(code):
                let token = try await service.exchangeMobileCode(code: code, nonce: nonce)
                keychain.save(token)
                await loadSession()
                await migrateGuestDataIfNeeded()
            case let .error(reason):
                lastError = Self.message(for: reason)
            case .linkResult, nil:
                lastError = "로그인 응답을 해석하지 못했습니다."
            }
        } catch {
            if !Self.isUserCancellation(error) {
                lastError = error.localizedDescription
            }
        }
    }

    /// Google 로그인. 네이티브 SDK가 설정돼 있으면(Info.plist `GIDClientID`) 네이티브 로그인으로
    /// id_token을 받아 Bearer로 교환하고, 미설정이면 기존 웹 위임(`signIn`)으로 폴백한다.
    ///
    /// - Parameter invite: 신규 등록용 초대코드(선택). 네이티브 경로에선 교환 요청 body로 전달된다.
    func signInGoogle(invite: String? = nil) async {
        guard AppConfig.googleClientID != nil else {
            await signIn(provider: "google", invite: invite)
            return
        }
        lastError = nil
        do {
            let cred = try await googleSignIn.signIn()
            let token = try await service.exchangeGoogleIDToken(
                idToken: cred.idToken, serverAuthCode: cred.serverAuthCode, invite: invite)
            keychain.save(token)
            await loadSession()
            await migrateGuestDataIfNeeded()
        } catch {
            if !GoogleSignInManager.isUserCancellation(error) {
                lastError = error.localizedDescription
            }
        }
    }

    /// Apple 로그인(시스템 창) → `/api/mobile-auth/apple` 교환 → 다른 로그인과 같은 뒤처리.
    /// 요청엔 nonce 의 해시를, 서버엔 원래 nonce 를 보낸다.
    /// - Parameter perform: 시스템 창을 띄우고 결과를 돌려준다(뷰의 `authorizationController`).
    func signInApple(_ perform: (ASAuthorizationRequest) async throws -> ASAuthorizationResult) async {
        lastError = nil
        let nonce = Self.makeNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = AppleSignIn.sha256(nonce)
        do {
            guard case .appleID(let cred) = try await perform(request) else { throw AppleSignIn.Failure.missingToken }
            let body = try AppleSignIn.body(identityToken: cred.identityToken, authorizationCode: cred.authorizationCode,
                                            nonce: nonce, fullName: cred.fullName)
            let token = try await service.exchangeAppleIdentity(body)
            keychain.save(token)
            await loadSession()
            await migrateGuestDataIfNeeded()
        } catch {
            if !AppleSignIn.isUserCancellation(error) {
                lastError = AppleSignIn.message(for: error)
            }
        }
    }

    // MARK: - 게스트→로그인 데이터 이관 (P1)

    /// 로그인 직후: 게스트 로컬 데이터가 있으면 계정으로 이관 시도(웹 migrate-local).
    /// - 계정에 처리위탁 동의(최신 약관 버전)가 없으면 손님 데이터를 올리기 전에 동의부터 받는다(웹 `_app` ConsentDpaLayer).
    /// - 사장님(owner) 계정만 이관한다(웹 `_app`·안드로이드). 아니면 동의도 묻지 않고 조용히 스킵(로컬 데이터 보존).
    /// - 이미 매장이 있으면(409) `pendingMigration`을 세워 사용자 확인을 받는다.
    /// - 이관 실패는 로그인 자체를 막지 않는다(로컬 데이터 보존, 재시도 가능).
    /// - Parameter onlyIfConsentNeeded: 앱 시작 때 — 동의가 필요할 때만 시트를 띄우고, 이미 동의했으면 이관하지 않는다
    ///   (이관을 취소해 둔 게스트 데이터를 켤 때마다 다시 묻지 않게). 내 정보를 못 받아도 조용히 넘어간다.
    private func migrateGuestDataIfNeeded(onlyIfConsentNeeded: Bool = false) async {
        guard isSignedIn, GuestStore.shared.snapshot.hasData else { return }
        // 직원에게 올라가지도 않을 데이터로 동의를 묻지 않는다 — 역할은 토큰에 있어 내 정보를 받기 전에 거른다
        guard let account = user?.id, user?.role == .owner else { return }
        let me: AccountMe
        do {
            me = try await service.fetchMe()
        } catch {
            if !onlyIfConsentNeeded { migrationMessage = "게스트 데이터 이관에 실패했습니다. 로컬 데이터는 보존됩니다." }
            return
        }
        guard user?.id == account else { return } // 받는 사이 로그아웃·다른 계정
        if me.needsTermsConsent {
            consentError = nil
            pendingConsent = true
            return
        }
        if onlyIfConsentNeeded { return }
        await migrateGuestData()
    }

    /// '동의하고 계속' — 동의를 서버에 적은 뒤에야 이관한다. 기록에 실패하면 이관하지 않고 시트에 오류를 띄운다.
    func agreeConsent() async {
        guard pendingConsent, !isSubmittingConsent, let account = user?.id else { return }
        isSubmittingConsent = true
        consentError = nil
        defer { isSubmittingConsent = false }
        do {
            try await service.agreeToTerms()
        } catch {
            guard user?.id == account else { return }
            consentError = "동의 처리 중 오류가 발생했습니다. 다시 시도해 주세요."
            return
        }
        guard user?.id == account else { return }
        pendingConsent = false
        await migrateGuestData(announce: true) // 버튼을 눌렀으니 결과를 알린다
    }

    /// '동의 안 함' — 이관하지 않고 로그아웃한다(웹·안드로이드). 게스트 데이터는 기기에 그대로 둔다.
    func declineConsent() {
        guard pendingConsent, !isSubmittingConsent else { return }
        signOut()
        toast = Toast(text: "처리위탁에 동의하지 않아 로그아웃했습니다. 게스트 데이터는 이 기기에 그대로 있습니다.", kind: .info)
    }

    /// confirm:false 로 이관 — 빈 매장이면 끝, 이미 매장이 있으면(409) 확인을 받는다.
    private func migrateGuestData(announce: Bool = false) async {
        do {
            switch try await service.migrateLocal(GuestStore.shared.snapshot, confirm: false) {
            case let .migrated(newIds): await finishMigration(announce: announce, newAssigneeIds: newIds)
            case .alreadySetup: pendingMigration = true
            }
        } catch APIError.forbidden {
            // owner 아님(위에서 거르지만 서버가 막은 경우) → 이관 스킵.
        } catch {
            migrationMessage = "게스트 데이터 이관에 실패했습니다. 로컬 데이터는 보존됩니다."
        }
    }

    /// 이미 매장이 있을 때 사용자가 이관을 확정 → `confirm: true`로 재전송.
    func confirmMigration() async {
        pendingMigration = false
        guard GuestStore.shared.snapshot.hasData else { return }
        do {
            switch try await service.migrateLocal(GuestStore.shared.snapshot, confirm: true) {
            case let .migrated(newIds):
                await finishMigration(announce: true, newAssigneeIds: newIds)
            case .alreadySetup:
                // confirm:true인데도 서버가 진행하지 않음 → 로컬 데이터는 절대 삭제하지 않는다.
                migrationMessage = "게스트 데이터를 이관하지 못했습니다. 로컬 데이터는 보존됩니다."
            }
        } catch {
            migrationMessage = "게스트 데이터 이관에 실패했습니다. 로컬 데이터는 보존됩니다."
        }
    }

    /// 이관 취소 — 로컬 게스트 데이터는 그대로 두고 계정은 기존 상태 유지.
    func cancelMigration() {
        pendingMigration = false
    }

    /// 이관 성공 후: 로컬 게스트 데이터 제거 + 매장 재로드로 이관 결과 반영.
    /// 게스트 데이터는 병합 확인 전에 지운다 — 확인 도중 앱이 꺼져도 다시 이관되어 겹치지 않게(데이터는 이미 서버에 있다).
    private func finishMigration(announce: Bool, newAssigneeIds: [Int]) async {
        GuestStore.shared.reset()
        GuestStore.shared.deactivate()
        await loadSession()
        guard isSignedIn else { return } // 다시 받기가 401 로 로그아웃 — 만료 안내 뒤에 '이관했습니다'를 띄우지 않는다
        let pairs = await findAssigneeMergePairs(newIds: newAssigneeIds)
        if pairs.isEmpty {
            endMigration(announce: announce)
        } else {
            announceAfterAssigneeMerge = announce
            assigneeMergePairs = pairs
        }
    }

    /// 웹 `GuestMigrationLayer` — 담당자 목록을 다시 받아 새 담당자 중 기존과 이름이 같은 쌍을 찾는다.
    /// 목록을 못 받으면 묻지 않는다(이관 자체는 끝났다).
    private func findAssigneeMergePairs(newIds: [Int]) async -> [AssigneeMergePair] {
        guard let account = user, !newIds.isEmpty,
              let assignees = try? await service.fetchAssignees().assignees,
              user == account else { return [] } // 받는 사이 로그아웃·다른 계정이면 묻지 않는다
        return AssigneeMergePair.pairs(in: assignees, newIds: Set(newIds))
    }

    /// 맨 앞 쌍 답 — 병합이면 새 담당자 예약을 기존 담당자로 옮기고 새 담당자를 지운다(`/api/assignees/merge`).
    /// 실패하면 남은 쌍은 묻지 않고 안내한다.
    func resolveAssigneeMerge(merge: Bool) async {
        guard !isMergingAssignee, !assigneeMergePairs.isEmpty, let account = user else { return }
        let pair = assigneeMergePairs.removeFirst()
        if merge {
            isMergingAssignee = true
            defer { isMergingAssignee = false }
            do {
                try await service.mergeAssignees(sourceId: pair.newAssignee.id, targetId: pair.existingAssignee.id)
            } catch {
                guard user == account else { return } // 요청 중 로그아웃·계정 바뀜 — 다른 화면에 안내를 띄우지 않는다
                assigneeMergePairs = []
                announceAfterAssigneeMerge = false
                dataEpoch += 1 // 앞서 성공한 병합은 반영
                migrationMessage = "\(labels.assignee) 병합에 실패했습니다. 같은 이름 \(labels.assignee.josa(.iGa)) 따로 남아 있어요."
                return
            }
            guard user == account else { return }
        }
        if assigneeMergePairs.isEmpty {
            endMigration(announce: announceAfterAssigneeMerge)
            announceAfterAssigneeMerge = false
        }
    }


    /// 이관(과 병합 확인)이 다 끝났을 때 — 화면을 다시 받게 하고, 확인을 거친 이관이면 안내.
    private func endMigration(announce: Bool) {
        dataEpoch += 1
        if announce { toast = Toast(text: "게스트 데이터를 계정으로 이관했습니다.") }
    }

    func signOut() {
        ReminderScheduler.shared.clearAll() // 이 기기에서 나간 계정의 예약 알림이 울리지 않게
        keychain.clear()
        currentStore = nil
        gmailConnected = nil
        assigneeMergePairs = [] // 묻던 병합 쌍은 그 계정 것 — 로그인 화면에 남기지 않는다
        pendingMigration = false // 이관 확인 중 401 로 나가도 로그인 화면에 확인 창이 남지 않게
        pendingConsent = false
        consentError = nil
        announceAfterAssigneeMerge = false
        state = .signedOut
    }

    /// 토큰으로 매장을 조회해 세션 확정. 401이면 토큰 폐기·로그아웃.
    /// 별명·이메일 채우기 — 웹 세션의 `user.name`(=별명)·`email` 과 같은 값. 실패하면 그대로 둔다(화면은 '-').
    func refreshProfile() async {
        guard let current = user, let me = try? await service.fetchMe() else { return }
        // 기다리는 사이 로그아웃·다른 계정 로그인이 끼면 덮지 않는다
        guard user?.id == current.id else { return }
        var updated = current
        updated.name = me.nickname
        updated.nickname = me.nickname
        updated.email = me.email
        state = .signedIn(updated)
    }

    private func loadSession() async {
        do {
            let store = try await service.fetchStore()
            currentStore = store
            gmailConnected = nil // 다른 계정·매장일 수 있다 — 캘린더가 다시 묻는다
            let claims = keychain.token.flatMap(MobileToken.decode)
            state = .signedIn(SessionUser(
                id: claims?.userId ?? "me",
                storeId: claims?.storeId ?? store.id,
                role: claims?.role ?? .staff
            ))
            // 로그인·이관 흐름이 내 정보 응답을 기다리지 않게 따로 채운다
            Task { await refreshProfile() }
        } catch APIError.unauthorized {
            // 쓰는 중(이관 뒤 다시 받기)이면 알림을 기다리지 않고 바로 안내까지 — 시작·로그인 중이면 expireSession 이 거른다
            if let token = keychain.token { expireSession(sentToken: token) }
            keychain.clear()
            currentStore = nil
            state = .signedOut
        } catch {
            // 네트워크 오류 등은 로그아웃까지 가지 않고 signedOut로만 처리.
            state = .signedOut
        }
    }

    // MARK: - Helpers

    static func isUserCancellation(_ error: Error) -> Bool {
        (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
    }

    static func makeNonce() -> String {
        let bytes = (0..<16).map { _ in UInt8.random(in: UInt8.min...UInt8.max) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func message(for reason: String) -> String {
        switch reason {
        case "no_store": return "매장이 없습니다. 웹에서 온보딩을 먼저 완료해주세요."
        case "no_session": return "로그인에 실패했습니다. 다시 시도해주세요."
        default: return "로그인 오류: \(reason)"
        }
    }
}

extension SessionStore {
    /// 지금 매장 업종의 화면 용어(담당자·서비스 자리).
    var labels: StoreLabels { StoreLabels.of(shopType: currentStore?.shopType) }
}
