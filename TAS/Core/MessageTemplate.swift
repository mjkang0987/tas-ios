import Foundation

/// 손님에게 보낼 예약 안내 — 웹 `features/messages/template.ts`·안드로이드 `domain/MessageTemplate.kt` 이식.
/// 서버는 보내지 않는다. 사장님이 복사하거나 자기 휴대폰의 문자·카카오톡으로 보낸다.
enum MessageKind: String, CaseIterable, Identifiable, Hashable {
    case confirm, change, cancel, remind

    var id: Self { self }

    var label: String {
        switch self {
        case .confirm: return "예약 확정"
        case .change: return "예약 변경"
        case .cancel: return "예약 취소"
        case .remind: return "전날 안내"
        }
    }

    var defaultTemplate: String {
        switch self {
        case .confirm: return "[{매장명}] {고객명}님, 예약이 확정되었어요.\n일시: {날짜} {시간}\n서비스: {서비스}\n담당: {담당자}\n예약 조회: {예약 조회 링크}\n방문을 기다릴게요. 감사합니다."
        case .change: return "[{매장명}] {고객명}님, 예약이 변경되었어요.\n바뀐 일시: {날짜} {시간}\n서비스: {서비스}\n담당: {담당자}\n예약 조회: {예약 조회 링크}\n확인 부탁드려요. 감사합니다."
        case .cancel: return "[{매장명}] {고객명}님, {날짜} {시간} 예약이 취소되었어요.\n다음에 또 찾아 주세요. 감사합니다."
        case .remind: return "[{매장명}] {고객명}님, 내일 예약을 알려 드려요.\n일시: {날짜} {시간}\n서비스: {서비스}\n담당: {담당자}\n예약 조회: {예약 조회 링크}\n일정이 바뀌면 미리 알려 주세요. 내일 뵐게요."
        }
    }

    /// 제안 토스트 문구 — 웹 `offerReservationMessage`
    var doneText: String {
        switch self {
        case .confirm: return "예약을 확정했어요"
        case .change: return "예약을 바꿨어요"
        case .cancel: return "예약을 취소했어요"
        // 전날 안내는 자동으로 권하지 않는다(보내기 창 탭에서만 고른다) — 제안 토스트에 쓰이지 않음
        case .remind: return label
        }
    }
}

enum MessageTemplate {
    static let maxLength = 1000
    static let variables = ["고객명", "날짜", "시간", "서비스", "담당자", "매장명", "예약 조회 링크"]

    private static let pattern = try! NSRegularExpression(pattern: "\\{(고객명|날짜|시간|서비스|담당자|매장명|예약 조회 링크)\\}")

    /// 고친 종류는 그 글, 없으면 기본 문구.
    static func template(_ templates: [String: String]?, _ kind: MessageKind) -> String {
        templates?[kind.rawValue] ?? kind.defaultTemplate
    }

    /// 값을 채운다. 값이 비어 있는 변수만 있는 줄(예: 담당자 없는 "담당: {담당자}")은 통째로 뺀다. 모르는 중괄호는 그대로.
    static func fill(_ template: String, values: [String: String]) -> String {
        func value(_ name: String) -> String { (values[name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        return template.components(separatedBy: "\n")
            .compactMap { line -> String? in
                let ns = line as NSString
                let matches = pattern.matches(in: line, range: NSRange(location: 0, length: ns.length))
                let names = matches.map { ns.substring(with: $0.range(at: 1)) }
                guard names.isEmpty || names.contains(where: { !value($0).isEmpty }) else { return nil }
                // 뒤에서부터 바꿔 앞 위치가 밀리지 않게(한 번에 바꾸는 웹 replace 와 같다 — 값 안의 '{고객명}' 은 다시 안 바꾼다)
                let out = NSMutableString(string: line)
                for (match, name) in zip(matches, names).reversed() { out.replaceCharacters(in: match.range, with: value(name)) }
                return out as String
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 서버·기기에서 읽은 값 정리 — 아는 종류는 비지 않은 글만, 1000자(글자 단위), 기본 문구와 같으면 뺀다.
    /// 모르는 종류(웹에 새로 생긴 것)는 값 그대로 둔다 — 서버 PATCH 가 통째로 덮어써, 버리면 앱 저장이 웹 문구를 지운다.
    static func parse(_ raw: [String: String]?) -> [String: String] {
        var out = (raw ?? [:]).filter { MessageKind(rawValue: $0.key) == nil }
        for kind in MessageKind.allCases {
            guard let value = raw?[kind.rawValue], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            // 웹은 코드포인트 단위로 자른다 — Swift Character(자소 묶음)보다 잘게라 unicodeScalars 로 맞춘다
            let text = String(String.UnicodeScalarView(value.unicodeScalars.prefix(maxLength)))
            if text != kind.defaultTemplate { out[kind.rawValue] = text }
        }
        return out
    }

    /// '2026-12-05' → '12월 5일(토)'
    static func formatDate(_ dateKey: String) -> String {
        guard let date = KST.dayKey.date(from: dateKey) else { return dateKey }
        let c = KST.calendar.dateComponents([.month, .day, .weekday], from: date)
        let weekday = ["일", "월", "화", "수", "목", "금", "토"][(c.weekday ?? 1) - 1]
        return "\(c.month ?? 0)월 \(c.day ?? 0)일(\(weekday))"
    }

    /// 손님이 이름·전화번호로 예약을 찾는 화면 — 예약 페이지를 켠 매장만.
    static func bookingLookupURL(store: Store?) -> String {
        guard store?.useOnlineBooking == true, let slug = store?.bookingSlug, !slug.isEmpty else { return "" }
        return AppConfig.bookingPublicURL(slug: slug) + "?m=lookup"
    }

    static func values(reservation: Reservation, customer: Customer?, assigneeName: String?, store: Store?) -> [String: String] {
        [
            "고객명": customer?.deleted == true ? "" : customer?.name ?? "",
            "날짜": formatDate(reservation.date),
            "시간": reservation.startTime,
            "서비스": reservation.service,
            "담당자": assigneeName ?? "",
            "매장명": store?.name ?? "",
            "예약 조회 링크": bookingLookupURL(store: store),
        ]
    }

    /// 상태 변경 → 손님에게 보낼 종류(웹 `messageKindForStatusChange`). 해당 없으면 nil.
    static func kindForChange(before: Reservation, after: Reservation) -> MessageKind? {
        let prev = before.status ?? .active
        let next = after.status ?? .active
        if prev != .cancelled && next == .cancelled { return .cancel }
        if prev == .requested && next == .active { return .confirm }
        // 아직 확정 전인 예약은 옮겨도 알릴 '변경'이 아니다
        guard next == .active else { return nil }
        let changed = before.date != after.date || before.startTime != after.startTime
            || (before.assigneeId ?? 0) != (after.assigneeId ?? 0) || before.service != after.service
        return changed ? .change : nil
    }

    /// 새 예약 저장 직후 확정 안내를 권할지(웹 `shouldOfferConfirmOnCreate`) — 확정 상태·네이버 아님·오늘 이후·번호 있음.
    /// `today` 는 KST "YYYY-MM-DD"(문자열 비교로 날짜 순서가 맞는다).
    static func shouldOfferConfirmOnCreate(_ reservation: Reservation, customer: Customer?, today: String) -> Bool {
        (reservation.status ?? .active) == .active
            && (reservation.naverBookingId ?? "").isEmpty
            && reservation.date >= today
            && (customer?.tel ?? "").contains { $0.isASCII && $0.isNumber }
    }

    /// 알림 종 요청 수락·거절 → 종류(웹 `messageKindForRequestDecision`).
    static func kindForRequest(_ kind: BookingRequestKind, _ decision: BookingDecision) -> MessageKind? {
        if decision == .reject { return kind == .new ? .cancel : nil }
        switch kind {
        case .new: return .confirm
        case .change: return .change
        case .cancel: return .cancel
        }
    }
}
