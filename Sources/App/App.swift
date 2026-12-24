import SwiftUI

@main
struct PaperPlaneApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        Window("Paper Plane", id: "main") {
            MainView().environmentObject(store)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 680, height: 760)

        Settings { SettingsView().environmentObject(store) }

        MenuBarExtra {
            MenuPanel().environmentObject(store)
        } label: {
            MenuLabel().environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Keep this a plain Text. A TimelineView here makes the status item re-measure itself endlessly and pins the CPU.
struct MenuLabel: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if let t = store.menuTitle { Text(t) } else { Image(systemName: "calendar.badge.clock") }
    }
}

/// Picks the conference shown in the menu bar. Used in both Settings and the menu bar panel.
struct MenuConfPicker: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Picker("Show in menu bar", selection: $store.user.menuConf) {
            Text("Nearest deadline").tag(Conf?.none)
            Divider()
            ForEach(store.user.confs) { Text($0.name).tag(Conf?.some($0.conf)) }
        }
    }
}

struct MenuPanel: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        TimelineView(.everyMinute) { t in
            VStack(spacing: 12) {
                ForEach(store.upcoming(submissionOnly: true, now: t.date).prefix(5)) { m in
                    DeadlineRow(title: "\(m.conf.name) \(String(m.year))", subtitle: "\(m.label) · \(Fmt.short(m))", m: m, now: t.date, size: 13)
                }
                Line()
                MenuConfPicker().font(.system(size: 12)).controlSize(.small)
                HStack(spacing: 4) {
                    FlatButton(title: "Open") { openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true) }
                    Spacer()
                    SettingsButton()
                    IconButton(title: "Quit", icon: "power") { NSApp.terminate(nil) }
                }
            }
        }.padding(14).frame(width: 350).background(Theme.card).preferredColorScheme(.light)
    }
}
