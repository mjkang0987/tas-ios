import XCTest
@testable import TAS

/// 게스트 이관 전 처리위탁 동의 판정 — 웹 `_app` 의 termsVersion 비교와 같아야 한다.
final class AccountMeConsentTests: XCTestCase {
    private func me(_ json: String) throws -> AccountMe {
        try JSONDecoder().decode(AccountMe.self, from: Data(json.utf8))
    }

    func testSameVersionNeedsNoConsent() throws {
        let m = try me(#"{"id":"u","storeId":"s","role":"owner","agreedTermsVersion":"2026-06-16","currentTermsVersion":"2026-06-16"}"#)
        XCTAssertFalse(m.needsTermsConsent)
    }

    func testOldOrMissingVersionNeedsConsent() throws {
        XCTAssertTrue(try me(#"{"id":"u","storeId":"s","role":"owner","agreedTermsVersion":"2025-01-01","currentTermsVersion":"2026-06-16"}"#).needsTermsConsent)
        XCTAssertTrue(try me(#"{"id":"u","storeId":"s","role":"owner","agreedTermsVersion":null,"currentTermsVersion":"2026-06-16"}"#).needsTermsConsent)
        // 옛 서버(버전을 안 줌) — 동의 기록을 확인할 수 없으니 받는다
        XCTAssertTrue(try me(#"{"id":"u","storeId":"s","role":"owner"}"#).needsTermsConsent)
    }
}
