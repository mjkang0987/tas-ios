import SwiftUI

/// 처리위탁 추가 동의 — 웹 `ConsentDpaLayer` 이식. 게스트로 쓰던 데이터를 로그인 계정으로 올리기 전에 받는다.
/// 닫기 버튼 없이 '동의 안 함'·'동의하고 계속' 둘 중 하나로만 닫힌다(웹 showCloseButton=false). 쓸어 내려 닫기도 막는다.
struct ConsentDpaSheet: View {
    @Environment(SessionStore.self) private var session
    @State private var agree = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text("추가 동의 필요")
                    .font(.tasTitle)
                    .accessibilityAddTraits(.isHeader)
                Text("계정 연동 시 데이터가 서버에 보관·처리되어 처리위탁 동의가 필요합니다.")
                    .font(.tasBody)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Toggle(isOn: $agree) {
                        Text("(필수)").font(.tasBody.weight(.semibold)).foregroundColor(.accentColor)
                            + Text(" 개인정보 처리위탁 동의").font(.tasBody)
                    }
                    .toggleStyle(CheckboxToggleStyle())
                    Link("보기", destination: AppConfig.apiBaseURL.appending(path: "dpa"))
                        .font(.tasMedium)
                        .underline()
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

            Spacer(minLength: 0)

            LayerFooter {
                Button("동의 안 함") { session.declineConsent() }
                    .buttonStyle(ActionButtonStyle())
                Button(session.isSubmittingConsent ? "처리 중..." : "동의하고 계속") {
                    Task { await session.agreeConsent() }
                }
                .buttonStyle(ActionButtonStyle(kind: .primary))
                .disabled(!agree)
            }
            .disabled(session.isSubmittingConsent)
        }
        .onChange(of: session.consentError) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled()
    }
}

/// 네모 체크 + 글자, 행 전체가 누르는 자리(44pt). 낭독기는 체크 상자로 읽는다.
private struct CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(configuration.isOn ? Color.accentColor : Color.textSecondary)
                configuration.label
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
