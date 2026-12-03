import SwiftUI

/// 사용 안내 — 웹 `MAIN_TOUR_STEPS`(캘린더 화면 투어)와 같은 차례·문구.
/// 웹은 버튼마다 말풍선을 띄우지만 앱은 한 장에 모아 보여 준다. 앱에 없는 기능(빈 칸 눌러 등록·멤버·네이버·쿠폰 알림)은 문구에서 뺐다.
struct GuideView: View {
    @Environment(\.dismiss) private var dismiss

    static let steps: [(icon: String, title: String, body: String)] = [
        ("plus", "예약 추가", "여기서 새 예약을 등록할 수 있어요."),
        ("calendar", "보기 전환", "일·주·월 등 원하는 방식으로 달력을 볼 수 있어요."),
        ("gearshape", "설정", "매장·서비스·담당자를 여기서 관리해요."),
        ("person.2", "담당자 필터", "특정 담당자의 예약만 모아서 볼 수 있어요."),
        ("magnifyingglass", "고객 검색", "고객·예약을 빠르게 찾을 수 있어요."),
        ("bell", "알림", "곧 시작하는 예약·고객 예약 요청이 여기에 모여요."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: step.icon)
                                .font(.tasBody.weight(.semibold))
                                .foregroundStyle(Color.brandFill)
                                .frame(width: 32, height: 32)
                                .background(Color.brandFill.opacity(0.1), in: Circle())
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(index + 1) / \(Self.steps.count)")
                                    .font(.tasXSmall)
                                    .foregroundStyle(Color.textTertiary)
                                    .accessibilityLabel("\(Self.steps.count)단계 중 \(index + 1)단계")
                                Text(step.title)
                                    .font(.tasBody.weight(.bold))
                                    .foregroundStyle(Color.textPrimary)
                                Text(step.body)
                                    .font(.tasMedium)
                                    .foregroundStyle(Color.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 12)
                        .accessibilityElement(children: .combine)
                        if index < Self.steps.count - 1 {
                            Rectangle().fill(Color.dividerLine).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .navigationTitle("사용 안내")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("확인") { dismiss() } }
            }
        }
    }
}
