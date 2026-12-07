import SwiftUI
import UIKit

/// 멤버 관리 — 웹 `/settings/member`(`MemberSection`, 오너 전용):
/// 초대코드 생성 · 사용 가능한 초대코드(코드·링크 복사, 취소) · 현재 멤버(역할 변경, 제거) · 사용/만료된 코드.
struct MembersView: View {
    @Environment(SessionStore.self) private var session
    var service = TASService()

    @State private var members: [StoreMember] = []
    @State private var invites: [StoreInvite] = []
    @State private var newRole: AppRole = .staff
    @State private var creating = false
    @State private var error: String?
    @State private var deleteTarget: StoreInvite?
    @State private var kickTarget: StoreMember?
    @State private var kicking = false
    @State private var roleSaving: String?
    @State private var copied: String?
    @State private var toast: Toast?
    /// 처음 받기 전엔 '없음' 대신 '불러오는 중' — 늦게 오면 비어 있는 것처럼 보였다.
    @State private var loaded = false

    private var isOwner: Bool { session.user?.role == .owner }
    private var myUserId: String? { session.user?.id }
    private var activeInvites: [StoreInvite] { invites.filter { $0.isActive() } }
    private var usedOrExpiredInvites: [StoreInvite] { invites.filter { !$0.isActive() } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHero(eyebrow: "MEMBER", subtitle: "초대코드를 생성하고 매장 멤버를 관리합니다.")
                if isOwner {
                    createCard
                    activeCard
                    membersCard
                    if !usedOrExpiredInvites.isEmpty { usedCard }
                } else {
                    hint("멤버 관리는 오너만 가능합니다.")
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .background(Color(.systemBackground))
        .navigationTitle("멤버 관리")
        .navigationBarTitleDisplayMode(.inline)
        .toast($toast)
        .task { if isOwner { await load() } }
        .refreshable { await load() }
        .alert("초대코드 취소", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
               presenting: deleteTarget) { invite in
            Button("닫기", role: .cancel) {}
            Button("취소하기", role: .destructive) { Task { await deleteInvite(invite) } }
        } message: { _ in
            Text("초대코드를 취소하면 더 이상 사용할 수 없습니다. 계속하시겠습니까?")
        }
        .alert("멤버 제거", isPresented: Binding(get: { kickTarget != nil }, set: { if !$0 && !kicking { kickTarget = nil } }),
               presenting: kickTarget) { member in
            Button("취소", role: .cancel) {}
            Button("제거하기", role: .destructive) { Task { await kick(member) } }
        } message: { member in
            Text("\(member.user.nickname)님을 매장에서 제거하면 더 이상 이 매장에 접근할 수 없습니다. 계속하시겠습니까?")
        }
    }

    // MARK: 카드

    private var createCard: some View {
        SettingsCard(title: "초대코드 생성") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    FormField(label: nil) {
                        SelectMenu(title: "역할 선택", value: newRole.label) {
                            Picker("역할 선택", selection: $newRole) {
                                ForEach(AppRole.allCases, id: \.self) { Text($0.label).tag($0) }
                            }
                        }
                    }
                    Button(creating ? "생성 중..." : "코드 생성") { Task { await createInvite() } }
                        .buttonStyle(.action(.primary))
                        .disabled(creating)
                }
                if let error {
                    Text(error).font(.tasSmall).foregroundStyle(Color.dangerText)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }

    private var activeCard: some View {
        SettingsCard(title: "사용 가능한 초대코드") {
            hint("‘링크’를 복사해 전달하면 받는 사람이 코드를 입력하지 않아도 자동으로 매장에 합류합니다.")
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            if activeInvites.isEmpty {
                empty
            } else {
                ForEach(activeInvites) { invite in
                    VStack(alignment: .leading, spacing: 4) {
                        codeLine(invite)
                        // 밀리면 줄내림 — 남은 시간 · 복사 두 개 · 취소
                        WrapLayout(spacing: 6) {
                            Text(StoreInvite.expiryLabel(invite.expiresDate))
                                .font(.tasSmall).foregroundStyle(Color.textTertiary)
                                .frame(minHeight: 44)
                            copyButton(text: invite.code, label: "코드", key: "code-\(invite.id)")
                            copyButton(text: StoreInvite.inviteLink(code: invite.code), label: "링크", key: "link-\(invite.id)")
                            Button("취소") { deleteTarget = invite }
                                .buttonStyle(.action(.dangerOutline))
                                .accessibilityLabel("초대코드 \(invite.code) 취소")
                        }
                    }
                    .padding(.vertical, 6)
                    .menuRowFrame()
                }
            }
        }
    }

    private var membersCard: some View {
        SettingsCard(title: "현재 멤버") {
            if members.isEmpty {
                empty
            } else {
                ForEach(members) { member in
                    memberRow(member)
                }
            }
        }
    }

    private var usedCard: some View {
        SettingsCard(title: "사용/만료된 코드") {
            ForEach(usedOrExpiredInvites) { invite in
                HStack(spacing: 8) {
                    codeLine(invite, dimmed: true)
                    Spacer(minLength: 8)
                    Text(invite.usedAt != nil
                         ? "사용됨" + (invite.usedByUser.map { " (\($0.nickname))" } ?? "")
                         : "만료됨")
                        .font(.tasSmall).foregroundStyle(Color.textTertiary)
                        .multilineTextAlignment(.trailing)
                }
                .menuRowFrame()
            }
        }
    }

    // MARK: 줄

    /// 웹 `StyledCodeBlock` — 굵은 고정폭 코드(보라, 자간 넓게, 쓴·끝난 건 회색) · 역할 배지.
    private func codeLine(_ invite: StoreInvite, dimmed: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(invite.code)
                .font(.system(.title3, design: .monospaced).weight(.bold))
                .tracking(3)
                .foregroundStyle(dimmed ? Color.textTertiary : Color.accentColor)
                .textSelection(.enabled)
            ToneBadge(tone: invite.role.badgeTone, text: invite.role.label)
        }
    }

    private func memberRow(_ member: StoreMember) -> some View {
        let isSelf = member.user.id == myUserId
        let canManage = isOwner && !isSelf
        let saving = roleSaving == member.id
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(member.user.nickname).font(.tasBody.weight(.semibold)).foregroundStyle(Color.textPrimary)
                    if isSelf {
                        // 웹 `StyledSelfTag` — 옅은 회색 칩
                        Text("나")
                            .font(.tasXSmall.weight(.medium))
                            .foregroundStyle(Color.textTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                }
                if let email = member.user.email, !email.isEmpty {
                    Text(email).font(.tasSmall).foregroundStyle(Color.textTertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if canManage {
                Picker("\(member.user.nickname) 역할 변경", selection: Binding(
                    get: { member.role },
                    set: { role in Task { await changeRole(member, to: role) } }
                )) {
                    ForEach(AppRole.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .tint(Color.textSecondary)
                .disabled(saving)
                Button("제거") { kickTarget = member }
                    .buttonStyle(.action(.dangerOutline))
                    .disabled(saving)
                    .accessibilityLabel("\(member.user.nickname) 제거")
            } else {
                ToneBadge(tone: member.role.badgeTone, text: member.role.label)
            }
        }
        .padding(.vertical, 6)
        .menuRowFrame()
    }

    /// 웹 `CopyButton` — 누르면 1.5초 동안 '복사됨'.
    private func copyButton(text: String, label: String, key: String) -> some View {
        Button(copied == key ? "복사됨" : label) {
            UIPasteboard.general.string = text
            copied = key
            AccessibilityNotification.Announcement("\(label) 복사됨").post()
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copied == key { copied = nil }
            }
        }
        .buttonStyle(.action())
        .accessibilityLabel("\(label) 복사")
    }

    private var empty: some View {
        Text(loaded ? "등록된 데이터가 없습니다" : "불러오는 중...")
            .font(.tasMedium)
            .foregroundStyle(Color.textTertiary)
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.tasSmall).foregroundStyle(Color.textTertiary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 요청 — 문구는 웹과 같다

    private func load() async {
        async let fetchedMembers = service.fetchMembers()
        async let fetchedInvites = service.fetchInvites()
        defer { loaded = true }
        do {
            members = try await fetchedMembers
            invites = try await fetchedInvites
        } catch {
            toast = Toast(text: APIError.userMessage(error, fallback: "멤버 정보를 불러오지 못했습니다."), kind: .error)
        }
    }

    private func createInvite() async {
        creating = true
        error = nil
        defer { creating = false }
        do {
            try await service.createInvite(role: newRole)
            invites = (try? await service.fetchInvites()) ?? invites
            toast = Toast(text: "초대코드가 생성되었습니다.")
        } catch {
            self.error = APIError.userMessage(error, fallback: "초대코드 생성에 실패했습니다.")
        }
    }

    private func deleteInvite(_ invite: StoreInvite) async {
        do {
            try await service.deleteInvite(id: invite.id)
            invites = (try? await service.fetchInvites()) ?? invites.filter { $0.id != invite.id }
            toast = Toast(text: "초대코드가 취소되었습니다.", kind: .info)
        } catch {
            toast = Toast(text: APIError.userMessage(error, fallback: "초대코드 취소에 실패했습니다."), kind: .error)
        }
    }

    private func kick(_ member: StoreMember) async {
        kicking = true
        defer { kicking = false; kickTarget = nil }
        do {
            try await service.removeMember(membershipId: member.id)
            members = (try? await service.fetchMembers()) ?? members.filter { $0.id != member.id }
            toast = Toast(text: "\(member.user.nickname)님을 멤버에서 제거했습니다.", kind: .info)
        } catch {
            toast = Toast(text: APIError.userMessage(error, fallback: "멤버 제거에 실패했습니다."), kind: .error)
        }
    }

    private func changeRole(_ member: StoreMember, to role: AppRole) async {
        guard role != member.role else { return }
        roleSaving = member.id
        defer { roleSaving = nil }
        do {
            try await service.changeMemberRole(membershipId: member.id, role: role)
            members = (try? await service.fetchMembers()) ?? members
            toast = Toast(text: "역할이 변경되었습니다.")
        } catch {
            toast = Toast(text: APIError.userMessage(error, fallback: "역할 변경에 실패했습니다."), kind: .error)
        }
    }
}
