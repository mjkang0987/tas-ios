import XCTest
@testable import TAS

/// 상세 쌓기 — 같은 레이어로 돌아가는 판정과 상세 데이터 해석.
final class DetailStackTests: XCTestCase {

    private func reservation(_ id: Int, customerId: Int) -> Reservation {
        Reservation(id: id, date: "2026-10-23", startTime: "10:00", endTime: "11:00", service: "커트", customerId: customerId)
    }

    private func assignee(_ id: Int, _ name: String, _ status: AssigneeStatus? = nil) -> Assignee {
        Assignee(id: id, name: name, schedule: [], status: status)
    }

    func testOpeningParentReturnsInsteadOfStacking() {
        // 고객 → 예약 → 같은 고객: 쌓지 않고 돌아간다
        XCTAssertTrue(DetailRoute.shouldReturn(opening: .customer(3), parent: .customer(3)))
        // 다른 고객·예약이면 쌓는다
        XCTAssertFalse(DetailRoute.shouldReturn(opening: .customer(4), parent: .customer(3)))
        XCTAssertFalse(DetailRoute.shouldReturn(opening: .reservation(3), parent: .customer(3)))
        XCTAssertFalse(DetailRoute.shouldReturn(opening: .customer(3), parent: nil))
    }

    func testDataResolvesReservationsAndAssignees() {
        let r1 = reservation(1, customerId: 7)
        let r2 = reservation(2, customerId: 8)
        let data = DetailData(
            reservations: [r1, r2],
            customersById: [7: Customer(id: 7, name: "가온", tel: ""), 9: Customer(id: 9, name: "하윤", tel: "")],
            assigneesById: [1: assignee(1, "원장"), 2: assignee(2, "실장", .retired), 3: assignee(3, "가실장", .leave)],
            services: [],
            serviceColorMap: [:]
        )
        XCTAssertEqual(data.reservation(2)?.customerId, 8)
        // 휴직·퇴직 빼고
        XCTAssertEqual(data.activeAssignees.map(\.name), ["원장"])
        XCTAssertEqual(data.nextReservationId, 3)
        XCTAssertEqual(data.nextCustomerId, 10)
        XCTAssertNil(data.reservation(99))
    }

    func testReservationHistoryStateNeverHidesWhileLoadingOrFailed() {
        var f = DetailSheet.Fetched()
        XCTAssertTrue(f.historyState.isLoading) // 받는 중: 숨기지 않고 받는 중
        f.failed = true
        XCTAssertNotNil(f.historyState.errorMessage) // 못 받음: 다시 시도
        f.failed = false
        f.done = true
        XCTAssertEqual(f.historyState.value?.count, 0) // 받았고 이력이 없으면 그때만 숨긴다
        f.failed = true // 받은 뒤 다시 받다 실패하면 받은 이력을 그대로 둔다
        XCTAssertNotNil(f.historyState.value)
    }
}
