import SwiftUI

/// 계정 관리 — 웹 `/mypage`(로그인한 사용자): '사용 상태' 카드(별명 수정) · '로그인 계정' 카드(로그아웃 · 회원탈퇴).
/// 앱에서 가입하므로 앱 안에서 탈퇴할 수 있어야 한다(App Store 심사 5.1.1(v)).
struct AccountView: View {
    @Environment(SessionStore.self) private var session
    var service = TASService()
    @State private var showDelete = false
    @State private var isEditingNickname = false
    @State private var nicknameInput = ""
    @State private var nicknameError: String?
    @State private var nicknameSuggestions: [String] = []
    @State private var nicknameLoading = false
    @State private var toast: Toast?
    @FocusState private var nicknameFocused: Bool

    /// 웹 `ROLE_LABELS`.
    private var roleLabel: String { session.user?.role.label ?? "없음" }
    private var nickname: String { session.user?.nickname ?? session.user?.name ?? "-" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SettingsCard(title: "사용 상태") {
                    row("세션 상태", "로그인됨")
                    nicknameRow
                    row("이메일", session.user?.email ?? "-")
                    row("권한", roleLabel)
                }
                SettingsCard(title: "로그인 계정") {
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
        .toast($toast)
        .navigationTitle("계정 관리")
        .navigationBarTitleDisplayMode(.inline)
        .tasSheet(isPresented: $showDelete) {
            AccountDeleteView(isOwner: session.user?.role == .owner)
                .environment(session)
        }
    }

    /// 웹 mypage 별명 줄 — 보기: 별명 · '수정' / 고치기: 입력(2~20자) · 저장 · 취소, 아래 오류 · 추천 닉네임.
    @ViewBuilder private var nicknameRow: some View {
        if isEditingNickname {
            VStack(alignment: .leading, spacing: 6) {
                Text("별명").font(.tasMedium).foregroundStyle(Color.textTertiary)
                HStack(spacing: 6) {
                    FormField(label: nil) {
                        TextField("2~20자", text: $nicknameInput)
                            .focused($nicknameFocused)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .submitLabel(.done)
                            .onSubmit { Task { await saveNickname() } }
                            .onChange(of: nicknameInput) { _, value in
                                // 웹 maxLength·서버 길이는 UTF-16 단위(이모지는 2) — 앞에서부터 20 이 넘지 않게 자른다
                                if value.utf16.count > 20 {
                                    var cut = ""
                                    for ch in value {
                                        if cut.utf16.count + String(ch).utf16.count > 20 { break }
                                        cut.append(ch)
                                    }
                                    nicknameInput = cut
                                }
                                nicknameError = nil
                            }
                            .disabled(nicknameLoading)
                            .accessibilityLabel("별명")
                    }
                    Button(nicknameLoading ? "..." : "저장") { Task { await saveNickname() } }
                        .buttonStyle(.action(.primary))
                        .disabled(nicknameLoading)
                    Button("취소") { cancelNickname() }.buttonStyle(.action())
                }
                if let nicknameError {
                    Text(nicknameError).font(.tasSmall).foregroundStyle(Color.dangerText)
                }
                if !nicknameSuggestions.isEmpty {
                    Text("추천 닉네임").font(.tasSmall.weight(.semibold)).foregroundStyle(Color.textSecondary)
                    WrapLayout(spacing: 6) {
                        ForEach(nicknameSuggestions, id: \.self) { suggestion in
                            Button(suggestion) {
                                nicknameInput = suggestion
                                nicknameError = nil
                                nicknameSuggestions = []
                            }
                            .buttonStyle(.action())
                        }
                    }
                }
            }
            .padding(.vertical, 10)
            .menuRowFrame()
        } else {
            HStack(alignment: .center, spacing: 12) {
                Text("별명").font(.tasMedium).foregroundStyle(Color.textTertiary)
                Spacer(minLength: 8)
                Text(nickname).font(.tasBody).foregroundStyle(Color.textPrimary).multilineTextAlignment(.trailing)
                Button("수정") {
                    nicknameInput = session.user?.nickname ?? session.user?.name ?? ""
                    isEditingNickname = true
                    nicknameFocused = true
                }
                .buttonStyle(.action())
                .accessibilityLabel("별명 수정")
            }
            .menuRowFrame()
        }
    }

    private func cancelNickname() {
        isEditingNickname = false
        nicknameError = nil
        nicknameSuggestions = []
    }

    /// 웹 `handleSaveNickname` — 문구도 같다. 저장되면 별명을 다시 읽어 설정 머리 카드까지 바뀐다.
    private func saveNickname() async {
        guard !nicknameLoading else { return }
        let trimmed = nicknameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.utf16.count < 2 { // 웹 trimmed.length 와 같은 단위
            nicknameError = "닉네임은 2자 이상 입력해 주세요."
            return
        }
        nicknameLoading = true
        nicknameError = nil
        nicknameSuggestions = []
        defer { nicknameLoading = false }
        do {
            switch try await service.updateNickname(trimmed) {
            case .saved:
                await session.refreshProfile()
                isEditingNickname = false
                toast = Toast(text: "별명을 바꿨습니다.")
            case let .duplicate(suggestions):
                nicknameError = "이미 사용 중인 닉네임입니다."
                nicknameSuggestions = suggestions
            case let .failed(message):
                nicknameError = message ?? "오류가 발생했습니다."
            }
        } catch {
            nicknameError = APIError.userMessage(error, fallback: "오류가 발생했습니다.")
        }
        if let nicknameError { AccessibilityNotification.Announcement(nicknameError).post() }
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
