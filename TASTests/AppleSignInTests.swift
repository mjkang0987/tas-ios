import XCTest
import AuthenticationServices
@testable import TAS

@MainActor
final class AppleSignInTests: XCTestCase {
    func testSha256IsLowercaseHex() {
        // 잘 알려진 값: SHA256("abc")
        XCTAssertEqual(AppleSignIn.sha256("abc"),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testBodyEncodesTokensAsUTF8AndKeepsRawNonce() throws {
        var name = PersonNameComponents()
        name.givenName = "지우"
        name.familyName = "김"
        let body = try AppleSignIn.body(identityToken: Data("id.tok.en".utf8), authorizationCode: Data("code1".utf8),
                                        nonce: "raw-nonce", fullName: name)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        XCTAssertEqual(json?["identityToken"] as? String, "id.tok.en")
        XCTAssertEqual(json?["authorizationCode"] as? String, "code1")
        XCTAssertEqual(json?["nonce"] as? String, "raw-nonce")
        XCTAssertEqual(json?["fullName"] as? [String: String], ["givenName": "지우", "familyName": "김"])
    }

    func testBodyOmitsEmptyFullName() throws {
        var empty = PersonNameComponents()
        empty.givenName = ""
        for name in [nil, empty] {
            let body = try AppleSignIn.body(identityToken: Data("t".utf8), authorizationCode: Data("c".utf8),
                                            nonce: "n", fullName: name)
            let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
            XCTAssertNil(json?["fullName"])
        }
    }

    func testBodyThrowsWithoutToken() {
        XCTAssertThrowsError(try AppleSignIn.body(identityToken: nil, authorizationCode: Data("c".utf8),
                                                  nonce: "n", fullName: nil))
        XCTAssertThrowsError(try AppleSignIn.body(identityToken: Data("t".utf8), authorizationCode: nil,
                                                  nonce: "n", fullName: nil))
    }

    func testOnlyCancelIsSilent() {
        XCTAssertTrue(AppleSignIn.isUserCancellation(ASAuthorizationError(.canceled)))
        XCTAssertFalse(AppleSignIn.isUserCancellation(ASAuthorizationError(.failed)))
        XCTAssertEqual(AppleSignIn.message(for: ASAuthorizationError(.unknown)), "Apple 로그인에 실패했습니다. 다시 시도해 주세요.")
        XCTAssertEqual(AppleSignIn.message(for: AppleSignIn.Failure.missingToken), "Apple 인증 정보를 받지 못했습니다.")
        XCTAssertEqual(AppleSignIn.message(for: APIError.forbidden), "매장이 없습니다. 웹에서 온보딩을 먼저 완료해주세요.")
        XCTAssertEqual(AppleSignIn.message(for: APIError.unauthorized), "로그인에 실패했습니다. 다시 시도해주세요.")
    }
}
