import SwiftUI
import Observation
import Charts

@MainActor
@Observable
final class RevenueViewModel {
    /// 집계 기간 — 월 단위 / 연 단위 / 직접 고른 기간(웹·안드로이드 `RevenueFilters` 의 시작일·종료일).
    enum Period: String, CaseIterable {
        case month = "월"
        case year = "년"
        case range = "기간"
    }

    /// 웹 KPI 그리드(`RevenueKpiGrid`)의 5칸.
    enum MetricKey: String, CaseIterable, Identifiable {
        case sales, count, new, returning, paid
        var id: String { rawValue }

        var label: String {
            switch self {
            case .sales: return "총 매출"
            case .count: return "예약 건수"
            case .new: return "신규 고객 수"
            case .returning: return "재방문 고객 수"
            case .paid: return "결제완료"
            }
        }

        var detailTitle: String {
            switch self {
            case .sales: return "총 매출 상세"
            case .count: return "예약 건수 상세"
            case .new: return "신규 고객 상세"
            case .returning: return "재방문 고객 상세"
            case .paid: return "결제완료 상세"
            }
        }
    }

    /// **무엇을 탭했는지**. 목록 자체가 아니라 이 키를 들고 있어야
    /// 상세에서 예약을 취소·삭제한 뒤에도 목록이 다시 계산된다(탭 시점 스냅샷이면 남는다).
    enum DetailKey: Identifiable, Hashable {
        case metric(MetricKey)
        case assignee(Int?)
        /// 추세 차트의 한 칸 — 월 보기는 일(1…말일), 연 보기는 월(1…12), 기간 보기는 시작일부터 n번째 날.
        case trend(Int)
        /// 일별 목록의 한 날("YYYY-MM-DD") — 웹 `RevenueDailyList` 의 날짜 행.
        case day(String)

        var id: String {
            switch self {
            case .metric(let key): return "metric-\(key.rawValue)"
            case .assignee(let id): return "assignee-\(id.map(String.init) ?? "none")"
            case .trend(let index): return "trend-\(index)"
            case .day(let key): return "day-\(key)"
            }
        }
    }

    /// 탭한 영역이 열어 보여줄 목록 — 웹 `RevenueMetricModal` / `RevenueDailyDetailModal`.
    struct DetailLayer {
        enum Content {
            case reservations([Reservation])
            case customers([RevenueStats.CustomerVisit])
        }

        let title: String
        var subtitle: String? = nil
        /// 푸터 요약("12건 · 1,200,000원").
        let summary: String
        let content: Content
        /// 그 칸에 든 충전 매출 — 예약 목록 아래에 따로 보인다(웹 `StyledSaleItem`).
        var sales: [RevenueStats.StoreSale] = []
    }

    /// 일별 목록 한 줄 — 예약 또는 충전이 있는 날만.
    struct DayRow: Identifiable {
        let date: String
        let count: Int          // 예약 건수(충전은 안 센다 — 웹과 같다)
        let total: Int          // 예약 매출 + 충전
        var id: String { date }
    }

    struct Data {
        var reservations: [Reservation]
        var assigneesById: [Int: Assignee]
        var customersById: [Int: Customer] = [:]
        var servicePriceByName: [String: Int]
        /// 서비스명 → hex. 드릴다운 목록의 시술 칩 색.
        var serviceColorMap: [String: String] = [:]
        /// 집계 기준이 된 매장 기준(KST) 날짜.
        var today: String = KST.dayKey.string(from: Date())
        /// 기간 전 고객별 마지막 대상 방문일 — 신규/재방문(서버 요약, 게스트는 기기 예약으로 같은 계산).
        var priorVisits: [Int: String] = [:]
        /// `reservations`·`priorVisits` 를 받은 조건(`periodKey`) — 지금 조건과 다르면 받는 중.
        var periodKey = ""
    }

    /// 추세 차트 한 점 — index는 일(1…말일) 또는 월(1…12).
    struct TrendPoint: Identifiable {
        let index: Int
        let total: Int
        var id: Int { index }
    }

    /// 한 번 훑어 만든 기간 집계 — KPI와 드릴다운이 같은 값을 쓰게 한 곳에서 만든다.
    struct Metrics {
        var total = 0
        /// 총 매출 중 충전 매출 — '회원권·충전 n원 포함'.
        var salesTotal = 0
        var count = 0
        var paidTotal = 0
        var paidReservations: [Reservation] = []
        var newCustomers: [RevenueStats.CustomerVisit] = []
        var returningCustomers: [RevenueStats.CustomerVisit] = []
    }

    var state: Loadable<Data> = .idle
    var selectedDate = Date()
    // 웹 기본 — 예약매출, 이번 달 1일 ~ 오늘(웹 매출 화면엔 월·년 보기가 없다; 월·년은 집계 시험용으로 남는다)
    var mode: RevenueStats.FilterMode = .booked
    var period: Period = .range
    /// 담당자 필터 — nil 이면 전체(웹 `RevenueFilters` 담당자 칩).
    var assigneeId: Int?
    /// '기간' 보기의 시작·종료(시작이 더 늦어도 그대로 두고 계산만 앞뒤를 바꾼다 — 웹과 같다). 기본 이번 달 1일 ~ 오늘.
    var rangeStart: Date = KST.calendar.date(from: KST.calendar.dateComponents([.year, .month], from: Date())) ?? Date()
    var rangeEnd = Date()

    private let service: TASService

    init(service: TASService = TASService()) {
        self.service = service
    }

    // MARK: - 기간 라벨·이동

    var periodLabel: String {
        switch period {
        case .month: return KST.monthLabel.string(from: selectedDate)
        case .year: return "\(KST.calendar.component(.year, from: selectedDate))년"
        case .range: return "\(bounds.from) ~ \(bounds.to)"
        }
    }

    /// date("YYYY-MM-DD") 필터용 프리픽스 — 월="YYYY-MM", 연="YYYY". 기간 보기엔 없다.
    private var periodPrefix: String {
        switch period {
        case .month: return KST.monthKey.string(from: selectedDate)
        case .year, .range: return String(format: "%04d", KST.calendar.component(.year, from: selectedDate))
        }
    }

    /// 집계 날짜 범위(양 끝 포함) — 날짜 키 문자열 비교로 거른다.
    var bounds: (from: String, to: String) {
        switch period {
        case .month: return ("\(periodPrefix)-01", "\(periodPrefix)-31")
        case .year: return ("\(periodPrefix)-01-01", "\(periodPrefix)-12-31")
        case .range:
            let a = KST.dayKey.string(from: rangeStart), b = KST.dayKey.string(from: rangeEnd)
            return (min(a, b), max(a, b))
        }
    }

    func shift(_ delta: Int) {
        switch period {
        case .range:
            (rangeStart, rangeEnd) = RevenueStats.moveRange(rangeStart, rangeEnd, forward: delta > 0, today: Date())
        case .month, .year:
            let component: Calendar.Component = period == .month ? .month : .year
            if let d = KST.calendar.date(byAdding: component, value: delta, to: selectedDate) {
                selectedDate = d
            }
        }
    }

    func applyQuick(_ q: RevenueStats.QuickRange) {
        (rangeStart, rangeEnd) = RevenueStats.quickRange(q, today: Date())
    }

    /// 날짜를 직접 고른 뒤 — 365일을 넘으면 당긴다.
    func clampRange() {
        let (s, e) = RevenueStats.clampRange(rangeStart, rangeEnd)
        if s != rangeStart { rangeStart = s }
        if e != rangeEnd { rangeEnd = e }
    }

    var quickRange: RevenueStats.QuickRange? { RevenueStats.quickRangeOf(rangeStart, rangeEnd, today: Date()) }

    /// 필터 칩용 담당자(이름 순 — 캘린더 필터와 같다).
    var assignees: [Assignee] { (state.value?.assigneesById.values).map { $0.sorted { $0.name < $1.name } } ?? [] }

    // MARK: - 집계

    /// 예약 매출 — 웹 `resolveRevenue`(예약가 또는 서비스별 가격 합 − 할인·적립금·회원권 결제분).
    func amount(_ r: Reservation) -> Int {
        RevenueStats.revenue(r, price: RevenueStats.price(r, priceByName: state.value?.servicePriceByName ?? [:]))
    }

    /// 받은 기간의 대상 예약. 담당자를 고르면 그 담당자 예약만(웹 `isRevenueTarget`).
    private var allTargets: [Reservation] {
        (state.value?.reservations ?? []).filter {
            RevenueStats.isTarget($0, mode: mode) && (assigneeId == nil || $0.assigneeId == assigneeId)
        }
    }

    /// 기간 안 충전 매출 — 담당자가 없는 매출이라 담당자를 고르면 뺀다(웹과 같다).
    var periodSales: [RevenueStats.StoreSale] {
        guard assigneeId == nil, let data = state.value else { return [] }
        let (from, to) = bounds
        return RevenueStats.storeSales(Array(data.customersById.values))
            .filter { $0.date >= from && $0.date <= to }
            .sorted { $0.date < $1.date }
    }

    /// 집계 기간 안의 대상 예약(날짜·시작시간 오름차순).
    var periodTargets: [Reservation] { targetsInPeriod(of: allTargets) }

    /// 이름을 프로퍼티와 겹치지 않게 둔다 — 같은 이름이면 재귀 호출로 읽힌다.
    private func targetsInPeriod(of all: [Reservation]) -> [Reservation] {
        let (from, to) = bounds
        return RevenueStats.sortedChronologically(all.filter { $0.date >= from && $0.date <= to })
    }

    var metrics: Metrics {
        guard state.value != nil else { return Metrics() }
        // 전체 대상은 한 번만 훑는다 — `periodTargets`가 다시 훑게 두면 렌더마다 두 배로 돈다.
        let all = allTargets
        let targets = targetsInPeriod(of: all)
        let visits = RevenueStats.customerVisits(periodTargets: targets, priorVisits: state.value?.priorVisits ?? [:])

        let sales = periodSales
        var result = Metrics()
        result.salesTotal = sales.reduce(0) { $0 + $1.amount }
        result.total = targets.reduce(0) { $0 + amount($1) } + result.salesTotal
        result.count = targets.count
        // 충전은 결제수단이 있는 것만 결제완료로 친다(웹 `if (sale.method)`)
        result.paidTotal = RevenueStats.paidTotal(targets) { self.amount($0) }
            + sales.filter { $0.method != nil }.reduce(0) { $0 + $1.amount }
        result.paidReservations = targets.filter { RevenueStats.isPaidTarget($0) }
        result.newCustomers = visits.new
        result.returningCustomers = visits.returning
        return result
    }

    var byAssignee: [(assignee: Assignee?, total: Int, count: Int)] {
        guard let data = state.value else { return [] }
        var groups: [Int?: (total: Int, count: Int)] = [:]
        for r in periodTargets {
            let cur = groups[r.assigneeId] ?? (0, 0)
            groups[r.assigneeId] = (cur.total + amount(r), cur.count + 1)
        }
        return groups
            .map { key, val in (key.flatMap { data.assigneesById[$0] }, val.total, val.count) }
            .sorted { $0.1 > $1.1 }
    }

    /// 추세: 월=일별(1…말일), 연=월별(1…12), 기간=시작일부터 하루씩. 값이 0인 구간도 포함해 축이 전체 기간을 덮게 한다.
    /// 충전 매출도 그 날(달)에 더한다.
    var trend: [TrendPoint] {
        guard state.value != nil else { return [] }
        let count = trendCount
        var totals = Array(repeating: 0, count: count + 1)   // 1-indexed
        func add(_ date: String, _ value: Int) {
            if let i = trendIndex(of: date), i >= 1, i <= count { totals[i] += value }
        }
        for r in periodTargets { add(r.date, amount(r)) }
        for sale in periodSales { add(sale.date, sale.amount) }
        return (1...max(count, 1)).map { TrendPoint(index: $0, total: totals.indices.contains($0) ? totals[$0] : 0) }
    }

    /// 차트 칸 수 — 월: 말일, 연: 12, 기간: 일수.
    private var trendCount: Int {
        switch period {
        case .month: return daysInSelectedMonth
        case .year: return 12
        case .range:
            let (from, to) = bounds
            guard let a = KST.dayKey.date(from: from), let b = KST.dayKey.date(from: to) else { return 1 }
            return RevenueStats.days(from: a, to: b) + 1
        }
    }

    /// 날짜("YYYY-MM-DD") → 차트 칸 번호.
    private func trendIndex(of date: String) -> Int? {
        switch period {
        case .month: return Self.datePart(date, at: 2)
        case .year: return Self.datePart(date, at: 1)
        case .range:
            guard let a = KST.dayKey.date(from: bounds.from), let d = KST.dayKey.date(from: date) else { return nil }
            return RevenueStats.days(from: a, to: d) + 1
        }
    }

    /// 일별 목록 — 예약이나 충전이 있는 날만, 최신 날짜부터(웹 `RevenueDailyList`).
    var dailyRows: [DayRow] {
        var byDate: [String: (count: Int, total: Int)] = [:]
        for r in periodTargets {
            let cur = byDate[r.date] ?? (0, 0)
            byDate[r.date] = (cur.count + 1, cur.total + amount(r))
        }
        for sale in periodSales {
            let cur = byDate[sale.date] ?? (0, 0)
            byDate[sale.date] = (cur.count, cur.total + sale.amount)
        }
        return byDate.map { DayRow(date: $0.key, count: $0.value.count, total: $0.value.total) }
            .sorted { $0.date > $1.date }
    }

    private var daysInSelectedMonth: Int {
        let cal = KST.calendar
        let comps = cal.dateComponents([.year, .month], from: selectedDate)
        let first = cal.date(from: comps) ?? selectedDate
        return cal.range(of: .day, in: .month, for: first)?.count ?? 30
    }

    /// "YYYY-MM-DD"의 index번째 조각(0=년, 1=월, 2=일).
    private static func datePart(_ date: String, at index: Int) -> Int? {
        let parts = date.split(separator: "-")
        guard parts.count == 3 else { return nil }
        return Int(parts[index])
    }

    // MARK: - 드릴다운 목록 구성 (웹 RevenueMetricModal)

    /// 키 → 목록. **볼 때마다 다시 계산한다** — 상세에서 예약이 바뀌면 목록도 따라 바뀌어야 한다.
    func layer(for key: DetailKey) -> DetailLayer {
        switch key {
        case .metric(let metric): return metricLayer(metric)
        case .assignee(let assigneeId): return assigneeLayer(assigneeId: assigneeId)
        case .trend(let index): return trendLayer(index: index)
        case .day(let key): return dayLayer(key)
        }
    }

    /// 추세 차트에서 탭한 칸이 열 만한 것이 있는지 — 빈 날은 열지 않는다.
    /// (차트 탭 좌표가 축 밖으로 튀는 경우도 여기서 걸러진다.)
    func trendKey(index: Int) -> DetailKey? {
        guard let dateKey = trendDateKey(index: index) else { return nil }
        // 있는지만 보면 되므로 정렬까지 돌지 않는다.
        guard allTargets.contains(where: { $0.date.hasPrefix(dateKey) })
                || periodSales.contains(where: { $0.date.hasPrefix(dateKey) }) else { return nil }
        return .trend(index)
    }

    func metricLayer(_ key: MetricKey) -> DetailLayer {
        let m = metrics
        switch key {
        case .sales:
            return DetailLayer(
                title: key.detailTitle,
                summary: Self.summary(count: m.count, total: m.total),
                content: .reservations(periodTargets),
                sales: periodSales
            )
        case .count:
            return DetailLayer(
                title: key.detailTitle,
                summary: "\(m.count)건",
                content: .reservations(periodTargets)
            )
        case .new:
            return DetailLayer(
                title: key.detailTitle,
                subtitle: mode == .completed
                    ? "선택 기간 안에서 첫 예약완료가 발생한 고객 목록"
                    : "선택 기간 안에서 첫 예약이 발생한 고객 목록",
                summary: "\(m.newCustomers.count)명",
                content: .customers(m.newCustomers)
            )
        case .returning:
            return DetailLayer(
                title: key.detailTitle,
                subtitle: mode == .completed
                    ? "선택 기간 내 예약완료가 있고, 그 이전 예약완료 이력이 있는 고객 목록"
                    : "선택 기간 내 예약이 있고, 그 이전 예약 이력이 있는 고객 목록",
                summary: "\(m.returningCustomers.count)명",
                content: .customers(m.returningCustomers)
            )
        case .paid:
            return DetailLayer(
                title: key.detailTitle,
                summary: Self.summary(count: m.paidReservations.count, total: m.paidTotal),
                content: .reservations(m.paidReservations),
                sales: periodSales.filter { $0.method != nil }
            )
        }
    }

    /// 담당자별 행 탭 — 웹 차트의 담당자 막대 클릭(`kind: 'assignee'`).
    func assigneeLayer(assigneeId: Int?) -> DetailLayer {
        let items = periodTargets.filter { $0.assigneeId == assigneeId }
        let name = assigneeId.flatMap { state.value?.assigneesById[$0]?.name } ?? "미지정"
        return DetailLayer(
            title: "\(name) 매출 상세",
            summary: Self.summary(count: items.count, total: items.reduce(0) { $0 + amount($1) }),
            content: .reservations(items)
        )
    }

    /// 추세 차트 막대 탭 — 웹 차트의 날짜 점 클릭(`kind: 'date'`).
    /// 월 보기는 그 날짜, 연 보기는 그 달의 예약을 연다.
    func trendLayer(index: Int) -> DetailLayer {
        guard let dateKey = trendDateKey(index: index) else {
            return DetailLayer(title: "\(periodLabel) 매출 상세", summary: Self.summary(count: 0, total: 0), content: .reservations([]))
        }
        return dayLayer(dateKey)
    }

    /// 한 날(또는 연 보기의 한 달) — 그 칸의 예약 + 충전. 추세 막대·일별 목록이 같이 쓴다.
    func dayLayer(_ dateKey: String) -> DetailLayer {
        let items = periodTargets.filter { $0.date.hasPrefix(dateKey) }
        let sales = periodSales.filter { $0.date.hasPrefix(dateKey) }
        let total = items.reduce(0) { $0 + amount($1) } + sales.reduce(0) { $0 + $1.amount }
        return DetailLayer(
            title: "\(dateKey) 매출 상세",
            summary: Self.summary(count: items.count, total: total),
            content: .reservations(items),
            sales: sales
        )
    }

    /// 추세 차트의 index번째 칸이 가리키는 날짜 프리픽스("YYYY-MM-DD" 또는 "YYYY-MM").
    /// 축 범위를 벗어나면 nil.
    private func trendDateKey(index: Int) -> String? {
        guard index >= 1, index <= trendCount else { return nil }
        switch period {
        case .month, .year: return "\(periodPrefix)-\(String(format: "%02d", index))"
        case .range:
            guard let from = KST.dayKey.date(from: bounds.from),
                  let d = KST.calendar.date(byAdding: .day, value: index - 1, to: from) else { return nil }
            return KST.dayKey.string(from: d)
        }
    }

    /// 웹 모달 푸터와 같은 형식.
    private static func summary(count: Int, total: Int) -> String {
        "\(count)건 · \(formatWon(total))"
    }

    // MARK: - 드릴다운에서 쓰는 해석기

    func assignee(_ id: Int?) -> Assignee? { id.flatMap { state.value?.assigneesById[$0] } }
    var assigneesById: [Int: Assignee] { state.value?.assigneesById ?? [:] }
    func customer(_ id: Int) -> Customer? { state.value?.customersById[id] }
    var serviceColorMap: [String: String] { state.value?.serviceColorMap ?? [:] }

    /// 상세 레이어(`DetailSheet`)에 넘길 데이터 — 마지막으로 불러온 값(다시 불러오는 동안에도 남긴다).
    private(set) var detailData: DetailData?
    var today: String { state.value?.today ?? KST.dayKey.string(from: Date()) }

    /// 서버에 묻는 기간(양끝 포함) — 월 보기의 "-31" 을 실제 말일로.
    private var fetchBounds: (from: String, to: String) {
        period == .month ? (bounds.from, CalendarViewModel.lastDay(of: periodPrefix)) : bounds
    }

    /// 받을 조건 — 기간·매출 기준·담당자(이전 방문일이 셋 다 따른다). 바뀌면 다시 받는다.
    var periodKey: String {
        let b = fetchBounds
        return "\(b.from)|\(b.to)|\(mode.rawValue)|\(assigneeId.map(String.init) ?? "")"
    }

    /// 지금 조건의 예약을 받아 두었다 — 아니면 화면은 숫자 대신 '불러오는 중'.
    var isPeriodLoaded: Bool { state.value?.periodKey == periodKey }

    /// 기간 예약 + 기간 전 방문일(예약 전부는 받지 않는다 — 웹 매출 화면과 같다).
    private func fetchPeriod() async throws -> (key: String, reservations: [Reservation], prior: [Int: String]) {
        let key = periodKey, b = fetchBounds
        async let rows = service.fetchReservations(from: b.from, to: b.to)
        async let prior = service.fetchPriorVisits(from: b.from, to: b.to, mode: mode, assigneeId: assigneeId)
        return try await (key, rows, prior)
    }

    func load() async {
        state = .loading
        do {
            async let period = fetchPeriod()
            async let assignees = service.fetchAssignees()
            async let services = service.fetchServices()
            async let customers = service.fetchCustomers()
            let (got, asg, svc, cus) = try await (period, assignees, services, customers)
            catalog = svc.services
            let all = RevenueStats.withResolvedPrices(got.reservations, catalog: svc.services)
            // 첫 방문일(신규 배지)은 서버가 전 기간 예약으로 센 값 — 게스트는 TASService 가 기기 예약으로 센다

            let assigneesById = Dictionary(asg.assignees.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let customersById = Dictionary(cus.customers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let prices = ServiceColor.buildCatalogMap(svc.services).mapValues(\.price)
            let serviceColorMap = ServiceColor.buildServiceColorMap(catalog: svc.services, storeMap: svc.categoryBaseColors)

            revision += 1
            state = .loaded(Data(
                reservations: all,
                assigneesById: assigneesById,
                customersById: customersById,
                servicePriceByName: prices,
                serviceColorMap: serviceColorMap,
                today: KST.dayKey.string(from: Date()),
                priorVisits: got.prior,
                periodKey: got.key
            ))
            detailData = DetailData(reservations: all, customersById: customersById, assigneesById: assigneesById,
                                    services: svc.services, serviceColorMap: serviceColorMap, revision: revision)
            // 불러오는 사이 기간을 바꿨으면 그 기간도
            await loadPeriod()
        } catch {
            state = .failed((error as? APIError)?.errorDescription ?? error.localizedDescription)
        }
    }

    private var catalog: [ServiceItem] = []
    private var revision = 0

    /// 보냄 표시를 남기거나 지웠다 — 받은 예약에서 그 예약 값만 바꾼다(다시 읽지 않는다).
    func applyNotice(_ change: (id: Int, noticeSent: NoticeSent?)) {
        if var data = state.value {
            data.reservations.applyNotice(change)
            state = .loaded(data)
        }
        detailData?.reservations.applyNotice(change)
    }

    /// 기간·기준·담당자를 바꿨다 — 그 조건의 예약만 다시 받는다(담당자·고객·서비스는 그대로).
    func loadPeriod() async {
        guard var data = state.value, data.periodKey != periodKey else { return }
        let key = periodKey
        do {
            let got = try await fetchPeriod()
            guard got.key == periodKey, let current = state.value else { return } // 기다리는 사이 또 바꿨다
            data = current
            data.reservations = RevenueStats.withResolvedPrices(got.reservations, catalog: catalog)
            data.priorVisits = got.prior
            data.periodKey = got.key
            data.today = KST.dayKey.string(from: Date())
            state = .loaded(data)
            detailData?.reservations = data.reservations
        } catch {
            // 조건을 또 바꿔 취소됐다 — 새 조건의 오류로 보이지 않게
            guard state.value != nil, !Task.isCancelled, key == periodKey else { return }
            periodError = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// 기간을 받지 못했다 — 화면이 숫자 자리에 알리고 다시 시도하게 한다.
    var periodError: String?
}

/// 매출 요약 — 웹 설정 > `revenue` 탭에 대응. 월/년 단위 + KPI + 추세 차트 + 담당자별.
/// 웹처럼 **집계된 숫자를 누르면 그 근거가 되는 예약/고객 목록**이 열린다.
struct RevenueView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel = RevenueViewModel()
    /// 열려 있는 드릴다운이 **무엇인지**만 들고 있는다 — 목록 자체를 들면
    /// 상세에서 예약을 취소·삭제해도 그 행이 그대로 남는다.
    @State private var detailKey: RevenueViewModel.DetailKey?

    // 탭 루트라 자기 NavigationStack 을 갖는다(다른 탭 루트 CalendarView·CustomersView·
    // SettingsView 와 같은 형태). 예전엔 설정에서 push 되던 화면이라 부모 스택에 얹혀 있었다.
    var body: some View {
        NavigationStack { content }
            // 다른 탭 루트(CalendarView·CustomersView)와 같이 스택 **바깥**에 붙인다.
            // 안쪽에 두면 나중에 push 목적지가 생겼을 때 루트가 사라지며 task 가 취소된다.
            .task { await viewModel.load() }
            .onReceive(NotificationCenter.default.publisher(for: .reservationNoticeChanged)) { note in
                if let change = note.noticeChange { viewModel.applyNotice(change) }
            }
            .task(id: viewModel.periodKey) { viewModel.periodError = nil; await viewModel.loadPeriod() }
    }

    /// 웹 `RevenueFilters` 의 보기 탭 — 휴대폰 웹엔 '매출 그래프' 탭이 없다(전체·일별목록 둘).
    private enum ViewTab: String, CaseIterable {
        case all = "전체"
        case list = "매출 일별목록"
    }

    @State private var viewTab: ViewTab = .all
    /// 내용 폭 — 641pt 이상(웹 데스크톱·안드로이드 태블릿)이면 차트를 일별 목록 위로.
    @State private var contentWidth: CGFloat = 0
    @State private var showsCriteria = false
    /// 펼친 날 — 웹 `RevenueDailyList` 처럼 여럿 동시에.
    @State private var expandedDays: Set<String> = []
    /// 펼친 날 안의 예약·고객 → 상세(드릴다운 시트와 같은 `DetailSheet`).
    @State private var route: DetailRoute?

    private var content: some View {
        LoadableView(state: viewModel.state, loadingText: "매출 불러오는 중…") { _ in
            // 웹 휴대폰 화면 차례: 거르기 → 숫자 카드 → 일별 목록. 웹은 휴대폰에서 차트를 숨기지만
            // 앱은 막대를 눌러 그날로 가는 길이 있어 맨 아래에 남긴다.
            // 넓은 화면은 웹 데스크톱처럼 차트가 숫자 카드 바로 밑 — 30일 목록 밑에 깔리면 첫 화면에 안 보인다.
            let chartsFirst = contentWidth >= 641
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHero(eyebrow: "REVENUE", subtitle: "기간별 매출 현황과 \(session.labels.assignee)별 실적을 확인합니다.")
                        .padding(.top, 4)
                    filters
                    if viewModel.isPeriodLoaded {
                        if viewTab == .all { kpiGrid }
                        if viewTab == .all && chartsFirst { extraCharts }
                        dailyList
                        if viewTab == .all && !chartsFirst { extraCharts }
                    } else if let error = viewModel.periodError {
                        // 이 기간을 받지 못했다 — 옛 기간 숫자를 이 기간 것처럼 보이지 않게
                        VStack(spacing: 8) {
                            Text(error).font(.tasMedium).foregroundStyle(Color.dangerText)
                            Button("다시 시도") { Task { viewModel.periodError = nil; await viewModel.loadPeriod() } }
                        }
                        .frame(maxWidth: .infinity, minHeight: 160)
                    } else {
                        ProgressView("매출 불러오는 중…").frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
                // 넓은 화면은 웹 설정 탭(매출 포함)처럼 가운데 880pt
                .readableWidth()
            }
            // 웹 일별 목록 아래 합계 줄(sticky bottom) — 탭바 위에 붙여 늘 보이고, 목록이 그 뒤로 비치지 않는다
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if viewModel.isPeriodLoaded, !viewModel.dailyRows.isEmpty { totalBar }
            }
        }
        // 탭 루트라 @State 뷰모델이 앱 수명 내내 산다 — 로드가 실패하면 .task 가 다시 돌지
        // 않아 앱을 껐다 켜야 복구된다. 다른 탭 루트 둘과 같이 당겨서 새로고침을 연다.
        .refreshable { await viewModel.load() }
        .tabHeader("매출")
        .tasSheet(item: $detailKey) { key in
            RevenueDetailListView(
                key: key,
                viewModel: viewModel,
                onChanged: { await viewModel.load() }
            )
        }
    }

    // MARK: 거르기 (웹 `RevenueFilters`)

    @ViewBuilder private var filters: some View {
        @Bindable var viewModel = viewModel
        // 칸 간격은 0 — 버튼마다 누를 자리 44pt 가 위아래 여백을 이미 만든다(웹 30px 버튼 + 6px 간격과 비슷한 눈 간격)
        VStack(alignment: .leading, spacing: 0) {
            // 큰 글자에선 한 줄에 안 들어간다 — 고정 한 줄이면 화면 전체가 옆으로 넘쳤다. 넘치면 다음 줄로.
            WrapLayout(spacing: 6) {
                ForEach(RevenueStats.QuickRange.allCases, id: \.self) { q in
                    FilterChip(label: q.rawValue, cornerRadius: 13, isSelected: viewModel.quickRange == q) { viewModel.applyQuick(q) }
                }
            }
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    // 날짜 둘이 한 줄에 안 들어가 위아래로 — 이전·다음은 맨 위 한 줄
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) { shiftButton(-1); shiftButton(1) }
                        dateBox("시작일", $viewModel.rangeStart)
                        HStack(spacing: 4) {
                            Text("~").foregroundStyle(Color.textSecondary)
                            dateBox("종료일", $viewModel.rangeEnd)
                        }
                    }
                } else {
                    HStack(spacing: 4) {
                        shiftButton(-1)
                        dateBox("시작일", $viewModel.rangeStart)
                        dateBox("종료일", $viewModel.rangeEnd)
                        shiftButton(1)
                    }
                }
            }
            .buttonStyle(.borderless)
            .onChange(of: viewModel.rangeStart) { _, _ in viewModel.clampRange() }
            .onChange(of: viewModel.rangeEnd) { _, _ in viewModel.clampRange() }
            assigneeChips
            // 웹은 한 줄(보기 탭 왼쪽 · 기준 오른쪽) — 폭이 모자라면(좁은 기기·큰 글자) 두 줄로
            ViewThatFits(in: .horizontal) {
                // Spacer 를 끼우면 양옆에 간격이 하나씩 더 붙어 390pt 폭에서 넘친다 — 왼쪽 묶음을 늘려 오른쪽 끝으로 민다
                HStack(spacing: 6) {
                    HStack(spacing: 6) { viewTabs; exportButton }.frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) { modeTabs }.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    WrapLayout(spacing: 6) { viewTabs; exportButton }
                    WrapLayout(spacing: 6) { modeTabs }
                }
            }
            if showsCriteria {
                Text(viewModel.mode == .completed
                     ? "예약완료 매출은 예약상태가 예약완료인 건만 집계합니다. 결제완료 금액은 결제수단과 금액이 입력된 내역만 합산됩니다."
                     : "예약매출은 취소, 노쇼를 제외한 전체 예약 기준으로 집계합니다. 결제완료 금액은 예약완료 기준으로만 집계됩니다.")
                    .font(.tasXSmall)
                    .foregroundStyle(Color.textSecondary)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
            }
            Rectangle().fill(Color.dividerLine).frame(height: 1)
        }
    }

    /// 웹 날짜 입력 — 흰 바탕 테두리 사각 칸(값 + 달력 아이콘). 누르면 기본 달력.
    private func dateBox(_ title: String, _ date: Binding<Date>) -> some View {
        DateBoxButton(title: title, date: date)
    }

    /// 웹 내려받기 — 28pt 테두리 네모 안 아래 화살표. 지금 거르기(기간·담당자·기준)대로 CSV.
    private var exportButton: some View {
        let (from, to) = viewModel.bounds
        let labels = session.labels
        let vm = viewModel
        return ShareLink(item: RevenueCSVFile(fileName: "매출_\(from)_\(to).csv") {
            RevenueExport.csv(
                targets: vm.periodTargets,
                customerName: { vm.customer($0)?.name ?? "" },
                assigneeName: { vm.assigneesById[$0]?.name ?? "" },
                amount: vm.amount,
                labels: labels
            )
        }, preview: SharePreview("매출_\(from)_\(to).csv")) {
            Image(systemName: "arrow.down.to.line")
                .font(.tasSmall.weight(.semibold))
                .foregroundStyle(Color.textSecondary)
                .frame(width: 28, height: 28)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.dividerLine))
                .frame(minWidth: 32, minHeight: 44)
                .expandedTapArea(vertical: 0, horizontal: 6)   // 보이는 칸은 웹 크기, 누르는 폭만 44pt
        }
        .buttonStyle(.plain)
        .accessibilityLabel("매출 내려받기")
    }

    private func shiftButton(_ delta: Int) -> some View {
        Button { viewModel.shift(delta) } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .font(.tasBody.weight(.semibold))
                .foregroundStyle(Color.textPrimary)
                .frame(width: 44, height: 44)   // 손가락 크기
                .contentShape(Rectangle())
        }
        .accessibilityLabel(delta < 0 ? "이전 기간" : "다음 기간")
    }

    @ViewBuilder private var viewTabs: some View {
        ForEach(ViewTab.allCases, id: \.self) { tab in
            FilterChip(label: tab.rawValue, style: .inverse, cornerRadius: 6, horizontalPadding: 8, isSelected: viewTab == tab) { viewTab = tab }
        }
    }

    @ViewBuilder private var modeTabs: some View {
        ForEach(RevenueStats.FilterMode.allCases, id: \.self) { mode in
            FilterChip(label: mode.rawValue, style: .outline, isSelected: viewModel.mode == mode) { viewModel.mode = mode }
        }
        Button { showsCriteria.toggle() } label: {
            // 웹 20pt 동그라미 'i'
            Text("i")
                .font(.tasXSmall.weight(.bold))
                .foregroundStyle(Color.textSecondary)
                .frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(Color.dividerLine))
                .frame(width: 26, height: 44)
                .expandedTapArea(vertical: 0, horizontal: 9)   // 누르는 폭 44pt
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("집계기준 설명")
        .accessibilityValue(showsCriteria ? "펼침" : "접힘")
    }

    /// 담당자 필터 — 담당자 전체 + 담당자(캘린더 필터와 같은 칩).
    @ViewBuilder private var assigneeChips: some View {
        let assignees = viewModel.assignees
        if !assignees.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    FilterChip(label: "\(session.labels.assignee) 전체", isSelected: viewModel.assigneeId == nil) { viewModel.assigneeId = nil }
                    ForEach(assignees) { a in
                        FilterChip(label: a.name, isSelected: viewModel.assigneeId == a.id) {
                            viewModel.assigneeId = a.id
                        }
                    }
                }
            }
        }
    }

    // MARK: 숫자 카드 (웹 `RevenueKpiGrid` — 2열, 누르면 근거 목록)

    private var kpiGrid: some View {
        let metrics = viewModel.metrics
        // 큰 글자에선 2열이면 금액이 안 들어간다 — 1열로
        let columns = dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 8) {
            kpiCard(.sales, value: formatWon(metrics.total),
                    note: metrics.salesTotal > 0 ? "회원권·충전 \(formatWon(metrics.salesTotal)) 포함" : nil)
            kpiCard(.count, value: "\(metrics.count)건")
            kpiCard(.new, value: "\(metrics.newCustomers.count)명")
            kpiCard(.returning, value: "\(metrics.returningCustomers.count)명")
            kpiCard(.paid, value: formatWon(metrics.paidTotal))
        }
    }

    private func kpiCard(_ key: RevenueViewModel.MetricKey, value: String, note: String? = nil) -> some View {
        Button {
            detailKey = .metric(key)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(key.label).font(.tasSmall).foregroundStyle(Color.textSecondary)
                Text(value).font(.tasTitle.weight(.bold)).foregroundStyle(Color.textPrimary).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let note { Text(note).font(.tasXSmall).foregroundStyle(Color.textSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemBackground)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.borderLine))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("\(key.label) 상세 목록 열기")
    }

    // MARK: 일별 목록 (웹 `RevenueDailyList` — 날 머리를 누르면 그 자리에서 펼침)

    private var dailyList: some View {
        let rows = viewModel.dailyRows
        return VStack(spacing: 0) {
            if rows.isEmpty {
                Text("등록된 데이터가 없습니다")
                    .font(.tasBody).foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
            ForEach(rows) { row in
                dayGroup(row)
                Divider().overlay(Color.dividerLine)
            }
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.borderLine))
        .tasSheet(item: $route) { route in
            if let data = viewModel.detailData {
                DetailSheet(route: route, data: data, reload: { await viewModel.load() })
            }
        }
    }

    private var totalBar: some View {
        let total = viewModel.metrics
        return HStack {
            Text("\(total.count)건").font(.tasBody).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(formatWon(total.total)).font(.tasTitle.weight(.bold)).foregroundStyle(Color.blueText).monospacedDigit()
        }
        // 화면 아래 붙은 줄이라 큰 글자에서 두 줄로 커지면 목록을 가린다 — 한 줄에 줄여 넣는다
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(12)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.borderLine))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .readableWidth()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("합계 \(total.count)건 \(formatWon(total.total))")
    }

    @ViewBuilder private func dayGroup(_ row: RevenueViewModel.DayRow) -> some View {
        let expanded = expandedDays.contains(row.date)
        Button {
            if expanded { expandedDays.remove(row.date) } else { expandedDays.insert(row.date) }
        } label: {
            DailyRevenueRow(row: row, expanded: expanded)
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded ? "펼침" : "접힘")
        .accessibilityHint("그날 예약 펼치기")
        if expanded {
            let layer = viewModel.dayLayer(row.date)
            VStack(spacing: 6) {
                if case .reservations(let reservations) = layer.content {
                    ForEach(reservations) { reservation in
                        let customer = viewModel.customer(reservation.customerId)
                        let assignee = viewModel.assignee(reservation.assigneeId)
                        Button { route = .reservation(reservation.id) } label: {
                            ReservationInfoCard(
                                reservation: reservation,
                                serviceColorMap: viewModel.serviceColorMap,
                                customerName: customer?.name ?? "고객 미지정",
                                isNewCustomer: customer?.isNewCustomerVisit(on: reservation.date) ?? false,
                                onCustomerTap: customer == nil ? nil : { route = .customer(reservation.customerId) },
                                assigneeName: assignee?.name,
                                assigneeColor: Color(hex: assignee?.color),
                                showPrice: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(layer.sales) { sale in
                    Button { route = .customer(sale.customerId) } label: {
                        SaleRow(sale: sale, customerName: viewModel.customer(sale.customerId)?.name)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.customer(sale.customerId) == nil)
                }
            }
            .padding(.bottom, 10)
        }
    }

    // MARK: 차트 (웹 데스크톱 `RevenueChartGrid` 의 추이·담당자별 — 휴대폰 웹엔 없다)

    @ViewBuilder private var extraCharts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("기간별 매출 추이").font(.tasMedium.weight(.semibold)).foregroundStyle(Color.textSecondary)
                .accessibilityAddTraits(.isHeader)
            RevenueTrendChart(
                points: viewModel.trend,
                unitLabel: "일",
                label: trendLabel,
                onSelect: { index in detailKey = viewModel.trendKey(index: index) }
            )
            .frame(height: 180)
        }
        let byAssignee = viewModel.byAssignee
        if !byAssignee.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(session.labels.assignee)별 매출").font(.tasMedium.weight(.semibold)).foregroundStyle(Color.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(byAssignee.enumerated()), id: \.offset) { item in
                    Button {
                        detailKey = .assignee(item.element.assignee?.id)
                    } label: {
                        AssigneeRevenueRow(row: item.element).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// 차트 칸 이름 — 기간의 실제 날짜(M/d).
    private func trendLabel(_ index: Int) -> String {
        guard let from = KST.dayKey.date(from: viewModel.bounds.from),
              let d = KST.calendar.date(byAdding: .day, value: index - 1, to: from) else { return "\(index)" }
        let c = KST.calendar.dateComponents([.month, .day], from: d)
        return "\(c.month ?? 0)/\(c.day ?? 0)"
    }
}

/// 매출 추세 막대 차트(단일 시리즈, accent color). 월=일별 / 연=월별.
/// 막대를 탭하면 그 날(달)의 예약 목록을 연다 — 웹 차트 점 클릭에 대응.
/// 웹 매출 날짜 입력(`StyledDateInput`) — 흰 바탕 · 테두리 사각 칸 · 값 + 달력 아이콘. 누르면 기본 달력 팝오버.
private struct DateBoxButton: View {
    let title: String
    @Binding var date: Date
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 4) {
                Text(KST.dayKey.string(from: date).replacingOccurrences(of: "-", with: ". ") + ".")   // 웹 date 입력(한국어) 표시
                    .font(.tasSmall).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "calendar").font(.tasSmall)
            }
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.borderLine))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(date.formatted(Date.FormatStyle(date: .long, time: .omitted, timeZone: KST.calendar.timeZone)))   // 칸 글자와 같은 한국 날짜
        .popover(isPresented: $open) {
            DatePicker(title, selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.popover)
        }
        .onChange(of: date) { _, _ in open = false }
    }
}

private struct RevenueTrendChart: View {
    let points: [RevenueViewModel.TrendPoint]
    let unitLabel: String
    var label: (Int) -> String = { "\($0)" }
    let onSelect: (Int) -> Void

    var body: some View {
        if points.isEmpty || points.allSatisfy({ $0.total == 0 }) {
            Text("매출 없음")
                .font(.footnote)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            Chart(points) { point in
                BarMark(
                    x: .value(unitLabel, point.index),
                    y: .value("매출", point.total)
                )
                .foregroundStyle(Color.accentColor.gradient)
                // 막대마다 접근성 요소를 만들어 VoiceOver 로 값을 읽을 수 있게 한다.
                // 탭으로 여는 상세는 제스처 전용 — VoiceOver 는 아래 일별 목록에서 같은 날 예약을 연다.
                .accessibilityLabel(label(point.index) == "\(point.index)" ? "\(point.index)\(unitLabel)" : label(point.index))
                .accessibilityValue(formatWon(point.total))
            }
            // 칸 번호(1~N)는 연속 축이라 그냥 두면 0 에 눈금이 서고(기간 밖 날짜) 마지막 막대가 오른쪽 끝에 붙는다
            .chartXScale(domain: 0.5...(Double(points.count) + 0.5))
            .chartXAxis {
                AxisMarks(values: axisIndices) { value in
                    AxisGridLine()
                    AxisValueLabel(anchor: .top) {   // 숫자 축 기본은 눈금 오른쪽에 붙는다 — 막대 밑 가운데로
                        // 양 끝 칸은 반 칸 폭밖에 없어 가운데 두면 '…' 로 잘린다(30일·iPhone) — 제 폭을 지킨다
                        if let i = value.as(Int.self) { Text(label(i)).fixedSize() }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let won = value.as(Int.self) { Text(Self.compact(won)) }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            guard let plotFrame = proxy.plotFrame else { return }
                            let x = location.x - geometry[plotFrame].origin.x
                            guard let raw: Double = proxy.value(atX: x) else { return }
                            onSelect(Int(raw.rounded()))
                        }
                }
            }
        }
    }

    /// 눈금 칸 — 처음부터 6개 안팎으로 고르게(마지막 칸까지 넘지 않게).
    private var axisIndices: [Int] {
        Array(stride(from: 1, through: points.count, by: max(1, Int((Double(points.count) / 6).rounded(.up)))))
    }

    /// 축 라벨용 금액 축약(만 단위).
    private static func compact(_ won: Int) -> String {
        won >= 10_000 ? "\(won / 10_000)만" : "\(won)"
    }
}

/// 일별 목록 한 줄 — 날짜(요일) · 건수 · 금액.
private struct DailyRevenueRow: View {
    let row: RevenueViewModel.DayRow
    var expanded = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 큰 글자에선 한 줄에 다 넣으면 날짜·금액이 글자 단위로 쪼개진다 — 날짜 윗줄, 건수·금액 아랫줄
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout())
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(dateLabel).font(.tasBody.weight(.semibold))
                Text(yearLabel).font(.caption2).foregroundStyle(Color.textSecondary)
            }
            HStack {
                Spacer(minLength: 0)
                Text("\(row.count)건").font(.caption).foregroundStyle(Color.textSecondary)
                Text(formatWon(row.total)).font(.tasBody.weight(.semibold)).monospacedDigit()
                // 웹 StyledExpandIcon — 펼치면 위로
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.textTertiary)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    /// "10월 20일"
    private var dateLabel: String {
        let p = row.date.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return row.date }
        return "\(m)월 \(d)일"
    }

    /// "2026년 (화)"
    private var yearLabel: String {
        guard let date = KST.dayKey.date(from: row.date) else { return "" }
        let weekday = KST.calendarWeekdayLabels[KST.calendar.component(.weekday, from: date) - 1]
        return "\(KST.calendar.component(.year, from: date))년 (\(weekday))"
    }
}

private struct AssigneeRevenueRow: View {
    let row: (assignee: Assignee?, total: Int, count: Int)

    var body: some View {
        HStack {
            ColorDot(color: Color(hex: row.assignee?.color) ?? .gray)
            Text(row.assignee?.name ?? "미지정")
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatWon(row.total)).font(.tasBody.weight(.semibold))
                Text("\(row.count)건").font(.caption2).foregroundStyle(Color.textSecondary)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.textTertiary)
        }
        .contentShape(Rectangle())
    }
}
