import SwiftUI
import GoogleSignIn
import UserNotifications

@main
struct TASApp: App {
    @State private var session = SessionStore()

    init() {
        // 예약 알림 — 앞에 있을 때 배너·누르면 상세. 앱이 꺼진 채 알림을 눌러 켜질 때도 받도록 시작하자마자 단다.
        UNUserNotificationCenter.current().delegate = ReminderScheduler.shared
    }

    /// 웹 탭(`MobileViewTabs`)처럼 글자 굵게 · 고른 칸만 보라(AccentColor — 어두운 화면 값 따로). 앱의 모든 세그먼트에 같이 건다.
    /// init 에서 부르면 앱 전체 tint 가 시스템 파랑으로 바뀐다(실측) — 첫 화면이 뜰 때 건다.
    private static func styleSegmentedControls() {
        let base = UIFont.preferredFont(forTextStyle: .footnote)
        let bold = UIFont(descriptor: base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor, size: 0)
        let font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: bold)
        let appearance = UISegmentedControl.appearance()
        appearance.setTitleTextAttributes([.font: font, .foregroundColor: UIColor(named: "AccentColor") ?? .systemPurple], for: .selected)
        appearance.setTitleTextAttributes([.font: font, .foregroundColor: UIColor.secondaryLabel], for: .normal)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(GuestStore.shared)
                .environment(ReminderScheduler.shared)
                .onAppear(perform: Self.styleSegmentedControls)
                .task { await session.bootstrap() }
                // 네이티브 Google 로그인 OAuth 콜백 URL 처리(리버스 클라이언트 ID 스킴).
                // Google URL이 아니면 handle이 false를 반환해 무해하다.
                .onOpenURL { url in
                    _ = GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}
