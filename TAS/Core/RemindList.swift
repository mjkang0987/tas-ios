import Foundation

/// 매장의 안내 알림 하나 — 켜짐과 'HH:mm'(매장 시각).
struct NoticeAlert: Codable, Hashable {
    var enabled: Bool
    var time: String
}

/// 매장 설정 `noticeAlerts` — 웹 `features/messages/remindList.ts` 이식. eve = 전날 저녁(내일 예약), morning = 당일 아침(오늘 예약, 12단계).
struct NoticeAlerts: Codable, Hashable {
    var eve: NoticeAlert
    var morning: NoticeAlert

    /// 처음 값: 둘 다 켜짐(기획 결정 3·4)
    static let `default` = NoticeAlerts(eve: NoticeAlert(enabled: true, time: "18:00"), morning: NoticeAlert(enabled: true, time: "09:00"))

    init(eve: NoticeAlert, morning: NoticeAlert) {
        self.eve = eve
        self.morning = morning
    }

    /// 칸마다 올바르지 않으면 처음 값(웹 `parseNoticeAlerts`) — 한 칸이 깨져도 다른 칸·매장 전체는 읽는다.
    init(from decoder: Decoder) throws {
        let c = try? decoder.container(keyedBy: CodingKeys.self)
        func read(_ key: CodingKeys, _ fallback: NoticeAlert) -> NoticeAlert {
            guard let value = (try? c?.decodeIfPresent(NoticeAlert.self, forKey: key)) ?? nil, RemindList.isAlertTime(value.time) else { return fallback }
            return value
        }
        eve = read(.eve, Self.default.eve)
        morning = read(.morning, Self.default.morning)
    }
}

/// 전날(이후 당일 아침) 안내 목록: 누구에게 보낼지, 언제 알릴지. 웹 `remindList.ts` 와 같은 규칙.
enum RemindList {
    /// 'HH:mm'(00:00~23:59)
    static func isAlertTime(_ value: String) -> Bool {
        value.range(of: #"^([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil
    }

    /// 그 날 안내 대상(시간순). 진행 중(active)인 예약 중 전화번호가 있고, 네이버 예약이 아니고(네이버가 알린다),
    /// 지운 고객이 아닌 것. 이미 보낸 것도 목록에 남는다(보냄 표시·취소를 그 줄에서 한다).
    static func targets(_ reservations: [Reservation], on dateKey: String, customers: [Int: Customer]) -> [Reservation] {
        reservations
            .filter { r in
                guard r.date == dateKey, (r.status ?? .active) == .active, (r.naverBookingId ?? "").isEmpty,
                      let customer = customers[r.customerId], customer.deleted != true else { return false }
                return customer.tel.contains { $0.isASCII && $0.isNumber }
            }
            .sorted { ($0.startTime, $0.id) < ($1.startTime, $1.id) }
    }

    struct Progress: Equatable {
        var total: Int
        var sent: Int
    }

    /// "N건 중 M건 보냄"
    static func progress(_ targets: [Reservation]) -> Progress {
        Progress(total: targets.count, sent: targets.filter { $0.noticeSent?[.remind] != nil }.count)
    }

    /// 알림 종 한 줄: "내일 예약 3건 (1건 보냄), 안내 보내기 ›"
    static func alertLabel(_ p: Progress) -> String {
        "내일 예약 \(p.total)건\(p.sent > 0 ? " (\(p.sent)건 보냄)" : ""), 안내 보내기 ›"
    }

    /// 매장 시각 'HH:mm'
    static func clock(_ date: Date) -> String {
        let c = KST.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// 알림 종 항목을 띄울지: 켜져 있고, 지금이 설정 시각 이후이고, 아직 안 보낸 대상이 있을 때(웹 `shouldAlertRemind`).
    static func shouldAlert(_ alert: NoticeAlert, now: Date, progress p: Progress) -> Bool {
        alert.enabled && p.sent < p.total && clock(now) >= alert.time
    }

    /// '2026-12-31' + 1 → '2027-01-01'(매장 달력)
    static func addDays(_ dateKey: String, _ days: Int) -> String {
        guard let date = KST.dayKey.date(from: dateKey),
              let next = KST.calendar.date(byAdding: .day, value: days, to: date) else { return dateKey }
        return KST.dayKey.string(from: next)
    }

    struct EveItem: Equatable {
        /// 안내할 예약 날짜(알림은 그 전날 저녁)
        var date: String
        var fireDate: Date
        var progress: Progress
    }

    /// 걸어 둘 전날 저녁 알림 — 내일부터 [days]일 치. 날마다 그 날 건수로, 안 보낸 대상이 없는 날·이미 지난 시각은 뺀다.
    /// 로컬 알림은 울릴 때 다시 셀 수 없어 캘린더를 불러올 때마다 다시 건다.
    static func eveItems(_ reservations: [Reservation], customers: [Int: Customer], alert: NoticeAlert, now: Date, days: Int = 7) -> [EveItem] {
        guard alert.enabled, isAlertTime(alert.time) else { return [] }
        let today = KST.dayKey.string(from: now)
        let hm = alert.time.split(separator: ":").compactMap { Int($0) }
        return (1...max(1, days)).compactMap { offset in
            let date = addDays(today, offset)
            let p = progress(targets(reservations, on: date, customers: customers))
            guard p.sent < p.total, let eve = KST.dayKey.date(from: addDays(date, -1)),
                  let fire = KST.calendar.date(bySettingHour: hm[0], minute: hm[1], second: 0, of: eve),
                  fire > now else { return nil }
            return EveItem(date: date, fireDate: fire, progress: p)
        }
    }
}
