import SwiftUI

/// Loadable 상태(idle/loading/failed/loaded)의 공통 분기 뷰.
/// 각 화면이 반복하던 switch 보일러플레이트를 한 곳으로.
struct LoadableView<Value, Content: View>: View {
    let state: Loadable<Value>
    var loadingText: String = "불러오는 중…"
    @ViewBuilder var content: (Value) -> Content

    var body: some View {
        switch state {
        case .idle, .loading:
            // 본문 자리를 다 채운다 — 작게 두면 `.safeAreaInset` 으로 붙인 머리(`tabHeader`)가 같이 화면 가운데로 내려온다
            ProgressView(loadingText).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView(
                "불러오지 못했습니다",
                systemImage: "exclamationmark.triangle",
                description: Text(message)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let value):
            content(value)
        }
    }
}

/// 받는 중 표시: 처음 0.3초는 자리만 비워 두고(같은 높이), 그래도 안 끝나면 스피너(웹 #367·안드로이드 #73 공통 규칙).
/// 빠른 응답에서 스피너가 번쩍여 새 깜빡임처럼 보이지 않게 한다. 판정은 `DelayedSpinner`.
struct DelayedProgressView: View {
    @State private var spinner = DelayedSpinner()

    var body: some View {
        ProgressView()
            .opacity(spinner.isVisible ? 1 : 0)
            .accessibilityHidden(!spinner.isVisible)
            .task { await spinner.wait() }
            .onDisappear { spinner.finish() } // 받아서 자리가 값으로 바뀌었다
    }
}

/// `DelayedProgressView` 의 판정. 기다리기(sleep)를 주입해 테스트한다.
@MainActor @Observable
final class DelayedSpinner {
    static let delay: Duration = .milliseconds(300)
    private(set) var isVisible = false
    private var isFinished = false
    private let sleep: (Duration) async throws -> Void

    init(sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.sleep = sleep
    }

    /// 0.3초를 기다리고, 그때도 받는 중이면 스피너를 보인다. 취소되면 아무것도 하지 않는다.
    func wait() async {
        do { try await sleep(Self.delay) } catch { return }
        if !isFinished { isVisible = true }
    }

    /// 받았다. 바로 숨기고, 늦게 끝난 기다리기도 다시 보이게 하지 않는다.
    func finish() {
        isFinished = true
        isVisible = false
    }
}

/// 자리 안에서 받지 못했음을 알리고 다시 받게 한다(웹 #369 '오류 + 다시 시도'). 빈 목록·0건 대신 보인다.
struct RetryNotice: View {
    var message = CalendarViewModel.loadFailedText
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text(message).font(.footnote).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
            // borderless: List 행 안에서도 행 전체가 아닌 이 버튼만 눌린다
            Button("다시 시도", action: retry).buttonStyle(.borderless).font(.footnote.weight(.semibold)).frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}
