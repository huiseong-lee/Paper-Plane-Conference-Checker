import SwiftUI

struct PapersView: View {
    @EnvironmentObject var store: Store
    @Binding var editing: Paper?

    var body: some View {
        if store.user.papers.isEmpty {
            VStack(spacing: 14) {
                Text("Add a paper to track its deadline and tasks.").textStyle(13, color: Theme.sub)
                FlatButton(title: "Add Paper", primary: true) { editing = .draft(store: store) }
            }.frame(maxWidth: .infinity).padding(56)
        } else {
            TimelineView(.everyMinute) { t in
                VStack(spacing: 10) { ForEach(sorted(t.date)) { row($0, now: t.date).card() } }
            }
        }
    }

    private func sorted(_ now: Date) -> [Paper] {
        let date = { store.next(for: $0, now: now)?.date ?? .distantFuture }
        return store.user.papers.sorted { date($0) < date($1) }
    }

    private func row(_ p: Paper, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HoverRow { editing = p } content: { summary(p, now: now) }.help("Edit paper")
            VStack(alignment: .leading, spacing: 6) {
                ForEach(p.tasks) { checkbox($0, in: p) }
                if !p.memo.isEmpty { Text(p.memo).textStyle(12, color: Theme.sub).textSelection(.enabled) }
            }.padding(.horizontal, 12).padding(.bottom, p.tasks.isEmpty && p.memo.isEmpty ? 0 : 10)
        }
    }

    @ViewBuilder private func summary(_ p: Paper, now: Date) -> some View {
        let title = p.title.ifEmpty("Untitled")
        let info = "\(p.conf.name) \(String(p.year))" + (p.round > 1 ? " Round \(p.round)" : "") + " · \(p.status.label)"
        if let m = store.next(for: p, now: now) {
            DeadlineRow(title: title, subtitle: "\(info) · \(Fmt.short(m))", m: m, now: now)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).textStyle(15, .medium).lineLimit(1)
                Text(info + (p.status == .rejected ? " · Pick another conference to resubmit" : " · No upcoming dates")).textStyle(12, color: Theme.sub)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func checkbox(_ task: PaperTask, in paper: Paper) -> some View {
        Toggle(isOn: Binding(get: { task.done }, set: { store.user.papers[id: paper.id]?.tasks[id: task.id]?.done = $0 })) {
            Text(task.title).strikethrough(task.done).textStyle(12, color: task.done ? Theme.faint : Theme.text)
        }.toggleStyle(.checkbox)
    }
}

extension Paper {
    /// A new paper aimed at the nearest paper deadline.
    @MainActor static func draft(store: Store) -> Paper {
        let next = store.upcoming(submissionOnly: true).first { $0.kind == .paper }
        return Paper(conf: next?.conf ?? store.user.confs.first?.conf ?? .icml, year: next?.year ?? Date.currentYear + 1, round: next?.round ?? 1)
    }
}

struct PaperEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ViewState var paper: Paper
    @ViewState private var newTask = ""
    @ViewState private var confirmDelete = false

    private var exists: Bool { store.user.papers[id: paper.id] != nil }
    private var years: [Int] {
        let y = store.editions.filter { e in e.conf == paper.conf && !e.papers.isEmpty }.map(\.year)
        return Array(Set(y.suffix(3) + [paper.year])).sorted()
    }
    private var rounds: Int { store.edition(paper.conf, paper.year)?.milestones.map(\.round).max() ?? 1 }

    // Bindings instead of onChange, whose signature differs between macOS 13 and 14
    private var conf: Binding<Conf> {
        Binding(get: { paper.conf }, set: { conf in
            guard conf != paper.conf else { return }
            let next = store.nextPaper(conf)
            paper.conf = conf
            paper.year = next?.year ?? paper.year
            paper.round = min(next?.round ?? 1, rounds)
        })
    }
    private var year: Binding<Int> {
        Binding(get: { paper.year }, set: { paper.year = $0; paper.round = min(paper.round, rounds) })
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Title", text: $paper.title, prompt: Text("Paper title or project name"))
                Picker("Conference", selection: conf) { ForEach(store.user.confs) { Text($0.name).tag($0.conf) } }
                Picker("Year", selection: year) { ForEach(years, id: \.self) { Text(String($0)).tag($0) } }
                if rounds > 1 {
                    Picker("Round", selection: $paper.round) { ForEach(1...rounds, id: \.self) { Text("Round \($0)").tag($0) } }
                }
                Picker("Status", selection: $paper.status) { ForEach(PaperStatus.allCases) { Text($0.label).tag($0) } }
                Section("Tasks") { tasks }
                Section("Notes") { TextEditor(text: $paper.memo).frame(height: 70).font(.body) }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
            HStack {
                if exists { Button("Delete", role: .destructive) { confirmDelete = true } }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { addTask(); store.save(paper); dismiss() }
                    .buttonStyle(.borderedProminent).tint(Theme.blue)
                    .disabled(paper.title.trimmed.isEmpty)
            }.padding(16)
        }
        .frame(width: 500, height: 560).background(Theme.page)
        .confirmationDialog("Delete this paper?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { store.delete(paper); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Its tasks and notes will be deleted too. This can't be undone.") }
    }

    private func addTask() {
        guard !newTask.trimmed.isEmpty else { return }
        paper.tasks.append(PaperTask(title: newTask.trimmed))
        newTask = ""
    }

    @ViewBuilder private var tasks: some View {
        ForEach($paper.tasks) { $task in
            HStack {
                Toggle("Done", isOn: $task.done).toggleStyle(.checkbox).labelsHidden()
                TextField("Task", text: $task.title).labelsHidden()
                Button { paper.tasks[id: task.id] = nil } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Remove task")
            }
        }
        HStack {
            TextField("New task", text: $newTask, prompt: Text("New task")).labelsHidden().onSubmit(addTask)
            Button("Add", action: addTask).disabled(newTask.trimmed.isEmpty)
        }
    }
}
