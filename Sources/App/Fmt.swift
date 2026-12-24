import Foundation

/// Text for dates and times, in the Mac's time zone.
enum Fmt {
    private static func make(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.timeZone = .autoupdatingCurrent
        d.dateFormat = f
        return d
    }
    private static let full = make("HH:mm, MMM d, yyyy")
    static let day = make("MMM d, yyyy")
    private static let time = make("HH:mm")
    static let stamp = make("MMM d, HH:mm")
    private static let monthDay = make("MMM d")

    static var zone: String { TimeZone.autoupdatingCurrent.identifier }

    static func local(_ d: Date) -> String { "\(full.string(from: d)) · \(zone)" }
    static func local(_ m: Milestone) -> String { m.kind.dateOnly ? day.string(from: m.date) : local(m.date) }

    /// Wall-clock time without a time zone, for manually entered dates.
    static let wall: DateFormatter = {
        let d = make("yyyy-MM-dd HH:mm:ss")
        d.timeZone = TimeZone(identifier: "UTC")
        return d
    }()

    /// Short form for lists: "Jan 23, 20:59"
    static func short(_ m: Milestone) -> String {
        // Show the year when the date is almost a year away or more, to avoid confusion
        if m.date.timeIntervalSinceNow > 330 * 86400 { return day.string(from: m.date) }
        return (m.kind.dateOnly ? monthDay : stamp).string(from: m.date)
    }

    /// Local time, then the announced time: "Jan 23, 2027, 20:59 · Jan 22, 23:59 AoE"
    static func both(_ m: Milestone) -> String {
        if m.kind.dateOnly { return day.string(from: m.date) }
        let here = "\(day.string(from: m.date)), \(time.string(from: m.date))"
        let zone = When.timeZone(m.zone)
        if m.certainty == .edited || zone.secondsFromGMT(for: m.date) == TimeZone.autoupdatingCurrent.secondsFromGMT(for: m.date) { return here }
        let f = make("MMM d, HH:mm")
        f.timeZone = zone
        return "\(here) · \(f.string(from: m.date)) \(m.zone)"
    }

    static func ticking(to d: Date, now: Date) -> String {
        let s = max(0, Int(d.timeIntervalSince(now)))
        return String(format: "%dd %02dh %02dm %02ds", s / 86400, s / 3600 % 24, s / 60 % 60, s % 60)
    }
}
