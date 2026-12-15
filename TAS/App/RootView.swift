import SwiftUI

/// Top-level router: login gate → main tabs.
struct RootView: View {
    @Environment(SessionStore.self) private var session
    @Environment(GuestStore.self) private var guest

    var body: some View {
        content
            // 글자를 따로 정하지 않은 곳(목록 행·입력칸 등)도 웹 본문 크기(14)로 — 공용 단계는 `Theme.swift`
            .font(.tasBody)
            // 한국어 전용 앱 — 기기 언어가 영어여도 날짜 고르기·요일이 웹처럼 한국어('2026년 10월 24일')로 나오게
            .environment(\.locale, Locale(identifier: "ko_KR"))
            // 게스트 데이터를 올리기 전에 계정에 처리위탁 동의가 없으면 먼저 받는다(웹 ConsentDpaLayer).
            .tasSheet(isPresented: consentBinding) { ConsentDpaSheet() }
            // 동의 안 함으로 로그아웃한 결과 등 — 화면이 바뀌어도 보이게 맨 위에 붙인다
            .toast(Binding(get: { session.toast }, set: { session.toast = $0 }))
            // 로그인 직후 게스트 데이터가 있고 계정에 이미 매장이 있으면 이관 확인.
            .alert("게스트 데이터 이관", isPresented: migrationConfirmBinding) {
                Button("취소", role: .cancel) { session.cancelMigration() }
                Button("이관") { Task { await session.confirmMigration() } }
            } message: {
                Text("이미 설정된 매장이 있습니다. 이 기기의 게스트 데이터를 계정으로 이관할까요?")
            }
            // 이관 뒤 기존 담당자와 이름이 같은 새 담당자 — 쌍마다 하나씩(웹 GuestMigrationLayer '담당자 병합').
            .alert("\(session.labels.assignee) 병합", isPresented: assigneeMergeBinding, presenting: session.assigneeMergePairs.first) { _ in
                Button("따로 유지") { Task { await session.resolveAssigneeMerge(merge: false) } }
                // 웹처럼 병합이 기본
                Button("병합") { Task { await session.resolveAssigneeMerge(merge: true) } }.keyboardShortcut(.defaultAction)
            } message: { pair in
                // 업종 용어(선생님·룸 등)에 와/과·라면/이라면이 갈리지 않게 문구를 짰다
                Text("게스트 데이터에 기존과 이름이 같은 \(session.labels.assignee.josa(.iGa)) 있습니다. 둘이 같다면 병합을 선택해 예약을 합쳐주세요.\n\n\(pair.existingAssignee.name) + \(pair.newAssignee.name) (게스트)")
            }
            .alert("알림", isPresented: migrationMessageBinding) {
                Button("확인", role: .cancel) { session.migrationMessage = nil }
            } message: {
                Text(session.migrationMessage ?? "")
            }
    }

    @ViewBuilder private var content: some View {
        switch session.state {
        case .loading:
            ProgressView("불러오는 중…")
        case .signedOut:
            LoginView()
        case .guest:
            // 게스트 진입 순서: 약관 동의 → 온보딩 → 메인.
            if !guest.hasConsented {
                GuestConsentView()
            } else if guest.isOnboarded {
                MainTabView()
            } else {
                GuestOnboardingView()
            }
        case .signedIn:
            // 이관·병합이 끝나면 새로 만들어 서버 데이터를 다시 받는다(웹 clearLocalAndReload)
            MainTabView().id(session.dataEpoch)
        }
    }

    /// 닫기는 시트 버튼(동의·동의 안 함)만 한다 — 쓸어 내리기는 시트가 막는다.
    private var consentBinding: Binding<Bool> {
        Binding(get: { session.pendingConsent }, set: { _ in })
    }

    private var migrationConfirmBinding: Binding<Bool> {
        Binding(get: { session.pendingMigration }, set: { if !$0 { session.pendingMigration = false } })
    }

    /// 병합 요청 중엔 내려 두고, 끝나면 다음 쌍을 띄운다. 닫기는 버튼 동작(resolveAssigneeMerge)이 맡는다.
    private var assigneeMergeBinding: Binding<Bool> {
        Binding(get: { !session.assigneeMergePairs.isEmpty && !session.isMergingAssignee }, set: { _ in })
    }

    private var migrationMessageBinding: Binding<Bool> {
        Binding(get: { session.migrationMessage != nil }, set: { if !$0 { session.migrationMessage = nil } })
    }
}

/// Primary navigation, mirroring the web app's top-level pages
/// (캘린더 `/`, 주소록 `/address`, 매출 `/settings/revenue`, 설정 `/menu`).
/// 좁은 화면은 웹 `MobileTabBar`와 항목·순서를 맞춘 아래 탭 — 탭바에 올린 화면은 설정 목록에서 뺀다
/// (웹 `pages/menu.tsx`의 `HIDDEN_IN_MENU`와 같은 규칙).
/// 넓은 화면(iPad 가로·세로)은 웹 PC 처럼 왼쪽 메뉴(`WebAside`) + 고른 화면 — 웹 641px 이상과 같은 갈림.
struct MainTabView: View {
    private enum Tab { case calendar, customers, revenue, settings }
    @State private var tab: Tab = .calendar
    @State private var destination: AsideDestination = .calendar
    @State private var hub = HeaderHub()
    /// 웹 localStorage `aside-visible` 처럼 접은 상태를 기억한다
    @AppStorage("aside-visible") private var asideVisible = true
    @Environment(ReminderScheduler.self) private var reminders
    @Environment(SessionStore.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isWide: Bool { sizeClass == .regular }
    /// 설정 아래 화면(적립금·서비스 등)은 탭 위에 덮어 보인다 — 휴대폰에선 설정 목록에서 밀어 들어가는 화면들
    private var showsSettingsScreen: Bool { isWide && Self.tab(for: destination) == nil }

    var body: some View {
        // 넓은·좁은 화면이 같은 TabView 를 쓴다: iPad 창 크기를 바꿔(Split View 등) 갈래가 바뀌어도
        // 캘린더·고객·매출이 새로 만들어지지 않아 보던 날짜·열린 시트가 그대로다. 넓은 화면은 탭 막대만 숨기고 왼쪽 메뉴를 붙인다.
        HStack(spacing: 0) {
            if isWide && asideVisible {
                WebAside(
                    destination: $destination,
                    calendarMode: hub.calendarMode,
                    onCalendarMode: { hub.pending = .calendarMode($0) },
                    onCreateReservation: { hub.pending = .createReservation },
                    onCreateCustomer: { hub.pending = .createCustomer }
                )
                .transition(.move(edge: .leading))
            }
            ZStack {
                tabs
                    .allowsHitTesting(!showsSettingsScreen)
                    .accessibilityHidden(showsSettingsScreen)
                if showsSettingsScreen { settingsScreen }
            }
        }
        .environment(\.webAside, isWide ? WebAsideControl(isVisible: asideVisible) {
            withAnimation(.easeInOut(duration: 0.25)) { asideVisible.toggle() }
        } : nil)
        .environment(hub)
        // 메뉴에서 고른 화면 ↔ 탭: 넓은 화면에서 고른 것이 좁아져도 맞는 탭으로, 반대도 같게
        .onChange(of: destination) { _, dest in
            if let t = Self.tab(for: dest) { tab = t } else { tab = .settings }
        }
        .onChange(of: tab) { _, t in
            if Self.tab(for: destination) != t, !(t == .settings && Self.tab(for: destination) == nil) {
                destination = Self.destination(for: t)
            }
        }
        // 머리의 종·돋보기와 왼쪽 메뉴의 동작 — 받는 화면으로 먼저 옮긴다(받은 화면이 pending 을 비운다)
        .onChange(of: hub.pending) { _, action in
            switch action {
            case .notifications, .calendarMode, .createReservation:
                destination = .calendar
            case .search, .createCustomer:
                destination = .customers
            case nil: break
            }
        }
        // 예약 알림은 기본이 켜짐(30분 전)이라 처음 한 번 권한을 묻는다 — 안 물으면 조용히 안 울린다
        .task { await reminders.requestAuthorizationIfNeeded() }
        // 예약 알림을 눌러 들어오면 캘린더 탭으로 — 상세는 캘린더가 연다
        .onChange(of: reminders.pendingReservationId) { _, id in
            if id != nil { destination = .calendar }
        }
        // 전날 안내 알림도 캘린더 탭으로 — 목록은 캘린더가 연다
        .onChange(of: reminders.pendingNoticeDate, initial: true) { _, date in
            if date != nil { destination = .calendar }
        }
        // 매장의 전날 안내 알림 설정 → 알림을 다시 건다(설정 변경·다른 기기에서 바꾼 값 모두)
        .onChange(of: session.currentStore?.noticeAlerts, initial: true) { _, alerts in
            reminders.setNoticeAlerts(alerts ?? .default)
        }
    }

    private static func tab(for dest: AsideDestination) -> Tab? {
        switch dest {
        case .calendar: .calendar
        case .customers: .customers
        case .revenue: .revenue
        case .appSettings: .settings
        default: nil
        }
    }

    private static func destination(for tab: Tab) -> AsideDestination {
        switch tab {
        case .calendar: .calendar
        case .customers: .customers
        case .revenue: .revenue
        case .settings: .appSettings
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            CalendarView()
                .tabItem { Label("캘린더", systemImage: "calendar") }
                .tag(Tab.calendar)
                .toolbar(isWide ? .hidden : .automatic, for: .tabBar)

            CustomersView()
                .tabItem { Label("고객", systemImage: "person.2") }
                .tag(Tab.customers)
                .toolbar(isWide ? .hidden : .automatic, for: .tabBar)

            RevenueView()
                .tabItem { Label("매출", systemImage: "wonsign") }
                .tag(Tab.revenue)
                .toolbar(isWide ? .hidden : .automatic, for: .tabBar)

            SettingsView()
                .tabItem { Label("설정", systemImage: "gearshape") }
                .tag(Tab.settings)
                .toolbar(isWide ? .hidden : .automatic, for: .tabBar)
        }
    }

    /// 왼쪽 메뉴 '설정' 아래 화면 — 휴대폰에선 설정 목록에서 밀어 들어가는 화면들.
    private var settingsScreen: some View {
        NavigationStack {
            settingsRoot
                // 접은 메뉴를 다시 펴는 단추 — 이 화면들은 탭 머리 대신 기본 툴바를 쓴다
                .toolbar { ToolbarItem(placement: .topBarLeading) { AsideToggleButton() } }
        }
        .id(destination)
    }

    @ViewBuilder private var settingsRoot: some View {
        switch destination {
        case .point: PointManageView()
        case .membership: MembershipsView()
        case .coupon: CouponsView()
        case .notice: NoticesView()
        case .message: MessageTemplatesView()
        case .service: ServicesView()
        case .assignee: AssigneesView()
        case .sns: SNSLinkingView()
        case .member: MembersView()
        case .account: AccountView()
        default: EmptyView()
        }
    }
}

#Preview {
    MainTabView()
        .environment(SessionStore())
        .environment(ReminderScheduler.shared)
}
