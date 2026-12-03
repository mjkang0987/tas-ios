import XCTest
@testable import TAS

/// 웹 `syncCustomerFirstVisitDates`·`isNewCustomerVisit` 이식본 — 신규 배지 판정.
final class FirstVisitSyncTests: XCTestCase {

    private func r(_ id: Int, _ date: String, customer: Int, _ status: ReservationStatus? = nil) -> Reservation {
        Reservation(id: id, date: date, startTime: "10:00", endTime: "11:00",
                    service: "커트", customerId: customer, status: status)
    }

    func testEarliestNonCancelledReservationIsFirstVisit() {
        let customers = [Customer(id: 1, name: "가", tel: ""), Customer(id: 2, name: "나", tel: ""),
                         Customer(id: 3, name: "다", tel: "", firstVisitDate: "2020-01-01")]
        let reservations = [
            r(1, "2026-10-01", customer: 1, .cancelled),
            r(2, "2026-10-02", customer: 1, .noshow),
            r(3, "2026-10-05", customer: 1),
            r(4, "2026-10-03", customer: 1, .active),
            r(5, "2026-10-04", customer: 2, .cancelled),
        ]
        let synced = Customer.syncFirstVisitDates(customers, reservations: reservations)

        XCTAssertEqual(synced[0].firstVisitDate, "2026-10-03")
        XCTAssertTrue(synced[0].isNewCustomerVisit(on: "2026-10-03"))
        XCTAssertFalse(synced[0].isNewCustomerVisit(on: "2026-10-05"))
        // 취소만 있으면 첫 방문 없음, 예약이 없으면 저장값도 지운다(웹과 같이 덮어씀)
        XCTAssertNil(synced[1].firstVisitDate)
        XCTAssertNil(synced[2].firstVisitDate)
    }
}
