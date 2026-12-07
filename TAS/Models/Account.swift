import CryptoKit
import Foundation

// 계정·매장 멤버 — 웹 `SNSLinkingSection`·`MemberSection` 의 타입 이식.

/// GET /api/account/linked 한 줄 — `{ provider, createdAt }`.
struct LinkedAccount: Decodable, Equatable {
    var provider: String
    var createdAt: String
}

/// 웹 `PROVIDERS` — 이름·점 색(채움·테두리). 차례도 웹과 같다.
enum SNSProvider: String, CaseIterable, Identifiable {
    case google, kakao, naver

    var id: String { rawValue }

    var label: String {
        switch self {
        case .google: return "Google"
        case .kakao: return "Kakao"
        case .naver: return "Naver"
        }
    }

    var dotFill: String {
        switch self {
        case .google: return "#FFFFFF"
        case .kakao: return "#FEE500"
        case .naver: return "#03C75A"
        }
    }

    var dotBorder: String {
        switch self {
        case .google: return "#DDDDDD"
        case .kakao: return "#FEE500"
        case .naver: return "#03C75A"
        }
    }
}

/// GET /api/members 한 줄.
struct StoreMember: Decodable, Identifiable, Equatable {
    struct User: Decodable, Equatable {
        var id: String
        var nickname: String
        var email: String?
    }

    var id: String
    var role: AppRole
    var user: User
}

/// GET /api/invites 한 줄.
struct StoreInvite: Decodable, Identifiable, Equatable {
    struct UsedBy: Decodable, Equatable {
        var nickname: String
    }

    var id: String
    var code: String
    var role: AppRole
    var expiresAt: String
    var usedAt: String?
    var createdAt: String
    var usedByUser: UsedBy?

    var expiresDate: Date? { Self.parse(expiresAt) }

    /// 웹 `activeInvites` — 안 쓰였고 아직 안 끝난 코드.
    func isActive(now: Date = Date()) -> Bool {
        guard usedAt == nil, let expires = expiresDate else { return false }
        return expires > now
    }

    /// 웹 `formatExpiry` — "3시간 12분 남음" · "45분 남음" · "만료됨".
    static func expiryLabel(_ expires: Date?, now: Date = Date()) -> String {
        guard let expires else { return "만료됨" }
        let diff = Int(expires.timeIntervalSince(now))
        if diff <= 0 { return "만료됨" }
        let hours = diff / 3600
        let minutes = (diff % 3600) / 60
        return hours > 0 ? "\(hours)시간 \(minutes)분 남음" : "\(minutes)분 남음"
    }

    /// 웹 `buildInviteLink` — 받는 사람이 코드를 입력하지 않아도 매장에 합류하는 로그인 주소.
    static func inviteLink(code: String) -> String {
        var components = URLComponents(url: AppConfig.loginURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "invite", value: code)]
        return components?.url?.absoluteString ?? AppConfig.loginURL.absoluteString
    }

    private static func parse(_ iso: String) -> Date? {
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFrac.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
    }
}

/// PATCH /api/user/nickname 결과 — 웹 mypage `handleSaveNickname` 의 세 갈래.
enum NicknameResult: Equatable {
    case saved(String)
    /// 409 — 이미 쓰는 별명. 서버가 고른 추천 목록.
    case duplicate(suggestions: [String])
    case failed(String?)
}

/// SNS 연결을 이 앱에 묶는 비밀값 — PKCE S256 과 같다. 서버엔 challenge 만 보내고,
/// 웹 로그인 창이 돌려준 결과를 붙일 때 verifier 를 보낸다(`/api/account/link-confirm`).
/// 연결 주소가 남의 브라우저에서 열려도 verifier 가 없으면 붙지 않는다.
struct AccountLinkSecret: Equatable {
    let verifier: String

    /// 32바이트 무작위(SystemRandomNumberGenerator = 암호용 난수) → base64url 43자.
    static func make() -> AccountLinkSecret {
        AccountLinkSecret(verifier: base64url(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) })))
    }

    var challenge: String { Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8)))) }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// POST /api/account/link-confirm 결과.
enum AccountLinkOutcome: Equatable {
    case linked
    /// 409 — 다른 사용자에게 이미 붙은 SNS(웹은 병합 창, 앱은 안내만).
    case alreadyLinked
}
