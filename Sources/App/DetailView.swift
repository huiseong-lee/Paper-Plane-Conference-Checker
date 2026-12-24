import SwiftUI

struct DetailView: View {
    @EnvironmentObject var store: Store
    let edition: Edition
    @Binding var editing: Paper?
    let close: () -> Void
    @ViewState private var changing: Milestone?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let future = edition.milestones.filter { $0.date > t.date }
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: edition.name, back: close) {
                    StarButton(conf: edition.conf, size: 15)
                    Spacer()
                    if let c = store.user.category(of: edition.conf) { CategoryTag(category: c) }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        summary.padding(.bottom, 14)
                        if let next = future.first { countdown(to: next, now: t.date).padding(.bottom, 14) }
                        CardList(items: edition.milestones, inset: 16) { m in DetailRow(m: m, now: t.date) { changing = m } }
                        if let note = future.compactMap(\.note).first {
                            Text(note).textStyle(11, color: Theme.sub).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                        }
                    }.padding(.horizontal, 24).padding(.bottom, 20)
                }
                Line()
                footer(future)
            }
        }
        .sheet(item: $changing) { DateEditor(m: $0).preferredColorScheme(.light) }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            if !edition.conf.fullName.isEmpty { Text(edition.conf.fullName).textStyle(13) }
            Text([edition.dateText, edition.place].filter { !$0.isEmpty }.joined(separator: " · ").ifEmpty("Dates and venue to be announced"))
                .textStyle(12, color: Theme.sub).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func countdown(to next: Milestone, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Next: \(next.label)").textStyle(12, color: Theme.sub)
            Text(next.kind.dateOnly ? When.timeLeft(next, now: now) : Fmt.ticking(to: next.date, now: now))
                .textStyle(26, .bold, color: Theme.urgency(next, now: now)).monospacedDigit()
            TimelineBar(items: edition.milestones, now: now).padding(.top, 8)
        }.padding(16).card()
    }

    private func footer(_ future: [Milestone]) -> some View {
        HStack(spacing: 8) {
            if let url = edition.link { Link(destination: url) { Text("Website").underline().textStyle(12, .medium) } }
            Spacer()
            if !future.isEmpty { FlatButton(title: "Export to Calendar") { store.exportCalendar(future, name: edition.name) } }
            if let p = future.first(where: { $0.kind == .paper }) {
                FlatButton(title: "Add Paper", primary: true) { editing = Paper(conf: edition.conf, year: edition.year, round: p.round) }
            }
        }.padding(.horizontal, 24).padding(.vertical, 12)
    }
}

private struct DetailRow: View {
    let m: Milestone
    let now: Date
    let edit: () -> Void
    @ViewState private var hover = false
    var body: some View {
        DeadlineRow(title: m.label, subtitle: Fmt.both(m), m: m, now: now, size: 14)
            .padding(.vertical, 10).padding(.leading, 16).padding(.trailing, 34)
            .overlay(alignment: .trailing) {
                Button(action: edit) { Image(systemName: "pencil").font(.system(size: 12)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(Theme.sub).padding(.trailing, 6)
                    .opacity(hover ? 1 : 0).help("Edit date").accessibilityLabel("Edit \(m.label) date")
            }
            .opacity(m.date < now ? 0.5 : 1).contentShape(Rectangle()).onHover { hover = $0 }
    }
}

/// Timeline with the current time and each deadline.
struct TimelineBar: View {
    let items: [Milestone]
    let now: Date
    var body: some View {
        let start = min(now, items.first?.date ?? now), end = max(now, items.last?.date ?? now)
        let span = max(end.timeIntervalSince(start), 1)
        VStack(spacing: 5) {
            GeometryReader { g in
                let x = { (d: Date) in 7 + (g.size.width - 14) * d.timeIntervalSince(start) / span }
                ZStack {
                    Capsule().fill(Theme.line).frame(height: 3)
                    Capsule().fill(Theme.blue.opacity(0.45)).frame(width: max(0, g.size.width - x(now)), height: 3)
                        .position(x: (x(now) + g.size.width) / 2, y: 8)
                    ForEach(items) { m in
                        dot(m.date < now ? Theme.faint : Theme.blue, 8).position(x: x(m.date), y: 8).help("\(m.label): \(Fmt.local(m))")
                    }
                    dot(Theme.orange, 11).position(x: x(now), y: 8).help("Now")
                }
            }.frame(height: 16)
            HStack { Text(Fmt.day.string(from: start)); Spacer(); Text(Fmt.day.string(from: end)) }.textStyle(10, color: Theme.faint)
        }.accessibilityHidden(true)
    }
    private func dot(_ c: Color, _ d: CGFloat) -> some View {
        Circle().fill(Theme.card).overlay(Circle().stroke(c, lineWidth: 2)).frame(width: d, height: d)
    }
}

/// Changes one date by hand.
struct DateEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let m: Milestone
    @ViewState private var date: Date

    init(m: Milestone) {
        self.m = m
        _date = ViewState(initialValue: m.date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(m.title).textStyle(14, .semibold)
            DatePicker("Date", selection: $date, displayedComponents: m.kind.dateOnly ? [.date] : [.date, .hourAndMinute])
                .environment(\.locale, Locale(identifier: "en_US"))
            Text("Enter the time in \(Fmt.zone). Updates won't change a date you set.").textStyle(11, color: Theme.sub)
            HStack {
                if m.certainty == .edited { Button("Reset") { store.user.overrides[m.id] = nil; dismiss() } }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { store.user.overrides[m.id] = date; dismiss() }.keyboardShortcut(.defaultAction).disabled(date == m.date)
            }
        }.padding(20).frame(width: 420).background(Theme.page)
    }
}
