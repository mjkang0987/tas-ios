import SwiftUI

/// 설정 — 매장 정보 및 로그아웃. 웹의 `/settings/*` 허브에 대응하는 스켈레톤.
struct SettingsView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReminderScheduler.self) private var reminders
    @State private var notificationsDenied = false
    @State private var showStoreEdit = false
    @State private var showBookingSettings = false
    @State private var toast: Toast?

    /// 쿠폰·회원권·온라인예약은 서버(발급/차감 API·공개 예약 페이지)가 있어야 동작한다.
    /// 게스트에겐 매장 정보 편집에서 토글도 감추므로 설정 목록에서도 함께 감춘다.
    private var serverFeaturesAvailable: Bool { !session.isGuest }

    /// 온라인예약을 켰지만 공개 주소(슬러그)나 매장 연락처가 비어 있는 상태.
    /// 게스트는 설정 자체가 로그인 전용이라 판정에서 제외한다.
    private var bookingNeedsSetup: Bool {
        guard !session.isGuest, let store = session.currentStore, store.useOnlineBooking == true else { return false }
        let slug = store.bookingSlug ?? ""
        let contact = store.bookingSettings?.contactTel ?? ""
        return slug.isEmpty || contact.isEmpty
    }

    /// 웹 `isSettingsMenuVisible` — 로그인한 직원(오너 아님)은 관리 메뉴를 보지 않는다.
    private var isLoggedInStaff: Bool { session.user.map { $0.role != .owner } ?? false }
    @State private var confirmGuestLogout = false
    @State private var showGuide = false

    var body: some View {
        NavigationStack {
            // 웹 `/menu`: 흰 바탕 위 테두리 카드들(머리 카드 · 메뉴 · 고객센터·로그아웃 · 앱 전용 예약 알림) + 약관 링크
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 웹 `/menu` 머리 카드 — 매장 이름(작게) · 사용자(크게) · 이메일
                    VStack(alignment: .leading, spacing: 3) {
                        if let name = session.currentStore?.name, !name.isEmpty {
                            Text(name).font(.tasXSmall.weight(.semibold)).foregroundStyle(Color.textTertiary)
                        }
                        Text(session.isGuest ? "게스트" : (session.user?.name ?? "-")).font(.tasTitle.weight(.bold)).foregroundStyle(Color.textPrimary)
                        if !session.isGuest, let email = session.user?.email, !email.isEmpty {
                            Text(email).font(.tasSmall).foregroundStyle(Color.textTertiary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .menuCard()

                    // 웹 `SETTINGS_SUBMENU` 차례·이름·노출 조건(매출·고객 명단은 아래 탭에 있어 뺀다 — 웹 HIDDEN_IN_MENU)
                    // 멤버(스태프)는 웹처럼 계정 관리만 본다
                    if !isLoggedInStaff || session.user != nil {
                        menuGroup {
                            if !isLoggedInStaff {
                                menuButton("매장 관리", systemImage: "storefront") { showStoreEdit = true }
                                    .disabled(session.currentStore == nil)
                                if session.currentStore?.usePointSystem == true {
                                    NavigationLink { PointManageView() } label: { menuRow("적립금 관리", systemImage: "wonsign.circle") }
                                }
                                if serverFeaturesAvailable, session.currentStore?.useMembershipSystem == true {
                                    NavigationLink { MembershipsView() } label: { menuRow("회원권 관리", systemImage: "creditcard") }
                                }
                                if serverFeaturesAvailable, session.currentStore?.useCouponSystem == true {
                                    NavigationLink { CouponsView() } label: { menuRow("쿠폰 관리", systemImage: "ticket") }
                                }
                                if serverFeaturesAvailable, session.currentStore?.useOnlineBooking == true {
                                    menuButton("고객 예약 설정", systemImage: "calendar.badge.clock",
                                               // 토글만 켜고 주소·연락처를 비워두면 공개 예약 페이지가 열리지 않는다.
                                               note: bookingNeedsSetup ? "설정 필요" : nil) { showBookingSettings = true }
                                    // 웹처럼 공지는 고객 예약 페이지에 나가는 것이라 온라인예약을 켰을 때만
                                    NavigationLink { NoticesView() } label: { menuRow("공지사항 관리", systemImage: "megaphone") }
                                }
                                // 웹 차례(공지사항 다음) — 손님에게 보낼 확정·변경·취소 안내의 문구 틀
                                NavigationLink { MessageTemplatesView() } label: { menuRow("안내 메시지", systemImage: "text.bubble") }
                                NavigationLink { ServicesView() } label: { menuRow("\(session.labels.service) 관리", systemImage: "menucard") }
                                NavigationLink { AssigneesView() } label: { menuRow("\(session.labels.assignee) 관리", systemImage: "person.text.rectangle") }
                                // 웹처럼 서버 로그인 오너만(게스트는 계정이 없다)
                                if session.user?.role == .owner {
                                    NavigationLink { SNSLinkingView() } label: { menuRow("SNS 연동", systemImage: "link") }
                                    NavigationLink { MembersView() } label: { menuRow("멤버 관리", systemImage: "person.2") }
                                }
                            }
                            // 웹 `/mypage` — 로그인한 사람만(게스트는 계정이 없다)
                            if session.user != nil {
                                NavigationLink { AccountView() } label: { menuRow("계정 관리", systemImage: "person.crop.circle") }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        menuGroup {
                            Link(destination: AppConfig.apiBaseURL.appending(path: "inquiry")) {
                                menuRow("고객센터", systemImage: "envelope")
                            }
                            .accessibilityHint("웹 페이지 열기")
                            // 웹 '사용 안내' — 캘린더 화면 투어(MAIN_TOUR_STEPS)를 한 장으로
                            menuButton("사용 안내", systemImage: "questionmark.circle") { showGuide = true }
                            if session.user != nil {
                                Button { session.signOut() } label: { menuRow("로그아웃", systemImage: "rectangle.portrait.and.arrow.forward", chevron: false) }
                            } else if session.isGuest {
                                // 웹처럼 한 번 묻는다 — 게스트 데이터는 이 기기에만 있어 지우면 되돌릴 수 없다
                                Button { confirmGuestLogout = true } label: { menuRow("로그아웃", systemImage: "rectangle.portrait.and.arrow.forward", chevron: false) }
                                    // 누른 줄에 붙여야 묻는 창이 그 줄을 가리킨다
                                    // 웹 AsideGuestLogout 문구
                                    .alert("로그아웃할까요?", isPresented: $confirmGuestLogout) {
                                        Button("취소", role: .cancel) {}
                                        Button("로그아웃", role: .destructive) { session.logoutGuest() }
                                        // 웹·안드로이드 'SNS 계정 연동하기': 데이터를 두고 로그인 화면으로. 로그인하면 이관, '게스트로 사용하기'면 그대로 돌아온다
                                        Button("SNS 계정 연동하기") { session.exitGuest() }
                                    } message: {
                                        Text("이 기기에 저장된 예약·서비스·담당자·고객명단이 모두 삭제되며, 되돌릴 수 없습니다.\n\nSNS 계정을 연동하면 지금 데이터를 계정에 보관하고 다른 기기에서도 쓸 수 있습니다.")
                                    }
                            }
                        }
                        if session.isGuest {
                            footnote("게스트 데이터는 이 기기에만 저장돼요. 로그아웃하면 모두 삭제됩니다. 로그인하면 데이터를 계정으로 옮길 수 있어요.")
                        }
                    }

                    // 웹에 없는 앱 기능(지시자 2026-10-22) — 예약 시각 전 휴대폰 알림. 안드로이드와 같은 선택지.
                    VStack(alignment: .leading, spacing: 8) {
                        menuGroup {
                            HStack(spacing: 12) {
                                menuIcon("bell")
                                Text("예약 알림").font(.tasBody.weight(.semibold)).foregroundStyle(Color.textPrimary)
                                Spacer(minLength: 8)
                                Picker("예약 알림", selection: Binding(
                                    get: { reminders.leadMinutes },
                                    set: { minutes in
                                        reminders.setLeadMinutes(minutes)
                                        Task { notificationsDenied = !(await reminders.requestAuthorizationIfNeeded()) }
                                    }
                                )) {
                                    ForEach(ReservationReminder.leadOptions, id: \.self) { minutes in
                                        Text(ReservationReminder.leadLabel(minutes)).tag(minutes)
                                    }
                                }
                                .labelsHidden()
                                .tint(Color.textSecondary)
                            }
                            .menuRowFrame()
                        }
                        if notificationsDenied {
                            footnote("알림이 꺼져 있어 보낼 수 없어요. 설정 앱 › TAS › 알림에서 켜 주세요.")
                        }
                    }

                    // 웹 `/menu` 아래 약관 링크 — 웹 페이지를 브라우저로 연다
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 16) {
                            Link(destination: AppConfig.apiBaseURL.appending(path: "terms")) { Text("이용약관").expandedTapArea(vertical: 16, horizontal: 8) }
                            Link(destination: AppConfig.apiBaseURL.appending(path: "privacy")) { Text("개인정보처리방침").expandedTapArea(vertical: 16, horizontal: 8) }
                            if !session.isGuest {
                                Link(destination: AppConfig.apiBaseURL.appending(path: "dpa")) { Text("개인정보 처리위탁").expandedTapArea(vertical: 16, horizontal: 8) }
                            }
                        }
                        .font(.tasXSmall)
                        .foregroundStyle(Color.textTertiary)
                        .frame(minHeight: 44)
                        Text(AppConfig.apiBaseURL.absoluteString).font(.tasXSmall).foregroundStyle(Color.textTertiary)
                    }
                    .padding(.horizontal, 6)
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .readableWidth()
            }
            .background(Color(.systemBackground))
            .tabHeader("설정")
            .toast($toast)
            .task { notificationsDenied = !(await reminders.requestAuthorizationIfNeeded()) }
            .tasSheet(isPresented: $showGuide) { GuideView() }
            .tasSheet(isPresented: $showStoreEdit) {
                StoreSettingsEditView(onSaved: { toast = Toast(text: $0) }).environment(session)
            }
            .tasSheet(isPresented: $showBookingSettings) {
                BookingSettingsEditView().environment(session)
            }
        }
    }
}

extension SettingsView {
    /// 웹 `StyledRowIcon` — 30pt 연보라 네모(둥글기 6) 안 보라 아이콘.
    private func menuIcon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 17)) // 웹 18px 선 아이콘 — SF 는 같은 크기에서 더 커 보여 한 단계 낮춘다
            .foregroundStyle(Color.accentColor)
            .frame(width: 30, height: 30)
            .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }

    /// 웹 메뉴 줄 — 아이콘 네모 · 굵은 14 글자 · 오른쪽 화살표(밀어 들어가는 줄·시트 여는 줄·링크 모두 같은 모양).
    private func menuRow(_ title: String, systemImage: String, note: String? = nil, chevron: Bool = true) -> some View {
        HStack(spacing: 12) {
            menuIcon(systemImage)
            Text(title).font(.tasBody.weight(.semibold)).foregroundStyle(Color.textPrimary)
            Spacer(minLength: 8)
            if let note { Text(note).font(.tasSmall).foregroundStyle(Color.warningText) }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .menuRowFrame()
    }

    /// 시트를 여는 메뉴 줄 — 밀어 들어가는 줄(NavigationLink)과 같은 모양.
    private func menuButton(_ title: String, systemImage: String, note: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { menuRow(title, systemImage: systemImage, note: note) }
    }

    /// 웹 `StyledGroup` — 줄 사이 1px 선, 바깥은 테두리 카드.
    /// 선은 줄마다 위에 긋고(`menuRowFrame`) 카드를 1pt 끌어올려 잘라 첫 줄 선을 감춘다(웹 `&:first-child { border-top: none }`) —
    /// 조건부 줄이 많아 '첫 줄'을 따로 셀 수 없고, 줄 나누기(`Group(subviews:)`)는 iOS 18 부터다.
    private func menuGroup<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(spacing: 0) { rows() }
            .buttonStyle(.plain)
            .padding(.top, -1)
            .menuCard()
    }

    private func footnote(_ text: String) -> some View {
        Text(text).font(.tasSmall).foregroundStyle(Color.textTertiary).padding(.horizontal, 6)
    }
}

/// 웹 `StyledCard`(제목 + 본문) — 계정 관리·멤버 관리처럼 제목 달린 카드. 줄은 `menuRowFrame` 으로.
struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.tasBody.weight(.bold))
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .menuCard()
    }
}

extension APIError {
    /// 웹 설정 화면들의 실패 문구 — 네트워크면 '네트워크 오류가 발생했습니다.', 서버가 이유를 주면 그 문구, 아니면 `fallback`.
    static func userMessage(_ error: Error, fallback: String) -> String {
        switch error as? APIError {
        case .transport?: return "네트워크 오류가 발생했습니다."
        case let .server(_, message)?: return message ?? fallback
        default: return fallback
        }
    }
}

extension View {
    /// 웹 `StyledHeaderCard`·`StyledGroup` — 흰 바탕(어두우면 한 단 밝은 회색) · 1px 옅은 테두리 · 둥글기 8.
    func menuCard() -> some View {
        background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.dividerLine))
    }

    /// 웹 `rowBase` — 줄 높이 52 이상, 좌우 14, 줄 전체가 눌린다.
    func menuRowFrame() -> some View {
        padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .top) { Rectangle().fill(Color.dividerLine).frame(height: 1) }
    }
}

#Preview {
    SettingsView()
        .environment(SessionStore())
        .environment(HeaderHub())
        .environment(ReminderScheduler.shared)
}
