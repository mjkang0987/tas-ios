import SwiftUI

/// 계정 관리 — 웹 `/mypage`(로그인한 사용자): '사용 상태' 카드 · '로그인 계정' 카드(로그아웃 · 회원탈퇴).
/// 앱에서 가입하므로 앱 안에서 탈퇴할 수 있어야 한다(App Store 심사 5.1.1(v)).
struct AccountView: View {
    @Environment(SessionStore.self) private var session
    @State private var showDelete = false

    /// 웹 `ROLE_LABELS` — 없는 값은 그대로.
    private var roleLabel: String {
        guard let role = session.user?.role else { return "없음" }
        switch role {
        case .owner: return "오너"
        case .staff: return "멤버"
        default: return role.rawValue
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                card("사용 상태") {
                    row("세션 상태", "로그인됨")
                    row("별명", session.user?.nickname ?? session.user?.name ?? "-")
                    row("이메일", session.user?.email ?? "-")
                    row("권한", roleLabel)
                }
                card("로그인 계정") {
                    HStack(spacing: 6) {
                        Button("로그아웃") { session.signOut() }.buttonStyle(.action())
                        Button("회원탈퇴") { showDelete = true }.buttonStyle(.action(.dangerOutline))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color(.systemBackground))
        // 웹 /mypage 처럼 열 때마다 최신 별명·이메일
        .task { await session.refreshProfile() }
        .navigationTitle("계정 관리")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDelete) {
            AccountDeleteView(isOwner: session.user?.role == .owner)
                .environment(session)
        }
    }

    /// 웹 `StyledCard` + `StyledCardTitle`.
    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.tasBody.weight(.bold))
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .menuCard()
    }

    /// 웹 `StyledRow` — 왼쪽 이름(회색) · 오른쪽 값.
    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(.tasMedium).foregroundStyle(Color.textTertiary)
            Spacer(minLength: 8)
            Text(value).font(.tasBody).foregroundStyle(Color.textPrimary).multilineTextAlignment(.trailing)
        }
        .menuRowFrame()
        .accessibilityElement(children: .combine)
    }
}

/// 회원탈퇴 확인 — 웹 `AccountDeleteModal`: 빨간 경고 · '탈퇴'를 그대로 입력해야 버튼이 켜진다 · 성공하면 로그아웃.
struct AccountDeleteView: View {
    let isOwner: Bool
    var service = TASService()
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    static let confirmText = "탈퇴"
    @State private var input = ""
    @State private var loading = false
    @State private var error: String?

    private var confirmed: Bool { input == Self.confirmText }

    var body: some View {
        NavigationStack {
            // 큰 글자·키보드에서도 경고·입력칸·오류가 잘리지 않게 스크롤
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isOwner
                         ? "탈퇴 시 매장의 모든 데이터(고객, 예약, 담당자 등)가 영구 삭제됩니다. 이 작업은 되돌릴 수 없습니다."
                         : "탈퇴 시 계정이 삭제되고 매장 접근 권한이 제거됩니다. 이 작업은 되돌릴 수 없습니다.")
                        .font(.tasBody)
                        .foregroundStyle(Color.dangerText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 6)
                    (Text("확인을 위해 ") + Text("탈퇴").bold().foregroundStyle(Color.dangerText) + Text("를 입력해주세요."))
                        .font(.tasMedium)
                        .foregroundStyle(Color.textSecondary)
                    FormField(label: nil) {
                        TextField(Self.confirmText, text: $input)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .accessibilityLabel("확인을 위해 탈퇴를 입력")
                    }
                    if let error {
                        Text(error).font(.tasSmall).foregroundStyle(Color.dangerText)
                    }
                }
                .padding(14)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemBackground)) // 웹 레이어는 머리·본문·바닥 모두 흰 바탕
            // 웹 AccountDeleteModal footer — 취소 · 빨간 '회원탈퇴'(확인 문구를 넣어야 켜진다)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                LayerFooter {
                    Button("취소") { dismiss() }.buttonStyle(.action()).disabled(loading)
                    Button(loading ? "처리 중..." : "회원탈퇴") { Task { await delete() } }
                        .buttonStyle(.action(.dangerOutline))
                        .disabled(!confirmed || loading)
                }
            }
            .layerHeader("회원탈퇴", onClose: { dismiss() })
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(loading)
    }

    /// 웹 `handleDelete` — 실패 문구도 같다. 성공하면 이 기기 세션을 지워 로그인 화면으로.
    private func delete() async {
        guard confirmed, !loading else { return }
        loading = true
        error = nil
        do {
            try await service.deleteAccount()
            session.signOut()
        } catch let apiError as APIError {
            switch apiError {
            case .transport: error = "네트워크 오류가 발생했습니다."
            case let .server(_, message): error = message ?? "탈퇴 처리에 실패했습니다."
            default: error = "탈퇴 처리에 실패했습니다."
            }
            loading = false
        } catch {
            self.error = "탈퇴 처리에 실패했습니다."
            loading = false
        }
        // 버튼만 '회원탈퇴'로 돌아오면 VoiceOver 는 실패를 모른다 — 문구를 읽어 준다
        if let error { AccessibilityNotification.Announcement(error).post() }
    }
}
