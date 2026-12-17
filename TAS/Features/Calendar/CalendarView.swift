import SwiftUI

/// 메인 캘린더 — 일/주/월/년 뷰. 웹의 `/day`·`/week`·`/month`·`/year`에 대응.
struct CalendarView: View {
    enum Mode: String, CaseIterable { case day = "일", three = "3일", week = "주", month = "월", year = "년" }

    @Environment(SessionStore.self) private var session
    @Environment(ReminderScheduler.self) private var reminders
    @Environment(HeaderHub.self) private var hub
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 넓은 화면 왼쪽 메뉴 — 보기(일~연)는 메뉴가 바꾸므로 머리의 보기 탭은 휴대폰만(웹 MobileViewTabs)
    @Environment(\.webAside) private var webAside
    @State private var viewModel = CalendarViewModel()
    @State private var selectedDate = Date()
    @State private var selectedAssigneeId: Int?
    @State private var mode: Mode = .day
    @State private var showDatePicker = false
    /// 월 목록 머리 '＋'로 연 등록의 날짜(그날로 연다) — 없으면 보고 있는 날짜.
    @State private var createDate: Date?
    @State private var activeSheet: ActiveSheet?
    /// 병합 추천 창 높이 — 창이 잰 값(처음엔 어림값). 병합 직후 잠깐 다른 내용이 떠도 그대로 둔다.
    @State private var mergeSheetHeight: CGFloat = 480
    /// 알림 종의 예약 요청 — 툴바 버튼의 `.task` 는 안 돌 때가 있어(UIKit 바 버튼 호스팅) 캘린더가 들고 읽는다.
    @State private var bookingRequests = BookingRequestsViewModel()
    /// 네이버 마스킹 이름 고객 병합 추천 — 웹은 머리(Header)가 어느 화면에서나 띄우고, 앱은 늘 살아 있는 캘린더가 맡는다.
    @State private var mergeQueue = MergeSuggestionQueue()
    /// 월 뷰에서 앞뒤 달 날짜를 누르면 아래 목록만 그날로 — 달력은 보던 달 그대로(안드로이드 `listDateKey`). nil 이면 선택한 날.
    @State private var monthListDate: Date?
    /// 달력 화면 폭 — 넓으면 월·연 목록을 오른쪽 기둥으로(`calendarAndList`).
    @State private var contentWidth: CGFloat = 0
    /// 오른쪽 기둥일 때 달력 칸의 보이는 높이 — 월 보기 줄이 이 높이를 나눠 채운다(웹 `1fr`).
    @State private var calendarHeight: CGFloat = 0
    private var listDate: Date { monthListDate ?? selectedDate }
    /// 네이버 예약 '지금 동기화' 요청 중 — 버튼이 돌고 다시 눌리지 않는다.
    @State private var isNaverSyncing = false

    /// 매장 적립률(%) — 판정은 `Store.effectivePointRate` 한 곳에서만 한다.
    private var pointRate: Int { session.currentStore?.effectivePointRate ?? 0 }

    /// 예약 상세/추가 시트를 하나의 `.sheet(item:)`로 통합
    /// (같은 뷰에 `.sheet` 여러 개를 붙이면 SwiftUI에서 충돌해 안 뜨는 버그를 회피).
    /// 예약 변경·고객 상세는 상세 위에 쌓인다(`DetailSheet`).
    private enum ActiveSheet: Identifiable {
        case detail(Int)          // 예약 id
        case customer(Int)        // 고객 id — 예약 카드의 고객명(웹 `onCustomerClick`)
        case create
        case notifications
        case mergeSuggestion
        case message(MessageTarget) // 새 예약 저장 뒤 토스트 '안내 보내기'
        case noticeList(String)     // 전날 안내 목록(그 날짜) — 알림·알림 종
        var id: String {
            switch self {
            case .detail(let id): return "detail-\(id)"
            case .customer(let id): return "customer-\(id)"
            case .create: return "create"
            case .notifications: return "notifications"
            case .mergeSuggestion: return "merge-suggestion"
            case .message(let target): return "message-\(target.reservationId)"
            case .noticeList(let date): return "notice-list-\(date)"
            }
        }
    }

    private var dateKey: String { KST.dayKey.string(from: selectedDate) }
    /// 새 예약 저장 뒤 띄운 '안내 보내기' 토스트 — 떠 있는 동안 병합 추천 창이 그 위를 덮지 않게, 탭을 떠나면 닫는다.
    @State private var offerToastId: UUID?
    private var isOfferToastShown: Bool { offerToastId != nil && session.toast?.id == offerToastId }
    /// 병합 추천 창의 두 고객 예약(고객별 조회).
    @State private var mergePairReservations: (pair: MergeSuggestion.Pair?, items: [Reservation]) = (nil, [])
    /// 두 고객 예약을 받지 못한 후보 — 0건으로 그리지 않고 다시 시도를 띄운다.
    @State private var mergePairFailed: MergeSuggestion.Pair?
    @State private var mergeRetry = 0
    /// 앱이 뒤로 갔다 돌아오면 보이는 달을 다시 받는다(웹 탭 복귀).
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false

    // MARK: - 병합 추천

    /// 다시 불러오는 동안(`state` 가 loading)에도 남는 마지막 데이터 — 병합 뒤 다시 읽는 사이 추천 창이 닫히지 않게.
    private var mergeCustomers: [Customer] { Array((viewModel.detailData?.customersById ?? [:]).values) }

    private var mergeSignature: String {
        session.isGuest ? "" : MergeSuggestionQueue.signature(mergeCustomers)
    }

    /// 큐의 지금 제안 — 병합·삭제로 두 고객 중 하나라도 사라졌으면 없는 것으로 본다(웹 `currentSuggestion`).
    private var currentMergePair: MergeSuggestion.Pair? {
        guard let pair = mergeQueue.current, let byId = viewModel.detailData?.customersById,
              byId[pair.maskedId] != nil, byId[pair.candidateId] != nil else { return nil }
        return pair
    }

    /// 제안이 있고 다른 시트가 없으면 띄우고, 제안이 끝나면 닫는다.
    /// 병합 중엔 닫지 않는다 — 다시 불러오는 사이 합쳐진 고객이 빠져 잠깐 제안이 비어도 창이 깜빡이지 않게.
    private func syncMergeSheet() {
        if currentMergePair != nil {
            // 앱 맨 위 토스트는 시트 아래에 깔린다 — 안내 제안이 사라진 뒤에 띄운다
            if activeSheet == nil, !isOfferToastShown { activeSheet = .mergeSuggestion }
        } else if case .mergeSuggestion = activeSheet, !mergeQueue.isMerging {
            activeSheet = nil
            // 창 안에 걸린 알림('병합 완료' 등)은 창과 함께 사라지지 않게 앱 맨 위로 옮긴다
            if let toast = mergeQueue.toast { session.toast = toast; mergeQueue.toast = nil }
        }
    }

    private var mergeSuggestionSheet: some View {
        Group { mergeSuggestionContent }
            .toast(Binding(get: { mergeQueue.toast }, set: { mergeQueue.toast = $0 }))
            // 내용만큼만 띄운다(웹 가운데 작은 창). 아주 큰 글자면 시스템이 화면 높이에서 자르고 본문은 스크롤, 버튼 줄은 늘 보인다
            .presentationDetents([.height(mergeSheetHeight)])
            .presentationBackground(Color(.systemBackground)) // 낮은 창 유리 비침 막기(DetailStack 과 같은 이유)
    }

    @ViewBuilder private var mergeSuggestionContent: some View {
        if let pair = currentMergePair, let data = viewModel.detailData,
           let masked = data.customersById[pair.maskedId], let target = data.customersById[pair.candidateId],
           mergePairReservations.pair == pair {
            let ids = [masked.id, target.id]
            // 두 고객의 전 기간 예약 — 캘린더는 받은 달만 들고 있어 따로 받는다(받은 뒤에만 그린다, 0건으로 오해하지 않게)
            let pairReservations = mergePairReservations.items
            CustomerMergePicker(
                source: masked,
                reservationCounts: Dictionary(uniqueKeysWithValues: ids.map { id in (id, pairReservations.filter { $0.customerId == id }.count) }),
                suggestion: .init(
                    target: target,
                    latestReservations: Dictionary(uniqueKeysWithValues: ids.compactMap { id in
                        MergeSuggestion.latestReservation(of: id, in: pairReservations).map { (id, $0) }
                    }),
                    isMerging: mergeQueue.isMerging,
                    onSkip: { mergeQueue.skip(pair) },
                    onMerge: { Task { await mergeQueue.merge(pair) { await viewModel.reload() } } },
                    onClose: { mergeQueue.dismiss() },
                    onHeight: { if abs($0 - mergeSheetHeight) > 1 { mergeSheetHeight = $0 } }
                )
            )
        } else if let pair = currentMergePair, mergePairFailed == pair {
            VStack(spacing: 12) {
                Text("예약을 불러오지 못했습니다. 다시 시도해 주세요.").font(.tasMedium).foregroundStyle(.secondary)
                HStack {
                    Button("닫기") { mergeQueue.dismiss() }
                    Button("다시 시도") { mergePairFailed = nil; mergeRetry += 1 }
                }
            }
            .padding()
        } else {
            // 두 고객 예약을 받는 중, 또는 병합 직후 다시 감지하기 전 한순간 — 빈 시트 대신
            ProgressView()
        }
    }

    /// 새 예약 저장 직후 확정 안내를 권한다(웹 `addReservation` 뒤 `offerReservationMessage(id, 'confirm', '예약을 저장했어요')`).
    /// 다시 읽은 값으로 본다 — 저장 사이 다른 기기에서 취소·삭제됐으면 권하지 않는다.
    private func offerConfirmMessage(_ created: Reservation) async {
        // 다른 달에 만든 예약이면 그 달을 받은 뒤에 본다(받은 달만 들고 있다)
        try? await viewModel.ensureMonths([CalendarViewModel.month(of: created.date)])
        guard let data = viewModel.detailData, let reservation = data.reservation(created.id),
              MessageTemplate.shouldOfferConfirmOnCreate(reservation, customer: data.customersById[reservation.customerId],
                                                         today: KST.dayKey.string(from: Date())) else { return }
        session.toast = .messageOffer(.confirm, customer: data.customersById[reservation.customerId], text: "예약을 저장했어요") {
            activeSheet = .message(MessageTarget(reservationId: reservation.id, kind: .confirm))
        }
        offerToastId = session.toast?.id
    }

    // MARK: - 네이버 예약 동기화

    private var showsNaverSync: Bool {
        NaverSync.showsButton(role: session.user?.role, store: session.currentStore, gmailConnected: session.gmailConnected)
    }

    /// Gmail 연결 상태를 아직 모르고 물어도 되는 계정이면 true — 캘린더 진입·로그인 때 한 번 묻는다.
    private var needsGmailStatus: Bool {
        NaverSync.canCheckStatus(role: session.user?.role, store: session.currentStore) && session.gmailConnected == nil
    }

    /// 기다리는 사이 로그아웃·다른 계정(매장) 로그인이 끼었는지 보는 열쇠.
    private var accountKey: String? { session.user.map { "\($0.id)/\($0.storeId)" } }

    private func loadGmailStatus() async {
        guard needsGmailStatus, let key = accountKey else { return }
        // 실패하면 모르는 채로 둔다(버튼 숨김) — 누른 게 아니라 알릴 일이 없고, 다음 로그인 때 다시 묻는다
        guard let connected = try? await TASService().fetchGmailConnected(), accountKey == key else { return }
        session.gmailConnected = connected
    }

    /// 웹 설정 '지금 동기화'(POST /api/naver-booking-sync) — 결과는 늘 토스트, 바뀐 게 있으면 예약을 다시 읽는다.
    private func syncNaver() async {
        guard !isNaverSyncing else { return }
        isNaverSyncing = true
        defer { isNaverSyncing = false }
        let key = accountKey
        do {
            let result = try await TASService().syncNaverBookings()
            guard accountKey == key else { return } // 다른 계정의 결과를 지금 계정에 붙이지 않는다
            if result.error == "gmail_not_connected" { session.gmailConnected = false }
            session.toast = NaverSync.toast(for: result)
            if result.hasChanges { await viewModel.reload() }
        } catch {
            guard accountKey == key else { return }
            session.toast = NaverSync.failureToast
        }
    }

    private var naverSyncButton: some View {
        Button { Task { await syncNaver() } } label: {
            Group {
                if isNaverSyncing {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.tasHeaderIcon)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(isNaverSyncing)
        .accessibilityLabel("네이버 예약 동기화")
        .accessibilityValue(isNaverSyncing ? "동기화 중" : "")
    }

    /// 해당 날짜의 휴무 종류(임시 휴업일 / 정기 휴무). 매장 정보가 없으면 nil.
    private func closedKind(_ key: String) -> StoreClosedKind? {
        session.currentStore?.closedKind(on: key)
    }

    /// 요청함은 공개 예약 페이지에서만 생기므로 온라인예약을 켠 **로그인** 매장에서만 노출한다
    /// (웹 `BookingRequestNotification`의 `useOnlineBooking` 게이트 + 게스트 서버기능 차단 규칙).
    private var showsBookingRequests: Bool {
        !session.isGuest && session.currentStore?.useOnlineBooking == true
    }

    var body: some View {
        NavigationStack {
            // 머리는 불러오는 중·실패에도 남긴다(종·날짜 이동) — 툴바였을 때와 같다
            VStack(spacing: 0) {
                calendarHeader
                LoadableView(state: viewModel.state, loadingText: "예약 불러오는 중…") { _ in
                    switch mode {
                    case .day: dayList
                    case .three: threeList
                    case .week: weekList
                    case .month: monthView
                    case .year: yearView
                    }
                }
                .frame(maxHeight: .infinity)
                // 아직 안 받은 달로 넘어갔다 — 빈 날로 오해하지 않게 받는 동안 표시
                .overlay(alignment: .top) {
                    if viewModel.isLoadingVisibleMonths {
                        ProgressView().padding(8)
                            .background(Color(.systemBackground), in: Capsule())
                            .padding(.top, 8)
                            .accessibilityLabel("예약 불러오는 중")
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
            // 머리는 화면 안에 그린다(웹 `Header` 세 줄) — iOS 26 툴바는 버튼을 유리 알약에 담고 좁으면 ⋯ 로 접어 웹과 달라진다
            .toolbar(.hidden, for: .navigationBar)
            // 다른 시트가 닫히면 기다리던 병합 추천을 띄운다
            .tasSheet(item: $activeSheet, onDismiss: syncMergeSheet) { sheet in
                switch sheet {
                case .detail(let id):
                    if let data = viewModel.detailData {
                        DetailSheet(route: .reservation(id), data: data, reload: { await viewModel.reload() })
                    }
                case .customer(let id):
                    if let data = viewModel.detailData {
                        DetailSheet(route: .customer(id), data: data, reload: { await viewModel.reload() })
                    }
                case .notifications:
                    NotificationCenterView(
                        requests: showsBookingRequests ? bookingRequests : nil,
                        reservations: viewModel.allReservations,
                        customersById: viewModel.state.value?.customersById ?? [:],
                        assigneesById: viewModel.state.value?.assigneesById ?? [:],
                        onApplied: { await viewModel.reload() },
                        // 시트를 상세로 바꿔 띄운다(같은 `.tasSheet(item:)` — 알림을 닫고 상세가 올라온다).
                        // 받은 달에 없는 예약(불러온 뒤 들어온 요청·다른 달)은 상세가 단건으로 받아 연다.
                        onOpen: { id in activeSheet = .detail(id) },
                        noticeAlerts: session.currentStore?.noticeAlerts ?? .default,
                        onOpenNoticeList: { date in activeSheet = .noticeList(date) }
                    )
                case .mergeSuggestion:
                    mergeSuggestionSheet
                case .create:
                    ReservationCreateView(
                        service: TASService(),
                        customers: viewModel.customers,
                        assignees: viewModel.activeAssignees,
                        catalog: viewModel.serviceCatalog,
                        serviceColorMap: viewModel.serviceColorMap,
                        pointRate: pointRate,
                        initialDate: createDate ?? selectedDate,
                        nextReservationId: viewModel.nextReservationId,
                        nextCustomerId: viewModel.nextCustomerId,
                        onSaved: { created in
                            Task {
                                await viewModel.reload()
                                if let created { await offerConfirmMessage(created) }
                            }
                        }
                    )
                case .noticeList(let date):
                    NoticeListView(date: date, viewModel: viewModel).environment(session)
                case .message(let target):
                    if let data = viewModel.detailData, let reservation = data.reservation(target.reservationId) {
                        ReservationMessageSheet(reservation: reservation, customer: data.customersById[reservation.customerId],
                                                assigneeName: reservation.assigneeId.flatMap { data.assigneesById[$0] }?.name,
                                                initialKind: target.kind, store: session.currentStore)
                            .environment(session)
                    } else {
                        // 다시 읽은 목록에도 없다(다른 직원이 지웠거나 다시 읽기 실패) — 빈 창 대신 알리고 닫게 한다
                        Text("예약을 찾지 못했어요. 캘린더를 새로 고친 뒤 다시 시도해 주세요.")
                            .font(.tasMedium).foregroundStyle(.secondary).padding()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .layerHeader("안내 보내기", onClose: { activeSheet = nil })
                    }
                }
            }
        }
        .task { await viewModel.load() }
        .onReceive(NotificationCenter.default.publisher(for: .reservationNoticeChanged)) { note in
            if let change = note.noticeChange { viewModel.applyNotice(change) }
        }
        // 보이는 달 ±1 + 오늘 달 — 받은 달은 다시 안 받고, 달을 넘기면 안 받은 달만
        .task(id: visibleMonths) { await viewModel.setVisibleMonths(visibleMonths) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { wasInBackground = true }
            if phase == .active, wasInBackground {
                wasInBackground = false
                Task { await viewModel.reloadVisibleMonths() }
            }
        }
        .onChange(of: viewModel.monthLoadError) { _, message in
            guard let message else { return }
            session.toast = Toast(text: message, kind: .error)
            viewModel.monthLoadError = nil
        }
        .task(id: "\(String(describing: currentMergePair))|\(mergeRetry)") {
            guard let pair = currentMergePair else { return }
            async let a = try? TASService().fetchReservations(customerId: pair.maskedId)
            async let b = try? TASService().fetchReservations(customerId: pair.candidateId)
            let (left, right) = await (a, b)
            guard !Task.isCancelled, pair == currentMergePair else { return } // 다른 후보로 넘어갔다
            guard let left, let right else { mergePairFailed = pair; return }
            mergePairReservations = (pair, left + right)
        }
        .task(id: needsGmailStatus) { await loadGmailStatus() }
        // 고객 id·이름·연락처가 바뀔 때마다 다시 감지(웹 signature). 게스트는 서버 기능이라 띄우지 않는다.
        .task(id: mergeSignature) {
            guard !session.isGuest else { return }
            mergeQueue.showToastOutside = { session.toast = $0 }
            await mergeQueue.refresh(customers: mergeCustomers)
        }
        .onChange(of: currentMergePair) { _, _ in syncMergeSheet() }
        .onChange(of: mergeQueue.isMerging) { _, _ in syncMergeSheet() }
        .onChange(of: session.toast?.id) { _, _ in syncMergeSheet() }
        // 토스트는 앱 맨 위라 다른 탭에서도 보인다 — 거기서 누르면 보이지 않는 캘린더에 창이 걸리니 닫는다
        .onDisappear { if isOfferToastShown { session.toast = nil } }
        .task(id: showsBookingRequests) { if showsBookingRequests { await bookingRequests.load() } }
        // 날짜를 옮기거나(이전·다음·오늘·날짜 선택) 뷰를 바꾸면 앞뒤 달 목록 고르기는 풀린다
        .onChange(of: selectedDate) { _, _ in monthListDate = nil }
        .onChange(of: mode) { _, _ in monthListDate = nil }
        // 기본 달력에서 날을 고르면 닫는다(웹 네이티브 date input 과 같이)
        .onChange(of: selectedDate) { _, _ in showDatePicker = false }
        // 예약 알림을 눌러 들어오면 그 예약 상세 — 아직 불러오는 중이면 다 불러온 뒤에 연다
        .onChange(of: reminders.pendingReservationId, initial: true) { _, _ in openPendingReminder() }
        .onChange(of: viewModel.state.value?.reservations.count) { _, _ in openPendingReminder() }
        // 전날 안내 알림을 눌러 들어오면 그 날 목록 — 아직 불러오는 중이면 다 불러온 뒤에 연다
        .onChange(of: reminders.pendingNoticeDate, initial: true) { _, _ in openPendingNoticeList() }
        // 다른 탭 머리의 종 — 알림 센터는 여기서 연다
        .onChange(of: hub.pending, initial: true) { _, action in
            switch action {
            case .notifications:
                hub.pending = nil
                activeSheet = .notifications
            // 넓은 화면 왼쪽 메뉴 — 웹 Aside 처럼 보기를 바꾸면 오늘로
            case .calendarMode(let next):
                hub.pending = nil
                mode = next
                selectedDate = Date()
            case .createReservation:
                // 담당자·서비스 목록이 있어야 연다 — 불러오는 중이면 남겨 두었다가 다 불러온 뒤에 연다
                guard viewModel.state.value != nil else { return }
                hub.pending = nil
                createDate = nil
                activeSheet = .create
            default: break
            }
        }
        .onChange(of: viewModel.state.value != nil) { _, loaded in
            openPendingNoticeList()
            if loaded, hub.pending == .createReservation {
                hub.pending = nil
                createDate = nil
                activeSheet = .create
            }
        }
        // 불러오기에 실패하면 남은 '예약추가'는 버린다(다시 불러온 뒤 갑자기 열리지 않게)
        .onChange(of: viewModel.state.errorMessage) { _, message in
            if message != nil, hub.pending == .createReservation { hub.pending = nil }
        }
        .onChange(of: mode, initial: true) { _, mode in hub.calendarMode = mode }
        // 다른 탭 머리의 종도 같은 표시 — 예약·요청이 바뀌면 바로, 그 밖엔 1분마다 다시 센다(곧 시작은 시간이 지나며 바뀜)
        .task(id: bellInputs) {
            while !Task.isCancelled {
                let soon = UpcomingReservations.compute(viewModel.allReservations, now: Date()).soon.count
                let indicator = UpcomingReservations.bellIndicator(todo: showsBookingRequests ? bookingRequests.pendingCount : 0, soon: soon)
                hub.bellCount = indicator.count
                hub.bellDot = indicator.dot
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private var bellInputs: [Int] {
        [viewModel.allReservations.hashValue, showsBookingRequests ? bookingRequests.pendingCount : 0]
    }

    private func openPendingNoticeList() {
        guard let date = reminders.pendingNoticeDate, viewModel.state.value != nil else { return }
        reminders.pendingNoticeDate = nil
        activeSheet = .noticeList(date)
    }

    private func openPendingReminder() {
        guard let id = reminders.pendingReservationId, viewModel.state.value != nil else { return }
        reminders.pendingReservationId = nil
        Task {
            // 받은 달에 없으면 단건으로 — 그사이 지워진 예약이면 아무것도 열지 않는다
            guard let reservation = await viewModel.findReservation(id) else { return }
            if let day = KST.dayKey.date(from: reservation.date) { selectedDate = day }
            activeSheet = .detail(reservation.id)
        }
    }

    /// 지금 화면이 보는 달 — 일·월·연은 그 달, 주·3일은 걸친 달, 월 목록이 고른 이웃 날의 달(웹 `visibleMonths`).
    private var visibleMonths: [String] {
        let keys: [String]
        switch mode {
        case .day, .year: keys = [dateKey]
        case .three: keys = threeDayKeys
        case .week: keys = weekDayKeys
        case .month: keys = [dateKey, KST.dayKey.string(from: listDate)]
        }
        return Array(Set(keys.map(CalendarViewModel.month(of:)))).sorted()
    }

    // MARK: - 머리 (웹 `Header` 휴대폰: ① 오늘·‹·›·날짜 제목·'＋ 예약' ② 담당자 고르기·종·돋보기 ③ 일~년 탭)

    private var calendarHeader: some View {
        VStack(spacing: 8) {
            // 넓으면(웹 641px 이상) ①② 한 줄, 휴대폰은 두 줄, 접근성 큰 글자는 날짜 제목을 따로 한 줄
            if dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 4) { periodButtons; Spacer(minLength: 4); addButton }
                headingButton.frame(maxWidth: .infinity, alignment: .leading)
                filterRow
            } else if contentWidth >= 641 {
                HStack(spacing: 8) { navRow; filterRow }
            } else {
                navRow
                filterRow
            }
            if webAside == nil { modePicker }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .background(Color(.systemBackground))
        .overlay(alignment: .bottom) { Rectangle().fill(Color.dividerLine).frame(height: 1) }
    }

    private var navRow: some View {
        HStack(spacing: 4) {
            AsideToggleButton()
            periodButtons
            Spacer(minLength: 4)
            headingButton   // 자리가 모자라면 제목 글자가 줄어든다(minimumScaleFactor), 버튼들은 제 크기
            Spacer(minLength: 4)
            addButton
        }
    }

    /// 담당자 고르기(테두리 칸) · 종 · 돋보기 — 종·돋보기는 다른 탭 머리(`tabHeader`)와 같은 자리·같은 동작.
    private var filterRow: some View {
        HStack(spacing: 4) {
            if !viewModel.assignees.isEmpty {
                SelectMenu(title: session.labels.assignee, value: selectedAssigneeName) {
                    Picker(session.labels.assignee, selection: $selectedAssigneeId) {
                        Text("전체보기").tag(Int?.none)
                        ForEach(viewModel.assignees) { assignee in
                            Text(assignee.name).tag(Int?.some(assignee.id))
                        }
                    }
                }
                .font(.tasBody)
                .padding(.horizontal, 10)
                .fixedSize()
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.borderLine))
                .frame(minHeight: 44)
            }
            Spacer(minLength: 0)
            if showsNaverSync { naverSyncButton }
            NotificationBellButton(count: hub.bellCount, dot: hub.bellDot) { activeSheet = .notifications }
                .frame(minWidth: 44, minHeight: 44)
            Button { hub.pending = .search } label: {
                Image(systemName: "magnifyingglass").font(.tasHeaderIcon).frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("고객검색")
        }
        .foregroundStyle(Color.textPrimary)
    }

    private var selectedAssigneeName: String {
        selectedAssigneeId.flatMap { viewModel.assignee($0)?.name } ?? "전체보기"
    }

    private var addButton: some View {
        AddPillButton(title: "예약") { createDate = nil; activeSheet = .create }
            .disabled(viewModel.state.value == nil)
            .fixedSize()
    }

    /// 웹 `CalendarDirection` — '오늘' 테두리 알약 + ‹ › 테두리 32 네모. 누르는 자리는 44.
    /// '오늘'은 어느 뷰든 오늘이 든 칸으로 간다(늘 누를 수 있다).
    @ViewBuilder private var periodButtons: some View {
        Button { selectedDate = Date() } label: {
            Text("오늘").font(.tasBody).fixedSize()
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .overlay(Capsule().strokeBorder(Color.borderLine))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(Color.textPrimary)
        periodArrow("chevron.left", label: "이전") { shiftPeriod(-1) }
        periodArrow("chevron.right", label: "다음") { shiftPeriod(1) }
    }

    private func periodArrow(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .overlay(Capsule().strokeBorder(Color.borderLine))
                .frame(minWidth: 40, minHeight: 44)
                .expandedTapArea(vertical: 0, horizontal: 2) // 옆 화살표와 4 떨어져 좌우 2씩이면 44
        }
        .foregroundStyle(Color.textPrimary)
        .accessibilityLabel(label)
    }

    /// 웹 `CalendarHeading` — 회색 알약 '2026 / 12 / 3 ⌄'. 누르면 기본 달력(웹은 네이티브 date input).
    private var headingButton: some View {
        Button { showDatePicker = true } label: {
            HStack(spacing: 4) {
                // 걸친 주('2025 / 12 - 2026 / 1')처럼 길면 줄여 한 줄에 — 웹도 한 단계 작은 글자로 내린다
                Text(Self.headingLabel(mode: mode, selected: selectedDate, range: headingRange))
                    .font(.tasLarge.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.textTertiary)
            }
            .padding(.leading, 10)
            .padding(.trailing, 6)
            .frame(minHeight: 32)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .foregroundStyle(Color.textPrimary)
        .accessibilityLabel("날짜 선택")
        .accessibilityValue(Self.headingLabel(mode: mode, selected: selectedDate, range: headingRange))
        .popover(isPresented: $showDatePicker) {
            DatePicker("날짜", selection: $selectedDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.popover)
        }
    }

    /// 3일·주는 칸을 그리는 것과 같은 날짜 범위로 제목을 낸다(웹 `getRangeDates`).
    private var headingRange: [String] {
        switch mode {
        case .three: return threeDayKeys
        case .week: return weekDayKeys
        default: return []
        }
    }

    /// 웹 `CalendarHeading` 글자 — 일 '2026 / 12 / 3', 월 '2026 / 12', 3일·주 '2026 / 12' 또는 달을 걸치면
    /// '2026 / 11 - 12', 해를 걸치면 '2025 / 12 - 2026 / 1', 년 '2026'.
    static func headingLabel(mode: Mode, selected: Date, range: [String]) -> String {
        let c = KST.calendar.dateComponents([.year, .month, .day], from: selected)
        let y = c.year ?? 0, m = c.month ?? 0
        switch mode {
        case .year: return "\(y)"
        case .day: return "\(y) / \(m) / \(c.day ?? 0)"
        case .month: return "\(y) / \(m)"
        case .three, .week:
            guard let first = range.first.flatMap({ KST.dayKey.date(from: $0) }),
                  let last = range.last.flatMap({ KST.dayKey.date(from: $0) }) else { return "\(y) / \(m)" }
            let a = KST.calendar.dateComponents([.year, .month], from: first)
            let b = KST.calendar.dateComponents([.year, .month], from: last)
            if a.year != b.year { return "\(a.year ?? 0) / \(a.month ?? 0) - \(b.year ?? 0) / \(b.month ?? 0)" }
            if a.month != b.month { return "\(y) / \(a.month ?? 0) - \(b.month ?? 0)" }
            return "\(y) / \(a.month ?? 0)"
        }
    }

    private var modePicker: some View {
        Picker("보기", selection: $mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - 월(Month) 뷰

    private var gridColumns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 4), count: 7) }

    @ViewBuilder private var monthView: some View {
        let cal = KST.calendar
        let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: selectedDate)) ?? selectedDate
        let month = cal.component(.month, from: firstOfMonth)
        let dates = Self.monthGridDates(firstOfMonth)
        let cellHeight = monthCellHeight(rows: max(1, dates.count / 7))

        calendarAndList {
            LazyVGrid(columns: gridColumns, spacing: 4) {
                ForEach(Array(KST.calendarWeekdayLabels.enumerated()), id: \.offset) { i, s in
                    Text(s)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(i == 0 || i == 6 ? Color.textSecondary : Color.textPrimary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 12)

            LazyVGrid(columns: gridColumns, spacing: 4) {
                ForEach(dates, id: \.self) { date in
                    let key = KST.dayKey.string(from: date)
                    monthDayCell(date: date, key: key,
                                 inMonth: cal.component(.month, from: date) == month,
                                 isToday: cal.isDateInToday(date),
                                 isSelected: cal.isDate(date, inSameDayAs: listDate),
                                 minHeight: cellHeight)
                        .storeClosed(closedKind(key))
                }
            }
            .padding(.horizontal, 12)
        } list: {
            selectedDayList   // 선택 날짜 예약 리스트
        }
    }

    /// 웹 `ReservationListSection` 배치 — 641pt 이상이면 목록을 달력 오른쪽 기둥(폭 30%, 200~280pt, 따로 스크롤),
    /// 그보다 좁으면 달력 밑. 가로 iPad 에서 목록이 달력 밑에 깔리면 세로가 모자라 몇 건 안 보인다.
    @ViewBuilder private func calendarAndList<C: View, L: View>(@ViewBuilder calendar: () -> C,
                                                                @ViewBuilder list: () -> L) -> some View {
        if contentWidth >= 641 {
            HStack(spacing: 0) {
                ScrollView { VStack(spacing: 8) { calendar() }.padding(.bottom, 16) }
                    .frame(maxWidth: .infinity)   // 남는 폭은 달력이 — 안 주면 둘이 가운데로 몰린다
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { calendarHeight = $0 }
                Divider()
                list().frame(width: min(max(contentWidth * 0.3, 200), 280))
            }
        } else {
            VStack(spacing: 8) {
                calendar()
                Divider()
                list()
            }
        }
    }

    /// 월 보기 칸 높이 — 오른쪽 기둥이 있으면 줄이 남은 높이를 똑같이 나눈다(웹·안드로이드 `1fr`).
    /// 요일 줄·간격 몫(약 48pt)을 빼고 나눈다. 휴대폰 세로(기둥 없음)는 44 그대로.
    private func monthCellHeight(rows: Int) -> CGFloat {
        guard contentWidth >= 641, calendarHeight > 0 else { return 44 }
        let spare = calendarHeight - 48 - 4 * CGFloat(rows - 1)
        return max(44, (spare / CGFloat(rows)).rounded(.down))
    }

    /// 달력 칸 날짜 — 1일이 든 주의 일요일부터 말일이 든 주의 토요일까지(4~6주). 앞뒤 달 날짜도 채운다(웹 `Days`·안드로이드 `monthGrid`).
    static func monthGridDates(_ firstOfMonth: Date) -> [Date] {
        let cal = KST.calendar
        guard let days = cal.range(of: .day, in: .month, for: firstOfMonth)?.count,
              let last = cal.date(byAdding: .day, value: days - 1, to: firstOfMonth),
              let start = cal.dateInterval(of: .weekOfYear, for: firstOfMonth)?.start,
              let endWeek = cal.dateInterval(of: .weekOfYear, for: last)?.start else { return [] }
        let count = (cal.dateComponents([.day], from: start, to: endWeek).day ?? 0) + 7
        return (0..<count).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    /// 칸 하나 — 웹 `Num`·`ReservationList`(모바일 이름 1개): 예약 1건이면 고객명 태그(누르면 그 예약), 2건 이상이면 건수.
    /// 넓은 화면(641pt 이상)은 칸에 고객 이름을 모두 쌓는다(지시자 결정 — 웹 데스크톱 달력처럼).
    /// 앞뒤 달 날짜는 'M/D' 흐린 글자 — 누르면 아래 목록만 그날로.
    private func monthDayCell(date: Date, key: String, inMonth: Bool, isToday: Bool, isSelected: Bool,
                              minHeight: CGFloat = 44) -> some View {
        let cal = KST.calendar
        let items = viewModel.reservations(on: key, assigneeId: selectedAssigneeId)
        let day = cal.component(.day, from: date)
        let month = cal.component(.month, from: date)
        // 이름 태그로 보일 예약 — 넓으면 전부, 아니면 1건일 때만
        let tags: [Reservation] = contentWidth >= 641 ? items : (items.count == 1 ? items : [])
        let dayNumber = Text(inMonth ? "\(day)" : "\(month)/\(day)")
            .font(.tasBody.weight(isSelected ? .bold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, inMonth ? 0 : 4)
            .frame(minWidth: 28, minHeight: 28)
            .background(isSelected ? Color.brandFill : (isToday ? Color.accentColor.opacity(0.18) : Color.clear), in: Capsule())
            .foregroundStyle(isSelected ? Color.white : (inMonth ? Color.textPrimary : Color.textSecondary))
        return Button {
            if inMonth { selectedDate = date; monthListDate = nil } else { monthListDate = date }
        } label: {
            VStack(spacing: 2) {
                dayNumber
                if !tags.isEmpty {
                    // 자리만 잡는다 — 이름 태그는 따로 누르는 버튼이라 아래 overlay 로 얹는다
                    ForEach(tags) { monthNameTag($0).hidden() }
                } else if items.count > 1 {
                    Text("\(items.count)").font(.caption2.weight(.semibold)).foregroundStyle(Color.accentColor)
                } else {
                    Text(" ").font(.caption2)
                }
            }
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(month)월 \(day)일" + (items.isEmpty ? "" : ", 예약 \(items.count)건"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .overlay(alignment: .top) {
            if !tags.isEmpty {
                // 칸이 길어져도(넓은 화면) 태그는 날짜 바로 밑 — 날짜 자리만큼 비우고 얹는다
                VStack(spacing: 2) {
                    dayNumber.hidden()
                    ForEach(tags) { r in
                        Button { activeSheet = .detail(r.id) } label: { monthNameTag(r) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(viewModel.customerName(r.customerId)) 예약" + (r.isInactive ? ", \(r.isNoshow ? "노쇼" : "취소")" : ""))
                            .accessibilityHint("예약 상세 열기")
                    }
                }
            }
        }
    }

    /// 칸 안 고객명 태그 — 담당자 색 옅은 바탕·테두리·왼쪽 띠. 취소·노쇼는 회색 + 빗금 + 가로줄(타임라인 블록과 같은 규칙).
    private func monthNameTag(_ r: Reservation) -> some View {
        let color = Color(hex: viewModel.assignee(r.assigneeId)?.color) ?? .secondary
        let inactive = r.isInactive
        return Text(viewModel.customerName(r.customerId))
            .font(.caption2)
            .strikethrough(inactive)
            .foregroundStyle(inactive ? Color.textSecondary : Color.textPrimary)
            .lineLimit(1)
            .padding(.leading, 5).padding(.trailing, 2).padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    inactive ? Color(.secondarySystemBackground) : color.opacity(0.07)
                    if inactive { HatchPattern(noshow: r.isNoshow) }
                }
            }
            .overlay(alignment: .leading) { Rectangle().fill(inactive ? Color(.separator) : color).frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(inactive ? Color(.separator) : color.opacity(0.4), lineWidth: 1) }
    }

    /// 월 뷰 하단: 선택한 날짜의 예약 리스트.
    @ViewBuilder private var selectedDayList: some View {
        let listKey = KST.dayKey.string(from: listDate)
        let items = viewModel.reservations(on: listKey, assigneeId: selectedAssigneeId)
        let summary = viewModel.daySummary(on: listKey, assigneeId: selectedAssigneeId)
        VStack(spacing: 0) {
            listHeader(selectedDayLabel, count: summary.count, total: summary.total) {
                // 웹 월 목록 '＋' — 그날 예약 추가
                createDate = listDate
                activeSheet = .create
            }
            if items.isEmpty {
                Spacer()
                emptyMonthNotice(CalendarViewModel.month(of: listKey), text: "\(selectedDayLabel) 예약이 없습니다.")
                Spacer()
            } else {
                List(items) { r in
                    reservationButton(r)
                        // 카드가 테두리로 제 경계를 긋는다 — 행 구분선까지 두면 선이 두 겹이다.
                        .listRowSeparator(.hidden)
                        // 카드 간격은 웹(2px)에 맞추되, 좌우는 iOS 표준 16pt 를 지킨다 —
                        // 8pt 까지 좁히면 카드 왼쪽에서 시작하는 스와이프가 시스템 뒤로가기와 겹친다.
                        .listRowInsets(EdgeInsets(top: 1, leading: 16, bottom: 1, trailing: 16))
                }
                .listStyle(.plain)
                // 머리줄(날짜·건수) 과 첫 카드가 붙어 보인다 — 콘텐츠 상단만 띄운다.
                // 행 간격(listRowInsets)을 키우면 카드 사이까지 벌어진다.
                .contentMargins(.top, 4, for: .scrollContent)
            }
        }
    }

    /// 웹 목록 머리 — 흰 바탕 · 왼쪽 굵은 작은 제목 · 오른쪽 '5건 · 236,000원'(+ 월 목록은 '＋'). 위 선은 `calendarAndList` 의 Divider.
    private func listHeader(_ title: String, count: Int, total: Int, onAdd: (() -> Void)? = nil) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.tasSmall.weight(.bold)).foregroundStyle(Color.textPrimary)
            Spacer()
            if count > 0 {
                Text("\(count)건 · \(formatWon(total))").font(.tasSmall).foregroundStyle(Color.textSecondary)
            }
            if let onAdd {
                Button(action: onAdd) {
                    Image(systemName: "plus").font(.system(size: 14, weight: .semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("\(title) 예약 추가")
                .disabled(viewModel.state.value == nil)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, onAdd == nil ? 16 : 4)
        .frame(minHeight: 36)
        .background(Color(.systemBackground))
    }

    /// 빈 목록 자리: 그 달을 받았을 때만 '예약이 없습니다'. 받는 중이면 스피너, 못 받았으면 다시 시도(웹 #369).
    @ViewBuilder private func emptyMonthNotice(_ month: String, text: String) -> some View {
        switch viewModel.monthStatus(month) {
        case .loaded:
            Text(text).font(.footnote).foregroundStyle(Color.textSecondary)
        case .loading:
            DelayedProgressView().accessibilityLabel("예약 불러오는 중")
        case .failed:
            RetryNotice { Task { await viewModel.retryVisibleMonths() } }.padding(.horizontal, 16)
        }
    }

    private var selectedDayLabel: String {
        let cal = KST.calendar
        return "\(cal.component(.month, from: listDate))월 \(cal.component(.day, from: listDate))일"
    }

    // MARK: - 년(Year) 뷰

    @ViewBuilder private var yearView: some View {
        let cal = KST.calendar
        let year = cal.component(.year, from: selectedDate)
        let selMonth = cal.component(.month, from: selectedDate)
        let yearPrefix = String(format: "%04d", year)
        let monthly = viewModel.monthlySummaries(yearPrefix: yearPrefix, assigneeId: selectedAssigneeId)
        // 1년 건수·매출은 서버 요약(받은 달만으로는 1년이 안 맞는다)
        let summaryKey = "\(year)|\(selectedAssigneeId ?? -1)|\(viewModel.revision)"

        calendarAndList {
            // Grid — 한 줄의 칸들이 그 줄 가장 큰 칸 높이로 같이 늘어난다(예약 없는 줄은 낮게, 웹과 같이)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(0..<4, id: \.self) { row in
                  GridRow {
                    ForEach(row * 3 + 1...row * 3 + 3, id: \.self) { m in
                    let key = String(format: "%04d-%02d", year, m)
                    Button {
                        if let d = cal.date(from: DateComponents(year: year, month: m, day: 1)) {
                            selectedDate = d       // 모드 전환 없이 선택만
                        }
                    } label: {
                        monthCard(month: m, summary: monthly[key], isSelected: m == selMonth)
                    }
                    .buttonStyle(.plain)
                    // 웹 `Year` StyledMonthDetail·안드로이드 — 그 달 월 뷰로(오늘이 그 달이면 오늘, 아니면 1일)
                    .overlay(alignment: .bottom) {
                        Button("자세히") { openMonth(year: year, month: m) }
                            .font(.caption2)
                            .foregroundStyle(Color.textSecondary)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 24)
                            .contentShape(Capsule())
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(m)월 월 보기")
                    }
                    }
                  }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            // 1년 요약을 받는 중·못 받았으면 빈 12칸을 '예약 없음'처럼 두지 않는다
            .overlay {
                switch viewModel.yearSummaryStatus(year: year, assigneeId: selectedAssigneeId) {
                case .loaded: EmptyView()
                case .loading: DelayedProgressView().accessibilityLabel("\(year)년 요약 불러오는 중")
                case .failed:
                    RetryNotice { Task { await viewModel.ensureYearSummary(year: year, assigneeId: selectedAssigneeId) } }
                        .padding(12)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal, 32)
                }
            }
        } list: {
            selectedMonthList(year: year, month: selMonth)  // 선택 월 예약 리스트
        }
        .task(id: summaryKey) { await viewModel.ensureYearSummary(year: year, assigneeId: selectedAssigneeId) }
    }

    /// 웹 `Year` 달 칸 — 숫자만(고른 달은 보라 원), 예약 있으면 '3건'(보라 굵게)·금액, 없으면 비움. 아래 '자세히'.
    private func monthCard(month: Int, summary: CalendarViewModel.PeriodSummary?, isSelected: Bool) -> some View {
        VStack(spacing: 2) {
            Text("\(month)")
                .font(.tasBody.weight(isSelected ? .bold : .regular))
                .foregroundStyle(isSelected ? Color.white : Color.textPrimary)
                .frame(width: 28, height: 28)
                .background { if isSelected { Circle().fill(Color.brandFill) } }
            if let s = summary, s.count > 0 {
                Text("\(s.count)건").font(.tasXSmall.weight(.bold)).foregroundStyle(Color.accentColor)
                Text(formatWon(s.total)).font(.tasXSmall).foregroundStyle(Color.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 26)   // 아래 '자세히' 자리
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(month)월" + ((summary?.count ?? 0) > 0 ? ", \(summary!.count)건 \(formatWon(summary!.total))" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 날짜별 묶음 — 웹 목록의 `grouped` 와 같은 규칙(날짜 오름차순, 그 안은 시작시간 순).
    private struct DateGroup: Identifiable {
        let date: String
        let items: [Reservation]
        var id: String { date }
    }

    /// "2026-07-23" → "7월 23일". 머리줄에 ISO 키를 그대로 보여주지 않는다
    /// (화면의 다른 날짜 표기 `selectedDayLabel` 과 같은 모양).
    private func dayLabel(_ dateKey: String) -> String {
        let p = dateKey.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return dateKey }
        return "\(m)월 \(d)일"
    }

    private func groupedByDate(_ items: [Reservation]) -> [DateGroup] {
        Dictionary(grouping: items, by: \.date)
            .map { DateGroup(date: $0.key, items: $0.value.sorted { $0.startTime < $1.startTime }) }
            .sorted { $0.date < $1.date }
    }

    /// 년 뷰 하단: 선택한 월의 예약 리스트(날짜 포함).
    @ViewBuilder private func selectedMonthList(year: Int, month: Int) -> some View {
        let prefix = String(format: "%04d-%02d", year, month)
        let items = viewModel.reservations(inMonthPrefix: prefix, assigneeId: selectedAssigneeId)
        let summary = viewModel.monthlySummaries(yearPrefix: String(format: "%04d", year), assigneeId: selectedAssigneeId)[prefix]
        VStack(spacing: 0) {
            listHeader("\(year)년 \(month)월", count: summary?.count ?? 0, total: summary?.total ?? 0)
            if items.isEmpty {
                Spacer()
                emptyMonthNotice(prefix, text: "\(month)월 예약이 없습니다.")
                Spacer()
            } else {
                // 한 달치를 한 줄로 쌓으면 스크롤 중 지금 보는 게 며칠 건인지 잃는다.
                // 웹은 날짜 머리줄을 sticky 로 붙인다 — .plain 리스트의 Section 헤더가 같은 동작이다.
                List {
                    ForEach(groupedByDate(items), id: \.date) { group in
                        Section {
                            ForEach(group.items) { r in
                                monthReservationButton(r)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 1, leading: 16, bottom: 1, trailing: 16))
                            }
                        } header: {
                            // 붙어 있는 동안 밑으로 지나가는 카드가 글자에 비친다 — 바탕을 깔아 가린다.
                            // (웹 StyledDateTitle 도 같은 이유로 배경을 둔다.)
                            // 웹 `StyledDateTitle` — '2026-12-01 (2)' 테두리 알약
                            Text("\(group.date) (\(group.items.count))")
                                .font(.tasMedium.weight(.bold))
                                .foregroundStyle(Color.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 12)
                                .overlay(Capsule().strokeBorder(Color.dividerLine))
                                .padding(.vertical, 4)
                                .padding(.horizontal, 16)
                                .background(Color(.systemBackground))
                                .accessibilityLabel("\(dayLabel(group.date)) \(group.items.count)건")
                        }
                        .listRowInsets(EdgeInsets())
                    }
                }
                .listStyle(.plain)
                .contentMargins(.top, 4, for: .scrollContent)
            }
        }
    }

    /// 월 리스트용 행(날짜 포함) — 탭 시 상세.
    private func monthReservationButton(_ r: Reservation) -> some View {
        let assignee = viewModel.assignee(r.assigneeId)
        return Button {
            activeSheet = .detail(r.id)
        } label: {
            // 손으로 그린 행이라 혼자 카드 디자인 밖에 있었다 — 공용 카드로 합친다.
            ReservationInfoCard(
                reservation: r,
                serviceColorMap: viewModel.serviceColorMap,
                customerName: viewModel.customerName(r.customerId),
                isNewCustomer: viewModel.isNewCustomer(r),
                onCustomerTap: { activeSheet = .customer(r.customerId) },
                assigneeName: assignee?.name,
                assigneeColor: Color(hex: assignee?.color),
                // 날짜는 섹션 머리줄이 말한다 — 카드에 또 적으면 같은 말이 두 번이다.
                showPrice: true
            )
        }
        .buttonStyle(.plain)
    }

    private func openMonth(year: Int, month: Int) {
        let cal = KST.calendar
        let today = Date()
        let inThatMonth = cal.component(.year, from: today) == year && cal.component(.month, from: today) == month
        selectedDate = inThatMonth ? today : (cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? selectedDate)
        mode = .month
    }

    // MARK: - 기간 이동 헤더 (월/년 공용)

    /// 보고 있는 뷰의 한 칸만큼 움직인다 — 웹 헤더의 좌우 버튼과 같은 규칙.
    private func shiftPeriod(_ step: Int) {
        let cal = KST.calendar
        let moved: Date?
        switch mode {
        case .day:   moved = cal.date(byAdding: .day, value: step, to: selectedDate)
        case .three: moved = cal.date(byAdding: .day, value: 3 * step, to: selectedDate)
        case .week:  moved = cal.date(byAdding: .weekOfYear, value: step, to: selectedDate)
        case .month: moved = cal.date(byAdding: .month, value: step, to: selectedDate)
        case .year:  moved = cal.date(byAdding: .year, value: step, to: selectedDate)
        }
        if let moved { selectedDate = moved }
    }

    /// 예약 행 버튼 — 일/주 뷰 공용.
    private func reservationButton(_ reservation: Reservation) -> some View {
        let assignee = viewModel.assignee(reservation.assigneeId)
        return Button {
            activeSheet = .detail(reservation.id)
        } label: {
            ReservationInfoCard(
                reservation: reservation,
                serviceColorMap: viewModel.serviceColorMap,
                customerName: viewModel.customerName(reservation.customerId),
                isNewCustomer: viewModel.isNewCustomer(reservation),
                onCustomerTap: { activeSheet = .customer(reservation.customerId) },
                assigneeName: assignee?.name,
                assigneeColor: Color(hex: assignee?.color),
                // 웹 목록 카드는 금액까지 보여준다(ReservationListSection 의 showPrice).
                showPrice: true
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 일(Day) 뷰

    /// 웹 `Day` — 요약 줄 없이 시간축만. 예약이 없는 날도 빈 시간축(웹과 같이)이고, 휴무는 시간축 바탕 틴트.
    @ViewBuilder private var dayList: some View {
        let items = viewModel.reservations(on: dateKey, assigneeId: selectedAssigneeId)
        let range = timelineRange(for: items)
        DayTimelineView(
            reservations: items,
            startHour: range.0,
            endHour: range.1,
            customerName: { viewModel.customerName($0) },
            color: { timelineColor($0) },
            serviceColorMap: viewModel.serviceColorMap,
            onTap: { activeSheet = .detail($0.id) },
            isNewCustomer: { viewModel.isNewCustomer($0) },
            isToday: dateKey == KST.dayKey.string(from: Date()),
            closedKind: closedKind(dateKey)
        )
    }

    /// 타임라인 세로 범위(시) — 영업시간 기준 + 당일 예약을 포함하도록 확장.
    private func timelineRange(for items: [Reservation]) -> (Int, Int) {
        var startH = 9, endH = 21
        if let bh = session.currentStore?.businessHours {
            if let s = hourOf(bh.start) { startH = s }
            if let e = hourOf(bh.end) { endH = (minuteOf(bh.end) ?? 0) > 0 ? e + 1 : e }
        }
        for r in items {
            if let s = hourOf(r.startTime) { startH = min(startH, s) }
            if let e = hourOf(r.endTime) { endH = max(endH, (minuteOf(r.endTime) ?? 0) > 0 ? e + 1 : e) }
        }
        startH = max(0, min(startH, 23))
        endH = max(startH + 1, min(endH, 24))
        return (startH, endH)
    }

    /// 블록 색 — 취소·노쇼는 회색, 아니면 담당자 색 우선(없으면 서비스 색).
    private func timelineColor(_ r: Reservation) -> Color {
        if r.status == .cancelled || r.status == .noshow { return .gray }
        if let c = Color(hex: viewModel.assignee(r.assigneeId)?.color) { return c }
        return viewModel.serviceColor(r.service) ?? .accentColor
    }

    private func hourOf(_ hhmm: String) -> Int? { Int(hhmm.split(separator: ":").first ?? "") }
    private func minuteOf(_ hhmm: String) -> Int? {
        let p = hhmm.split(separator: ":")
        return p.count == 2 ? Int(p[1]) : nil
    }

    // MARK: - 주(Week) 뷰

    /// 선택 날짜가 속한 주(월~일)의 날짜 키 배열(KST).
    private var weekDayKeys: [String] {
        let cal = KST.calendar
        guard let interval = cal.dateInterval(of: .weekOfYear, for: selectedDate) else { return [] }
        return (0..<7).compactMap { offset in
            cal.date(byAdding: .day, value: offset, to: interval.start)
                .map { KST.dayKey.string(from: $0) }
        }
    }

    /// 3일 뷰가 그리는 날짜 — 기준일부터 3일(웹 `weekDates.ts` 와 같은 규칙).
    private var threeDayKeys: [String] {
        let cal = KST.calendar
        return (0..<3).compactMap { offset in
            cal.date(byAdding: .day, value: offset, to: selectedDate)
                .map { KST.dayKey.string(from: $0) }
        }
    }

    private var weekList: some View { timelineList(weekDayKeys) }
    private var threeList: some View { timelineList(threeDayKeys) }

    /// 날짜 칼럼 타임라인. 주·3일이 일수만 다르고 나머지가 같아 한 곳으로 묶는다.
    private func timelineList(_ keys: [String]) -> some View {
        let items = keys.flatMap { viewModel.reservations(on: $0, assigneeId: selectedAssigneeId) }
        // 시간축 범위는 주 전체로 한 번만 잡는다 — 날마다 다르면 칼럼끼리 눈금이 어긋난다.
        let range = timelineRange(for: items)
        return DayColumnsTimelineView(
            dayKeys: keys,
            todayKey: KST.dayKey.string(from: Date()),
            startHour: range.0,
            endHour: range.1,
            reservations: { viewModel.reservations(on: $0, assigneeId: selectedAssigneeId) },
            header: { key, _ in weekdayHeader(key) },
            closedKind: { closedKind($0) },
            customerName: { viewModel.customerName($0) },
            color: { timelineColor($0) },
            onTap: { activeSheet = .detail($0.id) },
            onSelectDay: { key in
                if let day = KST.dayKey.date(from: key) { selectedDate = day; mode = .day }
            }
        )
        .refreshable { await viewModel.load() }
    }

    /// 웹 주 머리 "12.1 화"(앞 0 없이). 요일은 칼럼 순서가 아니라 날짜에서 낸다 —
    /// 3일 뷰는 기준일부터 시작해 index 와 요일이 어긋난다.
    private func weekdayHeader(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]),
              let date = KST.dayKey.date(from: key) else { return "" }
        return "\(m).\(d) \(KST.weekdayLabel(for: date))"
    }
}

#Preview {
    CalendarView()
        .environment(SessionStore())
        .environment(HeaderHub())
}
