import AppKit
import ServiceManagement
import SwiftUI

/// Keys for UserDefaults and `@AppStorage`.
enum Pref {
    static let submissionOnly = "submissionOnly", starredFirst = "starredFirst", filter = "filter", lastUpdated = "lastUpdated"
    static let clearedBuild = "clearedBuild"
}

/// The app's state: the schedule, the user's data and everything that changes them.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var editions: [Edition] = []
    @Published var user = UserData() { didSet { if user != oldValue { userChanged(from: oldValue) } } }
    @Published private(set) var menuTitle: String?
    // Updates
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var refreshing = false
    @Published var updateError: String?
    @Published var changes: [String] = []
    // Other messages
    @Published var saveError: String?
    @Published var notifyDenied = false
    @Published private(set) var testStatus: String?

    /// Conferences that can be searched and added
    @Published private(set) var catalog: [CatalogEntry] = []
    private let bundledCatalog = Catalog.rows(Bundle.main.url(forResource: "catalog", withExtension: "json").flatMap { try? Data(contentsOf: $0) })
    private var catalogFile: URL { folder.appendingPathComponent("catalog.json") }      // The list from the last update
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("PaperPlane", isDirectory: true)
    private var userFile: URL { folder.appendingPathComponent("user.json") }
    private let source: DateSource
    private let notifier = Notifier()

    init() {
        Self.quitIfAlreadyRunning()
        source = DateSource(cache: folder.appendingPathComponent("cache", isDirectory: true))
        loadUser()
        loadCatalog()
        user.confs.forEach { source.loadSaved($0.conf) }
        lastUpdated = UserDefaults.standard.object(forKey: Pref.lastUpdated) as? Date
        rebuild()
        scheduleReminders()
        if user.notify { confirmPermission() }
        Task { await refreshIfStale() }
        every(60) { $0.updateMenuTitle() }
        every(3600) {
            $0.rebuild()                 // Adds an estimate for the next edition once a deadline passes
            $0.scheduleReminders()
            await $0.refreshIfStale()
        }
    }

    /// Two copies would overwrite each other's data and reminders, so the second one shows the first and quits.
    private static func quitIfAlreadyRunning() {
        guard let id = Bundle.main.bundleIdentifier,
              let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current && !$0.isTerminated }) else { return }
        other.activate(options: [])
        exit(0)
    }

    private func every(_ seconds: TimeInterval, _ action: @escaping @MainActor (Store) async -> Void) {
        Timer.scheduledTimer(withTimeInterval: seconds, repeats: true) { [weak self] _ in
            Task { @MainActor in if let self { await action(self) } }
        }
    }

    // MARK: Queries

    var visible: [Edition] { editions.filter { !user.hidden.contains($0.conf) } }

    func upcoming(submissionOnly: Bool = false, now: Date = Date()) -> [Milestone] {
        visible.flatMap(\.milestones)
            .filter { $0.date > now && (!submissionOnly || $0.kind.isSubmission) && user.shows($0) }
            .sorted { $0.date < $1.date }
    }

    func nextPaper(_ conf: Conf, now: Date = Date()) -> Milestone? {
        editions.filter { $0.conf == conf }.flatMap(\.papers).filter { $0.date > now }.earliest
    }

    func edition(_ conf: Conf, _ year: Int) -> Edition? { editions.first { $0.conf == conf && $0.year == year } }

    /// Next date that matters to a paper at its current stage.
    func next(for p: Paper, now: Date = Date()) -> Milestone? {
        edition(p.conf, p.year)?.milestones
            .filter { $0.date > now && ($0.round == p.round || $0.kind == .opening) && p.status.tracks($0.kind) }.earliest
    }

    // MARK: Editing

    func save(_ p: Paper) { user.papers[id: p.id] = p }
    func delete(_ p: Paper) { user.papers[id: p.id] = nil }

    func addCategory(id: String = UUID().uuidString, name: String) { user.addCategory(id: id, name: name, colors: Theme.palette.count) }

    /// Adds a conference from the catalog and downloads its dates right away.
    func add(_ info: ConfInfo) {
        guard user.confs[id: info.id] == nil else { return }
        source.loadSaved(info.conf)
        user.confs.append(info)
        Task {
            if await !source.download([info]).isEmpty { updateError = "Couldn't load \(info.name) dates. Check your connection, then click Update Now." }
            rebuild()
            scheduleReminders()
        }
    }

    func saveManual(_ info: ConfInfo) {
        var u = user                     // Changed in one step, so it is saved and rebuilt once
        u.clearOverrides(info.conf)      // So dates edited earlier don't mask the new ones
        u.confs[id: info.id] = info
        user = u
    }

    // MARK: Updates

    private func refreshIfStale() async {
        if let t = lastUpdated, Date().timeIntervalSince(t) < 12 * 3600 { return }
        await refresh()
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let all = user.confs.filter { $0.path != nil }
        let failed = await source.download(all)
        if failed.isEmpty {
            updateError = nil
            lastUpdated = Date()
            UserDefaults.standard.set(lastUpdated, forKey: Pref.lastUpdated)
        } else if failed.count == all.count {
            updateError = "Couldn't reach the update server. Showing saved dates."
        } else {
            updateError = "Couldn't update: " + failed.map(\.name).joined(separator: ", ")
        }
        if failed.count < all.count || all.isEmpty, await !refreshCatalog(), updateError == nil {
            updateError = "Dates are up to date, but the list of conferences to add couldn't be updated."
        }
        let old = editions
        rebuild()
        let diff = Schedule.changes(from: old, to: editions, now: Date())
        if !diff.isEmpty { changes = diff }
        scheduleReminders()
    }

    /// Conferences found by earlier updates. Uses only the list in the app until the first update.
    private func loadCatalog() {
        let saved = Catalog.rows(try? Data(contentsOf: catalogFile)), listed = Set(saved.map(\.path))
        catalog = Catalog.entries(saved.isEmpty ? bundledCatalog : Catalog.combine(bundledCatalog, found: saved).filter { listed.contains($0.path) })
    }

    private func refreshCatalog() async -> Bool {
        let saved = Catalog.rows(try? Data(contentsOf: catalogFile))
        guard let rows = await source.updateCatalog(known: Catalog.combine(bundledCatalog, found: saved)) else { return false }
        if rows != saved {
            try? JSONEncoder().encode(rows).write(to: catalogFile, options: .atomic)
            catalog = Catalog.entries(rows)
        }
        return true
    }

    private func rebuild() {
        Conf.registry = Conf.index(user.confs)
        let next = Schedule.build(yaml: source.yaml, confs: user.confs, overrides: user.overrides, now: Date())
        if next != editions { editions = next }
        updateMenuTitle()
    }

    private func updateMenuTitle() {
        let now = Date()
        let title = Schedule.menuMilestone(editions, user: user, now: now).map { Schedule.menuTitle($0, now: now) }
        if title != menuTitle { menuTitle = title }
    }

    // MARK: Saving

    private func loadUser() {
        guard FileManager.default.fileExists(atPath: userFile.path) else { return }
        do {
            user = try JSONDecoder().decode(UserData.self, from: Data(contentsOf: userFile))
        } catch {
            // Set the file aside, so it is neither overwritten nor backed up again at the next launch
            let stamp = Int(Date().timeIntervalSince1970)
            try? FileManager.default.moveItem(at: userFile, to: folder.appendingPathComponent("user-backup-\(stamp).json"))
            saveError = "Your saved data couldn't be read. It was backed up and a new file was started."
        }
    }

    private func userChanged(from old: UserData) {
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(user).write(to: userFile, options: .atomic)
        } catch { saveError = "Couldn't save: \(error.localizedDescription)" }
        let datesChanged = old.overrides != user.overrides || old.confs != user.confs
        if datesChanged { rebuild() } else { updateMenuTitle() }
        if datesChanged || old.hidden != user.hidden || old.notify != user.notify || old.notifyDays != user.notifyDays {
            scheduleReminders()
        }
    }

    // MARK: Notifications

    func setNotify(_ on: Bool) {
        guard on else { user.notify = false; return }
        Task {
            let allowed = await notifier.requestPermission()
            notifyDenied = !allowed
            user.notify = allowed
        }
    }

    /// Asks again if macOS has no permission on record, and warns if it was refused. Never changes the user's setting.
    private func confirmPermission() {
        Task {
            notifyDenied = await !notifier.requestPermission()
            scheduleReminders()          // Reminders planned before permission was given are dropped
        }
    }

    private func scheduleReminders() {
        notifier.schedule(user.notify ? plan(visible.flatMap(\.milestones), days: user.notifyDays) : [])
    }

    private func plan(_ items: [Milestone], days: Set<Int>) -> [Reminder] {
        Reminders.plan(items, days: days, now: Date()) { Fmt.local($0) }
    }

    /// Shows the next real reminder after 2 seconds. Scheduled reminders and settings stay unchanged.
    func sendTestNotification() {
        Task {
            testStatus = "Waiting for permission…"
            notifyDenied = await !notifier.requestPermission()
            guard !notifyDenied else { testStatus = nil; return }
            guard let reminder = testReminder else { testStatus = "No upcoming deadline to test with."; return }
            testStatus = "Sending in 2 seconds…"
            try? await Task.sleep(for: .seconds(2))
            do {
                testStatus = try await notifier.sendTest(reminder)
                    ? "Sent. If you didn't see it, check Focus and Notification Center."
                    : "Sent, but banners are off for Paper Plane in System Settings > Notifications."
            } catch { testStatus = "Couldn't send: \(error.localizedDescription)" }
        }
    }

    /// The next reminder for the conference in the menu bar, or for any conference if that one has none.
    private var testReminder: Reminder? {
        let days = user.notifyDays.isEmpty ? [7] : user.notifyDays
        let inMenu = Schedule.menuMilestone(editions, user: user, now: Date()).flatMap { plan([$0], days: days).first }
        return inMenu ?? plan(visible.flatMap(\.milestones), days: days).first
    }

    // MARK: Login item and calendar

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { saveError = "Couldn't change the login item: \(error.localizedDescription)" }
        }
    }

    func exportCalendar(_ items: [Milestone], name: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(name).ics"
        panel.message = "Open the saved file to add these dates to Calendar."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ICS.export(items, stamp: Date()).write(to: url, atomically: true, encoding: .utf8) }
        catch { saveError = "Couldn't export: \(error.localizedDescription)" }
    }
}
