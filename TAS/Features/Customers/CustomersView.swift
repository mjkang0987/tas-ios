import SwiftUI

/// 고객 주소록 — 웹의 `/address` 화면에 대응.
struct CustomersView: View {
    @Environment(SessionStore.self) private var session
    @State private var viewModel = CustomersViewModel()
    @State private var activeSheet: ActiveSheet?
    /// 펼친 행(웹 `AddressCustomerRow` 의 open) — 여럿을 같이 펼칠 수 있다.
    @State private var openIds: Set<Int> = []
    @Environment(HeaderHub.self) private var hub
    /// 돋보기로 왔을 때 검색칸에 포커스를 줄 차례인가 — 칸은 목록을 불러온 뒤에야 생겨, 칸이 나타날 때 쓴다.
    @State private var wantsSearchFocus = false
    @FocusState private var searchFocused: Bool

    /// 상세/등록 시트를 하나의 `.sheet(item:)`으로 통합(다중 sheet 충돌 회피).
    /// 고객 수정·예약 상세는 상세 위에 쌓인다(`DetailSheet`).
    private enum ActiveSheet: Identifiable {
        case detail(DetailRoute)  // 고객 상세 · 펼친 행의 예약 상세
        case create
        var id: String {
            switch self {
            case .detail(let route): return "detail-\(route)"
            case .create: return "create"
            }
        }
    }

    var body: some View {
        NavigationStack {
            LoadableView(state: viewModel.state, loadingText: "고객 불러오는 중…") { _ in
                list
            }
            // 웹 `Header`(휴대폰 고객 명단): 제목 · 종 · 돋보기 · '＋ 고객'
            .tabHeader("고객 명단") {
                AddPillButton(title: "고객") { activeSheet = .create }
                    .disabled(viewModel.state.value == nil)
            }
            .tasSheet(item: $activeSheet) { sheet in
                switch sheet {
                case .detail(let route):
                    if let data = viewModel.detailData {
                        DetailSheet(route: route, data: data, reload: { await viewModel.load() })
                    }
                case .create:
                    CustomerFormView(
                        service: TASService(),
                        nextCustomerId: viewModel.nextCustomerId,
                        onSaved: { await viewModel.load() }
                    )
                }
            }
        }
        .task { await viewModel.load() }
        // 어느 탭 머리의 돋보기든 이 탭으로 와서 검색칸에 포커스(웹은 고객 검색 레이어, 앱은 명단 위 검색칸에서 같은 검색).
        .onChange(of: hub.pending, initial: true) { _, action in
            switch action {
            case .search:
                hub.pending = nil
                wantsSearchFocus = viewModel.state.errorMessage == nil
            // 넓은 화면 왼쪽 메뉴의 고객추가('＋ 고객' 알약과 같이 다 불러온 뒤에만)
            case .createCustomer:
                // 불러오는 중이면 남겨 두었다가 다 불러온 뒤에 연다
                guard viewModel.state.value != nil else { return }
                hub.pending = nil
                activeSheet = .create
            default: break
            }
        }
        .onChange(of: viewModel.state.value != nil) { _, loaded in
            if loaded, hub.pending == .createCustomer {
                hub.pending = nil
                activeSheet = .create
            }
        }
        // 불러오기에 실패하면 칸이 없다 — 남은 요청이 나중에(다시 불러온 뒤) 갑자기 키보드를 띄우지 않게 버린다
        .onChange(of: viewModel.state.errorMessage) { _, message in
            if message != nil {
                wantsSearchFocus = false
                if hub.pending == .createCustomer { hub.pending = nil }
            }
        }
    }

    /// 웹 `PageHero` + 검색칸(테두리 사각 칸) — 목록 위에 고정.
    private var listTop: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHero(eyebrow: "CUSTOMER", subtitle: "고객 정보, 예약 이력, 메모 태그를 관리합니다.")
            FormField(label: nil) {
                TextField("고객명, 연락처, 메모 검색", text: $viewModel.searchText)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .accessibilityLabel("고객 검색")
                    .focused($searchFocused)
            }
            // 탭 전환 중이거나 처음 여는 탭(방금 불러와 칸이 막 생김)이면 iOS 가 포커스를 버린다 — 받아들일 때까지 잠깐씩 다시 준다
            .task(id: wantsSearchFocus) {
                guard wantsSearchFocus else { return }
                for _ in 0..<8 where !searchFocused {
                    do { try await Task.sleep(for: .milliseconds(250)) } catch { break } // 탭을 떠나면 그만
                    searchFocused = true
                }
                wantsSearchFocus = false
            }
        }
    }

    @ViewBuilder private var list: some View {
        let result = viewModel.filterResult
        let items = result.customers
        let stats = viewModel.statsByCustomer
        let query = viewModel.trimmedSearchQuery
        let data = viewModel.state.value
        // 적립금 충전은 매장이 적립금·충전을 둘 다 켰을 때만(웹 `enableRecharge`).
        let canRecharge = session.currentStore?.usePointSystem == true
            && session.currentStore?.pointSettings?.enableRecharge == true
        // 머리 소개·검색칸은 목록 밖에 둔다 — 결과가 없어도 남아 고쳐 칠 수 있다
        VStack(spacing: 0) {
            listTop.padding(.horizontal, 16).padding(.vertical, 12)
            List {
                if items.isEmpty {
                    // 웹 `EMPTY_TEXT`
                    Text("등록된 데이터가 없습니다")
                        .font(.tasBody).foregroundStyle(Color.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .listRowSeparator(.hidden)
                }
                ForEach(items) { customer in
                    let isOpen = openIds.contains(customer.id)
                    VStack(alignment: .leading, spacing: 12) {
                        CustomerRow(
                            customer: customer,
                            stats: stats[customer.id] ?? .empty,
                            serviceColorMap: viewModel.serviceColorMap,
                            searchQuery: query,
                            matchedMemoTags: result.matchedMemoTags[customer.id] ?? [],
                            isOpen: isOpen,
                            onNameTap: { activeSheet = .detail(.customer(customer.id)) },
                            onToggle: {
                                if isOpen { openIds.remove(customer.id) } else { openIds.insert(customer.id) }
                            }
                        )
                        if isOpen {
                            CustomerExpandedContent(
                                customer: customer,
                                // 받기 전엔 nil(스피너). 빈 목록으로 두면 '등록된 데이터가 없습니다'가 잠깐 비친다
                                groups: data?.reservationsByCustomer[customer.id].map { CustomerStats.groups($0, today: data?.today ?? "") },
                                loadFailed: viewModel.reservationLoadFailed.contains(customer.id),
                                onRetry: { Task { await viewModel.loadReservations(of: customer.id) } },
                                serviceColorMap: viewModel.serviceColorMap,
                                assigneesById: data?.assigneesById ?? [:],
                                canRecharge: canRecharge,
                                rechargeRules: session.currentStore?.pointSettings?.rechargeRules ?? [],
                                onSave: { updated in
                                    try await TASService().updateCustomer(updated)
                                    await viewModel.load()
                                },
                                onReservationTap: { activeSheet = .detail(.reservation($0.id)) }
                            )
                            // 펼칠 때 그 고객 전 기간 예약을 받는다(목록은 집계만 받아 둔다)
                            .task(id: viewModel.revision) { await viewModel.loadReservations(of: customer.id) }
                        }
                    }
                    // 웹: 펼친 행은 아래 선을 굵게 — 목록 구분선 대신 펼침 상태를 알린다
                    .listRowSeparatorTint(isOpen ? .primary : nil)
                    // 웹 행 여백(위아래 10) — 시스템 기본보다 좁혀 한 화면에 더 보이게
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 8))
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await viewModel.load() }
        }
        // 넓은 화면은 검색칸·목록을 함께 가운데 880pt 로(웹과 같은 기준)
        .readableWidth()
    }
}

/// 고객 목록 행 — 웹 `AddressCustomerSummary`가 접힌 상태에서 보여주는 것과 같은 정보:
/// 이름·연락처 / 최근 서비스 / 적립금 + 상태별 건수.
/// 웹·안드로이드처럼 **이름을 누르면 고객 상세**, 행의 나머지(·오른쪽 화살표)를 누르면 펼친다.
private struct CustomerRow: View {
    @Environment(SessionStore.self) private var session
    private var labels: StoreLabels { session.labels }
    let customer: Customer
    let stats: CustomerStats.Summary
    let serviceColorMap: [String: String]
    /// 트림된 실제 검색어(없으면 하이라이트 없음).
    var searchQuery: String = ""
    /// 이 검색어로 매치된 메모 태그 — 이름/전화가 아니라 메모 때문에 뜬 결과의 근거로 보여준다.
    var matchedMemoTags: [CustomerMemoTag] = []
    var isOpen = false
    var onNameTap: () -> Void = {}
    var onToggle: () -> Void = {}

    private var nameMatchRange: Range<String.Index>? {
        guard !searchQuery.isEmpty else { return nil }
        return SearchHighlight.matchRange(in: customer.name, query: searchQuery, caseInsensitive: true)
    }

    var body: some View {
        // 웹 `AddressCustomerSummary` 배치: 왼쪽 세 줄(이름·연락처 / 최근 서비스 / 적립금 · 상태 수), 오른쪽 가운데 화살표
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Button(action: onNameTap) {
                        // 웹처럼 굵은 검정 — 눌리는 건 VoiceOver 힌트가 알린다
                        highlightedText(customer.name, range: nameMatchRange)
                            .font(.tasBody.weight(.bold))
                            .foregroundStyle(Color.textPrimary)
                            .expandedTapArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("고객 상세 열기")
                    // 웹처럼 연락처를 누르면 전화
                    TelLink(customer: customer).font(.tasBody)
                }

                if !matchedMemoTags.isEmpty {
                    // 색 점 자체가 "이 메모 때문에 걸렸다"는 근거라 글자 안에 다시 마킹을 얹지 않는다
                    // (상세 화면 `FlowTags`와 같은 표시 방식 재사용, 컨텍스트만 목록 행).
                    // 태그가 여럿이거나 길면 한 줄로는 잘리므로 상태 배지와 같은 WrapLayout으로 줄바꿈한다.
                    WrapLayout(spacing: 8) {
                        ForEach(Array(matchedMemoTags.enumerated()), id: \.offset) { item in
                            HStack(spacing: 4) {
                                ColorDot(color: Color(hex: item.element.color) ?? .gray, size: 8)
                                // WrapLayout은 한 줄 높이로 측정하고 폭만 잘라 배치한다 — lineLimit(1)이
                                // 없으면 폭보다 긴 태그가 두 줄로 감싸이면서 레이아웃이 어긋난다.
                                Text(item.element.text).lineLimit(1)
                            }
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(Color.textSecondary)
                }

                HStack(spacing: 6) {
                    Text("최근 \(labels.service)").font(.tasSmall).foregroundStyle(Color.textSecondary)
                    if let recent = stats.recentService {
                        ServiceChipList(service: recent, colorMap: serviceColorMap, wraps: false)
                    } else {
                        Text("-").font(.tasSmall).foregroundStyle(Color.textTertiary)
                    }
                }

                // 적립금(왼쪽) · 상태 수(오른쪽) 한 줄 — 좁은 폭·큰 글자면 두 줄로(숫자가 잘리지 않게)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { points; Spacer(minLength: 4); counts }
                    VStack(alignment: .leading, spacing: 4) { points; counts }
                }
            }

            // 웹 StyledArrow — 펼치면 아래로. 누르는 영역은 44.
            Button(action: onToggle) {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 28, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(customer.name) 예약 내역")
            .accessibilityValue(isOpen ? "펼침" : "접힘")
        }
        .contentShape(Rectangle())
        // 이름 버튼 밖 아무 데나 눌러도 펼친다(웹 행 클릭). 낭독기는 오른쪽 화살표 버튼으로.
        .onTapGesture(perform: onToggle)
    }

    /// 적립금은 웹처럼 라벨과 함께 항상 보인다(0도) — 없다가 생기면 행 높이가 흔들린다.
    private var points: some View {
        HStack(spacing: 4) {
            Text("적립금").foregroundStyle(Color.textSecondary)
            Text(formatWon(customer.points ?? 0)).fontWeight(.bold).foregroundStyle(Color.textPrimary).monospacedDigit()
        }
        .font(.tasSmall)
        .fixedSize()
    }

    /// 건수 0인 상태도 웹처럼 전부 — 행마다 배지 개수가 달라지면 훑기 어렵다.
    /// 큰 글자에선 네 개가 한 줄에 안 들어간다 — 고정 한 줄이면 행이 화면보다 넓어져 왼쪽이 잘렸다. 넘치면 다음 줄로.
    private var counts: some View {
        WrapLayout(spacing: 4) {
            ForEach(CustomerStats.EffectiveStatus.summaryOrder, id: \.self) { status in
                StatusCountBadge(status: status, count: stats.count(status))
            }
        }
    }
}

/// 펼친 행 — 웹 `AddressCustomerTags`(메모 태그 바로 추가·삭제) · `AddressCustomerRecharge`(충전 + 최근 적립금 이력) ·
/// `AddressCustomerReservations`(상태별 예약). 바꾸면 바로 저장하고 목록을 다시 읽는다(웹과 같다).
private struct CustomerExpandedContent: View {
    let customer: Customer
    /// nil 이면 그 고객 예약을 받는 중.
    let groups: [CustomerStats.Group]?
    /// 처음 받기에 실패했다(그때 `groups` 는 nil). 빈 문구 대신 다시 시도.
    let loadFailed: Bool
    let onRetry: () -> Void
    let serviceColorMap: [String: String]
    let assigneesById: [Int: Assignee]
    let canRecharge: Bool
    let rechargeRules: [RechargeRule]
    let onSave: (Customer) async throws -> Void
    let onReservationTap: (Reservation) -> Void

    /// 편집 중인 태그 — 저장 뒤 다시 읽기 전에 또 더해도 앞의 것이 사라지지 않게 화면 쪽 사본으로 고친다. nil 이면 보기.
    @State private var draftTags: [CustomerMemoTag]?
    @State private var tagText = ""
    @State private var tagColor = MemoTagEditor.colors[0].hex
    /// 충전 금액 — 규칙 번호, nil 이면 직접 입력.
    @State private var ruleIndex: Int? = 0
    @State private var customAmount = 0
    @State private var paymentMethod: PaymentMethod = .card
    @State private var isSaving = false
    @State private var error: String?
    /// 적립금 이력 전체(웹 '더보기' 레이어). 그 안에서 예약을 누르면 시트를 닫은 뒤 예약 상세를 연다(시트 위에 또 띄울 수 없다).
    @State private var showsAllHistories = false
    @State private var pendingReservation: Reservation?

    private var histories: [PointHistoryEntry] { (customer.pointHistories ?? []).reversed() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            memoTags
            if canRecharge { recharge }
            if let latest = histories.first {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        sectionTitle("적립금 이력 (\(histories.count))")
                        Spacer(minLength: 0)
                        if histories.count > 1 {
                            Button { showsAllHistories = true } label: { Text("더보기").expandedTapArea() }
                                .font(.footnote.weight(.semibold))
                                .buttonStyle(.borderless)
                                .frame(minHeight: 44)
                                .accessibilityHint("적립금 이력 전체 보기")
                        }
                    }
                    historyRow(latest) { onReservationTap($0) }
                }
            }
            if let error, draftTags == nil {
                Text(error).font(.footnote).foregroundStyle(Color.dangerText)
            }
            reservations
        }
        .disabled(isSaving)
        .padding(.bottom, 4)
        .tasSheet(isPresented: $showsAllHistories, onDismiss: {
            if let reservation = pendingReservation {
                pendingReservation = nil
                onReservationTap(reservation)
            }
        }) {
            NavigationStack {
                List(histories) { entry in
                    historyRow(entry) { pendingReservation = $0; showsAllHistories = false }
                }
                .navigationTitle("적립금 이력 (\(histories.count))")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("닫기") { showsAllHistories = false } }
                }
            }
        }
    }

    /// 예약에서 생긴 이력은 누르면 그 예약(웹 `AddressCustomerRecharge`), 나머지는 글자만.
    @ViewBuilder private func historyRow(_ entry: PointHistoryEntry, open: @escaping (Reservation) -> Void) -> some View {
        if let id = entry.relatedReservationId, let reservation = groups?.flatMap(\.items).first(where: { $0.id == id }) {
            Button { open(reservation) } label: { PointHistoryRow(entry: entry) }
                .buttonStyle(.plain)
                .accessibilityHint("예약 상세 열기")
        } else {
            PointHistoryRow(entry: entry)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(Color.textSecondary).accessibilityAddTraits(.isHeader)
    }

    // MARK: 메모 태그

    @ViewBuilder private var memoTags: some View {
        if let draft = draftTags {
            MemoTagEditor(
                tags: draft,
                text: $tagText,
                color: $tagColor,
                error: error,
                onAdd: {
                    let result = MemoTagEditor.adding(tagText, color: tagColor, to: draft)
                    error = result.error
                    guard result.error == nil, result.tags.count != draft.count else { return }
                    tagText = ""
                    saveTags(result.tags)
                },
                onRemove: { tag in saveTags(draft.filter { $0.text != tag.text }) },
                onDone: { draftTags = nil; tagText = ""; error = nil }
            )
        } else {
            let tags = customer.memoTags ?? []
            HStack(alignment: .top, spacing: 8) {
                if tags.isEmpty {
                    Text("메모 없음").font(.footnote).foregroundStyle(Color.textSecondary)
                } else {
                    WrapLayout(spacing: 6) { ForEach(Array(tags.enumerated()), id: \.offset) { MemoTagPill(tag: $0.element) } }
                }
                Spacer(minLength: 0)
                Button(tags.isEmpty ? "추가" : "수정") { draftTags = tags; error = nil }
                    .buttonStyle(.action())
                    .accessibilityLabel(tags.isEmpty ? "메모 태그 추가" : "메모 태그 수정")
            }
        }
    }

    private func saveTags(_ tags: [CustomerMemoTag]) {
        draftTags = tags
        var updated = customer
        updated.memoTags = tags
        save(updated)
    }

    // MARK: 충전

    private var recharge: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionTitle("적립금 충전")
                Spacer(minLength: 0)
                Text("현재 잔액 \(formatWon(customer.points ?? 0))").font(.caption).foregroundStyle(Color.textSecondary)
            }
            HStack(spacing: 8) {
                Picker("충전 금액 선택", selection: $ruleIndex) {
                    ForEach(Array(rechargeRules.enumerated()), id: \.offset) { index, rule in
                        Text("\(formatWon(rule.baseAmount)) + \(formatWon(rule.bonusAmount))").tag(Optional(index))
                    }
                    Text("직접입력").tag(Int?.none)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                Picker("충전 결제수단", selection: $paymentMethod) {
                    ForEach(PaymentMethod.received, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                .labelsHidden() // 이름은 낭독기만 — 화면엔 고른 값만(웹 select 와 같다)
                Spacer(minLength: 0)
                Button("충전", action: charge).buttonStyle(.action(.primary))
            }
            if ruleIndex == nil {
                TextField("충전금액", value: $customAmount.emptyAsZero, format: .number)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("직접 입력 충전금액")
            }
        }
        // 매장 규칙이 줄어 고른 번호가 없어지면 첫 규칙(없으면 직접입력)으로
        .onAppear { if let i = ruleIndex, !rechargeRules.indices.contains(i) { ruleIndex = rechargeRules.isEmpty ? nil : 0 } }
    }

    private func charge() {
        let rule = ruleIndex.flatMap { rechargeRules.indices.contains($0) ? rechargeRules[$0] : nil }
        guard let updated = PointRecharge.charged(customer, rule: rule, custom: customAmount, method: paymentMethod,
                                                  now: ISO8601DateFormatter().string(from: Date()), id: UUID().uuidString) else {
            error = "충전 금액을 입력해주세요."; return
        }
        customAmount = 0
        save(updated)
    }

    private func save(_ updated: Customer) {
        isSaving = true
        Task {
            do { try await onSave(updated); error = nil } catch {
                self.error = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
            isSaving = false
        }
    }

    // MARK: 예약

    @ViewBuilder private var reservations: some View {
        if groups == nil, loadFailed {
            RetryNotice(retry: onRetry)
        } else if groups == nil {
            DelayedProgressView().frame(maxWidth: .infinity).padding(.vertical, 8).accessibilityLabel("예약 불러오는 중")
        } else if groups?.isEmpty == true {
            Text("등록된 데이터가 없습니다").font(.footnote).foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        ForEach(groups ?? []) { group in
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("\(group.status.label) (\(group.items.count))")
                ForEach(group.items) { reservation in
                    let assignee = reservation.assigneeId.flatMap { assigneesById[$0] }
                    Button { onReservationTap(reservation) } label: {
                        ReservationInfoCard(
                            reservation: reservation,
                            serviceColorMap: serviceColorMap,
                            assigneeName: assignee?.name,
                            assigneeColor: Color(hex: assignee?.color),
                            showDate: true,
                            showPrice: true // 배지는 웹 getReservationState 그대로(묶음은 날짜 판정, 카드는 결제·상태)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#Preview {
    CustomersView()
        .environment(SessionStore())
        .environment(HeaderHub())
}
