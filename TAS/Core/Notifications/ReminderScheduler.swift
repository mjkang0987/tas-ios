import Foundation
import Observation
import UserNotifications

/// 예약 알림 등록 — 알릴 예약(`ReservationReminder`)마다 로컬 알림을 걸고, 빠진 것은 지운다.
/// 안내 알림(전날 저녁 `RemindList.eveItems`·당일 아침 `morningItems`, 매장 설정 `noticeAlerts`)도 여기서 같이 건다 — iOS 대기 알림 64개를 나눠 쓴다.
/// 로컬 알림은 OS 가 정한 시각에 정확히 울린다(안드로이드처럼 따로 정확한 알람 권한이 없다).
/// 알림을 누르면 `pendingReservationId` 에 담아 캘린더가 그 예약 상세를 연다.
///
/// 한계: 로컬 알림은 등록할 때 내용·시각이 정해지고, 울릴 때 다시 확인할 수 없다(안드로이드는 울릴 때 다시 본다).
/// 그래서 로그인 모드에서 다른 기기·웹으로 취소·변경한 예약은 이 기기에서 캘린더를 다시 불러올 때까지 옛 알림이 남는다.
/// 서버 푸시(다음 단계)가 붙으면 변경을 바로 받아 고칠 수 있다.
@MainActor
@Observable
final class ReminderScheduler: NSObject {
    static let shared = ReminderScheduler()

    nonisolated private static let idPrefix = "reservation-reminder-"
    private static let leadKey = "reminderLeadMinutes"
    nonisolated static let reservationIdKey = "reservationId"
    nonisolated private static let evePrefix = "notice-eve-"
    nonisolated private static let morningPrefix = "notice-morning-"
    nonisolated private static let eveHintSeenKey = "noticeEveHintSeen"
    /// 안내 문구를 붙인 알림이 울릴 시각 — 지나면 본 것으로 친다(열지 않고 밀어 지워도 다시 붙지 않게)
    private static let hintFireKey = "noticeHintFireDate"
    nonisolated static let noticeDateKey = "noticeDate"
    /// iOS 앱당 대기 알림 한도
    private static let pendingLimit = 64

    /// 안내 알림(전날·당일 아침)을 눌러 열 목록 날짜("YYYY-MM-DD") — 캘린더가 목록을 연 뒤 비운다.
    var pendingNoticeDate: String?

    /// 매장 설정의 안내 알림 — 매장을 불러오거나 설정을 바꾸면 `setNoticeAlerts`.
    private(set) var noticeAlerts: NoticeAlerts = .default

    func setNoticeAlerts(_ alerts: NoticeAlerts) {
        guard alerts != noticeAlerts else { return }
        noticeAlerts = alerts
        // 캘린더가 아직 예약을 넘기기 전이면 빈 목록으로 다시 걸어 있던 알림을 지우지 않는다(불러오기가 실패한 채여도)
        if synced { Task { await resync() } }
    }

    override init() {
        super.init()
        // 보냄 표시가 바뀌면 그 날 건수를 다시 센다(다 보낸 날은 알림을 지운다)
        NotificationCenter.default.addObserver(forName: .reservationNoticeChanged, object: nil, queue: .main) { [weak self] note in
            guard let change = note.noticeChange else { return }
            MainActor.assumeIsolated {
                guard let self, self.lastReservations.contains(where: { $0.id == change.id }) else { return }
                self.lastReservations.applyNotice(change)
                Task { await self.resync() }
            }
        }
    }

    /// 알림을 눌러 열 예약 — 캘린더가 상세를 연 뒤 비운다.
    var pendingReservationId: Int?

    /// 설정의 알림 시점(분, 0 = 끔). 기기 설정이라 게스트 스냅샷·서버에는 넣지 않는다. 바꿀 땐 `setLeadMinutes`.
    private(set) var leadMinutes: Int = UserDefaults.standard.object(forKey: ReminderScheduler.leadKey) as? Int ?? ReservationReminder.defaultLead

    /// 값은 바로 바꾸고(선택 칸이 곧장 새 값을 보이게) 알림은 뒤에서 다시 건다.
    func setLeadMinutes(_ minutes: Int) {
        leadMinutes = minutes
        UserDefaults.standard.set(minutes, forKey: Self.leadKey)
        Task { await resync() }
    }

    /// 로그아웃·게스트 데이터 삭제 — 없어진 예약의 알림이 울리지 않게 모두 지운다.
    func clearAll() {
        lastReservations = []
        lastCustomers = [:]
        synced = false
        generation += 1 // 줄에 남은 옛 resync 는 건너뛴다
        Task {
            // 앞 작업의 add 가 다 끝난 뒤에 지운다. 뒤에 온 새 로그인의 resync 는 이 다음에 건다
            await serially {
                let ids = await self.center.pendingNotificationRequests().map(\.identifier).filter(Self.isMine)
                self.center.removePendingNotificationRequests(withIdentifiers: ids)
                // 이미 울려 알림 센터에 남은 것도 — 나간 계정의 고객 이름이 잠금 화면에 남지 않게
                let shown = await self.center.deliveredNotifications().map(\.request.identifier).filter(Self.isMine)
                self.center.removeDeliveredNotifications(withIdentifiers: shown)
            }
        }
    }

    /// resync·clearAll 을 한 줄로 돌린다 — 기다리는 자리(add 등)가 있어 겹치면 지운 뒤에 옛 add 가 늦게 들어올 수 있다.
    private var tail: Task<Void, Never>?
    private func serially(_ work: @escaping @MainActor () async -> Void) async {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        tail = task
        await task.value
    }

    // 설정을 바꿨을 때 다시 맞추려고 마지막으로 받은 예약을 들고 있는다(캘린더가 불러올 때마다 갱신).
    private var lastReservations: [Reservation] = []
    private var lastCustomers: [Int: Customer] = [:]
    /// 이번 로그인에서 캘린더가 예약을 한 번이라도 넘겼는지
    private var synced = false

    private nonisolated static func isNotice(_ id: String) -> Bool { id.hasPrefix(evePrefix) || id.hasPrefix(morningPrefix) }
    private nonisolated static func isMine(_ id: String) -> Bool { id.hasPrefix(idPrefix) || isNotice(id) }

    private let center = UNUserNotificationCenter.current()
    // 줄에서 차례를 기다리는 동안 더 새 resync·clearAll 이 오면 옛 것은 건너뛴다(세대 번호).
    private var generation = 0

    /// 켜져 있는데 아직 묻지 않았으면 권한을 묻는다. 거절 상태면 false.
    @discardableResult
    func requestAuthorizationIfNeeded() async -> Bool {
        guard leadMinutes > 0 || noticeAlerts.eve.enabled || noticeAlerts.morning.enabled else { return true }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .denied:
            return false
        default:
            return true
        }
    }

    /// 지금 예약에 맞춰 알림을 다시 건다. 캘린더가 예약을 불러올 때마다(추가·변경·취소 뒤 reload 포함) 부른다.
    func sync(reservations: [Reservation], customers: [Int: Customer]) async {
        lastReservations = reservations
        lastCustomers = customers
        synced = true
        await resync()
    }

    private func resync() async {
        generation += 1
        let mine = generation
        await serially { await self.apply(mine) }
    }

    private func apply(_ mine: Int) async {
        guard mine == generation else { return }
        let now = Date()
        // 안내 알림(전날 저녁·당일 아침): (식별자, 제목, 본문, 울릴 때, 열 날짜)
        let eves = RemindList.eveItems(lastReservations, customers: lastCustomers, alert: noticeAlerts.eve, now: now).map {
            (Self.evePrefix + $0.date, "전날 안내", RemindList.alertLabel($0.progress).replacingOccurrences(of: " ›", with: ""), $0.fireDate, $0.date)
        }
        let mornings = RemindList.morningItems(lastReservations, customers: lastCustomers, alert: noticeAlerts.morning, now: now).map {
            (Self.morningPrefix + $0.date, "당일 아침 안내", RemindList.morningLabel($0.progress).replacingOccurrences(of: " ›", with: ""), $0.fireDate, $0.date)
        }
        let notices = eves + mornings
        let items = ReservationReminder.upcoming(lastReservations, customerNames: lastCustomers.mapValues(\.name), leadMinutes: leadMinutes,
                                                 now: now, limit: Self.pendingLimit - notices.count)
        let keep = Set(items.map { Self.idPrefix + String($0.reservationId) } + notices.map(\.0))
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter(Self.isMine)
        // 한 번이라도 뜬 안내 알림이 있으면 "설정에서 끌 수 있어요" 는 이제 안 붙인다
        let hintFire = UserDefaults.standard.double(forKey: Self.hintFireKey)
        let shown = await center.deliveredNotifications().contains(where: { Self.isNotice($0.request.identifier) })
        if shown || (hintFire > 0 && hintFire <= now.timeIntervalSince1970) {
            UserDefaults.standard.set(true, forKey: Self.eveHintSeenKey)
        }
        guard mine == generation else { return } // 그사이 더 새 resync(또는 clearAll)가 시작됐다
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { !keep.contains($0) })
        let hint = UserDefaults.standard.bool(forKey: Self.eveHintSeenKey) ? "" : "\n설정에서 끌 수 있어요"
        // 시각순으로 걸어 처음 울릴 것에만 안내 문구를 붙인다
        let sortedNotices = notices.sorted(by: { $0.3 < $1.3 })
        if !hint.isEmpty, let first = sortedNotices.first {
            UserDefaults.standard.set(first.3.timeIntervalSince1970, forKey: Self.hintFireKey)
        }
        for (index, notice) in sortedNotices.enumerated() {
            guard mine == generation else { return }
            let content = UNMutableNotificationContent()
            content.title = notice.1
            content.body = notice.2 + (index == 0 ? hint : "")
            content.sound = .default
            content.userInfo = [Self.noticeDateKey: notice.4]
            try? await center.add(UNNotificationRequest(identifier: notice.0, content: content, trigger: Self.trigger(notice.3)))
        }
        for item in items {
            guard mine == generation else { return }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.userInfo = [Self.reservationIdKey: item.reservationId]
            // 같은 식별자는 덮어쓴다 — 시각이 바뀐 예약도 새 시각으로 바뀐다
            try? await center.add(UNNotificationRequest(identifier: Self.idPrefix + String(item.reservationId), content: content, trigger: Self.trigger(item.fireDate)))
        }
    }

    private static func trigger(_ date: Date) -> UNCalendarNotificationTrigger {
        var components = KST.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        components.timeZone = KST.timeZone // 기기 시간대와 달라도 매장 시각에 울린다
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }
}

extension ReminderScheduler: UNUserNotificationCenterDelegate {
    /// 앱이 앞에 있을 때도 배너로 보인다(기본은 안 보임).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    /// 알림을 누르면 그 예약 상세로, 안내 알림은 그 날 목록으로.
    /// async 판은 메인 밖에서 끝나 UIKit 이 "Call must be made on main thread" 로 앱을 죽인다 — 완료는 메인에서 부른다.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let date = info[Self.noticeDateKey] as? String
        let id = info[Self.reservationIdKey] as? Int
        if date != nil { UserDefaults.standard.set(true, forKey: Self.eveHintSeenKey) }
        Task { @MainActor in
            if let date {
                self.pendingNoticeDate = date
            } else if let id {
                self.pendingReservationId = id
            }
            completionHandler()
        }
    }
}
