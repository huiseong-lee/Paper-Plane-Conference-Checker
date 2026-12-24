import SwiftUI

struct CategoryTag: View {
    let category: Category
    var body: some View {
        let c = Theme.color(category.color)
        Text(category.displayName).textStyle(11, .medium, color: c).lineLimit(1).fixedSize()
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(c.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
    }
}

/// Layout that wraps its items to fit the width.
struct Flow: Layout {
    var gap: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? r.width, height: r.height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, p) in zip(subviews, arrange(b.width, subviews).points) {
            s.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified)
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0, x + z.width > width { x = 0; y += row + gap; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += z.width + gap; row = max(row, z.height); maxX = max(maxX, x - gap)
        }
        return (points, maxX, y + row)
    }
}

struct StarButton: View {
    @EnvironmentObject var store: Store
    let conf: Conf
    var size: CGFloat = 13
    var body: some View {
        let on = store.user.starred.contains(conf)
        Button { store.user.starred[contains: conf].toggle() } label: {
            Image(systemName: on ? "star.fill" : "star").textStyle(size, color: on ? Theme.star : Color(white: 0.75)).contentShape(Rectangle())
        }.buttonStyle(.plain).help(on ? "Unstar" : "Star").accessibilityLabel(on ? "Unstar \(conf.name)" : "Star \(conf.name)")
    }
}

struct Line: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1) }
}

struct CertaintyTag: View {
    let m: Milestone
    var body: some View {
        switch m.certainty {
        case .confirmed: EmptyView()
        case .estimated: tag("Est.", m.note ?? "Not announced yet.")
        case .edited: tag("Edited", "You set this date. Updates won't change it.")
        }
    }
    private func tag(_ t: String, _ help: String) -> some View {
        Text(t).textStyle(11, color: Theme.faint).fixedSize().help(help)
    }
}

/// One row with a title, subtitle and the time left on the right. Shared by every list.
struct DeadlineRow: View {
    let title: String, subtitle: String
    let m: Milestone
    let now: Date
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).textStyle(size, .medium).lineLimit(1)
                HStack(spacing: 6) {
                    Text(subtitle).textStyle(size * 0.8, color: Theme.sub).lineLimit(1)
                    CertaintyTag(m: m)
                }
            }
            Spacer(minLength: 0)
            Text(When.timeLeft(m, now: now)).textStyle(size * 1.2, .semibold, color: Theme.urgency(m, now: now)).monospacedDigit().fixedSize()
        }
    }
}

struct IconButton: View {
    let title: String, icon: String
    let action: () -> Void
    @ViewState private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).textStyle(14).frame(width: 28, height: 28)
                .background(hover ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }.help(title).accessibilityLabel(title)
    }
}

struct FlatButton: View {
    let title: String
    var primary = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).textStyle(12, .medium, color: primary ? .white : Theme.text).fixedSize()
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(primary ? Theme.blue : Theme.hover, in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// A full-width button that lights up under the pointer.
struct HoverRow<Content: View>: View {
    var compact = false
    let action: () -> Void
    @ViewBuilder let content: Content
    @ViewState private var hover = false
    var body: some View {
        Button(action: action) {
            content.padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 6 : 11)
                .background(hover ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: compact ? 6 : 8)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

/// Title bar with a back button, for screens opened from the main list.
struct PageHeader<Accessory: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder let accessory: Accessory
    var body: some View {
        HStack(spacing: 6) {
            IconButton(title: "Back", icon: "chevron.left", action: back).keyboardShortcut(.cancelAction)
            Text(title).textStyle(20, .semibold)
            accessory
        }.padding(.leading, 16).padding(.trailing, 24).padding(.top, 4).padding(.bottom, 8)
    }
}

/// A card with one row per item and lines between them.
struct CardList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    var inset: CGFloat = 14
    var placeholder: String?
    @ViewBuilder let row: (Item) -> Row
    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if item.id != items.first?.id { Line().padding(.horizontal, inset) }
                row(item)
            }
            if items.isEmpty, let placeholder { Text(placeholder).textStyle(12, color: Theme.sub).frame(maxWidth: .infinity).padding(16) }
        }.card()
    }
}
