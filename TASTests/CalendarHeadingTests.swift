import XCTest
@testable import TAS

/// 캘린더 머리 날짜 제목 — 웹 `CalendarHeading` 과 같은 글자.
@MainActor
final class CalendarHeadingTests: XCTestCase {
    private func date(_ key: String) -> Date { KST.dayKey.date(from: key)! }

    func testSingleDateModes() {
        let d = date("2026-12-03")
        XCTAssertEqual(CalendarView.headingLabel(mode: .day, selected: d, range: []), "2026 / 12 / 3")
        XCTAssertEqual(CalendarView.headingLabel(mode: .month, selected: d, range: []), "2026 / 12")
        XCTAssertEqual(CalendarView.headingLabel(mode: .year, selected: d, range: []), "2026")
    }

    func testRangeInOneMonth() {
        XCTAssertEqual(CalendarView.headingLabel(mode: .three, selected: date("2026-12-03"),
                                                 range: ["2026-12-03", "2026-12-04", "2026-12-05"]), "2026 / 12")
    }

    func testRangeAcrossMonths() {
        XCTAssertEqual(CalendarView.headingLabel(mode: .week, selected: date("2026-12-01"),
                                                 range: ["2026-11-29", "2026-12-05"]), "2026 / 11 - 12")
    }

    func testRangeAcrossYears() {
        XCTAssertEqual(CalendarView.headingLabel(mode: .week, selected: date("2026-12-31"),
                                                 range: ["2026-12-27", "2027-01-02"]), "2026 / 12 - 2027 / 1")
    }
}
