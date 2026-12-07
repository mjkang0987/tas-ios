import SwiftUI

/// SNS 연동 — 웹 `/settings/sns`(`SNSLinkingSection`): Google·Kakao·Naver 줄마다 연결됨 배지 · 연결하기/연결 해제.
/// 연결은 웹 로그인 창(앱 밖)에서 그 SNS 로 로그인한 뒤, 이 앱이 비밀값으로 확인해 지금 계정에 붙인다
/// (서버 `/api/mobile-auth/link` → `link_result` → `/api/account/link-confirm`).
/// 다른 계정에 이미 붙은 SNS 면 웹은 '계정 병합' 창을 띄우지만 앱은 안내만 한다.
struct SNSLinkingView: View {
    var service = TASService()
    @State private var linked: [LinkedAccount] = []
    @State private var loading = true
    @State private var actionLoading: SNSProvider?
    @State private var error: String?
    @State private var unlinkTarget: SNSProvider?
    @State private var toast: Toast?
    @State private var webAuth = WebAuthSession()

    private var linkedProviders: Set<String> { Set(linked.map(\.provider)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHero(eyebrow: "SNS", subtitle: "여러 SNS 계정을 연결하면 어떤 계정으로든 로그인할 수 있습니다.")
                VStack(alignment: .leading, spacing: 8) {
                    Text("SNS 계정 연동")
                        .font(.tasBody.weight(.bold))
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 2)
                    VStack(spacing: 0) {
                        if loading {
                            Text("불러오는 중...")
                                .font(.tasMedium)
                                .foregroundStyle(Color.textTertiary)
                                .frame(maxWidth: .infinity, minHeight: 80)
                        } else {
                            ForEach(SNSProvider.allCases) { providerRow($0) }
                        }
                    }
                    .padding(.top, loading ? 0 : -1) // 첫 줄 위 선 감추기(menuGroup 과 같다)
                    .menuCard()
                }
                if let error {
                    Text(error).font(.tasMedium.weight(.medium)).foregroundStyle(Color.dangerText)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .background(Color(.systemBackground))
        .navigationTitle("SNS 연동")
        .navigationBarTitleDisplayMode(.inline)
        .toast($toast)
        .task { await load() }
        .alert("연결 해제", isPresented: Binding(get: { unlinkTarget != nil }, set: { if !$0 { unlinkTarget = nil } }),
               presenting: unlinkTarget) { provider in
            Button("취소", role: .cancel) {}
            Button("연결 해제", role: .destructive) { Task { await unlink(provider) } }
        } message: { provider in
            Text("\(provider.label) 연결을 해제하면 해당 계정으로 로그인할 수 없게 됩니다. 계속하시겠습니까?")
        }
    }

    /// 웹 `StyledProviderRow` — 점 · 이름 · 연결됨 배지 | 버튼.
    private func providerRow(_ provider: SNSProvider) -> some View {
        let isLinked = linkedProviders.contains(provider.rawValue)
        let isProcessing = actionLoading == provider
        return HStack(spacing: 10) {
            Circle()
                .fill(Color(hex: provider.dotFill) ?? .white)
                .overlay(Circle().strokeBorder(Color(hex: provider.dotBorder) ?? .gray))
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            Text(provider.label).font(.tasBody.weight(.semibold)).foregroundStyle(Color.textPrimary)
            if isLinked { ToneBadge(tone: .completed, text: "연결됨") }
            Spacer(minLength: 8)
            if isLinked {
                Button(isProcessing ? "처리 중..." : "연결 해제") { askUnlink(provider) }
                    .buttonStyle(.action())
                    .disabled(isProcessing)
                    .accessibilityLabel("\(provider.label) 연결 해제")
            } else {
                Button(isProcessing ? "처리 중..." : "연결하기") { Task { await link(provider) } }
                    .buttonStyle(.action(.primary))
                    .disabled(actionLoading != nil)
                    .accessibilityLabel("\(provider.label) 연결하기")
            }
        }
        .menuRowFrame()
    }

    private func load() async {
        defer { loading = false }
        do {
            linked = try await service.fetchLinkedAccounts()
        } catch {
            self.error = APIError.userMessage(error, fallback: "연결된 SNS 를 불러오지 못했습니다.")
        }
    }

    /// 웹: 마지막 하나는 창도 띄우지 않고 안내만 — 로그인 수단이 없어지지 않게.
    private func askUnlink(_ provider: SNSProvider) {
        if linked.count <= 1 {
            toast = Toast(text: "로그인 수단 유지를 위해 마지막 계정은 해제할 수 없습니다.", kind: .info)
            return
        }
        unlinkTarget = provider
    }

    private func unlink(_ provider: SNSProvider) async {
        error = nil
        actionLoading = provider
        defer {
            actionLoading = nil
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        do {
            try await service.unlinkAccount(provider: provider.rawValue)
            linked = try await service.fetchLinkedAccounts()
            toast = Toast(text: "\(provider.label) 연결을 해제했습니다.")
        } catch {
            self.error = APIError.userMessage(error, fallback: "연결 해제에 실패했습니다.")
        }
    }

    private func link(_ provider: SNSProvider) async {
        error = nil
        actionLoading = provider
        defer {
            actionLoading = nil
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        do {
            let secret = AccountLinkSecret.make()
            let url = try await service.startAccountLink(provider: provider.rawValue, challenge: secret.challenge)
            let callback = try await webAuth.start(url: url, callbackScheme: AuthDeepLink.scheme)
            let parsed = AuthDeepLink.parse(callback)
            guard case let .linkResult(result) = parsed else {
                // 시작 표(5분)가 지난 경우만 따로, 나머지는 웹 기본 문구
                error = parsed == .error("link_expired")
                    ? "연결 시간이 지났습니다. 다시 시도해 주세요."
                    : "연동 중 오류가 발생했습니다."
                return
            }
            // 붙이기는 연결을 시작한 이 앱만(비밀값) — 웹 AUTH_ERROR_MESSAGES 문구
            if try await service.confirmAccountLink(result: result, verifier: secret.verifier) == .alreadyLinked {
                error = "이미 다른 계정에 연결된 SNS입니다."
                return
            }
            linked = try await service.fetchLinkedAccounts()
            toast = Toast(text: "\(provider.label) 계정을 연결했습니다.")
        } catch {
            if !SessionStore.isUserCancellation(error) {
                self.error = APIError.userMessage(error, fallback: "연결에 실패했습니다.")
            }
        }
    }
}
