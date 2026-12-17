import XCTest
@testable import TAS

/// 예약 달 단위 불러오기(tas 10단계) — 달 계산, 서버에 묻는 모양, 게스트 스냅샷이 서버 데이터로 바뀌지 않는지.
@MainActor
final class MonthLoadTests: XCTestCase {

    /// 보낸 요청(경로 + 쿼리)을 모으고 경로마다 정해 둔 응답을 돌려준다. 예약 기간 조회는 그 기간 안의 예약만 준다.
    final class Stub: URLProtocol {
        nonisolated(unsafe) static var requests: [URLComponents] = []
        /// 서버에 있는 예약(기간 조회가 여기서 거른다).
        nonisolated(unsafe) static var serverReservations: [Reservation] = []
        /// 이 `from` 으로 오는 기간 조회는 500 으로 실패시킨다.
        nonisolated(unsafe) static var failFrom: String?
        /// 이 고객의 예약 조회(`customerId=`)를 500 으로 실패시킨다.
        nonisolated(unsafe) static var failCustomerId: String?
        /// 연 요약 조회를 500 으로 실패시킨다.
        nonisolated(unsafe) static var failSummary = false

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let comps = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            Self.requests.append(comps)
            let query = Dictionary((comps.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
            let json: Data
            switch comps.path {
            case "/api/reservations":
                let from = query["from"] ?? "", to = query["to"] ?? "9999"
                let rows = Self.serverReservations.filter { $0.date >= from && $0.date <= to }
                json = try! JSONEncoder().encode(ReservationListResponse(reservations: rows))
            case "/api/reservations/summary":
                json = Data(#"{"year":2026,"months":[]}"#.utf8)
            case "/api/customers": json = Data(#"{"customers":[]}"#.utf8)
            case "/api/assignees": json = Data(#"{"assignees":[]}"#.utf8)
            case "/api/services": json = Data(#"{"services":[],"categoryBaseColors":{}}"#.utf8)
            default: json = Data("{}".utf8)
            }
            let fails = (comps.path == "/api/reservations" && query["from"] != nil && query["from"] == Self.failFrom)
                || (comps.path == "/api/reservations" && query["customerId"] != nil && query["customerId"] == Self.failCustomerId)
                || (comps.path == "/api/reservations/summary" && Self.failSummary)
            let status = fails ? 500 : 200
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: json)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    private var service: TASService!

    override func setUp() {
        super.setUp()
        GuestStore.shared.reset()
        GuestStore.shared.isActive = false
        Stub.requests = []
        Stub.serverReservations = []
        Stub.failFrom = nil
        Stub.failCustomerId = nil
        Stub.failSummary = false
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Stub.self]
        service = TASService(client: APIClient(baseURL: URL(string: "https://example.test")!, session: URLSession(configuration: config)))
    }

    override func tearDown() {
        GuestStore.shared.reset()
        GuestStore.shared.isActive = false
        super.tearDown()
    }

    private func reservation(_ id: Int, _ date: String) -> Reservation {
        Reservation(id: id, date: date, startTime: "10:00", endTime: "11:00", service: "커트", customerId: 1, status: .active)
    }

    private var reservationRequests: [URLComponents] { Stub.requests.filter { $0.path == "/api/reservations" } }

    // MARK: - 달 계산

    func testAddMonthsCrossesYears() {
        XCTAssertEqual(CalendarViewModel.addMonths("2026-12", 1), "2027-01")
        XCTAssertEqual(CalendarViewModel.addMonths("2026-01", -1), "2025-12")
        XCTAssertEqual(CalendarViewModel.addMonths("2026-05", 0), "2026-05")
    }

    func testMonthsToLoadAreVisibleAroundPlusToday() {
        // 보이는 달 ±1 + 오늘 달, 겹치면 한 번
        XCTAssertEqual(CalendarViewModel.monthsToLoad(visible: ["2026-12"], today: "2026-12-14"), ["2026-11", "2026-12", "2027-01"])
        // 주가 달 경계를 걸치면 두 달 다, 멀리 가 있어도 오늘 달은 받는다
        XCTAssertEqual(CalendarViewModel.monthsToLoad(visible: ["2027-03", "2027-04"], today: "2026-12-14"),
                       ["2026-12", "2027-02", "2027-03", "2027-04", "2027-05"])
    }

    func testRunsGroupContiguousMonthsWithRealLastDay() {
        let runs = CalendarViewModel.runs(["2028-01", "2028-02", "2028-05"])
        XCTAssertEqual(runs, [
            .init(from: "2028-01-01", to: "2028-02-29", months: ["2028-01", "2028-02"]), // 윤년 2월 말일
            .init(from: "2028-05-01", to: "2028-05-31", months: ["2028-05"]),
        ])
        XCTAssertEqual(CalendarViewModel.runs(["2026-12", "2027-01"]).count, 1) // 해를 넘겨도 이어진 달
    }

    func testReplacingSwapsOnlyThoseMonths() {
        let old = [reservation(1, "2026-11-30"), reservation(2, "2026-12-01"), reservation(3, "2026-12-20")]
        // 12월을 다시 받으니 2번은 바뀌고 3번은 서버에서 지워졌다
        var changed = reservation(2, "2026-12-01"); changed.startTime = "15:00"
        let result = CalendarViewModel.replacing(old, months: ["2026-12"], with: [changed])
        XCTAssertEqual(result.map(\.id).sorted(), [1, 2])
        XCTAssertEqual(result.first { $0.id == 2 }?.startTime, "15:00")
    }

    // MARK: - 서버에 묻는 모양

    func testServiceAsksRangeIdAndCustomerWithParameters() async throws {
        _ = try await service.fetchReservations(from: "2026-12-01", to: "2026-12-31")
        _ = try await service.fetchReservations(from: "2026-12-14", to: nil)
        _ = try await service.fetchReservations(customerId: 7)
        let queries = reservationRequests.map { Set(($0.queryItems ?? []).map { "\($0.name)=\($0.value ?? "")" }) }
        XCTAssertEqual(queries, [["from=2026-12-01", "to=2026-12-31"], ["from=2026-12-14"], ["customerId=7"]])
    }

    func testCalendarLoadsOnlyVisibleMonthsAndNeverAll() async {
        Stub.serverReservations = [reservation(1, "2026-12-03"), reservation(2, "2027-06-10"), reservation(3, "2025-01-01")]
        let vm = CalendarViewModel(service: service)
        await vm.setVisibleMonths(["2026-12"])
        await vm.load()
        // 파라미터 없는 전체 조회는 한 번도 없다 — tas 11단계(서버 전체 응답 제거)의 전제
        XCTAssertFalse(reservationRequests.contains { ($0.queryItems ?? []).isEmpty })
        XCTAssertTrue(vm.loadedMonths.isSuperset(of: ["2026-11", "2026-12", "2027-01"]))
        XCTAssertEqual(vm.allReservations.map(\.id), [1])

        // 멀리 넘기면 안 받은 달만, 이미 받은 달은 다시 안 받는다
        let before = reservationRequests.count
        await vm.setVisibleMonths(["2027-06"])
        XCTAssertEqual(reservationRequests.count, before + 1)
        XCTAssertEqual(reservationRequests.last?.queryItems?.first { $0.name == "from" }?.value, "2027-05-01")
        XCTAssertEqual(Set(vm.allReservations.map(\.id)), [1, 2])
        await vm.setVisibleMonths(["2027-06"])
        XCTAssertEqual(reservationRequests.count, before + 1)
    }

    func testReloadVisibleMonthsRefetchesOnlyVisible() async {
        Stub.serverReservations = [reservation(1, "2026-12-03")]
        let vm = CalendarViewModel(service: service)
        await vm.setVisibleMonths(["2026-12"])
        await vm.load()
        Stub.serverReservations = [reservation(1, "2026-12-03"), reservation(9, "2026-12-24")] // 그사이 다른 기기에서 추가
        await vm.reloadVisibleMonths()
        XCTAssertEqual(Set(vm.allReservations.map(\.id)), [1, 9])
    }

    func testFailedMonthStopsSpinnerAndIsNotMarkedLoaded() async {
        let vm = CalendarViewModel(service: service)
        await vm.setVisibleMonths(["2026-12"])
        await vm.load()
        Stub.failFrom = "2027-05-01"
        await vm.setVisibleMonths(["2027-06"])
        // 못 받은 달을 빈 달로 치지 않고, 알리고, 스피너는 멈춘다
        XCTAssertFalse(vm.loadedMonths.contains("2027-06"))
        XCTAssertEqual(vm.monthLoadError, CalendarViewModel.loadFailedText)
        XCTAssertFalse(vm.isLoadingVisibleMonths)
        // 다음에 보면 다시 받는다
        Stub.failFrom = nil
        await vm.setVisibleMonths(["2027-06"])
        XCTAssertTrue(vm.loadedMonths.contains("2027-06"))
    }

    func testFailedMonthShowsFailedNotEmptyAndRetryLoads() async {
        let vm = CalendarViewModel(service: service)
        await vm.setVisibleMonths(["2026-12"])
        await vm.load()
        XCTAssertEqual(vm.monthStatus("2026-12"), .loaded)
        XCTAssertEqual(vm.monthStatus("2027-06"), .loading) // 아직 안 받은 달은 '예약 없음'이 아니라 받는 중

        Stub.failFrom = "2027-05-01"
        await vm.setVisibleMonths(["2027-06"])
        XCTAssertEqual(vm.monthStatus("2027-06"), .failed)
        XCTAssertEqual(vm.monthStatus("2027-05"), .failed) // 같은 묶음으로 받은 이웃 달도

        Stub.serverReservations = [reservation(5, "2027-06-10")]
        Stub.failFrom = nil
        await vm.retryVisibleMonths()
        XCTAssertEqual(vm.monthStatus("2027-06"), .loaded)
        XCTAssertTrue(vm.failedMonths.isEmpty)
        XCTAssertEqual(vm.reservations(inMonthPrefix: "2027-06").map(\.id), [5])
    }

    func testReloadClearsFailedMonths() async {
        let vm = CalendarViewModel(service: service)
        await vm.setVisibleMonths(["2026-12"])
        await vm.load()
        Stub.failFrom = "2027-05-01"
        await vm.setVisibleMonths(["2027-06"])
        XCTAssertFalse(vm.failedMonths.isEmpty)
        Stub.failFrom = nil
        await vm.load()
        XCTAssertTrue(vm.failedMonths.isEmpty)
        XCTAssertEqual(vm.monthStatus("2027-06"), .loaded)
    }

    func testYearSummaryLoadingFailedThenRetry() async {
        let vm = CalendarViewModel(service: service)
        await vm.setVisibleMonths(["2026-12"])
        await vm.load()
        XCTAssertEqual(vm.yearSummaryStatus(year: 2026, assigneeId: nil), .loading)

        Stub.failSummary = true
        await vm.ensureYearSummary(year: 2026, assigneeId: nil)
        XCTAssertEqual(vm.yearSummaryStatus(year: 2026, assigneeId: nil), .failed)
        XCTAssertEqual(vm.yearSummaryStatus(year: 2026, assigneeId: 3), .loading) // 담당자별 요약은 따로

        Stub.failSummary = false
        await vm.ensureYearSummary(year: 2026, assigneeId: nil) // '다시 시도'
        XCTAssertEqual(vm.yearSummaryStatus(year: 2026, assigneeId: nil), .loaded)
    }

    func testGuestMonthsAndYearSummaryAreLoaded() async {
        GuestStore.shared.isActive = true
        let vm = CalendarViewModel(service: service)
        await vm.load()
        XCTAssertEqual(vm.monthStatus("2030-01"), .loaded)
        await vm.ensureYearSummary(year: 2030, assigneeId: nil)
        XCTAssertEqual(vm.yearSummaryStatus(year: 2030, assigneeId: nil), .loaded)
    }

    // MARK: - 게스트 스냅샷

    func testServerModeDataNeverWritesGuestSnapshot() async {
        // 게스트로 쓰던 기기 데이터가 있는 채로 로그인 — 서버 모드 달 데이터가 스냅샷에 섞이거나 덮으면 게스트 데이터를 잃는다
        GuestStore.shared.isActive = true
        _ = GuestStore.shared.createReservation(reservation(100, "2026-12-05"))
        GuestStore.shared.isActive = false
        let snapshotBefore = GuestStore.shared.snapshot.reservations

        Stub.serverReservations = [reservation(1, "2026-12-03")]
        let vm = CalendarViewModel(service: service)
        await vm.load()
        await vm.setVisibleMonths(["2027-03"])
        await vm.reloadVisibleMonths()

        XCTAssertNil(service.guestReservations)
        XCTAssertEqual(GuestStore.shared.snapshot.reservations, snapshotBefore)
        XCTAssertEqual(vm.allReservations.map(\.id), [1]) // 게스트 예약도 서버 화면에 안 섞인다
    }

    func testGuestCalendarKeepsWholeSnapshotWithoutNetwork() async {
        GuestStore.shared.isActive = true
        _ = GuestStore.shared.createReservation(reservation(1, "2020-01-01"))
        _ = GuestStore.shared.createReservation(reservation(2, "2030-12-31"))
        let vm = CalendarViewModel(service: service)
        await vm.load()
        XCTAssertEqual(Set(vm.allReservations.map(\.id)), [1, 2]) // 보이는 달과 무관하게 전부
        XCTAssertTrue(Stub.requests.isEmpty)
        // 게스트 기간 조회도 기기에서 같은 규칙으로
        let range = try? await service.fetchReservations(from: "2030-12-01", to: "2030-12-31")
        XCTAssertEqual(range?.map(\.id), [2])
    }
}
