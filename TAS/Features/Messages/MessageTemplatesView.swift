import SwiftUI
import UserNotifications

/// 설정 > 안내 메시지 — 웹 `MessageTemplateSection`. 손님에게 보낼 예약 확정·변경·취소·전날 안내의 문구 틀을 고친다.
/// 보내는 일은 사장님이 한다(예약 상세의 '손님에게 안내 보내기'). 서버는 보내지 않는다.
struct MessageTemplatesView: View {
    @Environment(SessionStore.self) private var session
    @State private var toast: Toast?
    /// 카드 하나가 저장 중이면 모두 막는다 — 저장은 문구 틀 전체를 보내서, 겹치면 먼저 저장한 카드 글을 덮는다.
    @State private var isSaving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHero(eyebrow: "MESSAGE",
                         subtitle: "손님에게 보낼 안내문의 틀이에요. 예약 상세의 '손님에게 안내 보내기'에서 값이 채워진 글을 복사하거나 문자·카카오톡으로 보낼 수 있어요.")
                NoticeAlertsCard(toast: $toast)
                ForEach(MessageKind.allCases) { MessageTemplateCard(kind: $0, toast: $toast, isSaving: $isSaving) }
                Text("값이 없는 칸만 있는 줄은 보낼 때 빠져요(예: 담당자가 없으면 담당 줄)."
                     + (session.currentStore?.useOnlineBooking == true ? "" : " {예약 조회 링크}는 고객 예약 페이지를 켜면 채워져요."))
                    .font(.tasSmall).foregroundStyle(Color.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.systemBackground))
        .navigationTitle("안내 메시지")
        .navigationBarTitleDisplayMode(.inline)
        .toast($toast)
    }
}

/// 안내 알림 — 웹 `NoticeAlertsCard`. 전날 안내 알림·당일 아침 알림 켜기와 시각(매장 설정, 처음 값 켜짐 18:00 / 09:00).
/// 앱은 이 시각에 기기 알림을 건다(`ReminderScheduler`). 당일 아침은 12단계에서 울린다.
private struct NoticeAlertsCard: View {
    @Binding var toast: Toast?

    @Environment(SessionStore.self) private var session
    @Environment(ReminderScheduler.self) private var reminders
    @Environment(\.scenePhase) private var scenePhase
    @State private var isSaving = false
    @State private var notificationsDenied = false
    private let service = TASService()

    private static let rows: [(key: WritableKeyPath<NoticeAlerts, NoticeAlert>, id: String, label: String, hint: String)] = [
        (\.eve, "eve", "전날 안내 알림", "이 시각에 \"내일 예약 N건\" 알림이 와요. 누르면 안내 보낼 목록이 열려요."),
        (\.morning, "morning", "당일 아침 알림", "전날 못 보낸 오늘 예약을 이 시각에 알려 드려요."),
    ]

    private var alerts: NoticeAlerts { session.currentStore?.noticeAlerts ?? .default }

    var body: some View {
        SettingsCard(title: "안내 알림") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Self.rows, id: \.id) { row in
                    let alert = alerts[keyPath: row.key]
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(row.label, isOn: Binding(get: { alert.enabled }, set: { on in
                            Task { await save(row.key, done: "\(row.label)을 \(on ? "켰어요" : "껐어요").") { $0.enabled = on } }
                        }))
                        .font(.tasBody.weight(.semibold))
                        .tint(Color.accentColor)
                        AlertTimePicker(time: alert.time, label: "\(row.label) 시각") { time in
                            await save(row.key, done: "\(row.label) 시각을 \(time)로 바꿨어요.") { $0.time = time }
                        }
                        .disabled(!alert.enabled)
                        Text(row.hint).font(.tasSmall).foregroundStyle(Color.textTertiary)
                    }
                }
                if notificationsDenied {
                    // 기본이 켜짐이라 권한이 없으면 조용히 안 울린다 — 끄는 길을 바로 준다
                    HStack(spacing: 8) {
                        Text("알림이 꺼져 있어요").font(.tasSmall.weight(.semibold)).foregroundStyle(Color.dangerText)
                        Spacer(minLength: 0)
                        Button("기기 설정 열기") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(.action())
                    }
                }
            }
            .disabled(isSaving)
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }
    }

    /// 지금 저장된 값에서 한 칸만 바꿔 저장한다(두 칸을 통째로 보낸다). 저장했으면 true.
    /// 저장 중이면 받지 않는다 — 겹치면 늦게 온 PATCH 가 먼저 바꾼 칸을 덮는다.
    @discardableResult
    private func save(_ key: WritableKeyPath<NoticeAlerts, NoticeAlert>, done: String, _ change: (inout NoticeAlert) -> Void) async -> Bool {
        guard !isSaving, let current = session.currentStore else { return false }
        var next = current.noticeAlerts
        change(&next[keyPath: key])
        guard next != current.noticeAlerts else { return true }
        isSaving = true
        defer { isSaving = false }
        do {
            try await service.updateNoticeAlerts(current: current, next)
            // 기다리는 사이 다른 카드(문구 틀)가 매장을 바꿨을 수 있다 — 이 칸만 고친다
            session.currentStore?.noticeAlerts = next
            toast = Toast(text: done)
            if next[keyPath: key].enabled { notificationsDenied = !(await reminders.requestAuthorizationIfNeeded()) }
            return true
        } catch {
            toast = Toast(text: APIError.userMessage(error, fallback: "안내 알림 저장에 실패했습니다."), kind: .error)
            return false
        }
    }
}

/// 'HH:mm' 시각 고르기 — 기본 시각 칸(매장 시각). 돌리는 동안 바뀔 때마다 저장하지 않고 멈춘 뒤 한 번(웹은 칸을 떠날 때).
private struct AlertTimePicker: View {
    let time: String
    let label: String
    /// 저장했으면 true. 못 했으면 칸을 저장된 시각으로 되돌린다.
    let onCommit: (String) async -> Bool
    @State private var draft = Date()

    private static func date(_ time: String) -> Date {
        let hm = time.split(separator: ":").compactMap { Int($0) }
        let today = KST.calendar.startOfDay(for: Date())
        return KST.calendar.date(bySettingHour: hm.first ?? 0, minute: hm.last ?? 0, second: 0, of: today) ?? today
    }

    var body: some View {
        DatePicker(label, selection: $draft, displayedComponents: .hourAndMinute)
            .font(.tasBody)
            .environment(\.timeZone, KST.timeZone)
            .onChange(of: time, initial: true) { _, value in draft = Self.date(value) }
            .task(id: draft) {
                let picked = RemindList.clock(draft)
                guard picked != time else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                if !(await onCommit(picked)) { draft = Self.date(time) }
            }
    }
}

/// 종류 하나 — 고칠 칸 · 넣을 수 있는 값 · 기본 문구로 되돌리기 · 저장.
private struct MessageTemplateCard: View {
    let kind: MessageKind
    @Binding var toast: Toast?
    @Binding var isSaving: Bool

    @Environment(SessionStore.self) private var session
    @State private var draft = ""
    @State private var lastSaved: String?
    @State private var pendingToken: String?
    @State private var confirmReset = false
    private let service = TASService()

    private var saved: String { MessageTemplate.template(session.currentStore?.messageTemplates, kind) }
    private var dirty: Bool { draft != saved }
    private var isDefault: Bool { saved == kind.defaultTemplate && draft == saved }

    var body: some View {
        SettingsCard(title: kind.label) {
            VStack(alignment: .leading, spacing: 10) {
                TemplateEditor(text: $draft, label: kind.label, pendingToken: $pendingToken) {
                    toast = Toast(text: "문구는 \(MessageTemplate.maxLength)자까지 쓸 수 있어요. 조금 줄인 뒤 넣어 주세요.", kind: .error)
                }
                Text("넣을 수 있는 값 (누르면 커서 자리에 들어가요)").font(.tasSmall).foregroundStyle(Color.textTertiary)
                WrapLayout(spacing: 6) {
                    ForEach(MessageTemplate.variables, id: \.self) { name in
                        Button("{\(name)}") { pendingToken = "{\(name)}" }.buttonStyle(.action())
                    }
                }
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Button("기본 문구로 되돌리기") {
                        if isDefault { toast = Toast(text: "이미 기본 문구예요.", kind: .info) } else { confirmReset = true }
                    }
                    .buttonStyle(.action())
                    .opacity(isDefault ? 0.5 : 1)
                    Button("저장") {
                        if !dirty { toast = Toast(text: "바뀐 내용이 없어요.", kind: .info); return }
                        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            toast = Toast(text: "문구를 입력해 주세요. 처음 문구가 필요하면 기본 문구로 되돌리기를 눌러 주세요.", kind: .error)
                            return
                        }
                        Task { await save(draft, done: "\(kind.label) 문구를 저장했어요.") }
                    }
                    .buttonStyle(.action(.primary))
                    .opacity(dirty ? 1 : 0.5)
                }
                .disabled(isSaving)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        // 저장값이 바뀌면(다른 카드 저장·되돌리기) 고치지 않은 칸은 따라간다(웹과 같다)
        .onChange(of: saved, initial: true) { _, value in
            if lastSaved == nil || draft == lastSaved { draft = value }
            lastSaved = value
        }
        .alert("기본 문구로 되돌릴까요?", isPresented: $confirmReset) {
            Button("취소", role: .cancel) {}
            Button("되돌리기") {
                draft = kind.defaultTemplate
                Task { await save(kind.defaultTemplate, done: "\(kind.label) 문구를 기본 문구로 되돌렸어요.") }
            }
        } message: {
            Text("\(kind.label) 문구가 처음 문구로 바뀌고 바로 저장돼요.")
        }
    }

    private func save(_ text: String, done: String) async {
        guard let current = session.currentStore else { return }
        var next = current.messageTemplates ?? [:]
        next[kind.rawValue] = text   // 기본 문구와 같으면 parse 가 뺀다
        isSaving = true
        defer { isSaving = false }
        do {
            // 문구만 바꾼다 — 그사이 저장된 안내 알림 설정을 PATCH 전 매장 값으로 되돌리지 않게
            session.currentStore?.messageTemplates = try await service.updateMessageTemplates(current: current, next).messageTemplates
            toast = Toast(text: done)
        } catch {
            toast = Toast(text: APIError.userMessage(error, fallback: "안내 메시지 저장에 실패했습니다."), kind: .error)
        }
    }
}

/// 문구 칸 — 값 버튼을 누르면 커서 자리에 넣는다(고른 글이 있으면 바꾼다). 커서 자리는 iOS 18 부터 읽을 수 있어
/// iOS 17 은 끝에 붙인다.
private struct TemplateEditor: View {
    @Binding var text: String
    let label: String
    @Binding var pendingToken: String?
    let onOverflow: () -> Void

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                CursorField(text: $text, label: label, pendingToken: $pendingToken, onOverflow: onOverflow)
            } else {
                field(TextField(label, text: $text, axis: .vertical))
                    .onChange(of: pendingToken) { _, token in
                        guard let token else { return }
                        pendingToken = nil
                        insert(token, in: text.endIndex..<text.endIndex) { _ in }
                    }
            }
        }
        // 넘치면 끝을 자른다(웹 textarea maxLength)
        .onChange(of: text) { _, value in
            // 저장(parse)과 같은 단위(코드포인트)로 센다 — 이모지가 많아도 저장 때 몰래 잘리지 않게
            if value.unicodeScalars.count > MessageTemplate.maxLength {
                text = String(String.UnicodeScalarView(value.unicodeScalars.prefix(MessageTemplate.maxLength)))
            }
        }
    }

    fileprivate func field(_ input: some View) -> some View {
        FormField(label: nil) { input.lineLimit(7...).padding(.vertical, 8) }
            .accessibilityLabel("\(label) 문구")
    }

    /// 넣고 나서 커서를 둘 자리(넣은 글 뒤)를 알려 준다. 넘치면 넣지 않고 알린다.
    fileprivate func insert(_ token: String, in range: Range<String.Index>, moveCursor: (String.Index) -> Void) {
        let next = text.replacingCharacters(in: range, with: token)
        guard next.unicodeScalars.count <= MessageTemplate.maxLength else { onOverflow(); return }
        let offset = text.distance(from: text.startIndex, to: range.lowerBound) + token.count
        text = next
        moveCursor(next.index(next.startIndex, offsetBy: offset))
    }
}

@available(iOS 18.0, *)
private struct CursorField: View {
    @Binding var text: String
    let label: String
    @Binding var pendingToken: String?
    let onOverflow: () -> Void
    @State private var selection: TextSelection?

    var body: some View {
        let editor = TemplateEditor(text: $text, label: label, pendingToken: $pendingToken, onOverflow: onOverflow)
        editor.field(TextField(label, text: $text, selection: $selection, axis: .vertical))
            .onChange(of: pendingToken) { _, token in
                guard let token else { return }
                pendingToken = nil
                var range = text.endIndex..<text.endIndex
                if case .selection(let r)? = selection?.indices, r.upperBound <= text.endIndex { range = r }
                editor.insert(token, in: range) { selection = TextSelection(insertionPoint: $0) }
            }
    }
}
