import SwiftUI

/// 날짜 칼럼 타임라인 — 시간축 하나에 날짜 칼럼 N개. 주(7일)·3일이 함께 쓴다.
/// 웹 `/week`·`/three` 와 같은 정보구조다.
///
/// **겹친 예약을 접지 않는다.** 웹은 칸 폭이 고정이라 `N건예약`으로 접지만, 여기선
/// 가로 스크롤이 폭을 흡수하므로 그 날 칼럼만 겹친 수만큼 넓혀 전부 보여준다.
/// 그래서 칼럼 폭이 날마다 다르다 — 바쁜 날이 넓다.
///
/// 블록은 고객명만 쓴다. 시술·담당자는 색이 말하고, 좁은 칸에서는 누가 오는지만 읽히면 된다.
struct DayColumnsTimelineView: View {
    let dayKeys: [String]                       // "YYYY-MM-DD" — 주는 7개(월~일), 3일은 기준일부터 3개
    let todayKey: String
    let startHour: Int
    let endHour: Int
    var reservations: (String) -> [Reservation] = { _ in [] }
    var header: (String, Int) -> String = { key, _ in key }
    var closedKind: (String) -> StoreClosedKind? = { _ in nil }
    var customerName: (Int) -> String = { "고객 #\($0)" }
    var color: (Reservation) -> Color = { _ in .accentColor }
    var onTap: (Reservation) -> Void = { _ in }
    /// 날짜 머리를 누르면 그날 일 뷰 — 웹 `Week` 의 `StyledDayHeading`. nil 이면 머리는 글자만.
    var onSelectDay: ((String) -> Void)? = nil

    // 칸·블록 치수는 글자 크기를 따라간다 — 고정이면 큰 글자에서 시각·이름이 블록 밖으로 잘린다.
    // 웹 시간당 100px(일 뷰와 같은 눈금)
    @ScaledMetric(relativeTo: .caption2) private var hourHeight: CGFloat = 100
    private let gutterWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .caption2) private var laneWidth: CGFloat = 64         // 한글 세 글자가 말줄임 없이 들어가는 폭
    private let laneSpacing: CGFloat = 2
    private let columnSpacing: CGFloat = 1
    @ScaledMetric(relativeTo: .caption2) private var minBlockHeight: CGFloat = 22
    @ScaledMetric(relativeTo: .caption2) private var headerHeight: CGFloat = 44     // 머리가 버튼이라 손가락 크기

    /// 가로 스크롤 칸의 보이는 폭 — 칼럼이 다 들어가면 남는 폭만큼 넓혀 꽉 채운다(3일 보기).
    @State private var viewportWidth: CGFloat = 0
    /// 세로로 밀린 거리 — 날짜 머리를 그만큼 내려 위에 붙여 둔다(웹 `Days` 머리 `position: sticky`).
    /// 열 때 지금 시각으로 스크롤하므로 고정하지 않으면 머리가 늘 화면 밖이다.
    @State private var stickY: CGFloat = 0

    private var ptPerMin: CGFloat { hourHeight / 60 }
    private var axisStartMin: Int { startHour * 60 }
    private var totalHeight: CGFloat { CGFloat(max(1, endHour - startHour)) * hourHeight }

    /// 날짜별 배치 결과를 한 번만 계산한다 — 칼럼 폭과 블록 위치가 같은 값을 쓴다.
    private var placedByDay: [String: [TimelineLayout.Placed]] {
        Dictionary(uniqueKeysWithValues: dayKeys.map { ($0, TimelineLayout.place(reservations($0))) })
    }

    var body: some View {
        let placed = placedByDay
        let lanes = laneWidths(placed)
        ScrollViewReader { vProxy in
        ScrollView(.vertical) {
            HStack(alignment: .top, spacing: 6) {
                gutter
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: columnSpacing) {
                            ForEach(Array(dayKeys.enumerated()), id: \.element) { index, key in
                                dayColumn(key, index: index, placed: placed[key] ?? [], laneWidth: lanes[key] ?? laneWidth)
                                    .id(key)
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
                    // 열 때 오늘 칸을 가운데로. 안 하면 늘 일요일부터라 주 후반엔 매번 밀어야 한다.
                    .onAppear {
                        guard dayKeys.contains(todayKey) else { return }
                        Task { @MainActor in proxy.scrollTo(todayKey, anchor: .center) }
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { max(0, -$0.frame(in: .scrollView).minY) } action: { stickY = $0 }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 16)
            // 날짜 머리 높이만큼 내려서 시각 선을 맞춘다
            .scrollsToNow(dayKeys.contains(todayKey)
                          ? TimelineNowLine.scrollAnchorY(startHour: startHour, endHour: endHour, ptPerMin: ptPerMin).map { $0 + headerHeight }
                          : nil, proxy: vProxy)
        }
        }
    }

    private var gutter: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Color.clear.frame(height: headerHeight)   // 날짜 헤더와 눈금 높이를 맞춘다
            ForEach(startHour..<endHour, id: \.self) { h in
                Text(String(format: "%02d", h))
                    .font(.caption2).monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5) // 시각 칸 폭은 고정 — 큰 글자에선 숫자를 줄여 넣는다(칸을 키우면 예약 폭을 먹는다)
                    .foregroundStyle(Color.textSecondary)
                    .frame(height: hourHeight, alignment: .top)
            }
        }
        .frame(width: gutterWidth, alignment: .trailing)
    }

    /// 날 key → 레인 폭(`TimelineLayout.fillLaneWidths`).
    private func laneWidths(_ placed: [String: [TimelineLayout.Placed]]) -> [String: CGFloat] {
        let widths = TimelineLayout.fillLaneWidths(
            lanes: dayKeys.map { TimelineLayout.maxLanes(placed[$0] ?? []) },
            viewport: viewportWidth, base: laneWidth, laneSpacing: laneSpacing, columnSpacing: columnSpacing
        )
        return Dictionary(uniqueKeysWithValues: zip(dayKeys, widths.map { CGFloat($0) }))
    }

    private func dayColumn(_ key: String, index: Int, placed: [TimelineLayout.Placed], laneWidth: CGFloat) -> some View {
        let lanes = TimelineLayout.maxLanes(placed)
        let width = laneWidth * CGFloat(lanes) + laneSpacing * CGFloat(lanes - 1)
        return VStack(spacing: 0) {
            Button {
                onSelectDay?(key)
            } label: {
                // 웹 주 머리 — 굵은 검정, 오늘 보라, 지난 날 회색
                Text(header(key, index))
                    .font(.tasMedium.weight(.bold))
                    .foregroundStyle(key == todayKey ? Color.accentColor : (key < todayKey ? Color.textTertiary : Color.textPrimary))
                    .lineLimit(1)
                    .frame(width: width, height: headerHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(onSelectDay == nil)
            .accessibilityHint(onSelectDay == nil ? "" : "그날 일 보기")
            .background(Color(.systemBackground))
            .offset(y: stickY)
            .zIndex(1)   // 밑으로 지나가는 블록보다 위

            ZStack(alignment: .topLeading) {
                ForEach(0...(endHour - startHour), id: \.self) { i in
                    Rectangle()
                        .fill(Color(.separator).opacity(0.5))
                        .frame(height: 0.5)
                        .offset(y: CGFloat(i) * hourHeight)
                }
                ForEach(placed, id: \.reservation.id) { p in
                    block(p, laneCount: lanes, laneWidth: laneWidth)
                }
                if key == todayKey {
                    TimelineNowLine(startHour: startHour, endHour: endHour, ptPerMin: ptPerMin)
                        .frame(width: width, height: totalHeight)
                }
            }
            .frame(width: width, height: totalHeight, alignment: .topLeading)
            .storeClosed(closedKind(key), cornerRadius: 0)
        }
    }

    private func block(_ p: TimelineLayout.Placed, laneCount: Int, laneWidth: CGFloat) -> some View {
        // 칼럼 폭은 그날 최대 겹침으로 잡혀 있다. 덜 겹친 묶음은 제 칸 수에 맞춰 넓게 쓴다.
        let span = CGFloat(laneCount) / CGFloat(p.laneCount)
        let w = laneWidth * span + laneSpacing * (span - 1)
        let x = CGFloat(p.laneIndex) * (w + laneSpacing)
        let top = CGFloat(p.startMin - axisStartMin) * ptPerMin
        let height = max(minBlockHeight, CGFloat(p.endMin - p.startMin) * ptPerMin)
        let c = color(p.reservation)

        return Button {
            onTap(p.reservation)
        } label: {
            Text(customerName(p.reservation.customerId))
                .font(.caption2)
                .lineLimit(1)
                .strikethrough(p.reservation.isInactive)   // 웹 `.strike` — 취소·노쇼
                .timelineBlockChrome(color: c, isInactive: p.reservation.isInactive,
                                     isNoshow: p.reservation.isNoshow, isPending: p.reservation.isPending,
                                     width: w, height: height)
        }
        .buttonStyle(.plain)
        .offset(x: x, y: top)
    }
}
