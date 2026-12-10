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
