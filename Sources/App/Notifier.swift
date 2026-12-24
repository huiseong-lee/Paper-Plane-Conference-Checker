import AppKit
import UserNotifications

/// Sends reminders through Notification Center.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    @MainActor private var scheduling: Task<Void, Never>?
    @MainActor private var cleared = false

    override init() {
        super.init()
        center.delegate = self
    }

    func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            NSLog("Notification permission: \(error)")
            return false
        }
    }

    /// Replaces the scheduled reminders. Calls run one after another, so an earlier one can't undo a later one.
    @MainActor func schedule(_ reminders: [Reminder]) {
        scheduling = Task { [previous = scheduling] in
            await previous?.value
            await update(to: reminders)
        }
    }

    @MainActor private func update(to reminders: [Reminder]) async {
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let build = (try? FileManager.default.attributesOfItem(atPath: Bundle.main.executablePath ?? ""))?[.modificationDate] as? Date
        if build == nil || UserDefaults.standard.object(forKey: Pref.clearedBuild) as? Date != build {
            await clearLeftovers()
            UserDefaults.standard.set(build, forKey: Pref.clearedBuild)
        }
        if await apply(reminders) { return }
        if !cleared {
            await clearLeftovers()
            if await apply(reminders) { return }
        }
        // Still no room for all of them, so keep the nearest ones
        let room = await center.pendingNotificationRequests().count
        _ = await apply(Array(reminders.sorted { $0.fire < $1.fire }.prefix(room)))
    }

    /// Touches only what changed. Returns whether macOS kept everything: over its limit it drops requests at random, without an error.
    private func apply(_ reminders: [Reminder]) async -> Bool {
        let wanted = Dictionary(reminders.map { ($0.id, request($0)) }, uniquingKeysWith: { a, _ in a })
        let pending = await center.pendingNotificationRequests()
        let current = Set(pending.filter { p in wanted[p.identifier].map { Self.same($0, p) } ?? false }.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { !current.contains($0) })
        for (id, request) in wanted where !current.contains(id) { try? await center.add(request) }
        return Set(await center.pendingNotificationRequests().map(\.identifier)) == Set(wanted.keys)
    }

    /// Removes reminders left by an earlier installation. macOS can treat a new build as a different app: the old reminders would still
    /// fire and count toward the limit, but can't be listed or removed. Filling every slot with blank requests pushes them out.
    @MainActor private func clearLeftovers() async {
        cleared = true
        center.removeAllPendingNotificationRequests()
        for _ in 0..<(15 * Reminders.systemLimit) {      // Drops are random, so this is far more than enough to reach every leftover
            let blank = UNTimeIntervalNotificationTrigger(timeInterval: 10 * 365 * 86400, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "blank-\(UUID().uuidString)", content: UNNotificationContent(), trigger: blank))
        }
        center.removeAllPendingNotificationRequests()
    }

    private static func same(_ a: UNNotificationRequest, _ b: UNNotificationRequest) -> Bool {
        let date = { (r: UNNotificationRequest) in (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
        return a.content.title == b.content.title && a.content.body == b.content.body && date(a) == date(b)
    }

    private func request(_ r: Reminder) -> UNNotificationRequest {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: r.fire)
        return UNNotificationRequest(identifier: r.id, content: content(r), trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
    }

    /// Shows a reminder right away as a test. Returns whether banners are turned on.
    func sendTest(_ r: Reminder) async throws -> Bool {
        let content = content(r)
        content.subtitle = "Test notification"
        try await center.add(UNNotificationRequest(identifier: "test-\(UUID().uuidString)", content: content, trigger: nil))
        return await center.notificationSettings().alertStyle != .none
    }

    private func content(_ r: Reminder) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = r.title
        c.body = r.body
        c.sound = .default
        return c
    }

    /// Shows banners even while the app is in front.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Opens the main window when a notification is clicked.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        // Same as launching a running app again, so a closed window comes back
        _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration())
    }
}
