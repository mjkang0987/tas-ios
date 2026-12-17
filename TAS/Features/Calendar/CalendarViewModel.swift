import SwiftUI
import Observation

@MainActor
@Observable
final class CalendarViewModel {
    /// 캘린더가 필요로 하는 묶음: 예약 + 이름/색 해석용 맵.
    /// 서버 모드의 예약은 받은 달(`loadedMonths`)만이다 — 게스트는 기기 스냅샷 전체.
    struct Data {
        var reservations: [Reservation]
        var customersById: [Int: Customer]
        var assigneesById: [Int: Assignee]
        var serviceColorMap: [String: String]
        var services: [ServiceItem]
    }

    var state: Loadable<Data> = .idle
    /// 받은 달("YYYY-MM"). 받은 달은 다시 받지 않는다(재조회가 비울 때까지).
    private(set) var loadedMonths: Set<String> = []
    /// 다 불러올 때마다 늘어난다 — 연 요약·상세 단건 조회가 다시 받을 때를 안다.
    private(set) var revision = 0
    /// 달을 받지 못했다 — 화면이 토스트로 알리고 비운다(그 달은 다음에 보일 때 다시 받는다).
    var monthLoadError: String?

    /// 화면이 보는 달(일·월·연은 그 달, 주·3일은 걸친 달, 월 목록이 고른 이웃 달). 처음엔 오늘 달.
    private var visibleMonths: [String] = [CalendarViewModel.month(of: KST.dayKey.string(from: Date()))]
    private var isGuest = false
    /// 재조회마다 늘어난다 — 그 전에 보낸 달 요청의 응답은 버린다.
    private var generation = 0
    private var inFlight: [String: (token: UUID, task: Task<Void, Error>)] = [:]
    /// 연 보기 달별 요약 — "YYYY|담당자" → "YYYY-MM" → 요약.
    private var yearSummaries: [String: [String: PeriodSummary]] = [:]
    /// 받지 못한 달("YYYY-MM")·연 요약 키. 화면이 '예약이 없습니다'·빈 칸 대신 '다시 시도'를 보인다(받으면 빠진다).
    private(set) var failedMonths: Set<String> = []
    private var failedYearSummaries: Set<String> = []

    /// 서버 모드 달·연 요약을 받았는지. 받는 중이거나 실패한 것을 빈 달·0건으로 보이지 않게 한다.
    enum FetchStatus: Equatable { case loaded, loading, failed }

    private let service: TASService

    init(service: TASService = TASService()) {
        self.service = service
    }

    /// 해당 날짜("YYYY-MM-DD") 예약을 시작시간 순으로. assigneeId 지정 시 담당자 필터.
    func reservations(on dateKey: String, assigneeId: Int? = nil) -> [Reservation] {
        (state.value?.reservations ?? [])
            .filter { $0.date == dateKey }
            .filter { assigneeId == nil || $0.assigneeId == assigneeId }
            .sorted { $0.startTime < $1.startTime }
    }

    /// 해당 월("YYYY-MM") 예약을 날짜·시작시간 순으로. 연 뷰의 월별 리스트용.
    func reservations(inMonthPrefix prefix: String, assigneeId: Int? = nil) -> [Reservation] {
        (state.value?.reservations ?? [])
            .filter { $0.date.hasPrefix(prefix) && (assigneeId == nil || $0.assigneeId == assigneeId) }
            .sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) }
    }

    /// 담당자 목록(이름 순) — 필터 바용.
    var assignees: [Assignee] {
        guard let map = state.value?.assigneesById else { return [] }
        return map.values.sorted { $0.name < $1.name }
    }

    // MARK: - 예약 생성 폼용 데이터

    /// 고객 목록.
    var customers: [Customer] { Array((state.value?.customersById ?? [:]).values) }

    /// 재직 중 담당자(휴직·퇴직 제외), 이름 순 — 웹 splitAssigneesByStatus(active).
    var activeAssignees: [Assignee] {
        assignees.filter { $0.status != .leave && $0.status != .retired }
    }

    /// 서비스 카탈로그(선택용).
    var serviceCatalog: [ServiceItem] { state.value?.services ?? [] }

    /// 받은 예약 전부(서버 모드는 받은 달만 — 오늘 달은 늘 받아 둔다: 곧 시작하는 예약·알림 센터).
    var allReservations: [Reservation] { state.value?.reservations ?? [] }

    /// 다음 예약/고객 정수 id(max+1) — 웹 getNextNumericId. 서버 모드는 받은 달만 보고 세지만,
    /// 서버가 겹치는 번호를 새 번호로 바꿔 돌려주고 앱은 돌려받은 번호를 쓴다.
    var nextReservationId: Int { ((state.value?.reservations.map(\.id).max()) ?? 0) + 1 }
    var nextCustomerId: Int { ((state.value?.customersById.keys.max()) ?? 0) + 1 }

    func reload() async { await load() }

    /// 보냄 표시를 남기거나 지웠다 — 받은 예약에서 그 예약 값만 바꾼다(다시 읽지 않는다).
    func applyNotice(_ change: (id: Int, noticeSent: NoticeSent?)) {
        if var data = state.value {
            data.reservations.applyNotice(change)
            state = .loaded(data)
        }
        detailData?.reservations.applyNotice(change)
    }

    /// 상세 레이어(`DetailSheet`)에 넘길 데이터 — 마지막으로 불러온 값. 다시 불러오는 동안(`.loading`)에도 남겨 둬
    /// 쌓인 상세가 빈 화면이 되지 않게 한다.
    private(set) var detailData: DetailData?

    /// 기간 요약 — 건수(전체) + 매출(취소·노쇼·확정대기 제외). 년 뷰 집계용.
    struct PeriodSummary: Equatable { var count: Int; var total: Int }

    /// 연 리스트용: "YYYY" 의 월별 요약("YYYY-MM" → 요약). 서버 요약을 받은 뒤에 채워진다(`ensureYearSummary`).
    func monthlySummaries(yearPrefix: String, assigneeId: Int? = nil) -> [String: PeriodSummary] {
        yearSummaries[Self.summaryKey(yearPrefix, assigneeId)] ?? [:]
    }

    private static func summaryKey(_ yearPrefix: String, _ assigneeId: Int?) -> String {
        "\(yearPrefix)|\(assigneeId.map(String.init) ?? "")"
    }

    /// 연 요약을 받았는지(게스트도 같은 경로로 기기에서 계산해 채운다).
    func yearSummaryStatus(year: Int, assigneeId: Int?) -> FetchStatus {
        let key = Self.summaryKey(String(format: "%04d", year), assigneeId)
        if yearSummaries[key] != nil { return .loaded }
        return failedYearSummaries.contains(key) ? .failed : .loading
    }

    /// 그 달("YYYY-MM") 예약을 받았는지. 게스트는 기기 스냅샷 전부라 늘 받은 것.
    func monthStatus(_ month: String) -> FetchStatus {
        if isGuest || loadedMonths.contains(month) { return .loaded }
        if inFlight[month] == nil, failedMonths.contains(month) { return .failed }
        return .loading // 받는 중이거나 곧 받는다
    }

    /// 못 받은 보이는 달을 다시 받는다('다시 시도').
    func retryVisibleMonths() async { await setVisibleMonths(visibleMonths) }

    /// 연 보기 달별 건수·매출을 받는다 — 서버 요약(`/api/reservations/summary?year=`), 게스트는 기기 예약으로 같은 계산.
    /// 받은 달만으로 세면 1년이 안 맞아서다. 실패하면 비운 채로 두고 알린다.
    func ensureYearSummary(year: Int, assigneeId: Int?) async {
        let key = Self.summaryKey(String(format: "%04d", year), assigneeId)
        guard state.value != nil, yearSummaries[key] == nil else { return }
        let gen = generation
        failedYearSummaries.remove(key) // 다시 받는 동안은 받는 중
        do {
            let months = try await service.fetchYearSummary(year: year, assigneeId: assigneeId)
            guard gen == generation else { return }
            var out: [String: PeriodSummary] = [:]
            for (i, m) in months.enumerated() where m.count > 0 {
                out[String(format: "%04d-%02d", year, i + 1)] = PeriodSummary(count: m.count, total: m.revenue)
            }
            yearSummaries[key] = out
        } catch {
            // 해·담당자·보기를 바꿔 `.task` 가 취소됐다 — 실패로 알리지 않는다
            guard gen == generation, !Task.isCancelled else { return }
            failedYearSummaries.insert(key)
            monthLoadError = Self.loadFailedText
        }
    }

    /// 캘린더 합계에 넣는 예약 — 웹 `getDailyRevenue(…, 'booked')`: 취소·노쇼·확정대기(아직 수락 전) 제외.
    static func countsAsBooked(_ r: Reservation) -> Bool {
        r.status != .cancelled && r.status != .noshow && r.status != .requested
    }

    /// 당일 요약: 건수 + 매출 합계(취소·노쇼·확정대기 제외).
    func daySummary(on dateKey: String, assigneeId: Int? = nil) -> (count: Int, total: Int) {
        let items = reservations(on: dateKey, assigneeId: assigneeId)
        let total = items
            .filter(Self.countsAsBooked)
            .reduce(0) { $0 + Self.revenue($1) }
        return (items.count, total)
    }

    /// 캘린더 합계의 한 건 — 웹 `resolveRevenue`: 할인·적립금·회원권으로 낸 만큼 뺀다(매출 탭과 같은 값).
    /// 가격 없는 예약은 불러올 때 서비스 합계로 채워 둔다(`RevenueStats.withResolvedPrices`).
    private static func revenue(_ r: Reservation) -> Int { RevenueStats.revenue(r, price: r.price ?? 0) }

    func customer(_ id: Int) -> Customer? { state.value?.customersById[id] }
    func assignee(_ id: Int?) -> Assignee? { id.flatMap { state.value?.assigneesById[$0] } }
    /// 서비스명 → hex 색 맵(웹 `SERVICE_COLOR_MAP`). 칩 렌더에 그대로 넘긴다.
    var serviceColorMap: [String: String] { state.value?.serviceColorMap ?? [:] }

    /// 단색 하나가 필요한 자리(타임라인 블록)용. 카탈로그에서 못 찾으면 nil —
    /// 폴백색(`#999`)을 억지로 칠하지 않고 호출부가 정하게 둔다.
    func serviceColor(_ name: String) -> Color? {
        let hex = ServiceColor.serviceHex(name, in: serviceColorMap)
        guard hex != ServiceColor.fallbackHex else { return nil }
        return Color(hex: hex)
    }

    func customerName(_ id: Int) -> String {
        customer(id)?.name ?? "고객 #\(id)"
    }

    /// 예약 날짜가 고객의 첫 방문일과 같으면 신규(웹 isNewCustomerVisit). 첫 방문일은 서버가 전 기간 예약으로 센 값.
    func isNewCustomer(_ reservation: Reservation) -> Bool {
        customer(reservation.customerId)?.isNewCustomerVisit(on: reservation.date) ?? false
    }

    /// 예약 하나 — 받은 달에 없으면 단건 조회(알림에서 다른 달 예약을 열 때). 없거나 실패하면 nil.
    func findReservation(_ id: Int) async -> Reservation? {
        if let r = allReservations.first(where: { $0.id == id }) { return r }
        return try? await service.fetchReservation(id: id).reservation
    }

    // MARK: - 달 단위 불러오기 (웹 calendarStore `ensureMonths`·`reloadVisibleMonths`)

    static let loadFailedText = "예약을 불러오지 못했습니다. 다시 시도해 주세요."

    /// 처음·재조회(저장·동기화·병합 뒤, 당겨서 새로고침): 받은 달을 비우고 보이는 달 ±1 + 오늘 달만 받는다.
    func load() async {
        state = .loading
        generation += 1
        let gen = generation
        inFlight = [:]
        loadedMonths = []
        yearSummaries = [:]
        failedMonths = []
        failedYearSummaries = []
        let guestAll = service.guestReservations
        isGuest = guestAll != nil
        let initial = isGuest ? [] : Self.monthsToLoad(visible: visibleMonths, today: Self.today)
        do {
            // 예약·고객·담당자·서비스를 병렬로. 이름/색 해석에 모두 필요.
            async let monthRows = fetchMonths(initial)
            async let upcoming = fetchUpcoming()
            async let customers = service.fetchCustomers()
            async let assignees = service.fetchAssignees()
            async let services = service.fetchServices()

            let (rows, cus, asg, svc) = try await (monthRows, customers, assignees, services)
            let soon = await upcoming
            guard gen == generation else { return }
            let all = RevenueStats.withResolvedPrices(guestAll?.reservations ?? rows, catalog: svc.services)

            // 첫 방문일(신규 배지)은 서버가 전 기간 예약으로 센 값 — 게스트는 TASService 가 기기 예약으로 센다
            let customersById = Dictionary(cus.customers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let assigneesById = Dictionary(asg.assignees.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            // 서비스명 → 색(웹 buildServiceColorMap: 카테고리 기본색 + 카탈로그 순번 농도).
            let serviceColorMap = ServiceColor.buildServiceColorMap(
                catalog: svc.services,
                storeMap: svc.categoryBaseColors
            )

            loadedMonths = Set(initial)
            revision += 1
            state = .loaded(Data(
                reservations: all,
                customersById: customersById,
                assigneesById: assigneesById,
                serviceColorMap: serviceColorMap,
                services: svc.services
            ))
            detailData = DetailData(reservations: all, customersById: customersById, assigneesById: assigneesById,
                                    services: svc.services, serviceColorMap: serviceColorMap, revision: revision)
            // 예약 알림·전날 안내 알림을 지금 예약에 맞춘다 — 추가·변경·취소 뒤 reload 도 여기를 지난다. 서버 모드는 오늘~30일 기간 조회
            if let reminderSource = guestAll?.reservations ?? soon {
                await ReminderScheduler.shared.sync(reservations: reminderSource, customers: customersById)
            }
            // 불러오는 사이 화면이 다른 달로 갔으면 그 달도
            await setVisibleMonths(visibleMonths)
        } catch {
            guard gen == generation else { return }
            state = .failed((error as? APIError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// 앱 복귀: 받은 달을 비우고 보이는 달만 다시(웹 탭 복귀). 받는 동안 화면은 옛 값 그대로.
    func reloadVisibleMonths() async {
        guard !isGuest, state.value != nil else { return }
        generation += 1
        inFlight = [:]
        loadedMonths = []
        yearSummaries = [:]
        failedMonths = []
        failedYearSummaries = []
        revision += 1
        detailData?.revision = revision // 열린 상세도 단건·고객별로 다시 받는다
        await setVisibleMonths(visibleMonths)
    }

    /// 화면이 보는 달이 바뀌었다 — 그 달 ±1 + 오늘 달 중 안 받은 달만 받는다. 실패는 알리고 다음에 다시.
    func setVisibleMonths(_ months: [String]) async {
        visibleMonths = months
        guard state.value != nil else { return } // 불러오는 중 — load 가 끝날 때 다시 본다
        do {
            try await ensureMonths(Self.monthsToLoad(visible: months, today: Self.today))
        } catch is CancellationError {
            // 재조회가 끼어들었다 — 그쪽이 보이는 달을 다시 받는다
        } catch {
            monthLoadError = Self.loadFailedText
        }
    }

    /// 보이는 달을 받는 중이면 true — 화면 위에 작은 '불러오는 중'을 띄운다(실패한 달은 토스트로 알리고 돌지 않는다).
    var isLoadingVisibleMonths: Bool {
        !isGuest && state.value != nil && visibleMonths.contains { inFlight[$0] != nil }
    }

    /// 달들을 받는다 — 이미 받았거나 받는 중인 달은 다시 안 받고, 안 받은 달은 이어진 묶음마다 한 번에. 실패하면 던진다.
    func ensureMonths(_ months: [String]) async throws {
        guard !isGuest else { return }
        let gen = generation
        let wanted = Set(months)
        for run in Self.runs(wanted.subtracting(loadedMonths).filter { inFlight[$0] == nil }) {
            let token = UUID()
            let task = Task {
                defer { for m in run.months where self.inFlight[m]?.token == token { self.inFlight[m] = nil } }
                let rows: [Reservation]
                do {
                    rows = try await self.service.fetchReservations(from: run.from, to: run.to)
                } catch {
                    if gen == self.generation, !(error is CancellationError) { self.failedMonths.formUnion(run.months) }
                    throw error
                }
                // 재조회가 끼어들었다 — 받은 걸로 치지 않게 던진다(겹침 검사가 빈 달로 통과하지 않게)
                guard gen == self.generation, var data = self.state.value else { throw CancellationError() }
                let fresh = RevenueStats.withResolvedPrices(rows, catalog: data.services)
                data.reservations = Self.replacing(data.reservations, months: Set(run.months), with: fresh)
                self.loadedMonths.formUnion(run.months)
                self.failedMonths.subtract(run.months)
                self.state = .loaded(data)
                self.detailData?.reservations = data.reservations
            }
            for m in run.months { inFlight[m] = (token, task) }
        }
        for m in wanted.sorted() { if let task = inFlight[m]?.task { try await task.value } }
    }

    /// 처음 불러올 때 — 이어진 묶음마다 동시에 받아 합친다.
    private func fetchMonths(_ months: [String]) async throws -> [Reservation] {
        try await withThrowingTaskGroup(of: [Reservation].self) { group in
            for run in Self.runs(Set(months)) {
                group.addTask { try await self.service.fetchReservations(from: run.from, to: run.to) }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
    }

    /// 예약 알림용 오늘~30일(`ReservationReminder.upcoming` 의 기본 범위) — 서버 모드만. 실패하면 nil(알림은 그대로 둔다).
    private func fetchUpcoming() async -> [Reservation]? {
        guard !isGuest, let end = KST.calendar.date(byAdding: .day, value: 31, to: Date()) else { return nil }
        return try? await service.fetchReservations(from: Self.today, to: KST.dayKey.string(from: end))
    }

    // MARK: - 달 계산(순수 함수)

    static var today: String { KST.dayKey.string(from: Date()) }

    /// "YYYY-MM-DD" → "YYYY-MM".
    static func month(of dateKey: String) -> String { String(dateKey.prefix(7)) }

    /// "YYYY-MM" 에서 delta 달 뒤(앞).
    static func addMonths(_ month: String, _ delta: Int) -> String {
        let parts = month.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return month }
        let total = y * 12 + (m - 1) + delta
        return String(format: "%04d-%02d", total / 12, total % 12 + 1)
    }

    /// 받을 달 — 보이는 달마다 앞뒤 한 달 + 오늘 달(웹 `ensureVisibleMonths`) + 내일 달(전날 안내 알림 종이 내일 예약을 센다, 웹 `useRemindAlert`).
    static func monthsToLoad(visible: [String], today: String) -> [String] {
        Array(Set(visible.flatMap { [addMonths($0, -1), $0, addMonths($0, 1)] } + [month(of: today), month(of: RemindList.addDays(today, 1))])).sorted()
    }

    /// 한 번에 받을 묶음 — 이어진 달끼리 from(첫 달 1일)~to(끝 달 말일).
    struct MonthRun: Equatable { let from: String; let to: String; let months: [String] }

    static func runs(_ months: Set<String>) -> [MonthRun] {
        var out: [[String]] = []
        for m in months.sorted() {
            if let last = out.last?.last, addMonths(last, 1) == m { out[out.count - 1].append(m) } else { out.append([m]) }
        }
        return out.map { MonthRun(from: "\($0[0])-01", to: lastDay(of: $0[$0.count - 1]), months: $0) }
    }

    /// "YYYY-MM" 의 말일 "YYYY-MM-DD".
    static func lastDay(of month: String) -> String {
        let next = addMonths(month, 1)
        guard let first = KST.dayKey.date(from: "\(next)-01"),
              let last = KST.calendar.date(byAdding: .day, value: -1, to: first) else { return "\(month)-28" }
        return KST.dayKey.string(from: last)
    }

    /// 받은 달의 예약을 서버 값으로 통째로 갈아끼운다(그 달에서 지워진 예약도 빠진다).
    static func replacing(_ reservations: [Reservation], months: Set<String>, with rows: [Reservation]) -> [Reservation] {
        reservations.filter { !months.contains(month(of: $0.date)) } + rows
    }
}
