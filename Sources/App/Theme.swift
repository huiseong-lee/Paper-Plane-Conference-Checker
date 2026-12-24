import SwiftUI

/// White cards on light gray. Color marks the time left (green, orange, red) and categories.
enum Theme {
    static let page = Color(white: 0.97), card = Color.white, text = Color(white: 0.1), sub = Color(white: 0.42), faint = Color(white: 0.55)
    static let line = Color(white: 0.91), hover = Color(white: 0.93)
    static let green = Color(red: 0.13, green: 0.55, blue: 0.27), orange = Color(red: 0.85, green: 0.45, blue: 0.05), red = Color(red: 0.84, green: 0.18, blue: 0.16)
    static let blue = Color(red: 0.16, green: 0.42, blue: 0.85), star = Color(red: 0.95, green: 0.68, blue: 0.15)

    /// Color for the time left
    static func urgency(_ m: Milestone, now: Date) -> Color {
        if m.date < now || m.certainty == .estimated { return faint }
        let days = m.date.timeIntervalSince(now) / 86400
        return days < 3 ? red : (days < 7 ? orange : green)
    }

    /// Category colors
    static let palette: [(name: String, color: Color)] = [
        ("Blue", blue), ("Purple", Color(red: 0.50, green: 0.30, blue: 0.78)), ("Teal", Color(red: 0.02, green: 0.50, blue: 0.53)),
        ("Pink", Color(red: 0.80, green: 0.22, blue: 0.52)), ("Brown", Color(red: 0.55, green: 0.38, blue: 0.22)), ("Olive", Color(red: 0.42, green: 0.48, blue: 0.10)),
        ("Indigo", Color(red: 0.25, green: 0.27, blue: 0.62)), ("Gray", Color(white: 0.38)),
    ]
    static func color(_ i: Int) -> Color { palette.indices.contains(i) ? palette[i].color : palette[0].color }
}

extension View {
    func textStyle(_ size: CGFloat, _ weight: Font.Weight = .regular, color: Color = Theme.text) -> some View {
        font(.system(size: size, weight: weight)).foregroundStyle(color)
    }
    /// Small explanation inside a form.
    func caption(_ color: Color = .secondary) -> some View { font(.caption).foregroundStyle(color) }
    func card(_ stroke: Color = Theme.line) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).stroke(stroke))
    }
}
