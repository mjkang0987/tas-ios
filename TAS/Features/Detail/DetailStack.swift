import SwiftUI

/// 상세 레이어가 쓰는 매장 데이터 — 캘린더·고객·매출 탭이 불러온 예약·고객·담당자·서비스.
/// 어느 탭에서 열든 같은 상세(변경·이력 포함)를 그리려고 한 모양으로 넘긴다.
/// 예약은 그 탭이 받은 만큼(캘린더는 받은 달, 매출은 기간)이라, 상세는 예약 단건·고객별 예약을 열 때 따로 받는다.
struct DetailData {
    var reservations: [Reservation]
    var customersById: [Int: Customer]
    var assigneesById: [Int: Assignee]
    var services: [ServiceItem]
    var serviceColorMap: [String: String]
    /// 탭이 다시 불러올 때마다 바뀐다 — 열린 상세가 단건·고객별 예약을 다시 받는다.
    var revision = 0

    func reservation(_ id: Int) -> Reservation? { reservations.first { $0.id == id } }
    func assignee(_ id: Int?) -> Assignee? { id.flatMap { assigneesById[$0] } }

    /// 재직 중 담당자(휴직·퇴직 제외), 이름 순 — 예약 변경 폼의 선택지.
    var activeAssignees: [Assignee] {
        assigneesById.values
            .filter { $0.status != .leave && $0.status != .retired }
            .sorted { $0.name < $1.name }
    }

    /// 다음 예약/고객 정수 id(max+1) — 웹 getNextNumericId.
    var nextReservationId: Int { (reservations.map(\.id).max() ?? 0) + 1 }
    var nextCustomerId: Int { (customersById.keys.max() ?? 0) + 1 }
}

/// 상세 레이어 하나 — 무엇을 그릴지. 데이터 대신 id 를 들고 있어, 다시 불러오면 바뀐 값으로 그린다.
enum DetailRoute: Hashable, Identifiable {
    case reservation(Int)
    case customer(Int)
    case editReservation(Int)
    case editCustomer(Int)

    var id: Self { self }

    var isForm: Bool {
        switch self {
        case .editReservation: return true
        // 고객 수정은 칸이 몇 개 안 돼 상세처럼 내용 높이만큼(웹 레이어 안 편집)
        case .reservation, .customer, .editCustomer: return false
        }
    }

    /// 바로 아래 레이어와 같은 것을 열면 새로 쌓지 않고 그리로 돌아간다(안드로이드 `DetailStack` 과 같은 동선 —
    /// 고객 → 예약 → 같은 고객 이름을 누르면 고객 상세가 두 겹이 되지 않는다).
    static func shouldReturn(opening next: DetailRoute, parent: DetailRoute?) -> Bool { next == parent }
}

/// 상세를 끝없이 쌓는다 — 예약 상세 고객명 → 고객 상세, 고객 상세 예약 → 예약 상세 → …
/// 레이어마다 다음 레이어를 시트로 올린다. 데이터는 부모가 다시 그릴 때마다 새 값으로 내려온다.
struct DetailSheet: View {
    let route: DetailRoute
    let data: DetailData
    /// 상태·결제·변경 뒤 탭의 데이터를 다시 읽는다.
    let reload: () async -> Void
    /// 바로 아래 레이어(없으면 맨 아래).
    var parent: DetailRoute? = nil
    /// 이 레이어가 변경 폼이면, 저장하고 다시 읽은 뒤 아래 예약 상세에 알린다(손님 안내 권하기).
    var onEditSaved: () -> Void = {}

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var next: DetailRoute?
    /// 상세가 알려준 내용 높이 — 웹 레이어처럼 내용만큼만 올라온다(아래가 비지 않게). 0 이면 아직 모름.
    @State private var fitHeight: CGFloat = 0
    @State private var editSaves = 0
    /// 이 예약의 보냄 표시가 이 기기에서 바뀐 횟수 — `data` 는 task 시작 때 값으로 굳어 있어 살아 있는 @State 로 센다
    @State private var noticeEdits = 0
    /// 이 레이어가 서버에서 받은 것(게스트는 기기 스냅샷에서 같은 값).
    @State private var fetched = Fetched()
    /// '다시 시도' 누른 횟수 — 바뀌면 다시 받는다.
    @State private var attempt = 0

    struct Fetched {
        /// 예약 단건 — 탭이 받은 범위 밖 예약(다른 달·고객 상세에서 연 지난 예약)도 연다.
        var reservation: Reservation?
        /// 그 예약의 변경 이력(최신순) — 상세를 열 때 그 예약 것만 받는다.
        var history: [ReservationHistoryEntry] = []
        /// 서버에 없다(404) 또는 받지 못했다 — 탭 데이터에도 없으면 '삭제된 예약'.
        var done = false
        /// 404 가 아닌 실패(네트워크 등) — '삭제된 예약' 대신 알리고 다시 시도하게 한다.
        var failed = false
        /// 고객 전 기간 예약 — 받기 전엔 nil(탭이 받은 만큼으로 그린다).
        var customerReservations: [Reservation]?
        /// 고객별 예약 수(병합 후보 카드) — 서버 고객 집계.
        var reservationCounts: [Int: Int]?

        /// 예약 상세 '변경 이력': 받은 적 있으면 그 값(다시 받다 실패해도 둔다), 못 받았으면 실패, 아니면 받는 중.
        var historyState: Loadable<[ReservationHistoryEntry]> {
            if done { return .loaded(history) }
            return failed ? .failed("변경 이력을 불러오지 못했습니다. 다시 시도해 주세요.") : .loading
        }
    }

    private var store: Store? { session.currentStore }

    /// 예약 레이어의 예약 — 탭 데이터(다시 불러온 값)가 있으면 그것, 없으면 받은 단건.
    private func reservation(_ id: Int) -> Reservation? { data.reservation(id) ?? fetched.reservation }

    /// 단건·고객별 예약을 받는다. 탭이 다시 불러오면(`revision`) 다시.
    private func fetch() async {
        let service = TASService()
        switch route {
        case .reservation(let id), .editReservation(let id):
            do {
                let seen = noticeEdits
                let r = try await service.fetchReservation(id: id)
                // 탭이 받아 둔 값보다 방금 받은 단건이 새것이다 — 다른 기기에서 남긴 보냄 표시를 탭 데이터에도 맞춘다(상세는 탭 데이터를 먼저 그린다).
                // 받는 사이 이 기기에서 표시가 바뀌었으면(보내기·취소) 이 응답이 더 낡았다 — 덮지 않는다
                if let cached = data.reservation(id), noticeEdits == seen, cached.noticeSent != r.reservation.noticeSent {
                    NotificationCenter.default.post(name: .reservationNoticeChanged, object: nil,
                                                    userInfo: ["id": id, "noticeSent": r.reservation.noticeSent as Any])
                }
                fetched.reservation = r.reservation
                fetched.history = r.history.sorted { $0.timestamp > $1.timestamp }
                fetched.failed = false
                fetched.done = true
            } catch {
                // 저장 뒤 다시 받느라 취소된 요청은 아무것도 쓰지 않는다(이전 값을 지우면 '삭제된 예약'이 깜빡인다)
                guard !Task.isCancelled else { return }
                if (error as? APIError) == .notFound {
                    fetched.reservation = nil
                    fetched.done = true
                } else {
                    fetched.failed = true
                }
            }
        case .customer(let id):
            async let list = try? service.fetchReservations(customerId: id)
            // 병합은 로그인 전용(게스트는 후보가 없다) — 게스트는 묻지 않는다
            async let summaries = session.isGuest ? nil : try? service.fetchCustomerSummaries()
            let (reservations, counts) = await (list, summaries)
            guard !Task.isCancelled else { return }
            if let reservations {
                fetched.customerReservations = RevenueStats.withResolvedPrices(reservations, catalog: data.services)
                fetched.failed = false
            } else {
                fetched.failed = true // 탭이 받은 일부로 통계를 그리지 않는다
            }
            if let counts { fetched.reservationCounts = counts.mapValues(\.total) }
        case .editCustomer:
            break
        }
    }

    /// 단건을 받지 못했다(404 아님) — 다시 시도.
    private var retryView: some View {
        VStack(spacing: 12) {
            Text("예약을 불러오지 못했습니다. 다시 시도해 주세요.").font(.tasMedium).foregroundStyle(.secondary)
            Button("다시 시도") { fetched.failed = false; attempt += 1 }
        }
        .frame(maxWidth: .infinity, minHeight: 160)
    }

    /// 단건을 받는 동안 — 탭 데이터에 없는 예약.
    private var loadingView: some View {
        ProgressView().frame(maxWidth: .infinity, minHeight: 160)
    }


    var body: some View {
        content
            // 웹 상세 레이어처럼 내용 높이만큼 올라와 뒤 화면이 보인다 — 끌어 올리면 전체. 수정 폼은 처음부터 전체.
            .environment(\.reportSheetHeight) { height in
                if !route.isForm, abs(height - fitHeight) > 1 { fitHeight = height }
            }
            .presentationDetents(route.isForm ? [.large] : [.fraction(0.6), .large])
            // SwiftUI 는 띄운 뒤 바뀐 높이를 시트에 반영하지 않는다(iOS 26 실측) — UIKit 시트에 직접 내용 높이 칸을 넣는다
            .background { if !route.isForm { SheetFitter(height: fitHeight) } }
            // iOS 26 은 낮은 높이 시트를 유리처럼 비춰 뒤 달력 글자가 겹친다 — 불투명 바탕으로 글자 대비를 지킨다
            .presentationBackground(Color(.systemBackground))
            .task(id: "\(route)|\(data.revision)|\(attempt)") { await fetch() }
            // 보냄 표시를 남기거나 지웠다 — 받은 단건(탭 데이터에 없는 예약)도 그 값으로
            .onReceive(NotificationCenter.default.publisher(for: .reservationNoticeChanged)) { note in
                guard let change = note.noticeChange else { return }
                switch route {
                case .reservation(let id), .editReservation(let id): if id == change.id { noticeEdits += 1 }
                default: break
                }
                guard fetched.reservation?.id == change.id else { return }
                fetched.reservation?.noticeSent = change.noticeSent
            }
            .tasSheet(item: $next) { nextRoute in
                DetailSheet(route: nextRoute, data: data, reload: reload, parent: route, onEditSaved: { editSaves += 1 })
            }
    }

    private func open(_ nextRoute: DetailRoute) {
        if DetailRoute.shouldReturn(opening: nextRoute, parent: parent) {
            dismiss()
        } else {
            next = nextRoute
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .reservation(let id):
            if let reservation = reservation(id) {
                let customer = data.customersById[reservation.customerId]
                ReservationDetailView(
                    reservation: reservation,
                    customer: customer,
                    assignee: data.assignee(reservation.assigneeId),
                    serviceColorMap: data.serviceColorMap,
                    isNewCustomer: customer?.isNewCustomerVisit(on: reservation.date) ?? false,
                    service: TASService(),
                    onChanged: reload,
                    onEdit: { open(.editReservation($0.id)) },
                    history: fetched.historyState,
                    onRetryHistory: { fetched.failed = false; attempt += 1 },
                    assigneeName: { data.assignee($0)?.name ?? "미지정" },
                    pointRate: store?.effectivePointRate ?? 0,
                    onCustomerTap: { open(.customer($0)) },
                    editSaves: editSaves
                )
            } else if fetched.done {
                gone("삭제된 예약입니다")
            } else if fetched.failed {
                retryView
            } else {
                loadingView
            }

        case .customer(let id):
            if data.customersById[id] != nil, fetched.failed, fetched.customerReservations == nil {
                retryView
            } else if let customer = data.customersById[id] {
                let today = KST.dayKey.string(from: Date())
                // 고객 전 기간: 받기 전엔 nil(스피너). 탭 데이터로 먼저 그리면 받은 달만이라 '(1)', 고객 탭은 예약이 비어 '(0)'으로 깜빡인다.
                let reservations = fetched.customerReservations
                CustomerDetailView(
                    customer: customer,
                    stats: reservations.map { CustomerStats.summarize($0, today: today) },
                    reservations: reservations,
                    serviceColorMap: data.serviceColorMap,
                    onEdit: { open(.editCustomer($0.id)) },
                    pointsEnabled: store?.usePointSystem ?? false,
                    pointSettings: store?.pointSettings,
                    service: TASService(),
                    onChanged: reload,
                    // 게스트는 합치기 없음 — 웹 게스트와 같다(웹 병합은 서버 API 라 로컬에선 숨김, 지시자 2026-10-21·10-27)
                    // 병합 창 건수는 고객 집계를 받은 뒤에만(탭이 받은 달만으로 세면 틀린 건수가 보인다)
                    mergeCandidates: session.isGuest || fetched.reservationCounts == nil ? [] : data.customersById.values.filter { $0.id != id },
                    reservationCounts: fetched.reservationCounts ?? [:],
                    assigneesById: data.assigneesById,
                    onReservationTap: { open(.reservation($0.id)) }
                )
            } else {
                gone("삭제된 고객입니다")
            }

        case .editReservation(let id):
            if let reservation = reservation(id) {
                ReservationCreateView(
                    service: TASService(),
                    customers: Array(data.customersById.values),
                    assignees: data.activeAssignees,
                    catalog: data.services,
                    serviceColorMap: data.serviceColorMap,
                    pointRate: store?.effectivePointRate ?? 0,
                    initialDate: KST.dayKey.date(from: reservation.date) ?? Date(),
                    nextReservationId: data.nextReservationId,
                    nextCustomerId: data.nextCustomerId,
                    editing: reservation,
                    onSaved: { _ in Task { await reload(); onEditSaved() } }
                )
            } else if fetched.done {
                gone("삭제된 예약입니다")
            } else if fetched.failed {
                retryView
            } else {
                loadingView
            }

        case .editCustomer(let id):
            if let customer = data.customersById[id] {
                CustomerFormView(service: TASService(), editing: customer, onSaved: reload)
            } else {
                gone("삭제된 고객입니다")
            }
        }
    }

    private func gone(_ message: String) -> some View {
        NavigationStack {
            ContentUnavailableView(message, systemImage: "tray")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } }
                }
        }
    }
}

/// 상세 시트가 내용만큼 올라오게 — 상세 화면이 (본문 + 아래 버튼 줄 + 머리) 높이를 시트에 알린다.
/// 프리퍼런스는 안쪽 NavigationStack 에서 끊겨 환경값(알림 함수)으로 내려준다.
extension EnvironmentValues {
    @Entry var reportSheetHeight: (CGFloat) -> Void = { _ in }
}

extension View {
    /// [content]·[bottomBar] 는 재어 둔 높이, 머리(끌기 손잡이 + `layerHeader`)는 글자 크기만 따라 같다.
    /// 홈 표시줄 자리는 더하지 않는다 — UIKit 시트 높이 칸은 아래 안전 영역을 뺀 값이다.
    func reportsSheetHeight(content: CGFloat, bottomBar: CGFloat = 0) -> some View {
        modifier(SheetHeightReporter(measured: content > 0 ? content + bottomBar : 0))
    }
}

private struct SheetHeightReporter: ViewModifier {
    let measured: CGFloat
    /// 시트 머리 — 끌기 손잡이 자리 + `layerHeader` 줄(실측 46). 머리 버튼 글자(.footnote)를 따라 커진다.
    @ScaledMetric(relativeTo: .footnote) private var header: CGFloat = 46
    @Environment(\.reportSheetHeight) private var report
    func body(content: Content) -> some View {
        content.onChange(of: measured > 0 ? measured + header : 0, initial: true) { _, value in if value > 0 { report(value) } }
    }
}

/// 시트를 내용 높이 칸 + 전체 칸으로 — 사장님이 끌어 올려 전체로 본 뒤엔 그대로 둔다.
/// 키보드가 뜨면 전체로 올린다(낮은 칸이면 키보드가 아래 입력칸을 덮는다).
private struct SheetFitter: UIViewControllerRepresentable {
    let height: CGFloat

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.height = height
        DispatchQueue.main.async { controller.apply() }
    }

    final class Controller: UIViewController {
        var height: CGFloat = 0
        private let fit = UISheetPresentationController.Detent.Identifier("fit")

        override func viewDidLoad() {
            super.viewDidLoad()
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow),
                                                   name: UIResponder.keyboardWillShowNotification, object: nil)
        }

        func apply() {
            guard height > 0, let sheet = sheetPresentationController else { return }
            let wasFull = sheet.selectedDetentIdentifier == .large
            let h = height
            sheet.animateChanges {
                sheet.detents = [.custom(identifier: fit) { context in min(h, context.maximumDetentValue) }, .large()]
                if !wasFull { sheet.selectedDetentIdentifier = fit }
            }
        }

        @objc private func keyboardWillShow() {
            // 이 시트가 맨 위에 떠 있을 때만(아래 깔린 시트는 그대로)
            guard let sheet = sheetPresentationController, sheet.presentedViewController.presentedViewController == nil else { return }
            sheet.animateChanges { sheet.selectedDetentIdentifier = .large }
        }
    }
}
