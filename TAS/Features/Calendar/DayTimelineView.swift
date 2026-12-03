import SwiftUI

/// 일(day) 타임라인 — 시간축 위에 예약을 블록으로 배치.
/// 시작시간=세로 위치, 소요시간=블록 높이. 같은 시간대 겹치는 예약은
/// 그리디 컬럼 배치로 나란히 표시(웹 Timeline 클러스터링과 동일 개념).
struct DayTimelineView: View {
    let reservations: [Reservation]     // 해당 날짜(담당자 필터 반영)
    let startHour: Int
    let endHour: Int
    var customerName: (Int) -> String = { "고객 #\($0)" }
    var color: (Reservation) -> Color = { _ in .accentColor }
    /// 서비스명 → hex. 기본값 없음 — 빠뜨리면 칩이 조용히 폴백 회색이 된다.
    let serviceColorMap: [String: String]
    var onTap: (Reservation) -> Void = { _ in }
    /// 웹 타임라인 카드처럼 이름 앞 '신규' 배지.
    var isNewCustomer: (Reservation) -> Bool = { _ in false }
    /// 오늘이면 현재 시각 선을 얹는다.
    var isToday: Bool = false
    /// 휴무면 시간축 바탕에 틴트(웹 `Timeline` storeClosedCss — 표시 전용).
    var closedKind: StoreClosedKind?

    // 칸·블록 치수는 글자 크기를 따라간다 — 고정이면 큰 글자에서 시각·이름이 블록 밖으로 잘린다.
    // 웹 시간당 100px(timeline-scale `hourHeightForUnit`, 15분 이상 단위)
    @ScaledMetric(relativeTo: .caption2) private var hourHeight: CGFloat = 100
    private let gutterWidth: CGFloat = 40
    private let laneSpacing: CGFloat = 3
    /// 레인 하나가 가질 최소 폭. 겹침이 많아 이보다 좁아져야 할 상황이면 좁히지 않고
    /// 가로로 스크롤한다 — 주·3일 뷰가 쓰는 방식과 같다. 좁히면 시술 칩이 `여…` 처럼
    /// 아무 정보도 없는 말줄임이 되어, 한 줄을 먹으면서 읽히지는 않는다.
    @ScaledMetric(relativeTo: .caption2) private var minLaneWidth: CGFloat = 104
    @ScaledMetric(relativeTo: .caption2) private var minBlockHeight: CGFloat = 26
    /// 칩 줄까지 보이는 블록 높이 — 웹 `FULL_MIN_HEIGHT`(50): 가장 흔한 30분 카드(50pt)에도 칩이 든다. 글자가 커지면 같이 커진다.
    @ScaledMetric(relativeTo: .caption2) private var chipMinHeight: CGFloat = 48
    private var ptPerMin: CGFloat { hourHeight / 60 }
    private var axisStartMin: Int { startHour * 60 }
    private var totalHeight: CGFloat { CGFloat(max(1, endHour - startHour)) * hourHeight }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            HStack(alignment: .top, spacing: 6) {
                gutter
                GeometryReader { geo in
                    let width = contentWidth(available: geo.size.width)
                    // 겹침이 많으면 레인을 좁히는 대신 가로로 스크롤한다(주·3일 뷰와 같은 방식).
                    // 다 들어가는 날은 내용 폭 = 화면 폭이라 스크롤이 생기지 않는다.
                    ScrollView(.horizontal, showsIndicators: false) {
                        ZStack(alignment: .topLeading) {
                            Color.clear.frame(width: width, height: totalHeight)
                                .storeClosed(closedKind, cornerRadius: 0)
                            // 시간 구분선
                            ForEach(0...(endHour - startHour), id: \.self) { i in
                                Rectangle()
                                    .fill(Color(.separator).opacity(0.5))
                                    .frame(width: width, height: 0.5)
                                    .offset(y: CGFloat(i) * hourHeight)
                            }
                            // 예약 블록
                            ForEach(positioned, id: \.reservation.id) { p in
                                block(p, totalWidth: width)
                            }
                            if isToday {
                                TimelineNowLine(startHour: startHour, endHour: endHour, ptPerMin: ptPerMin)
                                    .frame(width: width, height: totalHeight)
                            }
                        }
                        .frame(width: width, height: totalHeight, alignment: .topLeading)
                    }
                }
                .frame(height: totalHeight)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 16)
            .scrollsToNow(isToday ? TimelineNowLine.scrollAnchorY(startHour: startHour, endHour: endHour, ptPerMin: ptPerMin) : nil, proxy: proxy)
        }
        }
    }

    private var gutter: some View {
        VStack(alignment: .trailing, spacing: 0) {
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

    private func block(_ p: Positioned, totalWidth: CGFloat) -> some View {
        let laneW = max(1, (totalWidth - laneSpacing * CGFloat(p.colCount - 1)) / CGFloat(p.colCount))
        let x = CGFloat(p.colIndex) * (laneW + laneSpacing)
        let c = color(p.reservation)
        return Button {
            onTap(p.reservation)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(p.reservation.startTime).font(.caption2.weight(.semibold)).monospacedDigit()
                HStack(spacing: 3) {
                    if isNewCustomer(p.reservation) { NewCustomerBadge() }
                    Text(customerName(p.reservation.customerId)).font(.caption2).lineLimit(1)
                        .strikethrough(p.reservation.isInactive)   // 웹 `.strike` — 취소·노쇼
                }
                // 칩은 평문보다 위아래 패딩만큼 높다. 임계값을 그대로 두면 60분(56pt)보다
                // 짧은 블록에서 칩 줄이 잘린다.
                if p.height > chipMinHeight {
                    ServiceChipList(
                        service: p.reservation.service,
                        colorMap: serviceColorMap,
                        wraps: false,
                        // 블록이 색을 잃었는데 칩만 살아 있으면 거기로 눈이 간다(카드와 같은 규칙).
                        inactive: p.reservation.isInactive
                    )
                }
            }
            .timelineBlockChrome(color: c, isInactive: p.reservation.isInactive,
                                 isNoshow: p.reservation.isNoshow, isPending: p.reservation.isPending,
                                 width: laneW, height: p.height)
        }
        .buttonStyle(.plain)
        .offset(x: x, y: p.top)
    }

    // MARK: - 레이아웃 계산

    private struct Positioned {
        let reservation: Reservation
        let top: CGFloat
        let height: CGFloat
        let colIndex: Int
        let colCount: Int
    }

    /// 하루 안에서 가장 많이 겹친 수. 그 수만큼은 레인이 최소 폭을 갖도록 내용 폭을 잡는다.
    private var maxLanes: Int {
        max(1, positioned.map(\.colCount).max() ?? 1)
    }

    /// 화면에 다 들어가면 화면 폭, 아니면 레인들이 최소 폭을 갖는 만큼 넓힌 폭.
    private func contentWidth(available: CGFloat) -> CGFloat {
        let lanes = CGFloat(maxLanes)
        return max(available, minLaneWidth * lanes + laneSpacing * (lanes - 1))
    }

    /// 겹침 클러스터·레인 배치는 `TimelineLayout`이 한다(주 타임라인과 공용).
    /// 여기서는 분 단위를 이 뷰의 pt 좌표로 옮기기만 한다.
    private var positioned: [Positioned] {
        TimelineLayout.place(reservations).map { p in
            Positioned(
                reservation: p.reservation,
                top: CGFloat(p.startMin - axisStartMin) * ptPerMin,
                height: max(minBlockHeight, CGFloat(p.endMin - p.startMin) * ptPerMin),
                colIndex: p.laneIndex,
                colCount: p.laneCount
            )
        }
    }
}
