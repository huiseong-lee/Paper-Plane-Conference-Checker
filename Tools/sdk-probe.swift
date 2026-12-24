// build.sh type-checks this file to find an SDK that works with the active compiler.
// It touches every framework and property wrapper the app relies on.
import ServiceManagement
import SwiftUI
import UserNotifications

typealias ViewState = SwiftUI.State   // Same alias as Compat.swift

final class ProbeModel: ObservableObject { @Published var n = 0 }

struct Probe: View {
    @ViewState private var state = 0
    @StateObject private var model = ProbeModel()
    @EnvironmentObject var shared: ProbeModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("probe") private var stored = false
    @Binding var bound: Int
    var body: some View { Stepper("\(model.n)", value: $state) }
}
