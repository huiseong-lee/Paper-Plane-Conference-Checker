import SwiftUI

/// What the main list shows. Stored as "", "starred" or a category id.
enum ListFilter: RawRepresentable, Equatable {
    case all, starred, category(Category.ID)

    init(rawValue: String) {
        switch rawValue {
        case "": self = .all
        case "starred": self = .starred
        default: self = .category(rawValue)
        }
    }
    var rawValue: String {
        switch self {
        case .all: ""
        case .starred: "starred"
        case .category(let id): id
        }
    }
}

struct MainView: View {
    @EnvironmentObject var store: Store
    @AppStorage(Pref.submissionOnly) private var submissionOnly = false
    @AppStorage(Pref.starredFirst) private var starredFirst = false
    @AppStorage(Pref.filter) private var filter = ListFilter.all
    @ViewState private var papersPage = false
    @ViewState private var customizing = false
    @ViewState private var opened: String?
    @ViewState private var editing: Paper?

    var body: some View {
        VStack(spacing: 0) {
            if customizing {
                CustomizeView { customizing = false }
            } else if let id = opened, let e = store.editions.first(where: { $0.id == id }) {
                DetailView(edition: e, editing: $editing) { opened = nil }
            } else {
                header
                ScrollView {
                    Group { if papersPage { PapersView(editing: $editing) } else { deadlines } }
                        .padding(.horizontal, 24).padding(.top, 2).padding(.bottom, 24)
                }
            }
        }
        .frame(minWidth: 620, maxWidth: .infinity, minHeight: 460, maxHeight: .infinity, alignment: .top)
        .background(Theme.page.ignoresSafeArea())
        .preferredColorScheme(.light)
        .sheet(item: $editing) { PaperEditor(paper: $0).preferredColorScheme(.light) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                tab("Deadlines", papers: false)
                tab("My Papers", papers: true)
                Spacer()
                IconButton(title: store.refreshing ? "Updating…" : "Update Now", icon: "arrow.clockwise") { Task { await store.refresh() } }
                    .disabled(store.refreshing)
                IconButton(title: "Add Paper", icon: "plus") { editing = .draft(store: store) }
                SettingsButton()
            }
            notices
            if !papersPage { filters }
        }.padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 12)
    }

    private func tab(_ title: String, papers: Bool) -> some View {
        let on = papersPage == papers
        return Button { papersPage = papers } label: {
            Text(title).textStyle(20, .semibold, color: on ? Theme.text : Color(white: 0.72))
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Notices

    @ViewBuilder private var notices: some View {
        if !store.changes.isEmpty {
            let more = store.changes.count - 3
            notice("Updated: " + store.changes.prefix(3).joined(separator: ", ") + (more > 0 ? " and \(more) more" : "")) { store.changes = [] }
        }
        if let e = store.updateError { notice(e) { store.updateError = nil } }
        if let e = store.saveError { notice(e, color: Theme.red) { store.saveError = nil } }
        if store.notifyDenied { notice("Notifications are off. Allow them in System Settings > Notifications.") { store.notifyDenied = false } }
    }

    private func notice(_ text: String, color: Color = Theme.sub, close: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).textStyle(12, color: color).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: close) { Image(systemName: "xmark").textStyle(10, color: Theme.faint) }
                .buttonStyle(.plain).accessibilityLabel("Dismiss")
        }
    }

    // MARK: Filters

    private var filters: some View {
        HStack(alignment: .top, spacing: 6) {
            Flow(gap: 6) {
                chip("All", .all)
                ForEach(store.user.categories) { chip($0.displayName, .category($0.id)) }
                chip("Starred", .starred)
            }
            IconButton(title: "Customize Categories and Conferences", icon: "slider.horizontal.3") { customizing = true }
        }
    }

    private func chip(_ title: String, _ value: ListFilter) -> some View {
        let on = activeFilter == value
        return Button { filter = value } label: {
            Text(title).textStyle(12, .medium, color: on ? .white : Theme.sub)
                .padding(.horizontal, 11).padding(.vertical, 5).background(on ? Theme.text : Theme.hover, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Falls back to all when the chosen category has been deleted.
    private var activeFilter: ListFilter {
        if case .category(let id) = filter, store.user.categories[id: id] == nil { return .all }
        return filter
    }

    private func passesFilter(_ conf: Conf) -> Bool {
        switch activeFilter {
        case .all: true
        case .starred: store.user.starred.contains(conf)
        case .category(let id): store.user.category(of: conf)?.id == id
        }
    }

    // MARK: Deadlines

    private var deadlines: some View {
        TimelineView(.everyMinute) { t in
            let list = entries(t.date)
            if list.isEmpty {
                Text(filter == .starred ? "No starred conferences. Click a star to add one." : "No upcoming deadlines.")
                    .textStyle(13, color: Theme.sub).frame(maxWidth: .infinity).padding(48)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(list, id: \.edition.id) { e in Card(edition: e.edition, next: e.next, now: t.date) { opened = e.edition.id } }
            }
        }
    }

    /// Each conference edition with its next date, nearest first.
    private func entries(_ now: Date) -> [(edition: Edition, next: Milestone)] {
        let isFirst = { (e: Edition) in starredFirst && store.user.starred.contains(e.conf) }
        return store.visible.filter { passesFilter($0.conf) }.compactMap { e in
            e.milestones.first { $0.date > now && (!submissionOnly || $0.kind.isSubmission) && store.user.shows($0) }.map { (e, $0) }
        }.sorted { a, b in
            isFirst(a.edition) == isFirst(b.edition) ? a.next.date < b.next.date : isFirst(a.edition)
        }
    }
}

struct Card: View {
    @EnvironmentObject var store: Store
    let edition: Edition
    let next: Milestone
    let now: Date
    let open: () -> Void
    @ViewState private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Text(edition.name).textStyle(16, .semibold).lineLimit(1).minimumScaleFactor(0.8)
                StarButton(conf: edition.conf)
                Spacer(minLength: 4)
                Text(When.timeLeft(next, now: now)).textStyle(20, .bold, color: Theme.urgency(next, now: now)).monospacedDigit().fixedSize()
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(next.label).textStyle(13, .medium).lineLimit(1)
                    CertaintyTag(m: next)
                }
                Text(Fmt.both(next)).textStyle(12, color: Theme.sub).lineLimit(1)
            }
            Line()
            HStack(spacing: 8) {
                if let c = store.user.category(of: edition.conf) { CategoryTag(category: c) }
                Text(edition.place.ifEmpty("Venue to be announced")).textStyle(11, color: Theme.sub).lineLimit(1)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .topLeading)
        .card(hover ? Color(white: 0.75) : Theme.line)
        .contentShape(Rectangle()).onTapGesture(perform: open).onHover { hover = $0 }
        .accessibilityElement(children: .contain).accessibilityAction(named: "Show details", open)
    }
}
