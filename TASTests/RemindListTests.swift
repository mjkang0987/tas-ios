import XCTest
@testable import TAS

/// 전날 안내 대상·알림 규칙 — 웹 `remindList.test.ts` 와 같은 경우 + 앱의 저녁 알림 계산.
final class RemindListTests: XCTestCase {
    private let at = "2026-12-15T09:42:00.000Z"
    private let customers: [Int: Customer] = [
        1: Customer(id: 1, name: "김민지", tel: "010-1111-2222"),
        2: Customer(id: 2, name: "번호없음", tel: ""),
        3: Customer(id: 3, name: "삭제된 고객", tel: "010-3333-4444", deleted: true),
        4: Customer(id: 4, name: "이서준", tel: "01055556666"),
    ]

    private func r(_ id: Int, _ customerId: Int, _ start: String, date: String = "2026-12-16", status: ReservationStatus? = .active,
                   naver: String? = nil, sent: [MessageKind] = []) -> Reservation {
        var res = Reservation(id: id, date: date, startTime: start, endTime: "23:00", service: "커트", customerId: customerId, status: status)
        res.naverBookingId = naver
        if !sent.isEmpty { res.noticeSent = NoticeSent(Dictionary(uniqueKeysWithValues: sent.map { ($0, NoticeSentEntry(at: at, via: .sms)) })) }
        return res
    }

    private func kst(_ text: String) -> Date {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = KST.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: text)!
    }

    private func decode(_ json: String) -> NoticeAlerts {
        try! JSONDecoder().decode(NoticeAlerts.self, from: Data(json.utf8))
    }

    func testParseFallsBackPerSlot() {
        XCTAssertEqual(NoticeAlerts.default, NoticeAlerts(eve: NoticeAlert(enabled: true, time: "18:00"), morning: NoticeAlert(enabled: true, time: "09:00")))
        XCTAssertEqual(decode("{}"), .default)
        XCTAssertEqual(decode(#"{"eve":{"enabled":false,"time":"19:30"},"morning":{"enabled":"yes","time":"09:00"}}"#),
                       NoticeAlerts(eve: NoticeAlert(enabled: false, time: "19:30"), morning: NoticeAlerts.default.morning))
        XCTAssertEqual(decode(#"{"eve":{"enabled":true,"time":"24:00"}}"#), .default)
    }

    func testStoreReadsNoticeAlerts() throws {
        let store = try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"가게","noticeAlerts":{"eve":{"enabled":false,"time":"20:00"},"morning":{"enabled":true,"time":"08:30"}}}"#.utf8))
        XCTAssertEqual(store.noticeAlerts.eve, NoticeAlert(enabled: false, time: "20:00"))
        XCTAssertEqual(store.noticeAlerts.morning.time, "08:30")
        // null·없음·배열 = 처음 값, 매장은 읽힌다
        for raw in [#"{"noticeAlerts":null}"#, "{}", #"{"noticeAlerts":[]}"#] {
            XCTAssertEqual(try JSONDecoder().decode(Store.self, from: Data(raw.utf8)).noticeAlerts, .default, raw)
        }
    }

    func testAlertTime() {
        for ok in ["18:00", "23:59", "00:00"] { XCTAssertTrue(RemindList.isAlertTime(ok), ok) }
        for bad in ["24:00", "9:00", "18:60", "18:00:00", ""] { XCTAssertFalse(RemindList.isAlertTime(bad), bad) }
    }

    func testLabelAndAddDays() {
        XCTAssertEqual(RemindList.alertLabel(.init(total: 3, sent: 0)), "내일 예약 3건, 안내 보내기 ›")
        XCTAssertEqual(RemindList.alertLabel(.init(total: 3, sent: 1)), "내일 예약 3건 (1건 보냄), 안내 보내기 ›")
        XCTAssertEqual(RemindList.addDays("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(RemindList.addDays("2028-02-28", 1), "2028-02-29")
        XCTAssertEqual(RemindList.addDays("2027-03-01", -1), "2027-02-28")
    }

    func testTargets() {
        let list = [
            r(10, 4, "15:00"),
            r(11, 1, "10:00"),
            r(12, 2, "11:00"),                 // 번호 없음
            r(13, 3, "12:00"),                 // 지운 고객
            r(14, 1, "13:00", naver: "N1"),    // 네이버
            r(15, 1, "14:00", status: .cancelled),
            r(16, 1, "14:00", status: .requested),
            r(17, 1, "14:00", status: .noshow),
            r(18, 99, "09:00"),                // 고객 없음
            r(19, 1, "10:00", status: nil),    // 상태 없음 = active, 같은 시각은 번호순
            r(20, 1, "08:00", date: "2026-12-17"), // 다른 날
        ]
        XCTAssertEqual(RemindList.targets(list, on: "2026-12-16", customers: customers).map(\.id), [11, 19, 10])
        XCTAssertEqual(RemindList.targets([], on: "2026-12-16", customers: customers), [])
    }

    func testProgressAndShouldAlert() {
        let p = RemindList.progress([r(1, 1, "10:00", sent: [.remind]), r(2, 1, "11:00", sent: [.confirm]), r(3, 1, "12:00")])
        XCTAssertEqual(p, .init(total: 3, sent: 1))
        let eve = NoticeAlert(enabled: true, time: "18:00")
        XCTAssertFalse(RemindList.shouldAlert(eve, now: kst("2026-12-15 17:59"), progress: .init(total: 2, sent: 0)))
        XCTAssertTrue(RemindList.shouldAlert(eve, now: kst("2026-12-15 18:00"), progress: .init(total: 2, sent: 0)))
        XCTAssertTrue(RemindList.shouldAlert(eve, now: kst("2026-12-15 23:30"), progress: .init(total: 2, sent: 1)))
        XCTAssertFalse(RemindList.shouldAlert(NoticeAlert(enabled: false, time: "18:00"), now: kst("2026-12-15 19:00"), progress: .init(total: 2, sent: 0)))
        XCTAssertFalse(RemindList.shouldAlert(eve, now: kst("2026-12-15 19:00"), progress: .init(total: 0, sent: 0)))
        XCTAssertFalse(RemindList.shouldAlert(eve, now: kst("2026-12-15 19:00"), progress: .init(total: 2, sent: 2)))
    }

    func testEveItems() {
        let list = [
            r(1, 1, "10:00", date: "2026-12-16"),
            r(2, 4, "11:00", date: "2026-12-16", sent: [.remind]),
            r(3, 1, "10:00", date: "2026-12-17", sent: [.remind]), // 다 보낸 날 → 안 건다
            r(4, 2, "10:00", date: "2026-12-18"),                  // 번호 없음뿐 → 0건 → 안 건다
            r(5, 1, "10:00", date: "2026-12-22"),                  // 7일째(12/22) 안
            r(6, 1, "10:00", date: "2026-12-23"),                  // 8일째 밖
        ]
        let eve = NoticeAlert(enabled: true, time: "18:00")
        let items = RemindList.eveItems(list, customers: customers, alert: eve, now: kst("2026-12-15 12:00"))
        XCTAssertEqual(items.map(\.date), ["2026-12-16", "2026-12-22"])
        XCTAssertEqual(items.first?.fireDate, kst("2026-12-15 18:00"))
        XCTAssertEqual(items.first?.progress, .init(total: 2, sent: 1))
        // 오늘 저녁이 지났으면 내일 예약 알림은 안 건다(다음 날 것부터)
        XCTAssertEqual(RemindList.eveItems(list, customers: customers, alert: eve, now: kst("2026-12-15 18:00")).map(\.date), ["2026-12-22"])
        XCTAssertEqual(RemindList.eveItems(list, customers: customers, alert: NoticeAlert(enabled: false, time: "18:00"), now: kst("2026-12-15 12:00")), [])
    }

    func testMorningTargetsAndItems() {
        let list = [
            r(1, 1, "10:00", date: "2026-12-15"),
            r(2, 4, "11:00", date: "2026-12-15", sent: [.remind]), // 전날 안내 보냄 → 줄엔 남고 건수에선 빠진다
            r(3, 1, "09:00", date: "2026-12-15"),                  // 알림 시각에 시작 → 이미 시작
            r(4, 1, "08:30", date: "2026-12-15"),                  // 알림 전에 시작
            r(5, 2, "12:00", date: "2026-12-15"),                  // 번호 없음
            r(6, 1, "13:00", date: "2026-12-15", naver: "N1"),     // 네이버
            r(7, 1, "14:00", date: "2026-12-16", sent: [.confirm]), // 확정만 보냄 → 대상
            r(8, 1, "10:00", date: "2026-12-17", sent: [.remind]), // 다 보낸 날 → 안 건다
            r(9, 1, "10:00", date: "2026-12-21"),                  // 7일째(오늘 포함) 안
            r(10, 1, "10:00", date: "2026-12-22"),                 // 8일째 밖
        ]
        XCTAssertEqual(RemindList.morningTargets(list, on: "2026-12-15", customers: customers, after: "09:00").map(\.id), [1, 2])
        // 10:00 예약은 09:59 까지 대상, 10:00 부터 빠진다(분 단위)
        XCTAssertEqual(RemindList.morningTargets(list, on: "2026-12-15", customers: customers, after: "09:59").map(\.id), [1, 2])
        XCTAssertEqual(RemindList.morningTargets(list, on: "2026-12-15", customers: customers, after: "10:00").map(\.id), [2])
        XCTAssertEqual(RemindList.morningLabel(.init(total: 3, sent: 1)), "오늘 예약 중 안내 안 한 2건, 안내 보내기 ›")
        let morning = NoticeAlert(enabled: true, time: "09:00")
        let items = RemindList.morningItems(list, customers: customers, alert: morning, now: kst("2026-12-15 07:00"))
        XCTAssertEqual(items.map(\.date), ["2026-12-15", "2026-12-16", "2026-12-21"])
        XCTAssertEqual(items.first?.fireDate, kst("2026-12-15 09:00")) // 그 날 아침
        XCTAssertEqual(items.first?.progress, .init(total: 2, sent: 1))
        // 오늘 아침이 지났으면 내일 것부터
        XCTAssertEqual(RemindList.morningItems(list, customers: customers, alert: morning, now: kst("2026-12-15 09:00")).map(\.date), ["2026-12-16", "2026-12-21"])
        XCTAssertEqual(RemindList.morningItems(list, customers: customers, alert: NoticeAlert(enabled: false, time: "09:00"), now: kst("2026-12-15 07:00")), [])
    }

    func testRemindTextForDay() {
        let text = "[고객명]님, 내일 예약을 알려 드려요. 내일 뵐게요."
        XCTAssertEqual(RemindList.remindTextForDay(text, date: "2026-12-15", today: "2026-12-15"), "[고객명]님, 오늘 예약을 알려 드려요. 오늘 뵐게요.")
        XCTAssertEqual(RemindList.remindTextForDay(text, date: "2026-12-16", today: "2026-12-15"), text)
    }

    @MainActor func testMonthsToLoadIncludesTomorrow() {
        // 말일에는 내일(다음 달)도 받는다 — 알림 종이 내일 예약을 센다
        XCTAssertEqual(CalendarViewModel.monthsToLoad(visible: ["2027-03"], today: "2026-12-31"),
                       ["2026-12", "2027-01", "2027-02", "2027-03", "2027-04"])
    }
}
