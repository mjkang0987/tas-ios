import SwiftUI

/// 매출 거르기 칩 — 웹 `RevenueFilters` 버튼(높이 30, 고르지 않으면 흰 바탕 · 회색 테두리 · 회색 글자).
/// 고른 모양만 셋으로 나뉜다. 누를 자리는 44pt.
struct FilterChip: View {
    enum Style {
        /// 기간(오늘·7일·30일)·담당자 — 파랑 채움 + 흰 글자
        case fill
        /// 보기 탭(전체·매출 일별목록) — 검정 채움
        case inverse
        /// 집계 기준(예약완료매출·예약매출) — 옅은 파랑 바탕 + 파랑 테두리·굵은 글자
        case outline
    }

    let label: String
    var style: Style = .fill
    var cornerRadius: CGFloat = 10
    var horizontalPadding: CGFloat = 11
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.tasSmall.weight(isSelected && style == .outline ? .bold : .medium))
                .lineLimit(1)
                .padding(.horizontal, horizontalPadding)
                .frame(minHeight: 30)
                .foregroundStyle(foreground)
                .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(border))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var foreground: Color {
        guard isSelected else { return .textSecondary }
        switch style {
        case .fill: return .white
        case .inverse: return .inverseText
        case .outline: return .blueText
        }
    }

    private var background: Color {
        guard isSelected else { return Color(.systemBackground) }
        switch style {
        case .fill: return .blueFill
        case .inverse: return .inverseFill
        case .outline: return .infoFill
        }
    }

    private var border: Color {
        guard isSelected else { return .dividerLine }
        switch style {
        case .fill: return .blueFill
        case .inverse: return .inverseFill
        case .outline: return .blueText
        }
    }
}
