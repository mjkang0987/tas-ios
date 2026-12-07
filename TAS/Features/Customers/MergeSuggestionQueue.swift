import Foundation
import Observation

/// 고객 자동 병합 추천 큐 — 웹 `useCustomerMergeSuggestion`. 감지한 제안을 하나씩 묻는다.
/// 로그인 매장만 쓴다(게스트는 부르지 않는다). 규칙은 `MergeSuggestion`.
@MainActor @Observable
final class MergeSuggestionQueue {
    private(set) var pairs: [MergeSuggestion.Pair] = []
    private(set) var index = 0
    private(set) var isMerging = false
    /// 추천 창이 떠 있을 때 그 창 위에 보일 알림.
    var toast: Toast?
    /// 창이 닫혀 있을 때 알림을 보낼 곳(앱 맨 위 토스트).
    @ObservationIgnored var showToastOutside: (Toast) -> Void = { _ in }

    @ObservationIgnored private let service: TASService
    /// 서버의 건너뛴 쌍 — 한 번 받으면 들고 있다가 건너뛸 때 더한다(웹 `skippedRef`).
    @ObservationIgnored private var skipped: Set<String>?
    @ObservationIgnored private var signature: String?
    /// 다시 감지할 때마다 하나씩 — 병합 뒤 다시 불러오는 사이에 큐가 새로 짜였는지 본다.
    @ObservationIgnored private var generation = 0

    init(service: TASService = TASService()) { self.service = service }

    var current: MergeSuggestion.Pair? { pairs.indices.contains(index) ? pairs[index] : nil }

    /// 고객 id·이름·연락처가 바뀌었을 때만 다시 감지한다(웹 signature).
    /// 건너뛴 쌍을 못 받으면 감지하지 않는다 — 이미 '다른 사람'이라 한 제안이 다시 뜨느니 안 띄운다. 다음 변경 때 다시 해 본다.
    func refresh(customers: [Customer]) async {
        guard !customers.isEmpty else { return }
        let sig = Self.signature(customers)
        guard sig != signature else { return }
        let fetched: Set<String>
        if let skipped { fetched = skipped } else {
            guard let got = try? await service.fetchMergeSkips(), !Task.isCancelled else { return }
            fetched = got
        }
        skipped = fetched
        signature = sig
        pairs = MergeSuggestion.pending(customers, skipped: fetched)
        index = 0
        generation += 1
    }

    /// 마스킹 고객을 기준 고객으로 합친다. 성공하면 다시 불러오고 다음 제안으로.
    func merge(_ pair: MergeSuggestion.Pair, reload: () async -> Void) async {
        guard !isMerging, current == pair else { return }
        isMerging = true
        defer { isMerging = false }
        do {
            try await service.mergeCustomers(sourceId: pair.maskedId, targetId: pair.candidateId)
        } catch let error as APIError {
            if case .transport = error {
                post(Toast(text: "병합 중 네트워크 오류가 발생했습니다.", kind: .error))
            } else {
                post(Toast(text: "병합 실패: \(error.errorDescription ?? "")", kind: .error))
            }
            return
        } catch {
            post(Toast(text: "병합 실패: \(error.localizedDescription)", kind: .error))
            return
        }
        // 다시 불러오면 고객이 바뀌어 감지가 다시 돈다 — 건너뛰기 기록은 남기지 않는다(마스킹 고객이 사라진다).
        // 그 사이 새로 짜인 큐는 이미 이 쌍이 빠졌으니 넘기지 않는다(넘기면 새 큐의 첫 제안을 건너뛴다).
        let before = generation
        await reload()
        if generation == before { advance() }
        post(Toast(text: "병합 완료"))
    }

    /// '이 둘은 다른 사람' — 먼저 넘기고 서버에 남긴다. 못 남기면 알리고 다음 감지 때 다시 뜬다.
    func skip(_ pair: MergeSuggestion.Pair) {
        // 다시 그리기 전에 두 번 누르면 다음 제안이 기록 없이 넘어간다 — 지금 제안일 때만
        guard current == pair, !isMerging else { return }
        advance()
        skipped?.insert(pair.skipKey)
        Task {
            do {
                try await service.skipMergeSuggestion(pair)
            } catch {
                skipped?.remove(pair.skipKey)
                post(Toast(text: "건너뛰기가 저장되지 않았습니다. 다음에 다시 표시됩니다.", kind: .error))
            }
        }
    }

    /// X — 남은 제안을 모두 닫는다(고객이 바뀌면 다시 감지된다).
    func dismiss() {
        guard !isMerging else { return }  // 병합 요청 중 X 는 무시 — 큐를 비우면 결과 안내가 창 밖으로 밀린다
        pairs = []
        index = 0
    }

    private func advance() {
        index += 1
        if index >= pairs.count { pairs = []; index = 0 }
    }

    private func post(_ toast: Toast) {
        if current != nil { self.toast = toast } else { showToastOutside(toast) }
    }

    static func signature(_ customers: [Customer]) -> String {
        customers.sorted { $0.id < $1.id }.map { "\($0.id):\($0.name):\($0.tel)" }.joined(separator: "|")
    }
}
