import Foundation

/// 손님 안내 "보냄 표시" — 웹 `features/messages/noticeSent.ts` 이식.
/// 실제 전송 확인이 아니라 보내기 창의 복사·문자·카카오톡 버튼을 누른 기록이다. 서버·게스트 스냅샷이 같은 모양을 쓴다.
enum NoticeVia: String, Codable, Hashable {
    case sms, kakao, copy
}

struct NoticeSentEntry: Codable, Hashable {
    /// 누른 시각(ISO). 서버 모드는 서버 시각
    var at: String
    var via: NoticeVia
}

/// `{confirm|change|cancel|remind: {at, via}}` — 모르는 종류·틀린 값은 버리고 읽는다(웹 `parseNoticeSent`).
struct NoticeSent: Codable, Hashable {
    var entries: [MessageKind: NoticeSentEntry] = [:]

    subscript(kind: MessageKind) -> NoticeSentEntry? { entries[kind] }

    init(_ entries: [MessageKind: NoticeSentEntry] = [:]) { self.entries = entries }

    init(from decoder: Decoder) throws {
        // 객체가 아닌 값(배열·문자열)이어도 예약 하나·목록 전체가 깨지지 않게 빈 기록으로 읽는다
        let raw = (try? decoder.singleValueContainer().decode([String: Lossy].self)) ?? [:]
        for (key, value) in raw {
            if let kind = MessageKind(rawValue: key), let entry = value.entry, ISO.date(entry.at) != nil { entries[kind] = entry }
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(Dictionary(uniqueKeysWithValues: entries.map { ($0.key.rawValue, $0.value) }))
    }

    private struct Lossy: Decodable {
        let entry: NoticeSentEntry?
        init(from decoder: Decoder) throws { entry = try? NoticeSentEntry(from: decoder) }
    }

    /// 종류 하나만 기록(entry)하거나 지운다(nil). 비면 nil — 웹 `withNoticeSent`.
    static func with(_ current: NoticeSent?, _ kind: MessageKind, _ entry: NoticeSentEntry?) -> NoticeSent? {
        var next = current ?? NoticeSent()
        next.entries[kind] = entry
        return next.entries.isEmpty ? nil : next
    }

    /// 상세에 보일 줄 — 웹 `noticeLines`. 기록된 종류는 모두, 기록이 없어도 다가오는 활성 예약(네이버 아님, 네이버가 손님에게 알린다)은
    /// 확정·전날 안내를 "아직 안 보냄" 으로 보인다. 지난 예약·취소·노쇼·완료엔 빈 줄을 늘어놓지 않는다.
    static func lines(_ reservation: Reservation, todayKey: String) -> [(kind: MessageKind, sent: NoticeSentEntry?)] {
        let upcoming = (reservation.status ?? .active) == .active && reservation.date >= todayKey && reservation.naverBookingId == nil
        return MessageKind.allCases.compactMap { kind in
            if let sent = reservation.noticeSent?[kind] { return (kind, sent) }
            return upcoming && (kind == .confirm || kind == .remind) ? (kind, nil) : nil
        }
    }

    /// "12/8 14:02"(KST). 올해가 아니면 앞에 연도 — 웹 `formatNoticeTime`.
    static func timeLabel(_ iso: String, now: Date = Date()) -> String {
        guard let date = ISO.date(iso) else { return iso }
        let c = KST.calendar
        let p = c.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let year = p.year == c.component(.year, from: now) ? "" : "\(p.year ?? 0)/"
        return "\(year)\(p.month ?? 0)/\(p.day ?? 0) " + String(format: "%02d:%02d", p.hour ?? 0, p.minute ?? 0)
    }

    /// 기기에서 남길 때의 시각(웹 `new Date().toISOString()` 과 같은 모양).
    static func nowISO(_ now: Date = Date()) -> String { ISO.fractional.string(from: now) }

    private enum ISO {
        static let fractional: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f
        }()
        static let plain = ISO8601DateFormatter()
        static func date(_ s: String) -> Date? { fractional.date(from: s) ?? plain.date(from: s) }
    }
}

extension MessageKind {
    /// 상세 표시 이름 — 웹 `NOTICE_LABELS`.
    var noticeLabel: String {
        switch self {
        case .confirm: return "확정 안내"
        case .change: return "변경 안내"
        case .cancel: return "취소 안내"
        case .remind: return "전날 안내"
        }
    }
}

extension Notification.Name {
    /// 보냄 표시를 서버(게스트는 기기)에 남기거나 지웠다 — userInfo `id`(Int)·`noticeSent`(NoticeSent?).
    /// 받은 예약을 들고 있는 화면이 그 예약 값만 바꾼다(전체 다시 읽기 없이).
    static let reservationNoticeChanged = Notification.Name("reservationNoticeChanged")
}

extension Notification {
    /// `.reservationNoticeChanged` 의 내용 — 예약 번호와 남은 기록 전체.
    var noticeChange: (id: Int, noticeSent: NoticeSent?)? {
        guard name == .reservationNoticeChanged, let id = userInfo?["id"] as? Int else { return nil }
        return (id, userInfo?["noticeSent"] as? NoticeSent)
    }
}

extension Array where Element == Reservation {
    /// 그 번호 예약의 보냄 표시만 바꾼다(없으면 그대로).
    mutating func applyNotice(_ change: (id: Int, noticeSent: NoticeSent?)) {
        for i in indices where self[i].id == change.id { self[i].noticeSent = change.noticeSent }
    }
}
