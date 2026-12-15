import SwiftUI

/// 공용 디자인 값 — 웹 `styles/globalStyle.ts`·안드로이드 `TasTokens.kt` 와 같은 값(지시자 2026-10-24: 세 플랫폼 일관성).
/// 밝은 값은 웹 그대로, 어두운 값은 같은 색을 어두운 바탕에 맞춘 것(글자 7:1 이상, 바탕이 카드와 구분). 시스템 테마를 따라간다.
/// 화면에서 색·글자 크기를 직접 적지 말고 여기 이름을 쓴다.
extension Color {
    // MARK: 글자 — 웹 --black-color · --dark-gray-color · --dark-gray-color2
    static let textPrimary = adaptive(light: "#212121", dark: "#F5F5F7")
    static let textSecondary = adaptive(light: "#525252", dark: "#D1D1D6")
    static let textTertiary = adaptive(light: "#6E6E6E", dark: "#AEAEB2")

    // MARK: 선 — 웹 --border-color · --light-gray-color
    static let borderLine = adaptive(light: "#CCCCCC", dark: "#48484A")
    static let dividerLine = adaptive(light: "#E3E3E3", dark: "#3A3A3C")

    // MARK: 의미 색(글자로 쓰는 것) — 웹 --success-text · --warning-text · --info-color · --caution-color · --orange-color
    static let successText = adaptive(light: "#15803D", dark: "#A8DAB5")
    static let warningText = adaptive(light: "#92400E", dark: "#FDE68A")
    static let infoText = adaptive(light: "#1660CC", dark: "#AECBFA")
    static let cautionText = adaptive(light: "#806600", dark: "#F6D860")
    /// 주황(현재 시각 선·강조 점) — 웹 --orange-color. 글자에는 쓰지 않는다(흰 바탕 대비 부족).
    static let accentOrange = Color(hex: "#FF7300") ?? .orange
    /// 네이버 — 웹 --naver-color(흰 글자 바탕).
    static let naverFill = Color(hex: "#208200") ?? .green
    /// 파랑 글자(적립금 증감 등) — 웹 --blue-color hsl(196,100%,32%).
    static let blueText = adaptive(light: "#0080A3", dark: "#7FD4F0")
    /// 흰 글자를 얹는 파랑 채움(매출 고른 기간·담당자 칩) — 웹 --blue-fill. 어두운 화면에서도 같은 값(웹과 같음).
    static let blueFill = Color(hex: "#0080A3") ?? .blue
    /// 뒤집은 채움(매출 고른 보기 탭) — 웹 --inverse-bg · --inverse-text.
    static let inverseFill = adaptive(light: "#212121", dark: "#F5F5F7")
    static let inverseText = adaptive(light: "#FFFFFF", dark: "#1C1C1E")
    /// 옅은 파랑 바탕(매출 고른 기준 탭) — 웹 --info-bg rgba(45,127,249,.1 / .22).
    static let infoFill = Color(uiColor: UIColor { UIColor(red: 45 / 255, green: 127 / 255, blue: 249 / 255, alpha: $0.userInterfaceStyle == .dark ? 0.22 : 0.1) })
    /// 흰 글자를 얹는 위험 채움(알림 개수 배지 등) — 웹 --danger-color. 모드와 상관없이 고정(흰 글자 4.9:1).
    static let dangerFill = Color(hex: "#C93A30") ?? .red
    /// 신규 고객 — 웹 --new-customer-color.
    static let newCustomerText = adaptive(light: "#00756A", dark: "#8EE6DA")
}

/// 글자 단계 — 웹 18 / 16 / 14 / 13 / 12 / 11px 과 같은 pt.
/// iOS 글자 크기 설정(Dynamic Type)을 따라 함께 커지도록 가까운 시스템 단계에 묶는다(안드로이드 sp 와 같은 방식).
/// 시스템 글꼴에는 `relativeTo` 가 없어 `.custom` 을 쓴다 — 없는 이름은 시스템 글꼴로 바뀌고 크기 따라가기는 그대로 산다.
extension Font {
    private static func scaled(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(".AppleSystemUIFont", size: size, relativeTo: style)
    }

    /// 18 — 웹 --big-font(레이어 제목·큰 숫자)
    static let tasTitle = scaled(18, .headline).weight(.semibold)
    /// 16 — 웹 --large-font
    static let tasLarge = scaled(16, .callout)
    /// 14 — 웹 --font(본문)
    static let tasBody = scaled(14, .subheadline)
    /// 13 — 웹 --medium-font (= .footnote)
    static let tasMedium = scaled(13, .footnote)
    /// 12 — 웹 --small-font (= .caption)
    static let tasSmall = scaled(12, .caption)
    /// 11 — 웹 --xsmall-font (= .caption2, 배지)
    static let tasXSmall = scaled(11, .caption2)
    /// 10 — 웹 --tiny-font(왼쪽 메뉴 약관 링크)
    static let tasTiny = scaled(10, .caption2)
    /// 22 — 머리 줄 아이콘 버튼(종·돋보기·동기화). SF Symbol 이라 시스템 단계를 그대로 쓴다(누를 칸 44 는 버튼이 따로 잡는다).
    static let tasHeaderIcon = Font.title2
}

extension Color {
    /// 사장님이 고른 색(서비스 카테고리 등)을 **글자**로 쓸 때 — 밝은 화면은 그대로(웹과 같다),
    /// 어두운 화면은 흰색 쪽으로 섞어 어두운 바탕에서 읽히게 한다.
    var tintText: Color {
        let base = UIColor(self)
        return Color(uiColor: UIColor { traits in
            guard traits.userInterfaceStyle == .dark else { return base }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            base.getRed(&r, green: &g, blue: &b, alpha: &a)
            let mix: CGFloat = 0.55
            return UIColor(red: r + (1 - r) * mix, green: g + (1 - g) * mix, blue: b + (1 - b) * mix, alpha: a)
        })
    }

    /// 같은 색을 **옅은 바탕**으로 — 밝은 화면은 웹과 같은 9.4%, 어두운 화면은 카드와 구분되게 더 진하게.
    var tintFill: Color {
        let base = UIColor(self)
        return Color(uiColor: UIColor { traits in
            base.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.28 : 0.094)
        })
    }
}

// MARK: - 넓은 화면 목록 폭

/// iPad 처럼 넓은 화면에서 목록을 가운데로 모으는 최대 폭. 웹 고객 명단·설정 탭 `max-width: 880px; margin: 0 auto` 와 같은 기준.
/// 캘린더는 넓은 화면을 다 쓰므로 쓰지 않는다(매출은 웹 설정 탭 안이라 같은 폭).
enum ReadableWidth {
    static let max: CGFloat = 880
}

extension View {
    /// 내용을 가운데 최대 880pt 로 모은다. 그보다 좁은 화면(아이폰)은 그대로.
    func readableWidth() -> some View {
        frame(maxWidth: ReadableWidth.max).frame(maxWidth: .infinity)
    }
}

// MARK: - 시트 모서리

/// 시트 위쪽 모서리 — 웹 --modal-radius-mobile(12px)·안드로이드 `TasShapes.SheetTop`(12dp) 과 같은 값.
/// iOS 기본값은 이보다 훨씬 둥글어 위쪽 제목·버튼 끝을 가린다(지시자 2026-12-15).
enum SheetStyle {
    static let cornerRadius: CGFloat = 12
}

extension View {
    /// `.sheet` 대신 쓴다 — 띄우는 내용에 공용 모서리를 붙인다. 새 시트도 이것으로 띄울 것.
    func tasSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                 @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().presentationCornerRadius(SheetStyle.cornerRadius)
        }
    }

    func tasSheet<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                     @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, onDismiss: onDismiss) {
            content($0).presentationCornerRadius(SheetStyle.cornerRadius)
        }
    }
}
