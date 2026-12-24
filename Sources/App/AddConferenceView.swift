import SwiftUI

/// Searches the catalog and adds conferences from it.
struct AddConferenceView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ViewState private var search = ""
    @ViewState private var category: String?      // id of a user category or a Topic; nil means all
    @ViewState private var manual: ConfInfo?

    var body: some View {
        let pool = Catalog.filter(store.catalog, category: category), list = Catalog.search(pool, search)
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Conference").textStyle(16, .semibold)
            HStack {
                categoryPicker.labelsHidden().frame(width: 190)
                TextField("Search", text: $search, prompt: Text("Search \(pool.count) conferences")).textFieldStyle(.roundedBorder).labelsHidden()
            }
            if let c = category, Topic.find(c) == nil {
                Text("This is your own category, so every conference is shown. The ones you add go into it.").textStyle(11, color: Theme.sub)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(list) { e in
                        row(e)
                        Line().padding(.horizontal, 12)
                    }
                }
                if list.isEmpty { noMatch }
            }.id(category).card()                // Start from the top when the category changes
            HStack {
                Button("Add Manually…") { manual = .custom(name: search.trimmed, category: category.flatMap { store.user.categories[id: $0]?.id }) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20).frame(width: 520, height: 560).background(Theme.page)
        .sheet(item: $manual) { ManualEditor(info: $0) { dismiss() }.preferredColorScheme(.light) }
    }

    private var categoryPicker: some View {
        Picker("Category", selection: $category) {
            Text("All categories").tag(String?.none)
            Section("My Categories") { ForEach(store.user.categories) { Text($0.displayName).tag(String?.some($0.id)) } }
            Section("More Categories") {
                ForEach(Topic.all.filter { store.user.categories[id: $0.id] == nil }) { Text($0.name).tag(String?.some($0.id)) }
            }
        }
    }

    private func row(_ e: CatalogEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(e.info.name).textStyle(13, .medium).lineLimit(1)
                Text(e.info.fullName).textStyle(11, color: Theme.sub).lineLimit(1)
            }
            Spacer(minLength: 0)
            if store.user.confs[id: e.id] != nil {
                Text("Added").textStyle(12, color: Theme.faint)
            } else {
                FlatButton(title: "Add") { add(e) }.accessibilityLabel("Add \(e.info.name)")
            }
        }.padding(.horizontal, 12).padding(.vertical, 7)
    }

    /// Offers the matches from other categories, if there are any.
    private var noMatch: some View {
        let elsewhere = Catalog.search(store.catalog, search).count
        return VStack(spacing: 10) {
            Text(elsewhere > 0 ? "No match in this category." : "No match. You can add it manually with your own dates.").textStyle(12, color: Theme.sub)
            if elsewhere > 0 { FlatButton(title: "Show \(elsewhere) in All Categories") { category = nil } }
        }.padding(30)
    }

    /// Adds to the chosen category. When browsing all, uses the first matching user category.
    private func add(_ e: CatalogEntry) {
        if let t = category.flatMap(Topic.find) { store.addCategory(id: t.id, name: t.name) }
        var info = e.info
        info.category = category ?? e.topics.first { store.user.categories[id: $0] != nil }
        store.add(info)
    }
}
