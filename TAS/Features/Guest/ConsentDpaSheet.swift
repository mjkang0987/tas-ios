import SwiftUI

/// 처리위탁 추가 동의 — 웹 `ConsentDpaLayer` 이식. 게스트로 쓰던 데이터를 로그인 계정으로 올리기 전에 받는다.
/// 닫기 버튼 없이 '동의 안 함'·'동의하고 계속' 둘 중 하나로만 닫힌다(웹 showCloseButton=false). 쓸어 내려 닫기도 막는다.
struct ConsentDpaSheet: View {
    @Environment(SessionStore.self) private var session
    @State private var agree = false
    /// 내용 높이 — 시트를 그만큼만 띄운다(웹 ConfirmDialog 처럼 가운데 작은 창 느낌, 빈 공간 없이).
    /// 글자를 아주 크게 키워 화면보다 길어지면 시스템이 시트 높이를 화면에서 자르고, 본문은 스크롤·버튼 줄은 늘 보인다.
    @State private var contentHeight: CGFloat = 200
    @State private var footerHeight: CGFloat = 56

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("추가 동의 필요")
                        .font(.tasTitle)
                        .accessibilityAddTraits(.isHeader)
                    Text("계정 연동 시 데이터가 서버에 보관·처리되어 처리위탁 동의가 필요합니다.")
                        .font(.tasBody)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        ConsentRow(isOn: $agree, text: "개인정보 처리위탁 동의", required: true)
                            .padding(.leading, -16) // 행 자체 왼쪽 여백 — 시트 본문 글줄과 맞춘다
                        Link(destination: AppConfig.apiBaseURL.appending(path: "dpa")) {
                            Text("보기").font(.tasMedium).underline()
                                .expandedTapArea(vertical: 14, horizontal: 11)
                        }
                        .foregroundStyle(Color.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("개인정보 처리위탁 약관 보기")
                    }

                    if let error = session.consentError {
                        Text(error)
                            .font(.tasMedium)
                            .foregroundStyle(Color.dangerText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(8)
                            .background(Color.dangerText.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.dangerText.opacity(0.3)))
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)

            LayerFooter {
                // 아주 큰 글자에서 버튼 글이 잘리지 않게 자리가 모자라면 위아래로 쌓는다
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { footerButtons }
                    VStack(alignment: .trailing, spacing: 0) { footerButtons }
                }
            }
            .disabled(session.isSubmittingConsent)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
        }
        .onChange(of: session.consentError) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        .presentationDetents([.height(contentHeight + footerHeight)])
        .presentationBackground(Color(.systemBackground)) // 바닥 버튼 줄과 같은 바탕
        .interactiveDismissDisabled()
    }
}

private extension ConsentDpaSheet {
    @ViewBuilder var footerButtons: some View {
        Button("동의 안 함") { session.declineConsent() }
            .buttonStyle(ActionButtonStyle())
        Button(session.isSubmittingConsent ? "처리 중..." : "동의하고 계속") {
            Task { await session.agreeConsent() }
        }
        .buttonStyle(ActionButtonStyle(kind: .primary))
        .disabled(!agree)
    }
}
