import Foundation
import Observation

@MainActor
@Observable
final class CustomersViewModel {
    struct Data {
        /// 이름순(`sortedByName`) — 만들 때 한 번 정렬한다. 로케일 비교라 고객 3,000명이면
        /// 한 번에 30ms 넘게 걸려, 검색 글자마다 도는 `filterResult` 에서 정렬하면 타이핑이 끊긴다.
        var customers: [Customer]
        var reservationsByCustomer: [Int: [Reservation]]
        /// 담당자 id → 담당자. 예약 이력 행의 이름·색과 예약 상세에 쓴다.
        var assigneesById: [Int: Assignee]
        /// 서비스명 → hex(웹 `SERVICE_COLOR_MAP`). 예약 이력의 시술 칩 색.
        var serviceColorMap: [String: String]
        /// 고객별 집계 — 로드 시점에 한 번 만든다. 목록 body는 검색 타이핑마다 재평가되므로
        /// 여기서 계산하면 매 글자마다 전체 예약을 다시 훑게 된다.
        var statsByCustomer: [Int: CustomerStats.Summary]
        /// 집계 기준이 된 매장 기준(KST) 날짜.
        var today: String

        init(customers: [Customer], reservationsByCustomer: [Int: [Reservation]], assigneesById: [Int: Assignee],
             serviceColorMap: [String: String], statsByCustomer: [Int: CustomerStats.Summary], today: String) {
            self.customers = customers.sortedByName()
            self.reservationsByCustomer = reservationsByCustomer
            self.assigneesById = assigneesById
            self.serviceColorMap = serviceColorMap
            self.statsByCustomer = statsByCustomer
            self.today = today
        }
    }


    var state: Loadable<Data> = .idle
    var searchText = ""

    private let service: TASService

    init(service: TASService = TASService()) {
        self.service = service
    }

    struct FilterResult {
        var customers: [Customer]
        /// 검색어로 걸린 메모 태그(고객 id별) — 이름·전화가 아니라 메모 때문에 뜬 결과를
        /// 행에서 근거로 보여줄 때 쓴다(웹 `address.tsx`의 memoTags 매칭과 동일 규칙 — 초성 대상 아님).
        var matchedMemoTags: [Int: [CustomerMemoTag]]
    }

    /// 트림된 검색어 — 필터와 화면(하이라이트 등)이 같은 트림 규칙을 보게 한다. 각자 트림하면
    /// 규칙이 갈릴 때 "필터엔 걸리는데 하이라이트만 안 뜨는" 어긋남이 생긴다.
    var trimmedSearchQuery: String { searchText.trimmingCharacters(in: .whitespaces) }

    /// 필터링과 메모 매치 산출을 한 번에 한다 — 행마다 같은 매칭 규칙을 다시 구현하지 않는다
    /// (웹 코드리뷰에서 지적된 중복 계산과 같은 클래스, 여기서도 필터 계산 지점 한 곳으로 모은다).
    var filterResult: FilterResult {
        let all = state.value?.customers ?? []   // 이미 이름순(Data)
        let query = trimmedSearchQuery
        guard !query.isEmpty else { return FilterResult(customers: all, matchedMemoTags: [:]) }

        let digits = query.filter(\.isNumber)
        var tagsByCustomer: [Int: [CustomerMemoTag]] = [:]
        let filtered = all.filter { customer in
            let matchedTags = (customer.memoTags ?? []).filter { $0.text.localizedCaseInsensitiveContains(query) }
            if !matchedTags.isEmpty { tagsByCustomer[customer.id] = matchedTags }

            return customer.name.localizedCaseInsensitiveContains(query)
                || Chosung.matches(customer.name, query)
                || (!digits.isEmpty && customer.tel.contains(digits))
                || !matchedTags.isEmpty
        }

        return FilterResult(customers: filtered, matchedMemoTags: tagsByCustomer)
    }

    /// 다음 고객 정수 id(현재 최대 +1) — 신규 등록 폼용(웹 getNextNumericId).
    var nextCustomerId: Int { ((state.value?.customers.map(\.id).max()) ?? 0) + 1 }

    /// 고객별 집계(최근 시술 + 예약/취소/완료/노쇼) — 웹 `customerStats` 이식.
    var statsByCustomer: [Int: CustomerStats.Summary] { state.value?.statsByCustomer ?? [:] }

    var serviceColorMap: [String: String] { state.value?.serviceColorMap ?? [:] }

    /// 상세 레이어(`DetailSheet`)에 넘길 데이터 — 마지막으로 불러온 값(다시 불러오는 동안에도 남긴다).
    private(set) var detailData: DetailData?

    /// 다 불러올 때마다 늘어난다 — 펼친 행이 그 고객 예약을 다시 받는다.
    private(set) var revision = 0

    func load() async {
        // 다시 읽을 때는 목록을 그대로 둔다 — 펼친 행에서 태그·충전을 저장할 때마다 전체가 '불러오는 중'으로 깜빡이지 않게.
        if state.value == nil { state = .loading }
        do {
            // 고객(첫 방문일은 서버가 전 기간 예약으로 센 값) + 고객별 집계(건수·최근 시술) — 예약 전부는 받지 않는다.
            // 펼친 행의 예약은 펼칠 때 고객별로 받는다(`loadReservations`).
            async let customers = service.fetchCustomers()
            async let summaries = service.fetchCustomerSummaries()
            // 담당자도 색·이름 표시용이라 실패해도 고객 목록은 보여준다(색만 폴백).
            async let assignees = try? await service.fetchAssignees()
            // 서비스 카탈로그는 시술 칩 **색**에만 쓴다. /api/services가 실패했다고
            // 고객 목록까지 못 보여줄 이유는 없으므로 실패를 삼키고 색만 폴백시킨다.
            async let services = try? await service.fetchServices()
            let (cus, stats) = try await (customers, summaries)
            let svc = await services
            let asg = await assignees

            let today = KST.dayKey.string(from: Date())
            let assigneesById = Dictionary(
                (asg?.assignees ?? []).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let serviceColorMap = svc.map {
                ServiceColor.buildServiceColorMap(catalog: $0.services, storeMap: $0.categoryBaseColors)
            } ?? [:]
            catalog = svc?.services ?? []
            revision += 1
            detailData = DetailData(
                reservations: [],
                customersById: Dictionary(cus.customers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
                assigneesById: assigneesById,
                services: catalog,
                serviceColorMap: serviceColorMap,
                revision: revision
            )
            state = .loaded(Data(
                customers: cus.customers,
                reservationsByCustomer: state.value?.reservationsByCustomer ?? [:], // 다시 받는 동안 펼친 행이 비지 않게
                assigneesById: assigneesById,
                serviceColorMap: serviceColorMap,
                statsByCustomer: stats,
                today: today
            ))
        } catch {
            state = .failed((error as? APIError)?.errorDescription ?? error.localizedDescription)
        }
    }

    private var catalog: [ServiceItem] = []

    /// 펼친 행 예약을 처음 받기에 실패한 고객. 빈 목록('등록된 데이터가 없습니다') 대신 '다시 시도'를 보인다.
    private(set) var reservationLoadFailed: Set<Int> = []

    /// 펼친 행의 예약: 그 고객 전 기간을 받아 둔다(다시 불러오면 `revision` 이 바뀌어 다시 받는다).
    /// 받기 전엔 키가 없어 스피너. 처음 받기에 실패하면 `reservationLoadFailed`(다시 시도 = 이 함수를 다시 부른다).
    /// 이미 받은 목록은 실패로 지우지 않고, 취소는 아무것도 쓰지 않는다.
    func loadReservations(of customerId: Int) async {
        let rev = revision
        reservationLoadFailed.remove(customerId) // 다시 받는 동안은 스피너
        let list: [Reservation]
        do {
            list = try await service.fetchReservations(customerId: customerId)
        } catch {
            guard !Task.isCancelled, rev == revision else { return }
            if state.value?.reservationsByCustomer[customerId] == nil { reservationLoadFailed.insert(customerId) }
            return
        }
        guard rev == revision, var data = state.value else { return }
        data.reservationsByCustomer[customerId] = RevenueStats.withResolvedPrices(list, catalog: catalog)
        state = .loaded(data)
    }
}
