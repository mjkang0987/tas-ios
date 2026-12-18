import Foundation

/// High-level, typed access to the takeaseat (TAS) data API.
/// Mirrors the endpoints documented in the `tas` repo (`index.md` §백엔드 API).
///
/// 게스트(오프라인) 모드에선 API 대신 `GuestStore`의 로컬 스냅샷을 읽고 쓴다
/// (웹 `if (shouldUseLocalDb()) { …localDb } else { fetch(/api/…) }`와 동일).
/// 화면/뷰모델은 이 타입만 거치므로 모드 분기를 몰라도 된다.
struct TASService {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    private var guest: GuestStore { .shared }

    // MARK: - Reservations — /api/reservations
    // 서버엔 기간·단건·고객별로만 묻는다(파라미터 없는 전체 조회는 tas 11단계에서 없어진다).
    // 게스트는 같은 결과를 기기 스냅샷에서 낸다.

    /// 게스트 스냅샷의 예약 전부 + 이력 — 서버 모드면 nil. 게스트 캘린더는 지금처럼 전부 들고 있는다.
    var guestReservations: ReservationsResponse? { guest.isActive ? guest.reservationsResponse : nil }

    /// 기간 예약 — GET /api/reservations?from=&to= (양끝 포함, `to` 없으면 끝 없음, 이력 없음).
    func fetchReservations(from: String, to: String?) async throws -> [Reservation] {
        if guest.isActive {
            return guest.snapshot.reservations.filter { $0.date >= from && (to == nil || $0.date <= to!) }
        }
        var query = ["from": from]
        if let to { query["to"] = to }
        let resp: ReservationListResponse = try await client.get("api/reservations", query: query)
        return resp.reservations
    }

    /// 예약 하나 + 그 예약의 이력 — GET /api/reservations?id= (없으면 `APIError.notFound`).
    func fetchReservation(id: Int) async throws -> ReservationDetailResponse {
        if guest.isActive {
            guard let r = guest.snapshot.reservations.first(where: { $0.id == id }) else { throw APIError.notFound }
            return ReservationDetailResponse(reservation: r, history: guest.snapshot.history.filter { $0.reservationId == id })
        }
        return try await client.get("api/reservations", query: ["id": String(id)])
    }

    /// 고객 한 명의 전 기간 예약 — GET /api/reservations?customerId=.
    func fetchReservations(customerId: Int) async throws -> [Reservation] {
        if guest.isActive { return guest.snapshot.reservations.filter { $0.customerId == customerId } }
        let resp: ReservationListResponse = try await client.get("api/reservations", query: ["customerId": String(customerId)])
        return resp.reservations
    }

    /// 연 보기 달별 건수·매출(12칸) — GET /api/reservations/summary?year=[&assigneeId=].
    func fetchYearSummary(year: Int, assigneeId: Int?) async throws -> [YearMonthSummary] {
        if guest.isActive {
            let all = RevenueStats.withResolvedPrices(guest.snapshot.reservations, catalog: guest.snapshot.services)
            return RevenueStats.yearSummary(all, year: year, assigneeId: assigneeId)
        }
        struct Resp: Decodable { let months: [YearMonthSummary] }
        var query = ["year": String(year)]
        if let assigneeId { query["assigneeId"] = String(assigneeId) }
        let resp: Resp = try await client.get("api/reservations/summary", query: query)
        return resp.months
    }

    /// 매출 신규/재방문용 — 기간(from~to)에 예약이 있는 고객의 from 전 마지막 매출 대상 방문일(고객 번호 → 날짜).
    /// GET /api/reservations/summary?priorVisitsBefore=&to=&mode=[&assigneeId=].
    func fetchPriorVisits(from: String, to: String, mode: RevenueStats.FilterMode, assigneeId: Int?) async throws -> [Int: String] {
        if guest.isActive {
            return RevenueStats.priorVisits(guest.snapshot.reservations, before: from, mode: mode, assigneeId: assigneeId)
        }
        struct Resp: Decodable { let priorVisits: [String: String] }
        var query = ["priorVisitsBefore": from, "to": to, "mode": mode == .completed ? "completed" : "booked"]
        if let assigneeId { query["assigneeId"] = String(assigneeId) }
        let resp: Resp = try await client.get("api/reservations/summary", query: query)
        return Dictionary(resp.priorVisits.compactMap { k, v in Int(k).map { ($0, v) } }, uniquingKeysWith: { a, _ in a })
    }

    /// 고객별 예약 집계 — GET /api/customers/summary. 고객 번호 → 집계(예약 없는 고객은 빠진다).
    func fetchCustomerSummaries() async throws -> [Int: CustomerStats.Summary] {
        if guest.isActive {
            let today = KST.dayKey.string(from: Date())
            return CustomerStats.byCustomer(Dictionary(grouping: guest.snapshot.reservations, by: \.customerId), today: today)
        }
        struct Resp: Decodable { let customers: [CustomerSummaryRow] }
        let resp: Resp = try await client.get("api/customers/summary")
        return Dictionary(resp.customers.map { ($0.customerId, CustomerStats.Summary($0)) }, uniquingKeysWith: { a, _ in a })
    }

    /// 예약 생성 — POST /api/reservations (body=Reservation, 응답 `{reservation}`).
    @discardableResult
    func createReservation(_ reservation: Reservation) async throws -> Reservation {
        if guest.isActive { return guest.createReservation(reservation) }
        let env: ReservationEnvelope = try await client.post("api/reservations", body: reservation)
        return env.reservation
    }

    /// 예약 수정 — PUT /api/reservations (body=`{prev, updated}`, 응답 `{reservation, historyEntry}`).
    @discardableResult
    func updateReservation(prev: Reservation, updated: Reservation) async throws -> Reservation {
        if guest.isActive { return guest.updateReservation(prev: prev, updated: updated) }
        struct Body: Encodable { let prev: Reservation; let updated: Reservation }
        let env: ReservationUpdateEnvelope = try await client.put("api/reservations", body: Body(prev: prev, updated: updated))
        return env.reservation
    }

    /// 서비스 카탈로그 변경을 여러 예약에 한 번에 — PUT /api/reservations (body=`{updates: [{prev, updated}]}`).
    /// 서버가 한 트랜잭션으로 고치고 이력도 남긴다(웹 `updateService` 와 같은 경로 — 건마다 PUT 하지 않는다).
    func updateReservations(_ updates: [ServiceRename.Update]) async throws {
        guard !updates.isEmpty else { return }
        if guest.isActive { guest.updateReservations(updates); return }
        struct Body: Encodable { let updates: [ServiceRename.Update] }
        struct Count: Decodable { let count: Int }
        let _: Count = try await client.put("api/reservations", body: Body(updates: updates))
    }

    /// 예약 상태 변경(취소/노쇼/복원) — PATCH /api/reservations (body=`{id, status, reason?}`).
    @discardableResult
    func setReservationStatus(id: Int, status: ReservationStatus, reason: String? = nil) async throws -> Reservation {
        if guest.isActive {
            guard let r = guest.setReservationStatus(id: id, status: status) else { throw APIError.notFound }
            return r
        }
        struct Body: Encodable { let id: Int; let status: ReservationStatus; let reason: String? }
        let env: ReservationUpdateEnvelope = try await client.patch("api/reservations", body: Body(id: id, status: status, reason: reason))
        return env.reservation
    }

    /// 예약 영구 삭제 — DELETE /api/reservations (body=`{id}`, manager 권한).
    func deleteReservation(id: Int) async throws {
        if guest.isActive { guest.deleteReservation(id: id); return }
        struct Body: Encodable { let id: Int }
        let _: OkResponse = try await client.delete("api/reservations", body: Body(id: id))
    }

    /// 손님 안내 보냄 표시 — `POST /api/reservations/notice {id, kind, via}`(기록) · `DELETE {id, kind}`(via nil, 지우기).
    /// 응답은 남은 기록 전체(없으면 nil). 게스트는 기기 스냅샷에 같은 모양으로(기기 시각). 성공하면 `.reservationNoticeChanged` 를 알린다.
    @discardableResult
    func setNoticeSent(id: Int, kind: MessageKind, via: NoticeVia?) async throws -> NoticeSent? {
        let result: NoticeSent?
        if guest.isActive {
            guard let saved = guest.setNoticeSent(id: id, kind: kind, via: via) else { throw APIError.notFound }
            result = saved.noticeSent
        } else {
            struct Body: Encodable { let id: Int; let kind: String; let via: NoticeVia? }
            struct Resp: Decodable { let noticeSent: NoticeSent? }
            let body = Body(id: id, kind: kind.rawValue, via: via)
            let resp: Resp = via == nil
                ? try await client.delete("api/reservations/notice", body: body)
                : try await client.post("api/reservations/notice", body: body)
            result = resp.noticeSent?.entries.isEmpty == false ? resp.noticeSent : nil
        }
        await MainActor.run {
            NotificationCenter.default.post(name: .reservationNoticeChanged, object: nil,
                                            userInfo: ["id": id, "noticeSent": result as Any])
        }
        return result
    }

    // MARK: - Account — /api/account/delete

    /// 회원탈퇴 — DELETE /api/account/delete. 오너면 매장 전체, 아니면 계정만 서버가 지운다(웹 AccountDeleteModal).
    func deleteAccount() async throws {
        let _: OkResponse = try await client.delete("api/account/delete")
    }

    /// 내 정보 — GET /api/account/me. 앱 토큰에는 별명·이메일이 없어 따로 읽는다(웹은 세션에 들어 있다).
    func fetchMe() async throws -> AccountMe {
        try await client.get("api/account/me")
    }

    /// 처리위탁 동의 기록 — POST /api/consent(Bearer). 서버가 지금 약관 버전으로 적는다(웹 `/consent`).
    func agreeToTerms() async throws {
        let _: OkResponse = try await client.post("api/consent", body: [String: String]())
    }

    // MARK: - SNS 연동 — /api/account/linked·unlink·link

    /// 연결된 SNS 목록 — GET /api/account/linked.
    func fetchLinkedAccounts() async throws -> [LinkedAccount] {
        try await client.get("api/account/linked")
    }

    /// 연결 해제 — DELETE /api/account/unlink `{ provider }`. 마지막 하나는 서버가 400 으로 막는다.
    func unlinkAccount(provider: String) async throws {
        struct Body: Encodable { let provider: String }
        let _: OkResponse = try await client.delete("api/account/unlink", body: Body(provider: provider))
    }

    /// 연결 시작 주소 — POST /api/account/link(Bearer). 앱 밖 웹 로그인 창으로 열 주소(서버 기준 경로)를 받는다.
    func startAccountLink(provider: String, challenge: String) async throws -> URL {
        struct Body: Encodable { let provider: String; let app: String; let challenge: String }
        struct Resp: Decodable { let url: String }
        let resp: Resp = try await client.post("api/account/link", body: Body(provider: provider, app: "ios", challenge: challenge))
        guard let url = URL(string: resp.url, relativeTo: AppConfig.apiBaseURL)?.absoluteURL else { throw APIError.invalidURL }
        return url
    }

    /// 웹 로그인 창이 돌려준 결과를 이 계정에 붙인다 — POST /api/account/link-confirm. 409 는 다른 사용자의 SNS.
    func confirmAccountLink(result: String, verifier: String) async throws -> AccountLinkOutcome {
        struct Body: Encodable { let result: String; let verifier: String }
        struct Resp: Decodable { let error: String? }
        let (status, data) = try await client.sendRaw("api/account/link-confirm", method: "POST", body: Body(result: result, verifier: verifier))
        if status == 409 { return .alreadyLinked }
        if (200...299).contains(status) { return .linked }
        throw APIError.server(status: status, message: (try? JSONDecoder().decode(Resp.self, from: data))?.error)
    }

    // MARK: - 별명 — /api/user/nickname

    /// 별명 바꾸기 — PATCH /api/user/nickname. 겹치면 409 와 추천 목록(웹 mypage).
    func updateNickname(_ nickname: String) async throws -> NicknameResult {
        struct Body: Encodable { let nickname: String }
        struct Resp: Decodable { let nickname: String?; let error: String?; let suggestions: [String]? }
        let (status, data) = try await client.sendRaw("api/user/nickname", method: "PATCH", body: Body(nickname: nickname))
        let resp = try? JSONDecoder().decode(Resp.self, from: data)
        if status == 409 { return .duplicate(suggestions: resp?.suggestions ?? []) }
        if (200...299).contains(status) { return .saved(resp?.nickname ?? nickname) }
        return .failed(resp?.error)
    }

    // MARK: - 멤버 관리 — /api/members·/api/invites (오너)

    func fetchMembers() async throws -> [StoreMember] {
        try await client.get("api/members")
    }

    /// 역할 변경 — PATCH /api/members `{ membershipId, role }`.
    func changeMemberRole(membershipId: String, role: AppRole) async throws {
        struct Body: Encodable { let membershipId: String; let role: AppRole }
        let _: OkResponse = try await client.patch("api/members", body: Body(membershipId: membershipId, role: role))
    }

    /// 멤버 제거 — DELETE /api/members `{ membershipId }`.
    func removeMember(membershipId: String) async throws {
        struct Body: Encodable { let membershipId: String }
        let _: OkResponse = try await client.delete("api/members", body: Body(membershipId: membershipId))
    }

    func fetchInvites() async throws -> [StoreInvite] {
        try await client.get("api/invites")
    }

    /// 초대코드 생성 — POST /api/invites `{ role }`.
    func createInvite(role: AppRole) async throws {
        struct Body: Encodable { let role: AppRole }
        let _: EmptyResponse = try await client.post("api/invites", body: Body(role: role))
    }

    /// 초대코드 취소 — DELETE /api/invites `{ id }`. 쓰인 코드는 서버가 막는다.
    func deleteInvite(id: String) async throws {
        struct Body: Encodable { let id: String }
        let _: OkResponse = try await client.delete("api/invites", body: Body(id: id))
    }

    // MARK: - Customers — /api/customers
    /// 고객 — 첫 방문일은 서버가 예약으로 센 값. 게스트는 기기 예약으로 같은 값을 다시 센다(웹 `syncCustomerFirstVisitDates`).
    func fetchCustomers() async throws -> CustomersResponse {
        if guest.isActive {
            return CustomersResponse(customers: Customer.syncFirstVisitDates(guest.snapshot.customers, reservations: guest.snapshot.reservations))
        }
        return try await client.get("api/customers")
    }

    /// 고객 등록/수정 — POST /api/customers (body=`{customer}`, 응답 `{ok, id}`).
    @discardableResult
    /// 고객 등록 — POST /api/customers. 서버는 **생성 전용**이고(같은 번호의 다른 고객을 덮지 않는다, tas 2026-10-16)
    /// 번호가 겹치면 새 번호를 정한다 → 돌려준 번호로 바꾼 고객을 돌려준다(예약은 이 번호로 건다).
    /// 생성은 이름·연락처·적립금·첫 방문만 받으므로 메모 태그가 있으면 이어서 수정(PUT)으로 저장한다.
    func createCustomer(_ customer: Customer) async throws -> Customer {
        if guest.isActive { return guest.upsertCustomer(customer) }
        struct Body: Encodable { let customer: Customer }
        let resp: CustomerUpsertResponse = try await client.post("api/customers", body: Body(customer: customer))
        var saved = customer
        saved.id = resp.id
        if !(saved.memoTags ?? []).isEmpty {
            // 등록은 이미 됐다 — 태그 저장만 실패했다고 오류로 돌려보내면 다시 저장을 눌러 같은 고객이 또 생길 수 있다
            // (연락처가 없으면 서버가 재시도로 못 알아본다). 태그는 상세에서 다시 넣으면 된다.
            try? await updateCustomer(saved)
        }
        return saved
    }

    /// 고객 수정 — PUT /api/customers(`{customers: [고객]}`: 보낸 고객만 고치고 적립 이력은 새 것만 더한다 — 웹과 같은 경로).
    /// 예전엔 POST 로 보냈는데 POST 가 생성 전용이 된 뒤로 로그인 모드의 수정·적립금 조정·충전이 서버에 안 남았다.
    func updateCustomer(_ customer: Customer) async throws {
        if guest.isActive { guest.upsertCustomer(customer); return }
        struct Body: Encodable { let customers: [Customer] }
        struct Resp: Decodable {}
        let _: Resp = try await client.put("api/customers", body: Body(customers: [customer]))
    }

    /// 고객 병합 — POST /api/customers/merge (body=`{sourceIds, targetId}`).
    @discardableResult
    func mergeCustomers(sourceId: Int, targetId: Int) async throws -> Bool {
        if guest.isActive { return guest.mergeCustomers(sourceId: sourceId, targetId: targetId) }
        struct Body: Encodable { let sourceIds: [Int]; let targetId: Int }
        struct Resp: Decodable { let merged: Bool? }
        let resp: Resp = try await client.post("api/customers/merge", body: Body(sourceIds: [sourceId], targetId: targetId))
        return resp.merged ?? true
    }

    /// 병합 추천에서 '다른 사람'이라 건너뛴 쌍 — GET /api/customer-merge-skip. `skipKey` 꼴(`마스킹id-후보id`)로 돌려준다.
    func fetchMergeSkips() async throws -> Set<String> {
        struct Skip: Decodable { let maskedId: Int; let candidateId: Int }
        struct Resp: Decodable { let skips: [Skip]? }
        let resp: Resp = try await client.get("api/customer-merge-skip")
        return Set((resp.skips ?? []).map { MergeSuggestion.Pair(maskedId: $0.maskedId, candidateId: $0.candidateId).skipKey })
    }

    /// 병합 추천 건너뛰기 기록 — POST /api/customer-merge-skip. 기기·사람이 달라도 다시 뜨지 않게 서버에 남긴다.
    func skipMergeSuggestion(_ pair: MergeSuggestion.Pair) async throws {
        struct Body: Encodable { let maskedId: Int; let candidateId: Int }
        struct Resp: Decodable {}
        let _: Resp = try await client.post("api/customer-merge-skip", body: Body(maskedId: pair.maskedId, candidateId: pair.candidateId))
    }

    // MARK: - Services — /api/services
    func fetchServices() async throws -> ServicesResponse {
        if guest.isActive { return guest.servicesResponse }
        return try await client.get("api/services")
    }

    // MARK: - Assignees — /api/assignees
    func fetchAssignees() async throws -> AssigneesResponse {
        if guest.isActive { return guest.assigneesResponse }
        return try await client.get("api/assignees")
    }

    /// 담당자 목록 전체 저장 — PUT /api/assignees (body=`{assignees}`, 응답 `{assignees}`).
    /// 웹과 동일한 일괄 교체 모델(추가·수정 모두 전체 배열을 보낸다).
    @discardableResult
    func saveAssignees(_ assignees: [Assignee]) async throws -> [Assignee] {
        if guest.isActive { return guest.saveAssignees(assignees) }
        struct Body: Encodable { let assignees: [Assignee] }
        let env: AssigneesResponse = try await client.put("api/assignees", body: Body(assignees: assignees))
        return env.assignees
    }

    /// 담당자 삭제 — DELETE /api/assignees (body=`{id}`). 예약은 보존, assigneeId만 분리.
    func deleteAssignee(id: Int) async throws {
        if guest.isActive { guest.deleteAssignee(id: id); return }
        struct Body: Encodable { let id: Int }
        let _: OkResponse = try await client.delete("api/assignees", body: Body(id: id))
    }

    /// 담당자 병합 — POST /api/assignees/merge (body=`{sourceId, targetId}`, owner). 예약은 target 으로 옮기고 source 삭제.
    /// 게스트 이관 뒤 같은 이름 쌍에만 쓴다(웹 `GuestMigrationLayer`) — 로그인 전용.
    func mergeAssignees(sourceId: Int, targetId: Int) async throws {
        struct Body: Encodable { let sourceId: Int; let targetId: Int }
        let _: OkResponse = try await client.post("api/assignees/merge", body: Body(sourceId: sourceId, targetId: targetId))
    }

    /// 서비스 카탈로그 + 카테고리 색 저장 — PUT /api/services (body=`{services, categoryBaseColors}`).
    @discardableResult
    func saveServices(_ services: [ServiceItem], categoryBaseColors: [String: String]) async throws -> ServicesResponse {
        if guest.isActive { return guest.saveServices(services, categoryBaseColors: categoryBaseColors) }
        struct Body: Encodable { let services: [ServiceItem]; let categoryBaseColors: [String: String] }
        return try await client.put("api/services", body: Body(services: services, categoryBaseColors: categoryBaseColors))
    }

    // MARK: - Notices — /api/notices
    func fetchNotices() async throws -> NoticesResponse {
        if guest.isActive { return guest.noticesResponse }
        return try await client.get("api/notices")
    }

    /// 공지 생성 — POST /api/notices (응답=생성된 공지).
    @discardableResult
    func createNotice(_ notice: StoreNotice) async throws -> StoreNotice {
        if guest.isActive { return guest.createNotice(notice) }
        struct Body: Encodable {
            let category: NoticeCategory; let title: String; let body: String
            let visible: Bool; let pinned: Bool
        }
        return try await client.post("api/notices", body: Body(
            category: notice.category, title: notice.title, body: notice.body,
            visible: notice.visible, pinned: notice.pinned))
    }

    /// 공지 수정 — PUT /api/notices (body에 id 포함, 응답 `{ok}`).
    @discardableResult
    func updateNotice(_ notice: StoreNotice) async throws -> StoreNotice {
        if guest.isActive { return guest.updateNotice(notice) }
        struct Body: Encodable {
            let id: String; let category: NoticeCategory; let title: String; let body: String
            let visible: Bool; let pinned: Bool
        }
        let _: OkResponse = try await client.put("api/notices", body: Body(
            id: notice.id, category: notice.category, title: notice.title, body: notice.body,
            visible: notice.visible, pinned: notice.pinned))
        return notice
    }

    /// 공지 삭제 — DELETE /api/notices (body=`{id}`).
    func deleteNotice(id: String) async throws {
        if guest.isActive { guest.deleteNotice(id: id); return }
        struct Body: Encodable { let id: String }
        struct Resp: Decodable { let deleted: Bool? }
        let _: Resp = try await client.delete("api/notices", body: Body(id: id))
    }

    // MARK: - Coupons — /api/coupons (상품 등록만; 발급·차감은 웹도 추후)
    func fetchCoupons() async throws -> CouponsResponse {
        if guest.isActive { return guest.couponsResponse }
        return try await client.get("api/coupons")
    }

    @discardableResult
    func createCoupon(_ p: CouponProduct) async throws -> CouponProduct {
        if guest.isActive { return guest.createCoupon(p) }
        struct Body: Encodable {
            let name: String; let discountType: CouponDiscountType; let discountValue: Int
            let maxDiscount: Int?; let minOrderAmount: Int?; let validDays: Int?; let code: String?
            let oncePerCustomer: Bool
        }
        struct Resp: Decodable { let product: CouponProduct? }
        let resp: Resp = try await client.post("api/coupons", body: Body(
            name: p.name, discountType: p.discountType, discountValue: p.discountValue,
            maxDiscount: p.maxDiscount, minOrderAmount: p.minOrderAmount, validDays: p.validDays, code: p.code,
            oncePerCustomer: p.oncePerCustomer))
        return resp.product ?? p
    }

    @discardableResult
    func updateCoupon(_ p: CouponProduct) async throws -> CouponProduct {
        if guest.isActive { return guest.updateCoupon(p) }
        struct Body: Encodable {
            let id: String; let name: String; let discountType: CouponDiscountType; let discountValue: Int
            let maxDiscount: Int?; let minOrderAmount: Int?; let validDays: Int?; let code: String?; let status: String
            let oncePerCustomer: Bool
        }
        struct Resp: Decodable { let ok: Bool? }
        let _: Resp = try await client.put("api/coupons", body: Body(
            id: p.id, name: p.name, discountType: p.discountType, discountValue: p.discountValue,
            maxDiscount: p.maxDiscount, minOrderAmount: p.minOrderAmount, validDays: p.validDays, code: p.code, status: p.status,
            oncePerCustomer: p.oncePerCustomer))
        return p
    }

    func deleteCoupon(id: String) async throws {
        if guest.isActive { guest.deleteCoupon(id: id); return }
        struct Body: Encodable { let id: String }
        struct Resp: Decodable { let deleted: Bool?; let archived: Bool? }
        let _: Resp = try await client.delete("api/coupons", body: Body(id: id))
    }

    // MARK: - 쿠폰 발급 — /api/coupon-issue (로그인 전용, 백엔드 Phase 2)
    /// 쿠폰 발급/취소도 로그인 전용(게스트 미지원). 결제 자동 차감은 Phase 3 미구현.
    private static let couponLoginOnly = APIError.server(status: 403, message: "쿠폰은 로그인 후 이용할 수 있습니다.")

    /// 고객에게 쿠폰 직접 발급 — POST /api/coupon-issue (staff). 응답 `{id}`.
    @discardableResult
    func issueCoupon(customerId: Int, productId: String) async throws -> String {
        if guest.isActive { throw Self.couponLoginOnly }
        struct Body: Encodable { let customerId: Int; let productId: String }
        struct Resp: Decodable { let id: String }
        let resp: Resp = try await client.post("api/coupon-issue", body: Body(customerId: customerId, productId: productId))
        return resp.id
    }

    /// 발급 쿠폰 취소 — DELETE /api/coupon-issue (body=`{id}`, status→cancelled).
    func cancelCoupon(id: String) async throws {
        if guest.isActive { throw Self.couponLoginOnly }
        struct Body: Encodable { let id: String }
        let _: OkResponse = try await client.delete("api/coupon-issue", body: Body(id: id))
    }

    // MARK: - Memberships — /api/memberships (상품 등록만; 발급·차감은 웹도 후속)
    func fetchMemberships() async throws -> MembershipsResponse {
        if guest.isActive { return guest.membershipsResponse }
        return try await client.get("api/memberships")
    }

    @discardableResult
    func createMembership(_ p: MembershipProduct) async throws -> MembershipProduct {
        if guest.isActive { return guest.createMembership(p) }
        struct Body: Encodable { let name: String; let totalCount: Int?; let validDays: Int?; let price: Int }
        struct Resp: Decodable { let product: MembershipProduct? }
        let resp: Resp = try await client.post("api/memberships", body: Body(
            name: p.name, totalCount: p.totalCount, validDays: p.validDays, price: p.price))
        return resp.product ?? p
    }

    @discardableResult
    func updateMembership(_ p: MembershipProduct) async throws -> MembershipProduct {
        if guest.isActive { return guest.updateMembership(p) }
        struct Body: Encodable {
            let id: String; let name: String; let totalCount: Int?; let validDays: Int?; let price: Int; let status: String
        }
        struct Resp: Decodable { let ok: Bool? }
        let _: Resp = try await client.put("api/memberships", body: Body(
            id: p.id, name: p.name, totalCount: p.totalCount, validDays: p.validDays, price: p.price, status: p.status))
        return p
    }

    func deleteMembership(id: String) async throws {
        if guest.isActive { guest.deleteMembership(id: id); return }
        struct Body: Encodable { let id: String }
        struct Resp: Decodable { let deleted: Bool?; let archived: Bool? }
        let _: Resp = try await client.delete("api/memberships", body: Body(id: id))
    }

    // MARK: - 회원권 발급/차감 — /api/membership-issue · /api/membership-use (로그인 전용)
    /// 발급·차감은 웹도 로그인 전용(게스트 local-db 미지원). 게스트면 안내 후 차단.
    private static let membershipLoginOnly = APIError.server(status: 403, message: "회원권은 로그인 후 이용할 수 있습니다.")

    /// 고객에게 회원권 발급 — POST /api/membership-issue (staff). 응답 `{id}`.
    @discardableResult
    func issueMembership(customerId: Int, productId: String) async throws -> String {
        if guest.isActive { throw Self.membershipLoginOnly }
        struct Body: Encodable { let customerId: Int; let productId: String }
        struct Resp: Decodable { let id: String }
        let resp: Resp = try await client.post("api/membership-issue", body: Body(customerId: customerId, productId: productId))
        return resp.id
    }

    /// 발급 회원권 취소 — DELETE /api/membership-issue (body=`{id}`, status→cancelled).
    func cancelMembership(id: String) async throws {
        if guest.isActive { throw Self.membershipLoginOnly }
        struct Body: Encodable { let id: String }
        let _: OkResponse = try await client.delete("api/membership-issue", body: Body(id: id))
    }

    /// 회원권 횟수 수동 차감/복원 — POST /api/membership-use. 응답 `{remainingCount}`.
    @discardableResult
    func useMembership(id: String, action: MembershipUseAction) async throws -> Int? {
        if guest.isActive { throw Self.membershipLoginOnly }
        struct Body: Encodable { let membershipId: String; let action: String }
        struct Resp: Decodable { let remainingCount: Int? }
        let resp: Resp = try await client.post("api/membership-use", body: Body(membershipId: id, action: action.rawValue))
        return resp.remainingCount
    }

    // MARK: - 네이버 예약 동기화 — /api/gmail/status · /api/naver-booking-sync (오너 전용, 로그인 전용)
    func fetchGmailConnected() async throws -> Bool {
        struct Resp: Decodable { let connected: Bool }
        let resp: Resp = try await client.get("api/gmail/status")
        return resp.connected
    }

    func syncNaverBookings() async throws -> NaverSync.Result {
        try await client.post("api/naver-booking-sync", body: [String: String]())
    }

    // MARK: - Store — /api/store
    func fetchStore() async throws -> Store {
        if guest.isActive { return guest.syntheticStore }
        return try await client.get("api/store")
    }

    /// 매장 기본 정보 저장(이름·기능 토글) — PATCH /api/store.
    /// 응답은 부분 echo라 Store로 못 받으므로, 성공 시 입력을 현재 매장에 반영해 돌려준다.
    @discardableResult
    func updateStore(current: Store, name: String, shopType: String?, usePointSystem: Bool,
                     useMembershipSystem: Bool, useCouponSystem: Bool, useOnlineBooking: Bool) async throws -> Store {
        if guest.isActive {
            return guest.updateStoreSettings(name: name, shopType: shopType, usePointSystem: usePointSystem,
                                             useMembershipSystem: useMembershipSystem,
                                             useCouponSystem: useCouponSystem, useOnlineBooking: useOnlineBooking)
        }
        struct Body: Encodable {
            let storeName: String
            let shopType: String?
            let usePointSystem: Bool
            let useMembershipSystem: Bool
            let useCouponSystem: Bool
            let useOnlineBooking: Bool
        }
        // 응답은 부분 echo(id/name 없음) → error 여부만 확인.
        struct PatchResponse: Decodable { let error: String? }
        let resp: PatchResponse = try await client.patch("api/store", body: Body(
            storeName: name, shopType: shopType, usePointSystem: usePointSystem,
            useMembershipSystem: useMembershipSystem, useCouponSystem: useCouponSystem,
            useOnlineBooking: useOnlineBooking))
        if let error = resp.error { throw APIError.server(status: 400, message: error) }
        var updated = current
        updated.name = name
        updated.shopType = shopType
        updated.usePointSystem = usePointSystem
        updated.useMembershipSystem = useMembershipSystem
        updated.useCouponSystem = useCouponSystem
        updated.useOnlineBooking = useOnlineBooking
        return updated
    }

    /// 손님 안내 문구 틀 저장 — PATCH /api/store `{messageTemplates}`. 서버가 다시 정리해 저장한다(기본과 같은 종류는 빠짐).
    @discardableResult
    func updateMessageTemplates(current: Store, _ templates: [String: String]) async throws -> Store {
        let cleaned = MessageTemplate.parse(templates)
        if guest.isActive { return guest.updateMessageTemplates(cleaned) }
        struct Body: Encodable { let messageTemplates: [String: String] }
        struct PatchResponse: Decodable { let error: String? }
        let resp: PatchResponse = try await client.patch("api/store", body: Body(messageTemplates: cleaned))
        if let error = resp.error { throw APIError.server(status: 400, message: error) }
        var updated = current
        updated.messageTemplates = cleaned
        return updated
    }

    /// 안내 알림 저장 — PATCH /api/store `{noticeAlerts}`(오너만, 두 칸을 통째로 덮어쓴다).
    @discardableResult
    func updateNoticeAlerts(current: Store, _ alerts: NoticeAlerts) async throws -> Store {
        if guest.isActive { return guest.updateNoticeAlerts(alerts) }
        struct Body: Encodable { let noticeAlerts: NoticeAlerts }
        struct PatchResponse: Decodable { let error: String? }
        let resp: PatchResponse = try await client.patch("api/store", body: Body(noticeAlerts: alerts))
        if let error = resp.error { throw APIError.server(status: 400, message: error) }
        var updated = current
        updated.noticeAlerts = alerts
        return updated
    }

    // MARK: - 온라인 예약 설정 — PATCH /api/store (bookingSlug + bookingSettings)

    /// 공개 예약 페이지는 서버가 호스팅하므로 게스트(로컬)에선 설정할 것이 없다.
    private static let bookingLoginOnly = APIError.server(
        status: 403, message: "온라인 예약 설정은 로그인 후 이용할 수 있습니다.")

    /// 영문 매장명(슬러그) 중복 확인 — GET /api/store?checkSlug=…
    /// 서버는 형식 불량이면 `{available:false, reason:"format"}`, 확인 불가면 `reason:"unverified"`.
    func checkBookingSlug(_ slug: String) async throws -> Bool {
        if guest.isActive { throw Self.bookingLoginOnly }
        struct Resp: Decodable { let available: Bool; let reason: String? }
        let resp: Resp = try await client.get("api/store", query: ["checkSlug": slug])
        return resp.available
    }

    /// 예약 슬러그 + 공개 예약 규칙 저장 — PATCH /api/store.
    /// 서버는 온라인예약이 켜진 상태에서 `contactTel`이 비면 400(`contactTel required`),
    /// 슬러그가 이미 쓰이면 409를 준다.
    @discardableResult
    func updateBookingSettings(current: Store, slug: String, settings: BookingSettings) async throws -> Store {
        if guest.isActive { throw Self.bookingLoginOnly }
        struct Body: Encodable {
            let bookingSlug: String
            let bookingSettings: BookingSettings
        }
        struct PatchResponse: Decodable { let error: String? }
        let resp: PatchResponse = try await client.patch("api/store", body: Body(bookingSlug: slug, bookingSettings: settings))
        if let error = resp.error { throw APIError.server(status: 400, message: error) }
        var updated = current
        updated.bookingSlug = slug
        updated.bookingSettings = settings
        return updated
    }

    // MARK: - 온라인 예약 요청함 — /api/book-requests (staff, 로그인 전용)

    /// 공개 예약 페이지가 서버에만 있으므로 게스트에겐 대기 항목이 생길 수 없다(UI에서도 감춘다).
    private static let bookingRequestsLoginOnly = APIError.server(
        status: 403, message: "온라인 예약 요청은 로그인 후 이용할 수 있습니다.")

    /// 오너 확정 대기 목록 — 신규 예약 신청(`status='requested'`) + 변경/취소 요청(`pendingAction`).
    func fetchBookingRequests() async throws -> [BookingRequest] {
        if guest.isActive { throw Self.bookingRequestsLoginOnly }
        let resp: BookingRequestsResponse = try await client.get("api/book-requests")
        return resp.requests
    }

    /// 요청 수락/거절 — POST /api/book-requests (body=`{id, decision, reason?}`).
    ///
    /// 응답 `applied`는 실제로 적용된 결과(`confirmed`·`rejected`·`cancelled`·`changed`).
    /// 이미 처리된 항목이면 서버가 409(`no_pending`)를 준다.
    @discardableResult
    func decideBookingRequest(id: String, decision: BookingDecision, reason: String? = nil) async throws -> String? {
        if guest.isActive { throw Self.bookingRequestsLoginOnly }
        struct Body: Encodable { let id: String; let decision: BookingDecision; let reason: String? }
        struct Resp: Decodable { let ok: Bool?; let applied: String? }
        let resp: Resp = try await client.post(
            "api/book-requests", body: Body(id: id, decision: decision, reason: reason))
        return resp.applied
    }

    /// 영업시간·휴무 저장 — PUT /api/store (body=`{businessHours, closedDates, closedWeekdays}`).
    @discardableResult
    func updateSchedule(current: Store, businessHours: BusinessHours, closedDates: [String], closedWeekdays: [Int]) async throws -> Store {
        if guest.isActive {
            return guest.updateSchedule(businessHours: businessHours, closedDates: closedDates, closedWeekdays: closedWeekdays)
        }
        struct Body: Encodable { let businessHours: BusinessHours; let closedDates: [String]; let closedWeekdays: [Int] }
        struct Resp: Decodable { let error: String? }
        let resp: Resp = try await client.put("api/store", body: Body(businessHours: businessHours, closedDates: closedDates, closedWeekdays: closedWeekdays))
        if let e = resp.error { throw APIError.server(status: 400, message: e) }
        var updated = current
        updated.businessHours = businessHours
        updated.closedDates = closedDates
        updated.closedWeekdays = closedWeekdays
        return updated
    }

    /// 적립금 설정 저장 — PUT /api/store (body=`{pointSettings}`).
    @discardableResult
    func updatePointSettings(current: Store, pointSettings: PointSettings) async throws -> Store {
        if guest.isActive { return guest.updatePointSettings(pointSettings) }
        struct Body: Encodable { let pointSettings: PointSettings }
        struct Resp: Decodable { let error: String? }
        let resp: Resp = try await client.put("api/store", body: Body(pointSettings: pointSettings))
        if let e = resp.error { throw APIError.server(status: 400, message: e) }
        var updated = current
        updated.pointSettings = pointSettings
        return updated
    }

    // MARK: - Session / stores — /api/user/stores
    func fetchStores() async throws -> [Store] {
        if guest.isActive { return [guest.syntheticStore] }
        return try await client.get("api/user/stores")
    }

    // MARK: - Mobile auth — /api/mobile-auth/exchange
    /// 1회성 code + nonce를 access 토큰으로 교환한다.
    func exchangeMobileCode(code: String, nonce: String) async throws -> String {
        struct Body: Encodable { let code: String; let nonce: String }
        struct Response: Decodable { let accessToken: String; let expiresAt: Int }
        let response: Response = try await client.post("api/mobile-auth/exchange", body: Body(code: code, nonce: nonce))
        return response.accessToken
    }

    /// 네이티브 Google id_token을 access 토큰으로 교환한다(웹 위임 없이 iOS SDK 로그인).
    ///
    /// 백엔드 신규 엔드포인트 `POST /api/mobile-auth/google` 필요(계약: `docs/GOOGLE_SIGNIN.md`):
    ///   - 요청: `{ idToken, serverAuthCode?, invite? }`
    ///   - 서버: id_token 서명·audience(iOS/서버 클라이언트 ID) 검증 → 사용자 조회/생성(초대코드 반영)
    ///   - 응답: `{ accessToken, expiresAt }`  (기존 `/exchange`와 동일 형태)
    func exchangeGoogleIDToken(idToken: String, serverAuthCode: String? = nil, invite: String? = nil) async throws -> String {
        struct Body: Encodable { let idToken: String; let serverAuthCode: String?; let invite: String? }
        struct Response: Decodable { let accessToken: String; let expiresAt: Int }
        let response: Response = try await client.post(
            "api/mobile-auth/google",
            body: Body(idToken: idToken, serverAuthCode: serverAuthCode, invite: invite))
        return response.accessToken
    }

    /// Apple 로그인 결과를 access 토큰으로 교환한다(`POST /api/mobile-auth/apple`, 응답은 `/exchange` 와 같은 모양).
    func exchangeAppleIdentity(_ body: AppleSignIn.Body) async throws -> String {
        struct Response: Decodable { let accessToken: String; let expiresAt: Int }
        let response: Response = try await client.post("api/mobile-auth/apple", body: body)
        return response.accessToken
    }

    // MARK: - Guest→login migration — /api/migrate-local
    /// 게스트 로컬 스냅샷을 로그인 계정으로 이관한다(웹 POST /api/migrate-local, Bearer+owner).
    ///
    /// body = 스냅샷 필드(flat) + `confirm`. 이미 설정된 매장이 있으면 409(ALREADY_SETUP)를
    /// 반환하며, `confirm: true`로 재요청하면 진행한다. owner가 아니면 403.
    func migrateLocal(_ snapshot: GuestSnapshot, confirm: Bool) async throws -> MigrateOutcome {
        do {
            let resp: MigrateLocalResponse = try await client.post(
                "api/migrate-local", body: MigrateLocalBody(snapshot: snapshot, confirm: confirm))
            return .migrated(newAssigneeIds: resp.newAssigneeLegacyIds ?? [])
        } catch APIError.server(let status, let message) where status == 409 || message == "ALREADY_SETUP" {
            return .alreadySetup
        }
    }
}

/// `/api/migrate-local` 결과.
enum MigrateOutcome: Equatable {
    case migrated(newAssigneeIds: [Int])   // 이관으로 새로 생긴 담당자 id — 같은 이름 병합 확인용
    case alreadySetup   // 409 ALREADY_SETUP — 사용자 확인(confirm) 필요
}

/// migrate-local 응답 `{ok, status, newAssigneeLegacyIds}`.
struct MigrateLocalResponse: Decodable {
    var newAssigneeLegacyIds: [Int]?
}

/// migrate-local 요청 body — 스냅샷 필드를 최상위로 평탄화하고 `confirm` 플래그를 더한다.
/// (GuestSnapshot은 웹 payload와 필드명을 맞춰 두었으므로 그대로 평탄화해 보낸다.)
struct MigrateLocalBody: Encodable {
    let snapshot: GuestSnapshot
    let confirm: Bool

    private enum ExtraKey: String, CodingKey { case confirm, shopName }

    func encode(to encoder: Encoder) throws {
        try snapshot.encode(to: encoder)                 // 스냅샷 필드를 최상위로
        var container = encoder.container(keyedBy: ExtraKey.self)
        try container.encode(confirm, forKey: .confirm)
        // 서버는 매장 이름을 `shopName` 으로 읽는다(스냅샷 키는 `storeName`). 웹·안드로이드처럼 없으면 빈 문자열
        try container.encode(snapshot.storeName ?? "", forKey: .shopName)
    }
}

// MARK: - Write response envelopes

/// POST /api/reservations 응답.
struct ReservationEnvelope: Decodable {
    var reservation: Reservation
}

/// PUT/PATCH /api/reservations 응답.
struct ReservationUpdateEnvelope: Decodable {
    var reservation: Reservation
    var historyEntry: ReservationHistoryEntry?
}

/// GET /api/account/me 응답(`{ id, nickname, email, agreedTermsVersion, currentTermsVersion, storeId, role }`).
struct AccountMe: Decodable, Equatable {
    var id: String
    var nickname: String?
    var email: String?
    var agreedTermsVersion: String?
    var currentTermsVersion: String?
    var storeId: String
    var role: AppRole

    /// 손님 데이터를 서버에 올리기 전에 처리위탁 동의를 받아야 하는지(웹 `_app` termsVersion 비교).
    /// 서버가 버전을 안 주면(옛 서버) 동의 기록을 확인할 수 없으니 받는다.
    var needsTermsConsent: Bool { agreedTermsVersion == nil || agreedTermsVersion != currentTermsVersion }
}

/// `{ ok: true }` 형태 응답.
struct OkResponse: Decodable {
    var ok: Bool
}

/// POST /api/customers 응답(`{ ok, id }`).
struct CustomerUpsertResponse: Decodable {
    var ok: Bool
    var id: Int
}
