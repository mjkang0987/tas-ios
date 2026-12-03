import SwiftUI

/// 웹 `PageHero` — 화면 위 소개: 영문 eyebrow(11, 굵게, 자간 넓게, 파랑) + 설명(16, 회색). 제목은 머리가 말하니 두지 않는다.
struct PageHero: View {
    let eyebrow: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(.tasXSmall.weight(.bold))
                .tracking(2)   // 웹 letter-spacing 0.18em(11px 기준 약 2pt)
                .foregroundStyle(Color.blueText)
            if let subtitle {
                Text(subtitle).font(.tasLarge).foregroundStyle(Color.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
