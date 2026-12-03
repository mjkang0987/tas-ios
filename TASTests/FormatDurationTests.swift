import XCTest
@testable import TAS

/// 소요시간 표기 — 웹 `formatDuration` 과 같은 글자('1시간30분', 띄어쓰기 없음).
final class FormatDurationTests: XCTestCase {
    func testMatchesWeb() {
        XCTAssertEqual(formatDuration(30), "30분")
        XCTAssertEqual(formatDuration(60), "1시간")
        XCTAssertEqual(formatDuration(90), "1시간30분")
        XCTAssertEqual(formatDuration(120), "2시간")
        XCTAssertEqual(formatDuration(0), "")
        XCTAssertEqual(formatDuration(-5), "")
    }
}
