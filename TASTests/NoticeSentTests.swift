import XCTest
@testable import TAS

/// 안내 보냄 표시 — 웹 `noticeSent.ts`(parseNoticeSent·withNoticeSent·noticeLines·formatNoticeTime)와 같은 규칙.
final class NoticeSentTests: XCTestCase {
    private func reservation(date: String = "2026-12-20", status: ReservationStatus? = nil, naver: String? = nil,
                             noticeSent: NoticeSent? = nil) -> Reservation {
        Reservation(id: 1, date: date, startTime: "10:00", endTime: "11:00", service: "커트", customerId: 1,
                    status: status, naverBookingId: naver, noticeSent: noticeSent)
    }

    func testDecodeKeepsOnlyKnownValidEntries() throws {
        let json = """
        {"id":1,"date":"2026-12-20","startTime":"10:00","endTime":"11:00","service":"커트","customerId":1,
         "noticeSent":{"confirm":{"at":"2026-12-08T05:02:00.000Z","via":"sms"},
                       "remind":{"at":"not-a-date","via":"kakao"},
                       "change":{"at":"2026-12-08T05:02:00Z","via":"fax"},
                       "later":{"at":"2026-12-08T05:02:00Z","via":"copy"}}}
        """
        let r = try JSONDecoder().decode(Reservation.self, from: Data(json.utf8))
        XCTAssertEqual(r.noticeSent?.entries, [.confirm: NoticeSentEntry(at: "2026-12-08T05:02:00.000Z", via: .sms)])
    }

    func testNonObjectDoesNotBreakReservation() throws {
        let json = #"{"id":1,"date":"2026-12-20","startTime":"10:00","endTime":"11:00","service":"커트","customerId":1,"noticeSent":[]}"#
        let r = try JSONDecoder().decode(Reservation.self, from: Data(json.utf8))
        XCTAssertEqual(r.noticeSent?.entries ?? [:], [:])
    }

    func testMissingKeyDecodesNilAndEncodesWithoutKey() throws {
        let json = #"{"id":1,"date":"2026-12-20","startTime":"10:00","endTime":"11:00","service":"커트","customerId":1}"#
        let r = try JSONDecoder().decode(Reservation.self, from: Data(json.utf8))
        XCTAssertNil(r.noticeSent)
        let out = String(decoding: try JSONEncoder().encode(r), as: UTF8.self)
        XCTAssertFalse(out.contains("noticeSent"))
    }

    func testEncodesWebShape() throws {
        let sent = NoticeSent([.remind: NoticeSentEntry(at: "2026-12-08T05:02:00.000Z", via: .kakao)])
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sent)) as? [String: [String: String]]
        XCTAssertEqual(object, ["remind": ["at": "2026-12-08T05:02:00.000Z", "via": "kakao"]])
    }

    func testWithSetsAndRemoves() {
        let entry = NoticeSentEntry(at: "2026-12-08T05:02:00Z", via: .copy)
        let one = NoticeSent.with(nil, .confirm, entry)
        XCTAssertEqual(one?[.confirm], entry)
        XCTAssertNil(NoticeSent.with(one, .confirm, nil), "비면 nil")
        XCTAssertEqual(NoticeSent.with(one, .cancel, nil)?[.confirm], entry, "다른 종류는 그대로")
    }

    func testLinesUpcomingShowsConfirmAndRemindUnsent() {
        let lines = NoticeSent.lines(reservation(), todayKey: "2026-12-15")
        XCTAssertEqual(lines.map(\.kind), [.confirm, .remind])
        XCTAssertTrue(lines.allSatisfy { $0.sent == nil })
        // 오늘 예약도 다가오는 예약
        XCTAssertEqual(NoticeSent.lines(reservation(date: "2026-12-15"), todayKey: "2026-12-15").count, 2)
    }

    func testLinesSentKindsInKindOrder() {
        let sent = NoticeSent([.change: NoticeSentEntry(at: "2026-12-08T05:02:00Z", via: .sms),
                               .confirm: NoticeSentEntry(at: "2026-12-07T05:02:00Z", via: .copy)])
        let lines = NoticeSent.lines(reservation(noticeSent: sent), todayKey: "2026-12-15")
        XCTAssertEqual(lines.map(\.kind), [.confirm, .change, .remind])
        XCTAssertEqual(lines.map { $0.sent != nil }, [true, true, false])
    }

    func testLinesNoEmptyRowsForPastInactiveOrNaver() {
        let today = "2026-12-15"
        XCTAssertTrue(NoticeSent.lines(reservation(date: "2026-12-14"), todayKey: today).isEmpty)
        for status in [ReservationStatus.cancelled, .noshow, .completed, .requested] {
            XCTAssertTrue(NoticeSent.lines(reservation(status: status), todayKey: today).isEmpty, "\(status)")
        }
        XCTAssertTrue(NoticeSent.lines(reservation(naver: "123"), todayKey: today).isEmpty)
        // 기록이 있으면 지난·취소 예약에도 보인다
        let sent = NoticeSent([.cancel: NoticeSentEntry(at: "2026-12-08T05:02:00Z", via: .kakao)])
        XCTAssertEqual(NoticeSent.lines(reservation(date: "2026-12-01", status: .cancelled, noticeSent: sent), todayKey: today).map(\.kind), [.cancel])
    }

    func testTimeLabelKST() {
        let now = ISO8601DateFormatter().date(from: "2026-12-15T00:00:00Z")!
        XCTAssertEqual(NoticeSent.timeLabel("2026-12-08T05:02:00.000Z", now: now), "12/8 14:02")
        XCTAssertEqual(NoticeSent.timeLabel("2025-12-31T15:05:00Z", now: now), "1/1 00:05", "KST 로 넘어가면 올해")
        XCTAssertEqual(NoticeSent.timeLabel("2025-03-01T01:00:00Z", now: now), "2025/3/1 10:00")
        XCTAssertEqual(NoticeSent.timeLabel("bad", now: now), "bad")
    }

    func testNowISORoundTrips() {
        let iso = NoticeSent.nowISO(Date(timeIntervalSince1970: 0))
        XCTAssertEqual(iso, "1970-01-01T00:00:00.000Z")
    }
}
