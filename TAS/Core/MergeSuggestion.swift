import Foundation

/// 네이버 예약으로 들어온 마스킹 이름(`김*수`) 고객을 실명 고객과 합치자고 묻는 규칙 — 웹 `features/customers/merge-suggestion.ts`.
enum MergeSuggestion {
    /// 제안 한 건 — 언제나 마스킹 1명(합쳐져 사라짐) : 실명 1명(기준).
    struct Pair: Hashable {
        let maskedId: Int
        let candidateId: Int
        /// 서버 건너뛰기 기록과 같은 꼴(`${maskedId}-${candidateId}`).
        var skipKey: String { "\(maskedId)-\(candidateId)" }
    }

    static func isMaskedName(_ name: String) -> Bool { name.contains("*") }

    /// `*` 자리를 빼고 이름이 같은지. 웹처럼 UTF-16 단위로 비교한다(JS 문자열 길이·인덱스).
    static func isMaskedNameMatch(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let x = Array(a.utf16), y = Array(b.utf16), star = UInt16(UInt8(ascii: "*"))
        guard x.count == y.count else { return false }
        return zip(x, y).allSatisfy { $0 == star || $1 == star || $0 == $1 }
    }

    /// 마스킹 고객마다 맞는 실명 후보 수만큼 따로 낸다(id 순).
    /// 마스킹끼리는 묶지 않고(기준이 없다), 실명끼리 이어 합치지 않는다(다른 사람일 수 있다).
    /// 지운(익명) 고객은 서버도 병합을 거부하므로 뺀다(웹 `getSelectableCustomers`).
    static func detect(_ customers: [Customer]) -> [Pair] {
        let live = customers.filter { $0.deleted != true }.sorted { $0.id < $1.id }
        let named = live.filter { !isMaskedName($0.name) }
        return live.filter { isMaskedName($0.name) }.flatMap { masked in
            named.filter { isMaskedNameMatch(masked.name, $0.name) }
                .map { Pair(maskedId: masked.id, candidateId: $0.id) }
        }
    }

    /// 감지 결과에서 이 매장이 이미 '다른 사람'이라 건너뛴 쌍을 뺀다.
    static func pending(_ customers: [Customer], skipped: Set<String>) -> [Pair] {
        detect(customers).filter { !skipped.contains($0.skipKey) }
    }
}

extension MergeSuggestion {
    /// 카드에 보일 가장 최근 예약 — 날짜, 같은 날이면 시작시각이 늦은 것(웹 `summarizeCustomerReservations`).
    static func latestReservation(of customerId: Int, in reservations: [Reservation]) -> Reservation? {
        reservations.filter { $0.customerId == customerId }.max { ($0.date, $0.startTime) < ($1.date, $1.startTime) }
    }
}
