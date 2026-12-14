import XCTest
@testable import TAS

/// 웹 `features/messages/template.test.ts` 와 같은 경우를 본다.
final class MessageTemplateTests: XCTestCase {
    func testFill() {
        XCTAssertEqual(MessageTemplate.fill("{고객명}님 {날짜} {시간}", values: ["고객명": "김민지", "날짜": "12월 5일(토)", "시간": "14:00"]),
                       "김민지님 12월 5일(토) 14:00")
    }

    func testFillDropsLinesWithOnlyEmptyValues() {
        let text = MessageTemplate.fill(MessageKind.confirm.defaultTemplate,
                                        values: ["매장명": "피카헤어", "고객명": "김민지", "날짜": "12월 5일(토)", "시간": "14:00", "서비스": "커트"])
        XCTAssertFalse(text.contains("담당"))
        XCTAssertFalse(text.contains("예약 조회"))
        XCTAssertTrue(text.contains("서비스: 커트"))
        XCTAssertTrue(text.hasPrefix("[피카헤어] 김민지님"))
    }

    func testFillKeepsLineWithAnyValueAndUnknownBraces() {
        XCTAssertEqual(MessageTemplate.fill("{날짜} {시간} 예약", values: ["날짜": "12월 5일(토)"]), "12월 5일(토)  예약")
        XCTAssertEqual(MessageTemplate.fill("{쿠폰} 안내", values: [:]), "{쿠폰} 안내")
        // 값 안의 변수 글자는 다시 바꾸지 않는다(한 번에 바꾸는 웹 replace)
        XCTAssertEqual(MessageTemplate.fill("{고객명} {매장명}", values: ["고객명": "{매장명}", "매장명": "피카"]), "{매장명} 피카")
    }

    func testParse() {
        XCTAssertEqual(MessageTemplate.parse(["confirm": "확정!", "change": "", "cancel": MessageKind.cancel.defaultTemplate]),
                       ["confirm": "확정!"])
        XCTAssertEqual(MessageTemplate.parse(nil), [:])
        XCTAssertEqual(MessageTemplate.parse(["confirm": String(repeating: "a", count: 1005)])["confirm"]?.count, 1000)
        // 이모지를 반으로 자르지 않는다 — 코드포인트 1000개
        let cut = MessageTemplate.parse(["confirm": String(repeating: "a", count: 999) + "😀😀"])["confirm"] ?? ""
        XCTAssertTrue(cut.hasSuffix("😀"))
        XCTAssertEqual(cut.unicodeScalars.count, 1000)
        XCTAssertEqual(MessageTemplate.template(["confirm": "x"], .confirm), "x")
        XCTAssertEqual(MessageTemplate.template(nil, .cancel), MessageKind.cancel.defaultTemplate)
    }

    /// 웹에 새로 생긴 종류(앱이 아직 모르는 것)는 값 그대로 남아, 저장 때 같이 나간다(서버 PATCH 는 통째로 덮어씀).
    func testParseKeepsUnknownKindsAsIs() {
        let long = String(repeating: "a", count: 1005)
        let parsed = MessageTemplate.parse(["later": long, "future": "", "confirm": MessageKind.confirm.defaultTemplate])
        XCTAssertEqual(parsed, ["later": long, "future": ""])
        // 화면처럼 아는 종류 하나를 고쳐 다시 정리해도 모르는 종류는 그대로
        var next = parsed
        next["cancel"] = "취소!"
        XCTAssertEqual(MessageTemplate.parse(next), ["later": long, "future": "", "cancel": "취소!"])
        next["cancel"] = MessageKind.cancel.defaultTemplate
        XCTAssertEqual(MessageTemplate.parse(next), ["later": long, "future": ""])
    }

    /// 전날 안내(remind) — 웹 0.75.0 과 같은 순서·라벨·기본 문구. 이제 아는 종류라 다른 종류처럼 정리된다.
    func testRemindKind() {
        XCTAssertEqual(MessageKind.allCases.map(\.rawValue), ["confirm", "change", "cancel", "remind"])
        XCTAssertEqual(MessageKind.remind.label, "전날 안내")
        XCTAssertEqual(MessageKind.remind.defaultTemplate,
                       "[{매장명}] {고객명}님, 내일 예약을 알려 드려요.\n일시: {날짜} {시간}\n서비스: {서비스}\n담당: {담당자}\n예약 조회: {예약 조회 링크}\n일정이 바뀌면 미리 알려 주세요. 내일 뵐게요.")
        XCTAssertEqual(MessageTemplate.parse(["remind": MessageKind.remind.defaultTemplate, "change": ""]), [:])
        XCTAssertEqual(MessageTemplate.parse(["remind": String(repeating: "a", count: 1005)])["remind"]?.count, 1000)
        XCTAssertEqual(MessageTemplate.parse(["remind": "내일 봬요"]), ["remind": "내일 봬요"])
        // 값이 빈 줄은 빠진다(확정·변경과 같은 규칙)
        let text = MessageTemplate.fill(MessageKind.remind.defaultTemplate,
                                        values: ["매장명": "피카헤어", "고객명": "김민지", "날짜": "12월 5일(토)", "시간": "14:00", "서비스": "커트"])
        XCTAssertEqual(text, "[피카헤어] 김민지님, 내일 예약을 알려 드려요.\n일시: 12월 5일(토) 14:00\n서비스: 커트\n일정이 바뀌면 미리 알려 주세요. 내일 뵐게요.")
    }

    func testStoreDecodesTemplates() throws {
        let ok = try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"피카","messageTemplates":{"confirm":"확정!","cancel":""}}"#.utf8))
        XCTAssertEqual(ok.messageTemplates, ["confirm": "확정!"])
        let remind = try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"피카","messageTemplates":{"confirm":"확정!","remind":"내일 봬요"}}"#.utf8))
        XCTAssertEqual(remind.messageTemplates, ["confirm": "확정!", "remind": "내일 봬요"])
        // 모양이 틀려도 매장은 읽는다(문구는 기본)
        let bad = try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"피카","messageTemplates":{"confirm":5,"cancel":"취소!"}}"#.utf8))
        XCTAssertEqual(bad.name, "피카")
        XCTAssertEqual(bad.messageTemplates, ["cancel": "취소!"]) // 틀린 종류만 빠진다
        let notMap = try JSONDecoder().decode(Store.self, from: Data(#"{"storeName":"피카","messageTemplates":"x"}"#.utf8))
        XCTAssertEqual(notMap.messageTemplates, [:])
    }

    func testDateAndLookupLink() {
        XCTAssertEqual(MessageTemplate.formatDate("2026-12-05"), "12월 5일(토)")
        XCTAssertEqual(MessageTemplate.formatDate("bad"), "bad")
        var store = Store(id: "s", name: "피카", useOnlineBooking: true, bookingSlug: "pika")
        XCTAssertTrue(MessageTemplate.bookingLookupURL(store: store).hasSuffix("pika?m=lookup"))
        store.useOnlineBooking = false
        XCTAssertEqual(MessageTemplate.bookingLookupURL(store: store), "")
        store.useOnlineBooking = true
        store.bookingSlug = nil
        XCTAssertEqual(MessageTemplate.bookingLookupURL(store: store), "")
    }

    func testValuesHideDeletedCustomerName() {
        let r = Reservation(id: 1, date: "2026-12-05", startTime: "14:00", endTime: "15:00", service: "커트", customerId: 1)
        let gone = Customer(id: 1, name: "삭제된 고객", tel: "", deleted: true)
        XCTAssertEqual(MessageTemplate.values(reservation: r, customer: gone, assigneeName: nil, store: nil)["고객명"], "")
    }

    func testKindForChange() {
        let base = Reservation(id: 1, date: "2026-12-05", startTime: "14:00", endTime: "15:00", service: "커트",
                               customerId: 1, assigneeId: 1, status: .active)
        func with(_ edit: (inout Reservation) -> Void) -> Reservation { var r = base; edit(&r); return r }
        let requested = with { $0.status = .requested }

        XCTAssertEqual(MessageTemplate.kindForChange(before: base, after: with { $0.status = .cancelled }), .cancel)
        XCTAssertEqual(MessageTemplate.kindForChange(before: requested, after: with { $0.status = .cancelled }), .cancel)
        XCTAssertEqual(MessageTemplate.kindForChange(before: requested, after: base), .confirm)
        XCTAssertEqual(MessageTemplate.kindForChange(before: base, after: with { $0.date = "2026-12-06" }), .change)
        XCTAssertEqual(MessageTemplate.kindForChange(before: base, after: with { $0.startTime = "15:00" }), .change)
        XCTAssertEqual(MessageTemplate.kindForChange(before: base, after: with { $0.assigneeId = 2 }), .change)
        XCTAssertEqual(MessageTemplate.kindForChange(before: base, after: with { $0.service = "펌" }), .change)
        XCTAssertNil(MessageTemplate.kindForChange(before: base, after: with { $0.memo = "메모" }))
        XCTAssertNil(MessageTemplate.kindForChange(before: base, after: with { $0.status = .completed }))
        XCTAssertNil(MessageTemplate.kindForChange(before: base, after: with { $0.status = .noshow; $0.date = "2026-12-06" }))
        XCTAssertNil(MessageTemplate.kindForChange(before: requested, after: with { $0.status = .requested; $0.date = "2026-12-06" }))
    }

    func testShouldOfferConfirmOnCreate() {
        let base = Reservation(id: 1, date: "2026-12-11", startTime: "14:00", endTime: "15:00", service: "커트",
                               customerId: 1, status: .active)
        func with(_ edit: (inout Reservation) -> Void) -> Reservation { var r = base; edit(&r); return r }
        let tel = Customer(id: 1, name: "김손님", tel: "010-1234-5678")
        let today = "2026-12-11"
        func offer(_ r: Reservation, _ c: Customer? = tel) -> Bool { MessageTemplate.shouldOfferConfirmOnCreate(r, customer: c, today: today) }

        XCTAssertTrue(offer(base))                                   // 오늘
        XCTAssertTrue(offer(with { $0.date = "2026-12-12" }))
        XCTAssertTrue(offer(with { $0.status = nil }))               // 상태 없음 = 확정
        XCTAssertFalse(offer(with { $0.date = "2026-12-10" }))       // 지난 날짜
        XCTAssertFalse(offer(with { $0.status = .requested }))
        XCTAssertFalse(offer(with { $0.status = .cancelled }))
        XCTAssertFalse(offer(with { $0.naverBookingId = "N123" }))
        XCTAssertTrue(offer(with { $0.naverBookingId = "" }))
        XCTAssertFalse(offer(base, Customer(id: 1, name: "김손님", tel: "")))
        XCTAssertFalse(offer(base, Customer(id: 1, name: "김손님", tel: " - ")))
        XCTAssertFalse(offer(base, nil))
    }

    func testKindForRequest() {
        XCTAssertEqual(MessageTemplate.kindForRequest(.new, .approve), .confirm)
        XCTAssertEqual(MessageTemplate.kindForRequest(.new, .reject), .cancel)
        XCTAssertEqual(MessageTemplate.kindForRequest(.change, .approve), .change)
        XCTAssertEqual(MessageTemplate.kindForRequest(.cancel, .approve), .cancel)
        XCTAssertNil(MessageTemplate.kindForRequest(.change, .reject))
        XCTAssertNil(MessageTemplate.kindForRequest(.cancel, .reject))
    }
}
