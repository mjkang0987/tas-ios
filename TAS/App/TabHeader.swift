import SwiftUI

/// 웹 `Header` 의 종·돋보기를 어느 탭에서 눌러도 같은 곳으로 보낸다 — 알림 센터는 캘린더, 고객 검색은 고객 탭.
/// 종 표시(처리할 일 수·곧 시작 점)는 예약을 들고 있는 캘린더가 센 값을 같이 쓴다.
@Observable final class HeaderHub {
    /// 넓은 화면 왼쪽 메뉴(`WebAside`)의 보기 바꾸기·예약추가·고객추가도 같은 길로 보낸다.
    enum Action: Equatable { case notifications, search, calendarMode(CalendarView.Mode), createReservation, createCustomer }
    var pending: Action?
    /// 캘린더가 지금 보여 주는 보기 — 왼쪽 메뉴가 고른 줄을 칠한다.
    var calendarMode: CalendarView.Mode = .day
    var bellCount = 0
    var bellDot = false
}

extension View {
    /// 고객·매출·설정 탭 머리 — 웹 `Header`(휴대폰): 왼쪽 제목(18 굵게) · 오른쪽 종 · 돋보기(+ `trailing`), 아래 1px 선.
    /// 툴바 대신 화면 위에 그린다(iOS 26 툴바는 제목을 유리 알약에 담아 웹과 달라진다). 밀어 들어간 화면은 원래 툴바.
    func tabHeader<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) -> some View {
        modifier(TabHeaderModifier(title: title, trailing: trailing()))
    }
}

private struct TabHeaderModifier<Trailing: View>: ViewModifier {
    let title: String
    let trailing: Trailing
    @Environment(HeaderHub.self) private var hub

    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 4) {
                    AsideToggleButton()
                    Text(title)
                        .font(.tasTitle.weight(.bold))
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    NotificationBellButton(count: hub.bellCount, dot: hub.bellDot) { hub.pending = .notifications }
                        .frame(minWidth: 44, minHeight: 44)
                    Button { hub.pending = .search } label: {
                        Image(systemName: "magnifyingglass").font(.tasHeaderIcon).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("고객검색")
                    trailing
                }
                .foregroundStyle(Color.textPrimary)
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .frame(minHeight: 48)
                .background(Color(.systemBackground))
                .overlay(alignment: .bottom) { Rectangle().fill(Color.dividerLine).frame(height: 1) }
            }
    }
}

extension View {
    /// 레이어(시트) 머리 — 웹 `Layer` 머리: 왼쪽 제목(16 굵게) · 오른쪽 테두리 버튼(`trailing`, `.action()` 모양) · 테두리 ×, 아래 1px 선.
    /// 탭 머리와 같은 이유로 툴바 대신 그린다. 시트 안에서 밀어 들어간 화면은 원래 툴바(뒤로 가기).
    /// `subtitle` 은 제목 옆 작은 회색 글자(웹 `StyledHeaderTitleGroupText`, 예: 고객 · 번호).
    func layerHeader<Trailing: View>(_ title: String, subtitle: String? = nil, onClose: @escaping () -> Void,
                                     @ViewBuilder trailing: () -> Trailing = { EmptyView() }) -> some View {
        modifier(LayerHeaderModifier(title: title, subtitle: subtitle, onClose: onClose, trailing: trailing()))
    }
}

private struct LayerHeaderModifier<Trailing: View>: ViewModifier {
    let title: String
    var subtitle: String?
    let onClose: () -> Void
    let trailing: Trailing

    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.tasLarge.weight(.bold))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle).font(.tasSmall).foregroundStyle(Color.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    trailing.buttonStyle(.action())
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.tasMedium.weight(.semibold))
                            .expandedTapArea(vertical: 0, horizontal: 6) // 아이콘 버튼 폭 37 → 누르는 자리 44 이상
                    }
                    .buttonStyle(.action())
                    .accessibilityLabel("닫기")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 2) // 버튼이 위아래 6씩 누름 여백을 가져 웹 8에서 그만큼 뺀다
                .background(Color(.systemBackground))
                .overlay(alignment: .bottom) { Rectangle().fill(Color.dividerLine).frame(height: 1) }
            }
    }
}

/// 레이어 바닥 버튼 줄 — 웹 `Layer` footer: 오른쪽 정렬, 간격 6, 위 1px 선. `.safeAreaInset(edge: .bottom)`에 넣는다.
struct LayerFooter<Buttons: View>: View {
    /// 저장 실패 문구 — 본문에 두면 긴 폼·키보드에 가려져 버튼이 안 먹는 것처럼 보인다.
    var error: String? = nil
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let error {
                Text(error).font(.tasMedium).foregroundStyle(Color.dangerText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                buttons
            }
        }
        // 버튼이 위아래 6씩 누름 여백을 가져 웹 10 14 14에서 그만큼 뺀다
        .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 8)
        .background(Color(.systemBackground))
        .overlay(alignment: .top) { Rectangle().fill(Color.dividerLine).frame(height: 1) }
    }
}

/// 웹 `StyledMobileAddPill` — 머리 오른쪽 보라 알약('＋ 예약'·'＋ 고객'). 캘린더 '＋ 예약'과 같은 모양.
struct AddPillButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.webAside) private var webAside

    var body: some View {
        // 넓은 화면은 웹 PC 처럼 왼쪽 메뉴의 예약추가·고객추가가 맡는다(웹 StyledMobileAddPill 은 휴대폰만)
        if webAside == nil { pill }
    }

    private var pill: some View {
        Button(action: action) {
            Label(title, systemImage: "plus").font(.tasBody.weight(.semibold))
                // 흰 글자 고정: 탭 머리가 줄 전체에 진한 글자색을 깔아 보라 위에 진한 글자가 됐었다(웹 흰 글자)
                .foregroundStyle(.white)
                .expandedTapArea(vertical: 14, horizontal: 0) // 버튼 모양 여백 밖에서 글자 기준으로 넓혀야 44(글자 약 17 + 위아래 14)
        }
        .buttonStyle(.borderedProminent)
        .tint(.brandFill)
    }
}
