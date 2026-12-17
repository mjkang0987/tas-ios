import SwiftUI

/// 넓은 화면(iPad)에서 고르는 곳 — 웹 PC 왼쪽 메뉴(`Aside`) 항목과 같은 갈래.
enum AsideDestination: Hashable {
    case calendar, customers, revenue
    case point, membership, coupon, notice, message, service, assignee, sns, member, account
    /// 웹에 없는 앱 설정(예약 알림 등). 넓은 화면에선 설정 목록 화면이 따로 없어 여기로 연다.
    case appSettings
}

/// 머리 왼쪽 접기 단추가 쓰는 값 — 넓은 화면에서만 들어 있다(휴대폰은 nil).
struct WebAsideControl {
    var isVisible: Bool
    var toggle: () -> Void
}

extension EnvironmentValues {
    @Entry var webAside: WebAsideControl? = nil
}

/// 웹 PC 왼쪽 메뉴 — `Aside.tsx`·`Aside.styles.ts` 를 옮겼다(폭 200, 어두운 바탕, 고른 항목 보라 채움, 예약관리·설정 접기).
/// 줄 높이·간격은 웹 그대로: 큰 항목 36, 하위 32, 사이 2 (누르는 자리도 이 높이, 사용자 요청으로 iPad 메뉴만 44 대신 웹 값).
/// 가로 맞춤: 메뉴 안쪽 좌우 `inset`, 줄 안 `itemPad` → 글자·아이콘 시작선 하나(`textStart`), 하위만 `subIndent` 들임.
struct WebAside: View {
    @Binding var destination: AsideDestination
    let calendarMode: CalendarView.Mode
    let onCalendarMode: (CalendarView.Mode) -> Void
    let onCreateReservation: () -> Void
    let onCreateCustomer: () -> Void

    @Environment(SessionStore.self) private var session
    @State private var reservationOpen = true
    @State private var settingsOpen = true
    @State private var showStoreEdit = false
    @State private var showBookingSettings = false
    @State private var showGuide = false
    @State private var confirmGuestLogout = false
    @State private var toast: Toast?

    // 웹 globalStyle `--aside-*`
    static let width: CGFloat = 200
    private static let inset: CGFloat = 10
    private static let itemPad: CGFloat = 8
    private static let textStart = inset + itemPad
    private static let subIndent: CGFloat = 20 // 웹 StyledSubNavLink padding-left
    private static let gap: CGFloat = 2 // 웹 StyledNav gap
    private static let background = Color(hex: "#1C1C1E") ?? .black
    private static let text = Color(hex: "#F5F5F7") ?? .white
    private static let divider = Color.white.opacity(0.12)

    private var isOwner: Bool { session.user?.role == .owner }
    private var isLoggedInStaff: Bool { session.user != nil && !isOwner }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("LogoWhite")
                .resizable().scaledToFit()
                .frame(height: 30)
                .padding(.leading, Self.textStart - 4) // 로고 SVG 안쪽 왼쪽 빈자리(약 4) 만큼 당겨 글자 시작선에 맞춤
                .frame(height: 48, alignment: .leading)
                .accessibilityLabel("TAS")
            identity
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    nav
                    divider.padding(.horizontal, Self.inset)
                    bottomItems
                }
            }
            .scrollIndicators(.never)
        }
        .frame(width: Self.width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        // 위(상태 막대) 띠는 비워 둔다: 상태 막대 글자색은 앱 전체에 하나라 화면에 따라 어두운 바탕 위에 검은 글자가 된다
        .background(Self.background.ignoresSafeArea(edges: [.bottom, .leading]))
        .foregroundStyle(Self.text)
        .environment(\.colorScheme, .dark) // 어두운 바탕 위 시스템 색(알림 창 등)이 맞게
        .toast($toast)
        .tasSheet(isPresented: $showGuide) { GuideView() }
        .tasSheet(isPresented: $showStoreEdit) {
            StoreSettingsEditView(onSaved: { toast = Toast(text: $0) }).environment(session)
        }
        .tasSheet(isPresented: $showBookingSettings) { BookingSettingsEditView().environment(session) }
    }

    // MARK: 매장·사용자 (웹 StyledStoreNameLink · StyledUserInfoLink · StyledGuestInfo)

    @ViewBuilder private var identity: some View {
        if let name = session.currentStore?.name, !name.isEmpty {
            Text(name)
                .font(.tasXSmall.weight(.medium))
                .opacity(0.6)
                .padding(.leading, Self.textStart)
                .padding(.trailing, Self.inset)
                .padding(.bottom, 6)
        }
        VStack(alignment: .leading, spacing: 2) {
            Text(session.isGuest ? "게스트" : (session.user?.name ?? "-"))
                .font(.tasSmall.weight(.semibold))
            if !session.isGuest, let email = session.user?.email, !email.isEmpty {
                Text(email).font(.tasXSmall).opacity(0.7).lineLimit(1)
            }
        }
        .padding(.leading, Self.textStart)
        .padding(.trailing, Self.inset)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if session.user != nil {
                Rectangle().fill(Self.divider).frame(height: 1).padding(.horizontal, Self.inset)
            }
        }
    }

    // MARK: 메뉴 (웹 StyledNav 위 8. 웹은 왼쪽 0 이지만 앱은 보라 칸이 양옆에서 뜨게 좌우 같은 inset)

    private var nav: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            accordion("예약관리", icon: "calendarManage", isOpen: $reservationOpen) {
                ForEach(CalendarView.Mode.allCases, id: \.self) { mode in
                    subItem(Self.modeTitle(mode), icon: Self.modeIcon(mode),
                            active: destination == .calendar && calendarMode == mode) {
                        destination = .calendar
                        onCalendarMode(mode)
                    }
                }
            }
            divider
            // 웹 StyledCreateButton — 채움 없이 흰 글자
            plainItem("예약추가", icon: "create", dimmed: false) {
                destination = .calendar
                onCreateReservation()
            }
            plainItem("고객추가", icon: "customerAdd", dimmed: false) {
                destination = .customers
                onCreateCustomer()
            }
            divider
            accordion("설정", icon: "settings", isOpen: $settingsOpen) { settingsItems }
        }
        .padding(.top, 8)
        .padding(.horizontal, Self.inset)
    }

    /// 웹 `SETTINGS_SUBMENU` 차례·노출 조건(`isSettingsMenuVisible`). 앱에 화면이 없는 네이버는 뺀다.
    @ViewBuilder private var settingsItems: some View {
        let store = session.currentStore
        if !isLoggedInStaff {
            subItem("매출", icon: "revenue", active: destination == .revenue) { destination = .revenue }
            subItem("매장 관리", icon: "store", active: false) { showStoreEdit = true }
                .disabled(store == nil)
            if store?.usePointSystem == true {
                subItem("적립금 관리", icon: "point", active: destination == .point) { destination = .point }
            }
            if !session.isGuest, store?.useMembershipSystem == true {
                subItem("회원권 관리", icon: "membership", active: destination == .membership) { destination = .membership }
            }
            if !session.isGuest, store?.useCouponSystem == true {
                subItem("쿠폰 관리", icon: "coupon", active: destination == .coupon) { destination = .coupon }
            }
            if !session.isGuest, store?.useOnlineBooking == true {
                subItem("고객 예약 설정", icon: "booking", active: false) { showBookingSettings = true }
                subItem("공지사항 관리", icon: "notice", active: destination == .notice) { destination = .notice }
            }
            subItem("안내 메시지", icon: "message", active: destination == .message) { destination = .message }
            subItem("\(session.labels.service) 관리", icon: "service", active: destination == .service) { destination = .service }
            subItem("\(session.labels.assignee) 관리", icon: "assignee", active: destination == .assignee) { destination = .assignee }
        }
        subItem("고객 명단", icon: "customers", active: destination == .customers) { destination = .customers }
        // 웹처럼 서버 로그인 오너만(게스트·멤버는 숨김)
        if isOwner {
            subItem("SNS 연동", icon: "sns", active: destination == .sns) { destination = .sns }
            subItem("멤버 관리", icon: "member", active: destination == .member) { destination = .member }
        }
        if session.user != nil {
            subItem("계정 관리", icon: "account", active: destination == .account) { destination = .account }
        }
        // 앱에만 있는 예약 알림 — 휴대폰은 설정 탭에 있다
        subItem("앱 설정", icon: "notice", active: destination == .appSettings) { destination = .appSettings }
    }

    // MARK: 아래 (웹 StyledInquiryLink · StyledHelpButton · StyledLogoutButton · StyledLegalLinks)

    private var bottomItems: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            Link(destination: AppConfig.apiBaseURL.appending(path: "inquiry")) {
                rowLabel("고객센터", icon: "inquiry")
            }
            .opacity(0.7)
            .accessibilityHint("웹 페이지 열기")
            plainItem("사용 안내", icon: "guide", dimmed: true) { showGuide = true }
            plainItem("로그아웃", icon: "logout", dimmed: true) {
                if session.isGuest { confirmGuestLogout = true } else { session.signOut() }
            }
            // 웹 AsideGuestLogout 문구 — 게스트 데이터는 이 기기에만 있어 지우면 되돌릴 수 없다
            .alert("로그아웃할까요?", isPresented: $confirmGuestLogout) {
                Button("취소", role: .cancel) {}
                Button("로그아웃", role: .destructive) { session.logoutGuest() }
                // 웹·안드로이드 'SNS 계정 연동하기': 데이터를 두고 로그인 화면으로. 로그인하면 이관, '게스트로 사용하기'면 그대로 돌아온다
                Button("SNS 계정 연동하기") { session.exitGuest() }
            } message: {
                Text("이 기기에 저장된 예약·서비스·담당자·고객명단이 모두 삭제되며, 되돌릴 수 없습니다.\n\nSNS 계정을 연동하면 지금 데이터를 계정에 보관하고 다른 기기에서도 쓸 수 있습니다.")
            }
            VStack(alignment: .leading, spacing: 0) {
                legalLink("이용약관", path: "terms")
                legalLink("개인정보처리방침", path: "privacy")
                if !session.isGuest { legalLink("개인정보 처리위탁", path: "dpa") }
            }
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, Self.inset)
    }

    // MARK: 줄 모양

    private var divider: some View {
        Rectangle().fill(Self.divider).frame(height: 1).padding(.vertical, 8)
    }

    /// 웹 StyledAccordionToggle — 왼쪽 아이콘·이름, 오른쪽 꺾쇠(펼치면 위, 접으면 아래).
    private func accordion<Content: View>(_ title: String, icon: String, isOpen: Binding<Bool>,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isOpen.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 8) {
                    menuIcon(icon)
                    Text(title)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .rotationEffect(.degrees(isOpen.wrappedValue ? 270 : 90))
                }
                .font(.tasSmall.weight(.medium))
                .padding(.horizontal, Self.itemPad)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen.wrappedValue ? "펼침" : "접힘")
            if isOpen.wrappedValue { content() }
        }
    }

    /// 웹 StyledSubNavLink — 높이 32, 왼쪽 20 들임, 고르면 보라 채움·흰 글자, 아니면 흐리게(0.8).
    private func subItem(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                menuIcon(icon)
                Text(title).lineLimit(1)
            }
            .font(.tasSmall.weight(.medium))
            .padding(.leading, Self.subIndent)
            .padding(.trailing, Self.itemPad)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(active ? Color.brandFill : .clear, in: RoundedRectangle(cornerRadius: 6))
            .opacity(active ? 1 : 0.8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func plainItem(_ title: String, icon: String, dimmed: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, icon: icon) }
            .buttonStyle(.plain)
            .opacity(dimmed ? 0.7 : 1)
    }

    private func rowLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            menuIcon(icon)
            Text(title).lineLimit(1)
        }
        .font(.tasSmall.weight(.medium))
        .padding(.horizontal, Self.itemPad)
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func legalLink(_ title: String, path: String) -> some View {
        Link(destination: AppConfig.apiBaseURL.appending(path: path)) {
            Text(title)
                .font(.tasTiny)
                .opacity(0.55)
                .padding(.horizontal, Self.itemPad)
                .frame(minHeight: 32, alignment: .leading)
                .contentShape(Rectangle())
        }
    }

    /// 웹 AsideMenuIcon 을 옮긴 그림(16, 선 1.8) — 글자색을 따른다.
    private func menuIcon(_ name: String) -> some View {
        Image("aside.\(name)")
            .resizable()
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }

    // 웹 constants `ASIDE` 이름·아이콘
    static func modeTitle(_ mode: CalendarView.Mode) -> String {
        switch mode {
        case .day: "일별"
        case .three: "3일"
        case .week: "주별"
        case .month: "월별"
        case .year: "연별"
        }
    }

    static func modeIcon(_ mode: CalendarView.Mode) -> String {
        switch mode {
        case .day: "day"
        case .three: "three"
        case .week: "week"
        case .month: "month"
        case .year: "year"
        }
    }
}

/// 웹 Header `StyledAsideToggle` — 넓은 화면 머리 맨 왼쪽(32, 아이콘 18). 휴대폰에선 그리지 않는다.
struct AsideToggleButton: View {
    @Environment(\.webAside) private var webAside

    var body: some View {
        if let webAside {
            Button(action: webAside.toggle) {
                Image(webAside.isVisible ? "aside.toggleOpen" : "aside.toggleClosed")
                    .resizable()
                    .frame(width: 22, height: 22) // 머리 줄 아이콘(tasHeaderIcon 22)과 같은 크기
                    .foregroundStyle(Color.textSecondary)
                    .frame(width: 32, height: 32)
                    .expandedTapArea(vertical: 6, horizontal: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(webAside.isVisible ? "사이드바 접기" : "사이드바 펼치기")
        }
    }
}
