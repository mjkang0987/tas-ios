import XCTest
@testable import TAS

/// 받는 중 스피너 0.3초 지연(웹 #367·안드로이드 #73 공통 규칙). 기다리기를 주입해 시간 없이 검증한다.
@MainActor
final class DelayedSpinnerTests: XCTestCase {

    /// 0.3초가 다 되기 전에 받으면(기다리는 중 finish) 스피너가 안 보인다.
    func testHiddenWhenLoadedBeforeDelay() async {
        let (gate, open) = AsyncStream<Void>.makeStream()
        let spinner = DelayedSpinner(sleep: { _ in for await _ in gate { return } })
        let waiting = Task { await spinner.wait() }
        await Task.yield()
        spinner.finish()
        open.yield() // 그 뒤에 0.3초가 끝난다
        await waiting.value
        XCTAssertFalse(spinner.isVisible)
    }

    /// 0.3초가 지나도 못 받았으면 스피너가 보인다. 기다리는 시간은 0.3초.
    func testVisibleAfterDelayWhileLoading() async {
        var slept: Duration?
        let spinner = DelayedSpinner(sleep: { slept = $0 })
        XCTAssertFalse(spinner.isVisible)
        await spinner.wait()
        XCTAssertEqual(slept, .milliseconds(300))
        XCTAssertTrue(spinner.isVisible)
    }

    /// 스피너가 보이는 중에 받으면 바로 숨는다.
    func testHidesImmediatelyWhenLoaded() async {
        let spinner = DelayedSpinner(sleep: { _ in })
        await spinner.wait()
        XCTAssertTrue(spinner.isVisible)
        spinner.finish()
        XCTAssertFalse(spinner.isVisible)
    }

    /// 기다리기가 취소되면(뷰가 사라짐) 보이지 않는다.
    func testCancelledWaitStaysHidden() async {
        let spinner = DelayedSpinner(sleep: { _ in throw CancellationError() })
        await spinner.wait()
        XCTAssertFalse(spinner.isVisible)
    }
}
