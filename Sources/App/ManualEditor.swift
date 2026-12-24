import SwiftUI

/// Form for entering or editing a conference that is not in the catalog.
struct ManualEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ViewState private var info: ConfInfo
    @ViewState private var dates: ManualDates
    private let saved: () -> Void

    init(info: ConfInfo, saved: @escaping () -> Void = {}) {
        _info = ViewState(initialValue: info)
        _dates = ViewState(initialValue: info.manual!)
        self.saved = saved
    }

    private var localZone: String { When.zoneText(TimeZone.current.secondsFromGMT()) }
    private var zones: [String] {
        ["AoE", "UTC", localZone, dates.zone].reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
    private var years: [Int] { Set(Date.currentYear...(Date.currentYear + 3)).union([dates.year]).sorted() }
    private var valid: Bool {
        !info.name.trimmed.isEmpty && ![dates.abstract, dates.paper, dates.decision, dates.opening].allSatisfy(\.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $info.name, prompt: Text("e.g. KCGS"))
                    TextField("Full name", text: $info.fullName, prompt: Text("Optional"))
                    Picker("Year", selection: $dates.year) { ForEach(years, id: \.self) { Text(String($0)).tag($0) } }
                    CategoryPicker(selection: $info.category)
                }
                Section {
                    Picker("Time zone", selection: $dates.zone) { ForEach(zones, id: \.self) { Text($0 == localZone ? "\($0) (Local)" : $0).tag($0) } }
                    DateField(title: "Abstract deadline", text: $dates.abstract)
                    DateField(title: "Paper deadline", text: $dates.paper)
                    DateField(title: "Decision", text: $dates.decision, hasTime: false)
                    DateField(title: "Conference opening", text: $dates.opening, hasTime: false)
                } footer: {
                    Text("Enter dates exactly as announced. The app converts them to your time.").caption()
                }
                Section {
                    TextField("Venue", text: $dates.place, prompt: Text("Optional"))
                    TextField("Website", text: $dates.link, prompt: Text("https://"))
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).buttonStyle(.borderedProminent).tint(Theme.blue).disabled(!valid)
            }.padding(16)
        }.frame(width: 480, height: 580).background(Theme.page)
    }

    private func save() {
        info.name = info.name.trimmed
        dates.link = dates.link.trimmed
        if !dates.link.isEmpty, !dates.link.contains("://") { dates.link = "https://" + dates.link }
        info.manual = dates
        store.saveManual(info)
        dismiss()
        saved()
    }
}

/// Edits a date stored as text in the announced time zone (see `ManualDates`).
private struct DateField: View {
    let title: String
    @Binding var text: String
    var hasTime = true

    var body: some View {
        LabeledContent(title) {
            HStack {
                if text.isEmpty {
                    Button("Set Date") { text = suggestion }.controlSize(.small).accessibilityLabel("Set \(title)")
                } else {
                    DatePicker(title, selection: Binding(get: { Fmt.wall.date(from: text) ?? Date() }, set: { text = Fmt.wall.string(from: $0) }),
                               displayedComponents: hasTime ? [.date, .hourAndMinute] : [.date])
                        .labelsHidden().environment(\.locale, Locale(identifier: "en_US")).environment(\.timeZone, Fmt.wall.timeZone)
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.faint) }
                        .buttonStyle(.plain).help("Clear").accessibilityLabel("Clear \(title)")
                }
            }
        }
    }

    /// 30 days from now, at the end of the day if a time is needed.
    private var suggestion: String {
        Fmt.wall.string(from: Date().addingTimeInterval(30 * 86400)).prefix(10) + (hasTime ? " 23:59:59" : " 12:00:00")
    }
}
