import Foundation

struct Reminder: Equatable {
    var id: String, title: String, body: String, fire: Date
}

enum Reminders {
    /// Most pending notifications macOS keeps for one app. The usual figure is 64, but macOS 27 was seen to keep 60.
    static let systemLimit = 64

    /// Plans only the nearest reminders, well within the system limit. Later ones are added as these pass.
    static func plan(_ items: [Milestone], days: Set<Int>, now: Date, limit: Int = 50,
                     describe: (Date) -> String) -> [Reminder] {
        var out: [Reminder] = []
        for m in items where !m.kind.dateOnly && m.certainty != .estimated {
            for d in days {
                // 0 = 3 hours before the deadline
                let fire = m.date.addingTimeInterval(d == 0 ? -3 * 3600 : -Double(d) * 86400)
                guard fire > now else { continue }
                out.append(Reminder(id: "\(m.id)@\(d)",
                                    title: "\(m.conf.name) \(m.year): \(d == 0 ? "3 hours" : d == 1 ? "1 day" : "\(d) days") left",
                                    body: "\(m.label): \(describe(m.date))", fire: fire))
            }
        }
        return Array(out.sorted { $0.fire < $1.fire }.prefix(limit))
    }
}
