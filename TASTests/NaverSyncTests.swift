import XCTest
@testable import TAS

/// 캘린더 네이버 예약 '지금 동기화' — 노출 조건(웹 `isActive`)과 결과 → 토스트 문구.
final class NaverSyncTests: XCTestCase {
    private func store(naver: Bool?) -> Store {
        var store = Store(id: "s", name: "매장")
        store.naverBookingEnabled = naver
        return store
    }

    func testShowsButtonOnlyForConnectedOwnerOfEnabledStore() {
        XCTAssertTrue(NaverSync.showsButton(role: .owner, store: store(naver: true), gmailConnected: true))
        XCTAssertFalse(NaverSync.showsButton(role: .owner, store: store(naver: true), gmailConnected: false))
        XCTAssertFalse(NaverSync.showsButton(role: .owner, store: store(naver: true), gmailConnected: nil))   // 아직 모름
        XCTAssertFalse(NaverSync.showsButton(role: .owner, store: store(naver: false), gmailConnected: true))
        XCTAssertFalse(NaverSync.showsButton(role: .owner, store: store(naver: nil), gmailConnected: true))   // 옛 서버
        XCTAssertFalse(NaverSync.showsButton(role: .manager, store: store(naver: true), gmailConnected: true))
        XCTAssertFalse(NaverSync.showsButton(role: nil, store: store(naver: true), gmailConnected: true))     // 게스트
    }

    func testStatusIsAskedOnlyByOwnerOfEnabledStore() {
        XCTAssertTrue(NaverSync.canCheckStatus(role: .owner, store: store(naver: true)))
        XCTAssertFalse(NaverSync.canCheckStatus(role: .staff, store: store(naver: true)))   // 서버 403
        XCTAssertFalse(NaverSync.canCheckStatus(role: nil, store: store(naver: true)))
        XCTAssertFalse(NaverSync.canCheckStatus(role: .owner, store: nil))
    }

    func testToastText() {
        typealias R = NaverSync.Result
        XCTAssertEqual(NaverSync.toast(for: R(synced: 2, cancelled: 1)).text, "새 예약 2건·취소 1건 받았어요")
        XCTAssertEqual(NaverSync.toast(for: R(synced: 3)).text, "새 예약 3건 받았어요")
        XCTAssertEqual(NaverSync.toast(for: R(cancelled: 1)).text, "취소 1건 받았어요")
        XCTAssertEqual(NaverSync.toast(for: R()).text, "새 예약이 없어요")
        XCTAssertEqual(NaverSync.toast(for: R()).kind, .info)
        let mixed = NaverSync.toast(for: R(synced: 1, errors: ["x"]))   // 받은 것과 못 읽은 것을 함께
        XCTAssertEqual(mixed.text, "새 예약 1건 받았어요. 네이버 예약 메일 1건을 읽지 못했어요")
        XCTAssertEqual(mixed.kind, .error)
        XCTAssertEqual(NaverSync.toast(for: R(synced: 1)).kind, .success)
        let partial = NaverSync.toast(for: R(errors: ["a", "b"]))
        XCTAssertEqual(partial.text, "네이버 예약 메일 2건을 읽지 못했어요. 잠시 후 다시 시도해 주세요")
        XCTAssertEqual(partial.kind, .error)
        XCTAssertEqual(NaverSync.toast(for: R(error: "gmail_token_expired")).text, "Gmail 연동이 만료됐어요. 웹 설정에서 다시 연결해 주세요")
        XCTAssertEqual(NaverSync.toast(for: R(error: "gmail_not_connected")).kind, .error)
        XCTAssertEqual(NaverSync.toast(for: R(error: "something_new")).text, NaverSync.failureToast.text)
        XCTAssertNotEqual(NaverSync.failureToast, NaverSync.failureToast)   // 같은 실패가 또 나도 새 토스트로 뜬다
    }

    func testDecodesServerResult() throws {
        let json = """
        {"synced":[{"bookingId":"1","customerName":"김*","assigneeName":"A","appointmentDate":"2026-12-15","appointmentTime":"10:00","reservationId":7}],
         "cancelled":[],"skipped":["9"],"errors":[]}
        """
        let result = try JSONDecoder().decode(NaverSync.Result.self, from: Data(json.utf8))
        XCTAssertEqual(result.synced, 1)
        XCTAssertEqual(result.cancelled, 0)
        XCTAssertNil(result.error)
        XCTAssertTrue(result.hasChanges)

        let expired = try JSONDecoder().decode(NaverSync.Result.self,
                                               from: Data(#"{"error":"gmail_token_expired","synced":[],"cancelled":[],"skipped":[],"errors":[]}"#.utf8))
        XCTAssertEqual(expired.error, "gmail_token_expired")
        XCTAssertFalse(expired.hasChanges)
    }

    func testStoreDecodesNaverBookingEnabled() throws {
        let store = try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"가게","naverBookingEnabled":true}"#.utf8))
        XCTAssertEqual(store.naverBookingEnabled, true)
        XCTAssertNil(try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"가게"}"#.utf8)).naverBookingEnabled)
    }
}
