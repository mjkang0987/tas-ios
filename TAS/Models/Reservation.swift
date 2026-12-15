import Foundation

/// 결제 항목 — reservations/model.ts `PaymentEntry`
struct PaymentEntry: Codable, Hashable {
    var method: PaymentMethod
    var amount: Int
}

/// 예약 — reservations/model.ts `Reservation`
/// `id`/`customerId`/`assigneeId` are the frontend legacyId integers used across the `/api/*` surface.
struct Reservation: Codable, Identifiable, Hashable {
    var id: Int
    var date: String            // "YYYY-MM-DD" (KST)
    var startTime: String       // "HH:mm"
    var endTime: String         // "HH:mm"
    var service: String
    var customerId: Int
    var assigneeId: Int? = nil
    var status: ReservationStatus? = nil
    var price: Int? = nil
    var memo: String? = nil
    var paymentCompleted: Bool? = nil
    var paymentMethod: PaymentMethod? = nil
    var paymentEntries: [PaymentEntry]? = nil
    var pointEarned: Int? = nil
    var naverBookingId: String? = nil
    var naverBookingUrl: String? = nil
    var naverDeposit: Int? = nil
    var channel: ReservationChannel? = nil
    /// 손님 안내 보냄 표시 — 웹 `noticeSent`(없으면 키 없음). 예약 PUT 은 이 칸을 쓰지 않는다(`POST/DELETE /api/reservations/notice` 로만).
    var noticeSent: NoticeSent? = nil

    /// hasCompletedPayment(reservation) — reservations/model.ts
    var hasCompletedPayment: Bool {
        if let entries = paymentEntries, !entries.isEmpty { return true }
        return paymentCompleted == true
    }

    var isOnline: Bool { channel == .online }

    /// 뱃지 표시 상태 — 웹 `getReservationState`(ReservationInfoCard)와 동일 규칙.
    /// 결제 완료면 '결제완료', 아니면 '예약'으로 파생한다.
    /// 끝난 예약 — 색을 잃고 빗금으로 간다(웹 `.inactive` 와 같은 규칙).
    /// 카드·타임라인 블록이 같은 판정을 써야 세 화면이 어긋나지 않는다.
    var isInactive: Bool {
        displayState == .cancelled || displayState == .noshow
    }

    /// 아직 사장님이 수락하지 않은 온라인 신청. 확정된 예약과 같아 보이면 그 시간에
    /// 다른 손님을 받거나 반대로 비워 두는 실수가 난다 — 딤 + 배지로 "있지만 정해지지 않았다"를 말한다.
    var isPending: Bool {
        displayState == .requested
    }

    /// 끝난 예약 중에서도 노쇼 — 교차 빗금으로 취소와 가른다.
    /// `isInactive` 와 마찬가지로 판정이 화면마다 갈리지 않게 여기 한 곳에 둔다.
    var isNoshow: Bool {
        displayState == .noshow
    }

    var displayState: ReservationDisplayState {
        switch status {
        case .cancelled: return .cancelled
        case .noshow: return .noshow
        case .requested: return .requested
        default: return hasCompletedPayment ? .paid : .booked
        }
    }
}

extension Reservation {
    /// 이 예약이 `other`보다 **과거**인가 — 날짜, 같으면 시작시간.
    /// 예약을 시간순으로 놓는 규칙은 여기 한 곳만 둔다. 정렬(`sorted`)과 최신 건 찾기(`max`)가
    /// 서로 다른 기준을 쓰면 화면마다 순서가 달라진다.
    func precedes(_ other: Reservation) -> Bool {
        (date, startTime) < (other.date, other.startTime)
    }
}

/// 예약 카드/리스트 뱃지 상태 — 웹 `RESERVATION_STATUS_BADGE_STYLES` 매핑에 대응.
enum ReservationDisplayState {
    case booked, paid, cancelled, noshow, requested

    var label: String {
        switch self {
        case .booked: return "예약"
        case .paid: return "결제완료"
        case .cancelled: return "취소"
        case .noshow: return "노쇼"
        case .requested: return "신청"
        }
    }
}

/// 예약 변경 이력 — reservations/model.ts `ReservationHistoryEntry`
struct ReservationHistoryEntry: Codable, Hashable {
    var reservationId: Int
    var before: Reservation
    var after: Reservation
    var timestamp: String
}

/// 게스트 스냅샷의 예약 전부 + 이력 전부(서버 무파라미터 응답과 같은 모양이었다 — 앱은 이제 서버엔 이 조회를 하지 않는다).
struct ReservationsResponse: Codable {
    var reservations: [Reservation]
    var history: [ReservationHistoryEntry]?
}

/// GET /api/reservations?from=&to= · ?customerId= 응답(이력 없음).
struct ReservationListResponse: Codable {
    var reservations: [Reservation]
}

/// GET /api/reservations?id= 응답 — 예약 하나 + 그 예약의 이력(오래된 순).
struct ReservationDetailResponse: Codable {
    var reservation: Reservation
    var history: [ReservationHistoryEntry]
}

/// GET /api/reservations/summary?year= 의 달 하나(0=1월) — 웹 `YearMonthSummary`.
struct YearMonthSummary: Codable, Equatable {
    var count: Int
    var revenue: Int
}

/// GET /api/customers/summary 의 고객 하나 — 웹 `CustomerAggregate`(예약 없는 고객은 빠진다).
struct CustomerSummaryRow: Codable, Equatable {
    var customerId: Int
    var count: Int
    var booked: Int
    var cancelled: Int
    var completed: Int
    var noshow: Int
    /// 없으면 '-'(웹 그대로).
    var recentService: String
}
