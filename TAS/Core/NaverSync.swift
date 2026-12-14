import Foundation

/// 네이버 예약 수동 동기화 — 웹 `useNaverBookingSync`(자동·'지금 동기화')의 앱 쪽.
/// 웹은 자동 동기화라 결과 토스트가 없어, 문구는 앱에서 정한다(안드로이드와 같은 말).
enum NaverSync {
    /// POST /api/naver-booking-sync 응답(서버 `NaverSyncResult`). 앱은 건수만 쓴다.
    struct Result: Decodable {
        var error: String?
        var synced = 0
        var cancelled = 0
        var errors: [String] = []

        private struct Entry: Decodable {}
        private enum CodingKeys: String, CodingKey { case error, synced, cancelled, errors }

        init(error: String? = nil, synced: Int = 0, cancelled: Int = 0, errors: [String] = []) {
            self.error = error
            self.synced = synced
            self.cancelled = cancelled
            self.errors = errors
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            error = try c.decodeIfPresent(String.self, forKey: .error)
            synced = try c.decodeIfPresent([Entry].self, forKey: .synced)?.count ?? 0
            cancelled = try c.decodeIfPresent([Entry].self, forKey: .cancelled)?.count ?? 0
            errors = try c.decodeIfPresent([String].self, forKey: .errors) ?? []
        }

        /// 예약을 다시 읽어야 하는지.
        var hasChanges: Bool { synced > 0 || cancelled > 0 }
    }

    /// 버튼 노출 — 웹 `isActive`(오너 + 네이버 연동 허용 매장 + Gmail 연결)와 같다. 연결 상태를 아직 모르면 숨긴다.
    static func showsButton(role: AppRole?, store: Store?, gmailConnected: Bool?) -> Bool {
        canCheckStatus(role: role, store: store) && gmailConnected == true
    }

    /// Gmail 상태를 물어도 되는지 — 서버가 오너 아니면 403 이라 게스트·멤버는 부르지 않는다.
    static func canCheckStatus(role: AppRole?, store: Store?) -> Bool {
        role == .owner && store?.naverBookingEnabled == true
    }

    /// 결과 → 토스트. 실패도 빠짐없이 보이게(숨은 실패 금지).
    static func toast(for result: Result) -> Toast {
        switch result.error {
        case nil: break
        case "gmail_token_expired":
            return Toast(text: "Gmail 연동이 만료됐어요. 웹 설정에서 다시 연결해 주세요", kind: .error)
        case "gmail_not_connected":
            return Toast(text: "Gmail 연동이 끊겼어요. 웹 설정에서 다시 연결해 주세요", kind: .error)
        default:
            return failureToast
        }
        let parts = [result.synced > 0 ? "새 예약 \(result.synced)건" : nil,
                     result.cancelled > 0 ? "취소 \(result.cancelled)건" : nil].compactMap { $0 }
        let failed = "네이버 예약 메일 \(result.errors.count)건을 읽지 못했어요"
        if !parts.isEmpty {
            let received = parts.joined(separator: "·") + " 받았어요"
            // 못 읽은 메일이 취소 메일이면 예약이 그대로 남는다 — 받은 게 있어도 함께 알린다
            return result.errors.isEmpty ? Toast(text: received) : Toast(text: "\(received). \(failed)", kind: .error)
        }
        if !result.errors.isEmpty {
            return Toast(text: "\(failed). 잠시 후 다시 시도해 주세요", kind: .error)
        }
        return Toast(text: "새 예약이 없어요", kind: .info)
    }

    /// 요청 자체가 실패(네트워크·서버 오류)했을 때. 매번 새 토스트여야 같은 실패가 다시 떠도 보인다(토스트는 id 로 구분).
    static var failureToast: Toast { Toast(text: "네이버 예약을 받지 못했어요. 잠시 후 다시 시도해 주세요", kind: .error) }
}
