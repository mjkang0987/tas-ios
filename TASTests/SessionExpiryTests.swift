import XCTest
@testable import TAS

/// 쓰는 중 401 이면 로그아웃 — 판정(APIClient)과 한 번만 로그아웃(SessionStore).
@MainActor
final class SessionExpiryTests: XCTestCase {
    /// 메모리 토큰 보관소 — 실제 키체인을 건드리지 않고, 서명 없는 CI 에서도 돈다.
    private final class MemoryTokenStore: TokenStore {
        var token: String?
        func save(_ token: String) { self.token = token }
        func clear() { token = nil }
    }
    private let keychain = MemoryTokenStore()

    private func signedInSession(token: String) -> SessionStore {
        keychain.save(token)
        let session = SessionStore(keychain: keychain)
        session.state = .signedIn(SessionUser(id: "u1", storeId: "s1", role: .staff))
        return session
    }

    func testReportsOnlyBearerRequestUnauthorized() {
        XCTAssertTrue(APIClient.reportsUnauthorized(status: 401, path: "api/store", sentToken: "t"))
        // 토큰 없이 보낸 요청(게스트·로그아웃 뒤)과 401 아닌 응답은 아니다
        XCTAssertFalse(APIClient.reportsUnauthorized(status: 401, path: "api/store", sentToken: nil))
        XCTAssertFalse(APIClient.reportsUnauthorized(status: 403, path: "api/store", sentToken: "t"))
    }

    func testLoginRequestUnauthorizedIsExcluded() {
        XCTAssertFalse(APIClient.reportsUnauthorized(status: 401, path: "api/mobile-auth/exchange", sentToken: "t"))
        XCTAssertFalse(APIClient.reportsUnauthorized(status: 401, path: "api/mobile-auth/google", sentToken: "t"))
    }

    func testUnauthorizedSignsOutOnce() {
        let session = signedInSession(token: "old")
        session.pendingMigration = true // 이관 확인 창이 떠 있던 중
        session.expireSession(sentToken: "old")
        XCTAssertEqual(session.state, .signedOut)
        XCTAssertFalse(session.pendingMigration)
        XCTAssertNil(keychain.token)
        XCTAssertEqual(session.lastError, "로그인이 만료됐어요. 다시 로그인해 주세요.")

        // 같이 나갔던 다른 요청들의 401 — 이미 로그아웃했으니 다시 하지 않는다
        session.lastError = nil // 확인을 눌러 닫음
        session.expireSession(sentToken: "old")
        session.expireSession(sentToken: "old")
        XCTAssertNil(session.lastError)
        XCTAssertEqual(session.state, .signedOut)
    }

    func testStaleTokenAfterReloginIsIgnored() {
        let session = signedInSession(token: "new")
        session.expireSession(sentToken: "old") // 다시 로그인하기 전에 보낸 요청이 늦게 401
        XCTAssertTrue(session.isSignedIn)
        XCTAssertEqual(keychain.token, "new")
        XCTAssertNil(session.lastError)
    }

    func testNotSignedInIsIgnored() {
        keychain.save("t")
        let session = SessionStore(keychain: keychain)
        session.state = .loading // 앱 시작 중 매장 조회 401 은 loadSession 이 말없이 처리
        session.expireSession(sentToken: "t")
        XCTAssertEqual(session.state, .loading)
        XCTAssertNil(session.lastError)
    }

    func testNotificationTriggersLogout() {
        let session = signedInSession(token: "t")
        NotificationCenter.default.post(name: .sessionUnauthorized, object: nil, userInfo: ["token": "t"])
        XCTAssertEqual(session.state, .signedOut)
    }
}
