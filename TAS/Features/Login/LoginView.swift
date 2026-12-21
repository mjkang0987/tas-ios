import SwiftUI
import AuthenticationServices

/// 앱 최초 진입화면 — 소셜 로그인. 웹 `/login` 카드 디자인을 iOS 네이티브로 이식.
///
/// clipnote-ios처럼 `ASWebAuthenticationSession`(진짜 Safari)으로 웹 `/login`을 열어
/// 로그인하고, `tasios://auth/callback?code=`를 받아 Bearer 토큰으로 교환한다
/// (`SessionStore.signIn`). Safari 컨텍스트라 Google OAuth도 정상 동작한다.
///
/// 디자인 이식(웹 login.tsx 기준):
/// 브랜드 헤더 → "SNS 계정으로 로그인" 서브타이틀 → 초대코드(선택) → provider 버튼
/// (Google 흰색 / 카카오 #FEE500 / 네이버 #03C75A). 버튼 색·라벨은 웹과 동일.
struct LoginView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.colorScheme) private var colorScheme
    /// Apple 요청 때 만든 원래 nonce — 요청엔 해시를, 서버엔 이 값을 보낸다.
    @State private var appleNonce = ""
    @State private var inviteCode = ""
    @State private var authenticatingProvider: String?
    @FocusState private var inviteFocused: Bool

    /// 웹 `ALL_PROVIDERS`와 동일 — id / 라벨 / 배경 / 글자 / 테두리 색.
    private struct Provider: Identifiable {
        let id: String
        let label: String
        let background: Color
        let foreground: Color
        let border: Color
    }

    private let providers: [Provider] = [
        Provider(id: "google", label: "Google 로그인",
                 background: .white, foreground: Color(hex: "333333") ?? .black, border: Color(hex: "DDDDDD") ?? .gray),
        Provider(id: "kakao", label: "카카오 로그인",
                 background: Color(hex: "FEE500") ?? .yellow, foreground: Color(hex: "191919") ?? .black, border: Color(hex: "FEE500") ?? .yellow),
        Provider(id: "naver", label: "네이버 로그인",
                 background: Color(hex: "03C75A") ?? .green, foreground: .white, border: Color(hex: "03C75A") ?? .green),
    ]

    private var isAuthenticating: Bool { authenticatingProvider != nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 48)
                brandHeader
                Spacer(minLength: 40)
                card
                Spacer(minLength: 24)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
        }
        .background(Color(.systemBackground))
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("완료") { inviteFocused = false }
            }
        }
        .alert("로그인 오류", isPresented: Binding(
            get: { session.lastError != nil },
            set: { if !$0 { session.lastError = nil } }
        )) {
            Button("확인", role: .cancel) { session.lastError = nil }
        } message: {
            Text(session.lastError ?? "")
        }
    }

    // MARK: - Brand header

    /// 웹 로그인 로고 `logo-black.svg`(높이 88) — 이름과 달리 브랜드 보라(#6526d9)로 칠해져 있어 색을 그대로 쓴다.
    private var brandHeader: some View {
        Image("Logo")
            .resizable()
            .scaledToFit()
            .frame(height: 88)
            .accessibilityLabel("TAS")
    }

    // MARK: - Login card

    private var card: some View {
        VStack(spacing: 16) {
            // 웹 14 · dark-gray2
            Text("SNS 계정으로 로그인")
                .font(.tasBody)
                .foregroundStyle(Color.textTertiary)

            inviteSection

            VStack(spacing: 12) {
                appleButton
                ForEach(providers) { provider in
                    providerButton(provider)
                }
            }

            orDivider

            guestButton
        }
        .frame(maxWidth: 380)
    }

    /// 소셜 로그인과 게스트 사이 "또는" 구분선(clipnote 로그인과 동일).
    private var orDivider: some View {
        HStack(spacing: 12) {
            line
            Text("또는")
                .font(.tasMedium)
                .foregroundStyle(Color.textTertiary)
            line
        }
        .padding(.top, 4) // 웹 margin-top 16 — 카드 간격 16에 더해 위가 넓어 보이지 않게
    }

    private var line: some View {
        Rectangle()
            .fill(Color.dividerLine)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    /// 웹 `게스트로 사용하기` — 로그인 없이 로컬(오프라인) 모드로 시작.
    private var guestButton: some View {
        Button {
            session.enterGuest()
        } label: {
            // 웹: 위 12 · 안 12 · 둥글기 8 · 연회색 테두리 · 14 굵게
            Text("게스트로 사용하기")
                .font(.tasBody.weight(.semibold))
                .foregroundStyle(Color.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.dividerLine, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isAuthenticating)
    }

    /// 시스템 Apple 로그인 버튼(휴먼 인터페이스 지침) — 다른 버튼과 같은 높이·둥글기, 밝은 테마 검정·어두운 테마 흰색.
    private var appleButton: some View {
        SignInWithAppleButton(.signIn) { request in
            appleNonce = SessionStore.makeNonce()
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppleSignIn.sha256(appleNonce)
        } onCompletion: { result in
            let nonce = appleNonce
            Task {
                authenticatingProvider = "apple"
                await session.signInApple(result, nonce: nonce)
                authenticatingProvider = nil
            }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .id(colorScheme) // 스타일은 처음 만들 때만 읽혀서, 테마가 바뀌면 다시 만든다
        .frame(height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .disabled(isAuthenticating)
        .opacity(isAuthenticating && authenticatingProvider != "apple" ? 0.5 : 1)
    }

    private func providerButton(_ provider: Provider) -> some View {
        Button {
            startLogin(provider.id)
        } label: {
            ZStack {
                if authenticatingProvider == provider.id {
                    ProgressView()
                        .tint(provider.foreground)
                } else {
                    Text(provider.label)
                        .font(.tasLarge.weight(.semibold)) // 웹 16 굵게
                        .foregroundStyle(provider.foreground)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 46) // 웹 안 12 + 16 글자
            .background(provider.background)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(provider.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isAuthenticating)
        .opacity(isAuthenticating && authenticatingProvider != provider.id ? 0.5 : 1)
    }

    // MARK: - 초대코드 (신규 등록 시) — 웹처럼 항상 노출, provider 위.

    private var inviteSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("초대코드 (신규 등록 시)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.textSecondary)
            TextField("6자리 코드 입력", text: $inviteCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .multilineTextAlignment(.center)
                .font(.system(size: 16, weight: .semibold))
                .kerning(4)
                .focused($inviteFocused)
                .submitLabel(.done)
                .onSubmit { inviteFocused = false }
                .frame(height: 46)
                .frame(maxWidth: .infinity)
                // 웹: 흰 바탕 · 1px 연회색 테두리 · 둥글기 8
                .background(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.dividerLine, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onChange(of: inviteCode) { _, newValue in
                    inviteCode = String(newValue.uppercased().prefix(6))
                }
        }
    }

    // MARK: - Actions

    private func startLogin(_ provider: String) {
        guard !isAuthenticating else { return }
        let invite = inviteCode.trimmingCharacters(in: .whitespaces)
        let inviteArg = invite.isEmpty ? nil : invite
        Task {
            authenticatingProvider = provider
            // Google은 네이티브 SDK 경로(설정 시)로, 나머지는 웹 위임으로.
            if provider == "google" {
                await session.signInGoogle(invite: inviteArg)
            } else {
                await session.signIn(provider: provider, invite: inviteArg)
            }
            authenticatingProvider = nil
        }
    }
}

#Preview {
    LoginView()
        .environment(SessionStore())
}
