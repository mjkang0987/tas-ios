import Foundation
import CryptoKit
import AuthenticationServices

/// Sign in with Apple 의 순수 로직 — nonce 해시와 `POST /api/mobile-auth/apple` 본문.
/// 원래 nonce 는 서버로, 그 SHA256(소문자 hex)은 `request.nonce` 로 보낸다. 서버는 id_token 의 nonce 가 해시와 같은지 본다.
enum AppleSignIn {
    struct FullName: Encodable, Equatable {
        let givenName: String?
        let familyName: String?
    }

    struct Body: Encodable, Equatable {
        let identityToken: String
        let authorizationCode: String
        let nonce: String
        /// 이름은 처음 로그인할 때만 온다. 둘 다 없으면 키를 빼고 보낸다.
        let fullName: FullName?
    }

    enum Failure: LocalizedError {
        case missingToken

        var errorDescription: String? { "Apple 인증 정보를 받지 못했습니다." }
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func body(identityToken: Data?, authorizationCode: Data?, nonce: String,
                     fullName: PersonNameComponents?) throws -> Body {
        guard let token = identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
              let code = authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
            throw Failure.missingToken
        }
        let given = fullName?.givenName.flatMap { $0.isEmpty ? nil : $0 }
        let family = fullName?.familyName.flatMap { $0.isEmpty ? nil : $0 }
        let name = (given == nil && family == nil) ? nil : FullName(givenName: given, familyName: family)
        return Body(identityToken: token, authorizationCode: code, nonce: nonce, fullName: name)
    }

    /// '로그인 오류' 창 문구. 시스템 오류(기기에 Apple 계정이 없을 때 창을 닫으면 1000 등)는 영어 코드 대신 한 줄로.
    /// 서버 403 은 no_store, 401 은 토큰 검증 실패·no_account(웹 #376) — 웹 위임 로그인과 같은 문구로.
    @MainActor
    static func message(for error: Error) -> String {
        switch error {
        case is ASAuthorizationError: return "Apple 로그인에 실패했습니다. 다시 시도해 주세요."
        case APIError.forbidden: return SessionStore.message(for: "no_store")
        case APIError.unauthorized: return SessionStore.message(for: "no_session")
        default: return error.localizedDescription
        }
    }

    /// 사용자가 Apple 창을 닫았는지(오류로 보이지 않는다).
    static func isUserCancellation(_ error: Error) -> Bool {
        (error as? ASAuthorizationError)?.code == .canceled
    }
}
