import XCTest
@testable import TAS

/// SNS 연동·멤버 관리 — 웹 `MemberSection`(formatExpiry·activeInvites·buildInviteLink)·`ROLE_LABELS` 와 같아야 한다.
final class AccountModelsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testExpiryLabelMatchesWeb() {
        XCTAssertEqual(StoreInvite.expiryLabel(now.addingTimeInterval(3 * 3600 + 12 * 60 + 30), now: now), "3시간 12분 남음")
        XCTAssertEqual(StoreInvite.expiryLabel(now.addingTimeInterval(45 * 60 + 59), now: now), "45분 남음")
        XCTAssertEqual(StoreInvite.expiryLabel(now.addingTimeInterval(59), now: now), "0분 남음")
        XCTAssertEqual(StoreInvite.expiryLabel(now, now: now), "만료됨")
        XCTAssertEqual(StoreInvite.expiryLabel(now.addingTimeInterval(-1), now: now), "만료됨")
        XCTAssertEqual(StoreInvite.expiryLabel(nil, now: now), "만료됨")
    }

    func testDecodeInvitesAndSplitActive() throws {
        let json = #"""
        [{"id":"a","code":"ABC123","role":"staff","expiresAt":"2027-01-15T08:00:00.000Z","usedAt":null,"createdAt":"2027-01-14T08:00:00.000Z","usedByUser":null},
         {"id":"b","code":"USED01","role":"manager","expiresAt":"2027-01-15T08:00:00Z","usedAt":"2027-01-14T09:00:00.000Z","createdAt":"2027-01-14T08:00:00.000Z","usedByUser":{"nickname":"산뜻한별"}},
         {"id":"c","code":"OLD999","role":"owner","expiresAt":"2027-01-14T07:00:00.000Z","usedAt":null,"createdAt":"2027-01-13T08:00:00.000Z","usedByUser":null}]
        """#
        let invites = try JSONDecoder().decode([StoreInvite].self, from: Data(json.utf8))
        let at = ISO8601DateFormatter().date(from: "2027-01-14T10:00:00Z")!
        XCTAssertEqual(invites.filter { $0.isActive(now: at) }.map(\.id), ["a"])
        XCTAssertEqual(invites[1].usedByUser?.nickname, "산뜻한별")
        XCTAssertEqual(invites[2].role, .owner)
        XCTAssertNotNil(invites[1].expiresDate) // 소수점 없는 시각도 읽는다
    }

    func testInviteLinkIsLoginWithCode() {
        let link = StoreInvite.inviteLink(code: "ABC123")
        XCTAssertEqual(link, AppConfig.loginURL.absoluteString + "?invite=ABC123")
    }

    func testDecodeMembers() throws {
        let json = #"[{"id":"m1","role":"owner","user":{"id":"u1","nickname":"반짝이는고래","email":"a@b.test"}},{"id":"m2","role":"staff","user":{"id":"u2","nickname":"별","email":null}}]"#
        let members = try JSONDecoder().decode([StoreMember].self, from: Data(json.utf8))
        XCTAssertEqual(members.map(\.role), [.owner, .staff])
        XCTAssertNil(members[1].user.email)
    }

    func testRoleLabelsMatchWeb() {
        XCTAssertEqual(AppRole.allCases.map(\.label), ["오너", "매니저", "멤버"])
    }

    func testLinkCallbackParses() {
        XCTAssertEqual(AuthDeepLink.parse(URL(string: "tasios://auth/callback?link_result=abc.def")!), .linkResult("abc.def"))
        XCTAssertNil(AuthDeepLink.parse(URL(string: "tasios://auth/callback?link_result=")!))
        XCTAssertEqual(AuthDeepLink.parse(URL(string: "tasios://auth/callback?error=already_linked")!), .error("already_linked"))
        XCTAssertEqual(AuthDeepLink.parse(URL(string: "tasios://auth/callback?code=x")!), .code("x"))
    }

    /// 서버(node createHash sha256 base64url)와 같은 challenge — 다르면 연결 확인이 늘 400.
    func testLinkChallengeMatchesServer() {
        XCTAssertEqual(AccountLinkSecret(verifier: String(repeating: "v", count: 43)).challenge,
                       "7w_YNF9DSfIdPf_pRjSq646_kPr-2-o9NAl16JGghdM")
        let a = AccountLinkSecret.make(), b = AccountLinkSecret.make()
        XCTAssertEqual(a.verifier.count, 43) // 서버는 32~128자, challenge 는 43자만 받는다
        XCTAssertEqual(a.challenge.count, 43)
        XCTAssertNotEqual(a.verifier, b.verifier)
        XCTAssertNil(a.verifier.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=")))
    }

    func testProvidersInWebOrder() {
        XCTAssertEqual(SNSProvider.allCases.map(\.label), ["Google", "Kakao", "Naver"])
    }
}
