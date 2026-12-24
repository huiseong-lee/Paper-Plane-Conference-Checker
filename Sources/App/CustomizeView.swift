import SwiftUI

/// Screen for adding, editing and deleting categories and conferences.
struct CustomizeView: View {
    @EnvironmentObject var store: Store
    let close: () -> Void
    @ViewState private var adding = false
    @ViewState private var pickingCategory = false
    @ViewState private var manual: ConfInfo?
    @ViewState private var removing: Removal?

    private enum Removal: Identifiable {
        case category(Category), conf(ConfInfo)
        var id: String { switch self { case .category(let c): c.id; case .conf(let c): c.id } }
        var name: String { switch self { case .category(let c): c.name; case .conf(let c): c.name } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Customize", back: close) { Spacer() }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Categories") {
                        FlatButton(title: "Add Category") { pickingCategory = true }
                            .popover(isPresented: $pickingCategory, arrowEdge: .bottom) {
                                CategoryChooser { pickingCategory = false }.preferredColorScheme(.light)
                            }
                    }
                    CardList(items: store.user.categories, placeholder: "No categories.", row: categoryRow)
                    heading("Conferences") { FlatButton(title: "Add Conference", primary: true) { adding = true } }.padding(.top, 14)
                    CardList(items: store.user.confs, placeholder: "No conferences.", row: confRow)
                    Text("Unchecked conferences are hidden from the list, menu bar and reminders.").textStyle(11, color: Theme.sub)
                }.padding(.horizontal, 24).padding(.bottom, 20)
            }
        }
        .sheet(isPresented: $adding) { AddConferenceView().preferredColorScheme(.light) }
        .sheet(item: $manual) { ManualEditor(info: $0).preferredColorScheme(.light) }
        .confirmationDialog("Delete \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { r in
            Button("Delete", role: .destructive) {
                switch r {
                case .category(let c): store.user.remove(category: c.id)
                case .conf(let c): store.user.remove(c.conf)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { r in
            switch r {
            case .category: Text("Its conferences stay in your list without a category.")
            case .conf(let c): Text(c.manual == nil ? "You can add it again later. Dates you edited for it will be lost." : "The dates you entered will be lost.")
            }
        }
    }

    private func heading(_ t: String, @ViewBuilder button: () -> some View) -> some View {
        HStack { Text(t).textStyle(14, .semibold); Spacer(); button() }
    }

    private func trash(_ name: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        IconButton(title: enabled ? "Delete \(name)" : "Delete its papers first", icon: "trash", action: action)
            .disabled(!enabled).opacity(enabled ? 1 : 0.3)
    }

    // Both rows change items by id, not position, so they stay safe right after a deletion.

    private func categoryRow(_ c: Category) -> some View {
        HStack(spacing: 10) {
            TextField("Category name", text: Binding(get: { c.name }, set: { store.user.categories[id: c.id]?.name = $0 }))
                .textFieldStyle(.plain).textStyle(13, .medium, color: Theme.color(c.color))
            HStack(spacing: 5) { ForEach(Theme.palette.indices, id: \.self) { swatch($0, for: c) } }
            trash(c.name) { removing = .category(c) }
        }.padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 6)
    }

    private func swatch(_ color: Int, for c: Category) -> some View {
        let on = color == c.color, name = Theme.palette[color].name
        return Button { store.user.categories[id: c.id]?.color = color } label: {
            Circle().fill(Theme.color(color)).frame(width: 14, height: 14)
                .padding(3).overlay(Circle().stroke(on ? Theme.text : .clear, lineWidth: 1.5)).contentShape(Circle())
        }.buttonStyle(.plain).help(name).accessibilityLabel("\(name) for \(c.name)").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func confRow(_ c: ConfInfo) -> some View {
        let next = store.nextPaper(c.conf).map { "\($0.label) · \(Fmt.short($0))\($0.certainty == .estimated ? " (Est.)" : "")" }
        return HStack(spacing: 10) {
            Toggle("Show \(c.name)", isOn: Binding(get: { !store.user.hidden.contains(c.conf) }, set: { store.user.hidden[contains: c.conf] = !$0 }))
                .toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name).textStyle(13, .medium).lineLimit(1)
                Text(next ?? "No upcoming paper deadline").textStyle(11, color: Theme.sub).lineLimit(1)
            }
            Spacer(minLength: 0)
            if c.manual != nil { IconButton(title: "Edit \(c.name)", icon: "pencil") { manual = c } }
            CategoryPicker(selection: Binding(get: { store.user.category(of: c.conf)?.id }, set: { store.user.confs[id: c.id]?.category = $0 }))
                .labelsHidden().controlSize(.small).frame(width: 140).accessibilityLabel("Category for \(c.name)")
            trash(c.name, enabled: store.user.canRemove(c.conf)) { removing = .conf(c) }
        }.padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 6)
    }
}

/// Picks a ready-made category or creates a new one.
struct CategoryChooser: View {
    @EnvironmentObject var store: Store
    let done: () -> Void
    var body: some View {
        let added = Set(store.user.categories.map(\.id))
        VStack(spacing: 0) {
            row("New Category", icon: "plus", detail: nil) { store.addCategory(name: "New Category") }
            Line().padding(.vertical, 4)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Topic.all) { t in
                        let on = added.contains(t.id)
                        row(t.name, icon: on ? "checkmark" : nil, detail: on ? "Added" : "\(Catalog.filter(store.catalog, category: t.id).count) conferences") {
                            store.addCategory(id: t.id, name: t.name)
                        }.disabled(on).opacity(on ? 0.5 : 1)
                    }
                }
            }.frame(height: 330)
        }.padding(8).frame(width: 320).background(Theme.card)
    }
    private func row(_ title: String, icon: String?, detail: String?, action: @escaping () -> Void) -> some View {
        HoverRow(compact: true) { action(); done() } content: {
            HStack(spacing: 8) {
                Image(systemName: icon ?? "circle").font(.system(size: 11, weight: .semibold)).opacity(icon == nil ? 0 : 1).frame(width: 14)
                Text(title).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 0)
                if let detail { Text(detail).textStyle(11, color: Theme.sub) }
            }.foregroundStyle(Theme.text)
        }
    }
}

struct CategoryPicker: View {
    @EnvironmentObject var store: Store
    @Binding var selection: String?
    var body: some View {
        Picker("Category", selection: $selection) {
            Text("No category").tag(String?.none)
            Divider()
            ForEach(store.user.categories) { Text($0.displayName).tag(String?.some($0.id)) }
        }
    }
}
