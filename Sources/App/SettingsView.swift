import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @AppStorage(Pref.submissionOnly) private var submissionOnly = false
    @AppStorage(Pref.starredFirst) private var starredFirst = false

    var body: some View {
        Form {
            Section("List") { list }
            Section("Notifications") { notifications }
            Section("Menu Bar") {
                MenuConfPicker()
                Text("Counts down to that conference's next paper deadline.").caption()
            }
            Section("General") { general }
        }.formStyle(.grouped).frame(width: 460, height: 560)
    }

    @ViewBuilder private var list: some View {
        Toggle("Starred first", isOn: $starredFirst)
        Toggle("Submission deadlines only", isOn: $submissionOnly)
        Toggle("Estimated dates", isOn: $store.user.showEstimated)
        Text("Dates marked Est. are projected from the previous edition. Check the official site before you submit.").caption()
    }

    @ViewBuilder private var notifications: some View {
        Toggle("Deadline reminders", isOn: Binding(get: { store.user.notify }, set: { store.setNotify($0) }))
        if store.user.notify {
            ForEach(UserData.reminderDays, id: \.self) { d in
                Toggle(d == 0 ? "3 hours before" : "\(d) day\(d == 1 ? "" : "s") before", isOn: $store.user.notifyDays[contains: d])
            }
        }
        LabeledContent("Preview a reminder") { Button("Send Test Notification") { store.sendTestNotification() } }
        if let t = store.testStatus { Text(t).caption() }
        if store.notifyDenied { Text("Allow Paper Plane in System Settings > Notifications.").caption(.orange) }
        Text("Estimated dates never trigger reminders.").caption()
    }

    @ViewBuilder private var general: some View {
        Toggle("Open at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.launchAtLogin = $0 }))
        LabeledContent("Calendar file") {
            Button("Export All…") { store.exportCalendar(store.upcoming(submissionOnly: submissionOnly), name: "Paper Plane") }
        }
        LabeledContent("Updated " + (store.lastUpdated.map { Fmt.stamp.string(from: $0) } ?? "never")) {
            Button(store.refreshing ? "Updating…" : "Update Now") { Task { await store.refresh() } }.disabled(store.refreshing)
        }
        Text("Updates every 12 hours from [ccf-deadlines](https://github.com/ccfddl/ccf-deadlines) (MIT).").caption()
    }
}
