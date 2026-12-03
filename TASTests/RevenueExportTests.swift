import XCTest
@testable import TAS

/// 매출 내려받기 — 웹 `exportRevenueToExcel` 과 같은 칸·행 차례.
final class RevenueExportTests: XCTestCase {

    func testRowsAreNewestDateFirstWithWebColumns() {
        var a = Reservation(id: 1, date: "2026-12-01", startTime: "10:00", endTime: "11:00", service: "커트", customerId: 1)
        a.paymentEntries = [PaymentEntry(method: .card, amount: 30000), PaymentEntry(method: .cash, amount: 10000)]
        let b = Reservation(id: 2, date: "2026-12-03", startTime: "09:00", endTime: "10:00", service: "펌, \"특\"", customerId: 2,
                            status: .completed)

        let csv = RevenueExport.csv(
            targets: [a, b],
            customerName: { $0 == 1 ? "가" : "나" },
            assigneeName: { _ in "" },
            amount: { $0.id == 1 ? 40000 : 50000 },
            labels: .default
        )
        let lines = csv.components(separatedBy: "\r\n")

        XCTAssertEqual(lines[0], "날짜,요일,시간,고객명,서비스,담당자,금액,결제수단,상태,예약경로")
        // 12-03(목)이 먼저, 쉼표·따옴표가 든 칸은 따옴표로 감싼다
        XCTAssertEqual(lines[1], "2026-12-03,목,09:00~10:00,나,\"펌, \"\"특\"\"\",,50000,,완료,")
        XCTAssertEqual(lines[2], "2026-12-01,화,10:00~11:00,가,커트,,40000,\"카드 30,000원, 현금 10,000원\",예약,")
    }

    func testFormulaLikeTextIsNeutralized() {
        XCTAssertEqual(RevenueExport.plain("=HYPERLINK(\"x\")"), "'=HYPERLINK(\"x\")")
        XCTAssertEqual(RevenueExport.plain("+82 10"), "'+82 10")
        XCTAssertEqual(RevenueExport.plain("-1"), "'-1")
        XCTAssertEqual(RevenueExport.plain("@a"), "'@a")
        XCTAssertEqual(RevenueExport.plain("홍길동"), "홍길동")
        XCTAssertEqual(RevenueExport.plain(""), "")
    }
}
