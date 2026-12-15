import MessageUI
import SwiftUI
import UIKit

/// 보내기 창을 열 대상 — 예약과 처음 고를 종류. `.sheet(item:)` 로 띄운다.
struct MessageTarget: Identifiable, Hashable {
    let reservationId: Int
    let kind: MessageKind
    var id: Self { self }
}

extension Toast {
    /// 웹 `offerReservationMessage` — 바뀐 뒤 '안내 보내기' 버튼 달린 토스트로 권한다(강요 없음).
    /// 지운 고객에겐 보낼 곳이 없어 권하지 않는다(상세의 버튼도 숨긴다).
    static func messageOffer(_ kind: MessageKind, customer: Customer?, text: String? = nil, open: @escaping () -> Void) -> Toast? {
        guard customer?.deleted != true else { return nil }
        return Toast(text: text ?? kind.doneText, action: .init(label: "안내 보내기", perform: open))
    }
}

/// 손님에게 안내 보내기 — 웹 `ReservationMessageLayer`·안드로이드 `ReservationMessageSheet`.
/// 종류 고르기 · 채워진 글(여기서 고쳐도 문구 틀은 그대로) · 복사하기·문자 보내기·카카오톡으로 보내기.
/// 서버는 보내지 않는다: 문자는 iOS 문자 창(번호·본문 채움), 카카오톡은 공유 창으로 글을 넘긴다.
struct ReservationMessageSheet: View {
    let reservation: Reservation
    let customer: Customer?
    let assigneeName: String?
    let initialKind: MessageKind

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var kind: MessageKind
    @State private var text: String
    @State private var toast: Toast?

    init(reservation: Reservation, customer: Customer?, assigneeName: String?, initialKind: MessageKind, store: Store?) {
        self.reservation = reservation
        self.customer = customer
        self.assigneeName = assigneeName
        self.initialKind = initialKind
        _kind = State(initialValue: initialKind)
        _text = State(initialValue: Self.filled(initialKind, reservation: reservation, customer: customer, assigneeName: assigneeName, store: store))
    }

    private static func filled(_ kind: MessageKind, reservation: Reservation, customer: Customer?, assigneeName: String?, store: Store?) -> String {
        let template = MessageTemplate.template(store?.messageTemplates, kind)
        // 오늘 예약에 전날 안내를 고르면 안내 목록과 같이 '내일'을 '오늘'로
        return MessageTemplate.fill(kind == .remind ? RemindList.remindTextForDay(template, date: reservation.date, today: KST.dayKey.string(from: Date())) : template,
                                    values: MessageTemplate.values(reservation: reservation, customer: customer, assigneeName: assigneeName, store: store))
    }

    private func refill() {
        text = Self.filled(kind, reservation: reservation, customer: customer, assigneeName: assigneeName, store: session.currentStore)
    }

    private var tel: String { customer?.deleted == true ? "" : (customer?.tel ?? "").trimmingCharacters(in: .whitespaces) }
    private var name: String { customer?.deleted == true ? "" : customer?.name ?? "" }
    /// 문구 틀은 오너가 고친다(멤버 메뉴엔 없다). 게스트는 자기 기기 문구.
    private var canEditTemplates: Bool { session.isGuest || session.user?.role == .owner }

    private var hint: String {
        [
            tel.isEmpty ? "고객 전화번호가 없어요. 문자 창에서 받는 사람을 넣어 주세요." : nil,
            "카카오톡은 공유 창에서 카카오톡을 고른 뒤 손님을 골라 주세요.",
        ].compactMap { $0 }.joined(separator: " ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("안내 종류", selection: $kind) {
                        ForEach(MessageKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: kind) { _, _ in refill() }

                    FormField(label: "보낼 글 (여기서 고쳐도 문구 틀은 그대로예요)") {
                        TextField("보낼 글", text: $text, axis: .vertical)
                            .lineLimit(9...)
                            .padding(.vertical, 8)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(hint).font(.tasSmall).foregroundStyle(Color.textTertiary)
                        if canEditTemplates {
                            NavigationLink { MessageTemplatesView() } label: {
                                Text("문구 틀 바꾸기").font(.tasSmall.weight(.semibold)).underline()
                                    .foregroundStyle(Color.linkText)
                                    .expandedTapArea(vertical: 12, horizontal: 0)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                LayerFooter {
                    Button("복사하기", action: copy).buttonStyle(.action())
                    Button("문자 보내기", action: sendSms).buttonStyle(.action())
                    Button("카카오톡으로 보내기", action: shareKakao).buttonStyle(.action(.primary))
                }
            }
            .layerHeader("안내 보내기", subtitle: tel.isEmpty ? (name.isEmpty ? "고객" : name) : "\(name.isEmpty ? "고객" : name) · \(customer?.formattedTel ?? tel)",
                         onClose: { dismiss() })
            .toast($toast)
            // 문구 틀을 바꾸고 돌아오면 새 틀로 다시 채운다(웹은 창을 닫고 설정으로 간다)
            .onChange(of: session.currentStore?.messageTemplates) { _, _ in refill() }
        }
        .presentationDetents([.large])
    }

    // MARK: - 보내기

    private func ensureText() -> Bool {
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        toast = Toast(text: "보낼 글을 입력해 주세요.", kind: .error)
        return false
    }

    /// 누를 때의 종류·글로 보낸다(기다리는 사이 탭을 바꿔도).
    private var send: MessageSend {
        MessageSend(reservationId: reservation.id, kind: kind, tel: tel, text: text) { toast = $0 }
    }

    private func copy() { if ensureText() { send.copy() } }
    private func sendSms() { if ensureText() { send.sms() } }
    private func shareKakao() { if ensureText() { send.kakao() } }
}

/// 보내는 길 — 복사·문자·카카오톡을 열고 보냄 표시를 남긴다. 보내기 창과 전날 안내 목록이 같이 쓴다(웹 `useMessageSend`).
/// 결과는 `toast` 로 알린다.
@MainActor
struct MessageSend {
    let reservationId: Int
    let kind: MessageKind
    let tel: String
    let text: String
    let toast: (Toast) -> Void

    /// 버튼을 누른 기록일 뿐 실제로 갔는지는 모른다 — "보냈어요" 라고 단정하지 않는다(웹과 같은 문구).
    private var marked: String { " \(kind.noticeLabel) 보냄 표시를 남겼어요." }

    /// 보냄 표시를 남긴다(서버, 게스트는 기기). 실패해도 보내기는 이미 됐다 — 토스트로만 알린다.
    private func markSent(_ via: NoticeVia) {
        let id = reservationId, kind = kind, toast = toast
        // 문자 앱으로 넘어가 이 앱이 뒤로 가도 요청은 끝까지 가게(웹 keepalive)
        // 시간이 다 되면 끝내 준다(안 끝내면 iOS 가 앱을 죽인다). 표시는 못 남을 수 있다
        var background = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard background != .invalid else { return }
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
        background = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
        Task { @MainActor in
            defer { end() }
            do {
                try await TASService().setNoticeSent(id: id, kind: kind, via: via)
            } catch {
                toast(Toast(text: "보냄 표시를 저장하지 못했어요. 다시 시도해 주세요.", kind: .error))
            }
        }
    }

    func copy() {
        UIPasteboard.general.string = text
        toast(Toast(text: "복사했어요." + marked))
        markSent(.copy)
    }

    func sms() {
        let number = tel.filter { $0.isNumber || $0 == "+" }
        // 앱 안 문자 창을 못 쓰는 기기(문자 설정 안 된 아이패드·시뮬레이터 등)는 문자 앱을 주소로 연다(웹 smsHref).
        // 그것도 못 열면 복사 — 안드로이드 '문자 앱이 없어 복사' 와 같다
        guard MFMessageComposeViewController.canSendText() else {
            let body = text.addingPercentEncoding(withAllowedCharacters: Self.urlSafe) ?? ""
            guard let url = URL(string: "sms:\(number)&body=\(body)") else { return copyAfterSmsFailure() }
            // 받는 사람 없는 주소는 문자 앱이 글을 버리고 목록만 열 수 있다(시뮬레이터에서 확인) — 글을 미리 복사해 둔다
            if number.isEmpty { UIPasteboard.general.string = text }
            // 열렸을 때만 sms 로 남긴다 — 못 열면 복사가 copy 로 남긴다(두 요청이 엇갈리지 않게). 뒤로 가도 요청은 background task 가 지킨다
            UIApplication.shared.open(url) { opened in
                if opened {
                    markSent(.sms)
                    toast(Toast(text: (number.isEmpty ? "문자 앱을 열었어요. 글을 복사해 두었으니 받는 사람을 고른 뒤 붙여 넣어 주세요." : "문자 앱을 열었어요.") + marked, kind: .info))
                } else {
                    copyAfterSmsFailure()
                }
            }
            return
        }
        let compose = MFMessageComposeViewController()
        if !number.isEmpty { compose.recipients = [number] }
        compose.body = text
        MessageComposeDelegate.shared.onFinish = { result in
            switch result {
            case .sent:
                toast(Toast(text: "문자를 보냈어요." + marked))
                markSent(.sms)
            case .failed: toast(Toast(text: "문자를 보내지 못했어요. 다시 시도해 주세요.", kind: .error))
            default: break // 사장님이 직접 닫은 것 — 따로 알리지 않는다
            }
        }
        compose.messageComposeDelegate = MessageComposeDelegate.shared
        Self.presentOnTop(compose)
    }

    /// 주소에 그대로 둘 글자(영문·숫자·-_.~) — 나머지(한글·&·줄바꿈 등)는 % 로 바꾼다(웹 encodeURIComponent 와 같다).
    private static let urlSafe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")

    private func copyAfterSmsFailure() {
        UIPasteboard.general.string = text
        toast(Toast(text: "이 기기는 문자를 보낼 수 없어 복사했어요. 붙여 넣어 주세요." + marked, kind: .info))
        markSent(.copy)
    }

    func kakao() {
        let share = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        share.completionWithItemsHandler = { activity, completed, _, error in
            if completed {
                toast(Toast(text: "공유했어요." + marked))
                // 공유 창에서 '복사'를 고르면 복사로 남긴다(그 밖은 카카오톡을 골랐다고 본다)
                markSent(activity == .copyToPasteboard ? .copy : .kakao)
            }
            else if error != nil { copyAfterShareFailure() }
        }
        Self.presentOnTop(share)
    }

    private func copyAfterShareFailure() {
        UIPasteboard.general.string = text
        toast(Toast(text: "공유 창을 열지 못해 복사했어요. 카카오톡에 붙여 넣어 주세요." + marked, kind: .info))
        markSent(.copy)
    }

    /// 지금 화면(SwiftUI 시트) 위에 UIKit 창을 띄운다 — 맨 위 화면을 찾아 그 위에.
    private static func presentOnTop(_ controller: UIViewController) {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard var top = window?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        // 아이패드는 공유 창이 말풍선이라 기준 자리가 있어야 한다 — 아래 가운데
        if let popover = controller.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 40, width: 1, height: 1)
            popover.permittedArrowDirections = .down
        }
        top.present(controller, animated: true)
    }
}

/// 문자 창의 닫기·보내기 결과를 받는다. 창이 한 번에 하나라 하나를 돌려 쓴다.
private final class MessageComposeDelegate: NSObject, MFMessageComposeViewControllerDelegate {
    static let shared = MessageComposeDelegate()
    var onFinish: (MessageComposeResult) -> Void = { _ in }

    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        let finish = onFinish
        onFinish = { _ in }
        controller.dismiss(animated: true) { finish(result) }
    }
}
