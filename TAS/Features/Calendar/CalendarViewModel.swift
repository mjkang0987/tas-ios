import SwiftUI
import Observation

@MainActor
@Observable
final class CalendarViewModel {
    /// 캘린더가 필요로 하는 묶음: 예약 + 이름/색 해석용 맵.
    struct Data {
        var reservations: [Reservation]
        var customersById: [Int: Customer]
        var assigneesById: [Int: Assignee]
        var serviceColorMap: [String: String]
        var services: [ServiceItem]
        var history: [ReservationHistoryEntry]
    }

    var state: Loadable<Data> = .idle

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

    /// 전체 예약(예약폼의 담당자 겹침 체크용 — 날짜·담당자 필터는 폼 내부에서).
    var allReservations: [Reservation] { state.value?.reservations ?? [] }

    /// 다음 예약/고객 정수 id(max+1) — 웹 getNextNumericId.
    var nextReservationId: Int { ((state.value?.reservations.map(\.id).max()) ?? 0) + 1 }
    var nextCustomerId: Int { ((state.value?.customersById.keys.max()) ?? 0) + 1 }

    func reload() async { await load() }

    /// 상세 레이어(`DetailSheet`)에 넘길 데이터 — 마지막으로 불러온 값. 다시 불러오는 동안(`.loading`)에도 남겨 둬
    /// 쌓인 상세가 빈 화면이 되지 않게 한다.
    private(set) var detailData: DetailData?

    /// 기간 요약 — 건수(전체) + 매출(취소·노쇼·확정대기 제외). 년 뷰 집계용.
    struct PeriodSummary: Equatable { var count: Int; var total: Int }

    /// 연 리스트용: "YYYY" 프리픽스의 월별 요약("YYYY-MM" → 요약).
    func monthlySummaries(yearPrefix: String, assigneeId: Int? = nil) -> [String: PeriodSummary] {
        aggregate(prefix: yearPrefix, keyLength: 7, assigneeId: assigneeId)
    }

    /// 예약을 한 번 훑어 prefix로 필터하고, date의 앞 keyLength 글자를 키로 집계.
    private func aggregate(prefix: String, keyLength: Int, assigneeId: Int?) -> [String: PeriodSummary] {
        var out: [String: PeriodSummary] = [:]
        for r in state.value?.reservations ?? [] where r.date.hasPrefix(prefix) {
            guard assigneeId == nil || r.assigneeId == assigneeId else { continue }
            let key = String(r.date.prefix(keyLength))
            var s = out[key] ?? PeriodSummary(count: 0, total: 0)
            s.count += 1
            if Self.countsAsBooked(r) { s.total += Self.revenue(r) }
            out[key] = s
        }
        return out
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

    /// 예약 날짜가 고객의 첫 방문일과 같으면 신규(웹 isNewCustomerVisit).
    func isNewCustomer(_ reservation: Reservation) -> Bool {
        customer(reservation.customerId)?.isNewCustomerVisit(on: reservation.date) ?? false
    }

    func load() async {
        state = .loading
        do {
            // 예약·고객·담당자·서비스를 병렬로. 이름/색 해석에 모두 필요.
            async let reservations = service.fetchReservations()
            async let customers = service.fetchCustomers()
            async let assignees = service.fetchAssignees()
            async let services = service.fetchServices()

            let (res, cus, asg, svc) = try await (reservations, customers, assignees, services)
            let all = RevenueStats.withResolvedPrices(res.reservations, catalog: svc.services)
            // 신규 배지: 첫 방문일은 저장값 대신 예약에서 다시 센다(웹 syncCustomerFirstVisitDates)
            let syncedCustomers = Customer.syncFirstVisitDates(cus.customers, reservations: all)

            let customersById = Dictionary(syncedCustomers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let assigneesById = Dictionary(asg.assignees.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            // 서비스명 → 색(웹 buildServiceColorMap: 카테고리 기본색 + 카탈로그 순번 농도).
            let serviceColorMap = ServiceColor.buildServiceColorMap(
                catalog: svc.services,
                storeMap: svc.categoryBaseColors
            )

            state = .loaded(Data(
                reservations: all,
                customersById: customersById,
                assigneesById: assigneesById,
                serviceColorMap: serviceColorMap,
                services: svc.services,
                history: res.history ?? []
            ))
            detailData = DetailData(reservations: all, customersById: customersById, assigneesById: assigneesById,
                                    services: svc.services, serviceColorMap: serviceColorMap, history: res.history ?? [])
            // 예약 알림을 지금 예약에 맞춘다 — 추가·변경·취소 뒤 reload 도 여기를 지난다
            await ReminderScheduler.shared.sync(reservations: res.reservations, customerNames: customersById.mapValues(\.name))
        } catch {
            state = .failed((error as? APIError)?.errorDescription ?? error.localizedDescription)
        }
    }
}
