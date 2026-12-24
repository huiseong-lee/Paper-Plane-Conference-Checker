import SwiftUI

#if swift(<5.9)
#error("Paper Plane needs Swift 5.9 or later (Xcode 15 or its Command Line Tools).")
#endif

/// Use this instead of `@State`. Since the macOS 27 SDK, `@State` is a macro whose plugin ships only with full Xcode.
/// The alias names the property wrapper type itself, so every SDK compiles it the same way.
typealias ViewState = SwiftUI.State

/// An app hidden from the Dock (LSUIElement) has no app menu, so it needs its own button to open Settings.
struct SettingsButton: View {
    var body: some View {
        if #available(macOS 14, *) {
            EnvironmentButton()
        } else {
            // macOS 13 has no public way to open the Settings scene from code
            IconButton(title: "Settings", icon: "gearshape") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
        }
    }

    @available(macOS 14, *)
    private struct EnvironmentButton: View {
        @Environment(\.openSettings) private var openSettings
        var body: some View {
            IconButton(title: "Settings", icon: "gearshape") { NSApp.activate(ignoringOtherApps: true); openSettings() }
        }
    }
}
