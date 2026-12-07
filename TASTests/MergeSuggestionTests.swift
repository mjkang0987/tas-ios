import XCTest
@testable import TAS

/// 고객 자동 병합 추천 규칙 — 웹 `merge-suggestion.test.ts` 와 같은 경우를 본다.
final class MergeSuggestionTests: XCTestCase {

    private func c(_ id: Int, _ name: String, tel: String = "", deleted: Bool? = nil) -> Customer {
        Customer(id: id, name: name, tel: tel, deleted: deleted)
    }

    private func pairs(_ list: [Customer]) -> [[Int]] {
        MergeSuggestion.detect(list).map { [$0.maskedId, $0.candidateId] }
    }

    func testMaskedName() {
        XCTAssertTrue(MergeSuggestion.isMaskedName("김*수"))
        XCTAssertTrue(MergeSuggestion.isMaskedName("김민*"))
        XCTAssertFalse(MergeSuggestion.isMaskedName("김민수"))
    }

    func testMaskedNameMatch() {
        XCTAssertTrue(MergeSuggestion.isMaskedNameMatch("김*수", "김민수"))
        XCTAssertTrue(MergeSuggestion.isMaskedNameMatch("김민*", "김민수"))
        XCTAssertTrue(MergeSuggestion.isMaskedNameMatch("김*수", "김진수"))
        // 길이가 다르면 다른 사람 — 남궁민수는 김*수가 아니다
        XCTAssertFalse(MergeSuggestion.isMaskedNameMatch("김*수", "남궁민수"))
        XCTAssertFalse(MergeSuggestion.isMaskedNameMatch("김*수", "박민수"))
    }

    func testOneMaskedOneNamedMakesOnePair() {
        XCTAssertEqual(pairs([c(1, "김민수"), c(2, "김*수")]), [[2, 1]])
    }

    func testManyCandidatesSplitOneToOneInIdOrder() {
        // 운영에서 '후보 2종 이상이면 접기' 로 통째로 사라졌던 조합
        let list = [c(388, "이유민"), c(204, "이상민"), c(389, "이*민"), c(329, "이승민")]
        XCTAssertEqual(pairs(list), [[389, 204], [389, 329], [389, 388]])
    }

    func testSameNameCandidatesAlsoSplit() {
        XCTAssertEqual(pairs([c(2, "김민수"), c(1, "김민수"), c(3, "김*수")]), [[3, 1], [3, 2]])
    }

    func testTelDoesNotDecide() {
        XCTAssertEqual(pairs([c(1, "김민수", tel: "01012345678"), c(2, "김*수")]).count, 1)
        XCTAssertEqual(pairs([c(1, "김민수"), c(2, "김*수")]).count, 1)
    }

    func testTwoMaskedAreNeverPairedWithEachOther() {
        XCTAssertEqual(pairs([c(1, "김민수"), c(2, "김*수"), c(3, "김민*")]), [[2, 1], [3, 1]])
    }

    func testNoTransitiveMergeBetweenNamedCustomers() {
        // 김민수1 ↔ 김*수 ↔ 김진수: 실명 둘이 한 건에 들어가지 않는다
        let result = MergeSuggestion.detect([c(1, "김민수"), c(2, "김진수"), c(3, "김*수")])
        XCTAssertEqual(result.map(\.maskedId), [3, 3])
        XCTAssertEqual(result.map(\.candidateId), [1, 2])
    }

    func testNoPairWithoutNamedCandidate() {
        XCTAssertEqual(pairs([c(1, "김*수"), c(2, "김민*")]), [])
        XCTAssertEqual(pairs([c(1, "김민수"), c(2, "박지영")]), [])
        XCTAssertEqual(pairs([c(1, "박지영"), c(2, "김*수")]), [])
    }

    func testDeletedCustomersAreLeftOut() {
        XCTAssertEqual(pairs([c(1, "김민수", deleted: true), c(2, "김*수")]), [])
        XCTAssertEqual(pairs([c(1, "김민수"), c(2, "김*수", deleted: true)]), [])
    }

    func testSkippedPairsAreLeftOut() {
        let list = [c(1, "김민수"), c(2, "김진수"), c(3, "김*수")]
        let left = MergeSuggestion.pending(list, skipped: ["3-1"])
        XCTAssertEqual(left, [MergeSuggestion.Pair(maskedId: 3, candidateId: 2)])
        XCTAssertEqual(left.first?.skipKey, "3-2")
    }

    func testLatestReservationByDateThenStartTime() {
        func r(_ id: Int, _ customer: Int, _ date: String, _ time: String) -> Reservation {
            Reservation(id: id, date: date, startTime: time, endTime: time, service: "컷", customerId: customer)
        }
        let list = [r(1, 1, "2026-12-01", "10:00"), r(2, 1, "2026-12-03", "09:00"),
                    r(3, 1, "2026-12-03", "15:00"), r(4, 2, "2026-12-09", "10:00")]
        XCTAssertEqual(MergeSuggestion.latestReservation(of: 1, in: list)?.id, 3)
        XCTAssertNil(MergeSuggestion.latestReservation(of: 9, in: list))
    }
}
