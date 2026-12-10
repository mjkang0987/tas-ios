import SwiftUI

/// 고객 병합 대상 선택 — 웹 고객 병합 흐름 이식.
/// `source`(현재 고객)를 선택한 대상 고객으로 합친다. source의 예약·적립금·이력·메모는
/// 대상으로 이동하고 source는 삭제된다. 저장은 mergeCustomers(게스트=로컬).
/// `suggestion` 이 있으면 자동 병합 추천(웹 `CustomerMergeSuggestionModal`) — 고르기 대신 두 고객을 보이고 건너뛰기·병합을 묻는다.
struct CustomerMergePicker: View {
    let source: Customer
    var candidates: [Customer] = []     // source 제외 후보
    /// 고객 id → 예약 건수. 이름·연락처만으로는 동명이인이나 마스킹된 이름(네이버 유입 `*`)을
    /// 구분할 수 없어 판단 근거를 함께 보여준다(웹 병합 미리보기 이식).
    var reservationCounts: [Int: Int] = [:]
    var service: TASService = TASService()
    /// 병합 완료 후: 상위 리로드 + 상세 닫기.
    var onCompleted: () async -> Void = {}
    var suggestion: Suggestion?

    /// 자동 병합 추천 한 건. 병합·건너뛰기·닫기는 큐(`MergeSuggestionQueue`)가 한다.
    struct Suggestion {
        let target: Customer
        /// 고객 id → 가장 최근 예약(카드에 한 줄로).
        var latestReservations: [Int: Reservation] = [:]
        var isMerging = false
        let onSkip: () -> Void
        let onMerge: () -> Void
        let onClose: () -> Void
        /// 잰 창 높이(머리·본문·버튼 줄). 띄운 쪽이 시트 높이로 쓴다 — 병합 직후 잠깐 다른 내용이 떠도 높이가 남게.
        var onHeight: (CGFloat) -> Void = { _ in }
    }

    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var target: Customer?
    @State private var isMerging = false
    @State private var errorMessage: String?
    /// 추천 창 높이 재료 — 본문·머리 줄·버튼 줄(`ConsentDpaSheet` 와 같은 방식). 0 이면 아직 모름.
    @State private var contentHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0

    private var filtered: [Customer] {
        let all = candidates.sorted { $0.name < $1.name }
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        let digits = q.filter(\.isNumber)
        return all.filter { $0.name.localizedCaseInsensitiveContains(q) || (!digits.isEmpty && $0.tel.contains(digits)) }
    }

    var body: some View {
        if let suggestion {
            NavigationStack { suggestionBody(suggestion) }
                .onChange(of: min(contentHeight, headerHeight, footerHeight) > 0 ? contentHeight + headerHeight + footerHeight : 0,
                          initial: true) { _, height in if height > 0 { suggestion.onHeight(height) } }
        } else {
            pickerBody
        }
    }

    private var pickerBody: some View {
        NavigationStack {
            Group {
                if candidates.isEmpty {
                    ContentUnavailableView("합칠 고객 없음", systemImage: "person.2.slash")
                } else {
                    List(filtered) { customer in
                        Button {
                            target = customer
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(customer.name).font(.tasBody.weight(.medium))
                                    Text(customer.formattedTel).font(.caption2).foregroundStyle(Color.textSecondary)
                                    Text(metaText(for: customer)).font(.caption2).foregroundStyle(Color.textSecondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .searchable(text: $searchText, prompt: "합칠 대상 고객")
                }
            }
            .navigationTitle("\(source.name) 합치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
            }
            .disabled(isMerging)
            .overlay(alignment: .bottom) {
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(Color.dangerText).padding()
                }
            }
            .confirmationDialog(confirmMessage, isPresented: confirmBinding, titleVisibility: .visible) {
                if let target {
                    Button("\(target.name)(으)로 합치기", role: .destructive) {
                        Task { await merge(into: target) }
                    }
                }
                Button("취소", role: .cancel) {}
            }
        }
    }

    // MARK: - 자동 병합 추천

    private func suggestionBody(_ s: Suggestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(source.name) 님과 \(s.target.name) 님이 같은 분이면 합칩니다.")
                    .font(.tasMedium).foregroundStyle(Color.textSecondary)
                    .padding(.bottom, 12)
                customerCard(source, latest: s.latestReservations[source.id], isTarget: false)
                Image(systemName: "arrow.down")
                    .font(.tasMedium.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Color(.secondarySystemBackground), in: Circle())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .accessibilityHidden(true)
                Text("병합 기준 고객")
                    .font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                    .padding(.bottom, 6)
                customerCard(s.target, latest: s.latestReservations[s.target.id], isTarget: true)
                Text("병합 기준 고객의 이름·연락처가 유지되고, 위 고객의 예약·적립금이 옮겨집니다.")
                    .font(.caption).foregroundStyle(Color.textSecondary)
                    .padding(.top, 12)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // 위 안쪽 여백 = 바깥 `layerHeader` 줄 높이(시트엔 다른 위 여백이 없다)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { headerHeight = $0 }
        .safeAreaInset(edge: .bottom) {
            LayerFooter {
                Button("건너뛰기", action: s.onSkip).buttonStyle(.action())
                Button(s.isMerging ? "병합 중..." : "병합", action: s.onMerge).buttonStyle(.action(.primary))
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
        }
        .layerHeader("같은 고객인가요?", onClose: s.onClose)
        // 병합 요청 중엔 X 까지 못 누르게 그린다(누른 것처럼 보이는데 아무 일 없지 않게)
        .disabled(s.isMerging)
        // 닫기는 X 로만 — 쓸어내리면 남은 추천이 조용히 사라진다
        .interactiveDismissDisabled()
    }

    /// 웹 병합 카드 — 이름·연락처, 예약·적립금·첫방문·메모 태그, 최근 예약. 기준 고객은 파란 바탕.
    private func customerCard(_ customer: Customer, latest: Reservation?, isTarget: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(customer.name).font(.tasBody.weight(.bold)).foregroundStyle(Color.textPrimary)
                Spacer(minLength: 8)
                Text(customer.tel.isEmpty ? "연락처 없음" : customer.formattedTel)
                    .font(.tasMedium).foregroundStyle(Color.textSecondary)
            }
            Divider()
            Text(detailLine(customer)).font(.caption).foregroundStyle(Color.textSecondary)
            if let tags = customer.memoTags, !tags.isEmpty {
                WrapLayout(spacing: 6) { ForEach(Array(tags.enumerated()), id: \.offset) { MemoTagPill(tag: $0.element) } }
            }
            if let latest {
                Text("최근 예약 \(Self.dotDate(latest.date)) \(latest.startTime) \(latest.service)")
                    .font(.caption).foregroundStyle(Color.textSecondary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isTarget ? Color.blue.opacity(0.10) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isTarget ? Color.blue.opacity(0.45) : Color(.separator), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// "예약 3건 · 적립금 12,000원 · 첫방문 2026.12.01" — 웹 카드 한 줄.
    private func detailLine(_ customer: Customer) -> String {
        var parts = ["예약 \(reservationCounts[customer.id] ?? 0)건", "적립금 \(formatWon(customer.points ?? 0))"]
        if let first = customer.firstVisitDate, !first.isEmpty { parts.append("첫방문 \(Self.dotDate(first))") }
        return parts.joined(separator: " · ")
    }

    private static func dotDate(_ date: String) -> String { date.replacingOccurrences(of: "-", with: ".") }

    /// "예약 3건 · 적립 12,000P" — 기준 고객을 고를 판단 근거.
    private func metaText(for customer: Customer) -> String {
        let count = reservationCounts[customer.id] ?? 0
        return "예약 \(count)건 · 적립 \(formatWon(customer.points ?? 0))"
    }

    private var confirmBinding: Binding<Bool> {
        Binding(get: { target != nil }, set: { if !$0 { target = nil } })
    }

    private var confirmMessage: String {
        guard let target else { return "" }
        // 웹 병합 미리보기처럼 삭제될 쪽/남을 쪽의 규모를 나란히 보여준다.
        // 기준 고객의 이름·연락처가 남으므로 잘못 고르면 틀린 번호가 유지된다.
        return """
        삭제: \(source.name) (\(metaText(for: source)))
        기준: \(target.name) (\(metaText(for: target)))

        \(source.name)의 예약·적립금·메모가 \(target.name)(으)로 이동하고 \(source.name)은(는) 삭제됩니다. 되돌릴 수 없습니다.
        """
    }

    private func merge(into target: Customer) async {
        isMerging = true
        errorMessage = nil
        do {
            _ = try await service.mergeCustomers(sourceId: source.id, targetId: target.id)
            await onCompleted()
            dismiss()
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
        isMerging = false
    }
}
