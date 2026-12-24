import Foundation

/// Time zones and dates.
enum When {
    /// 2000 to 2100. Dates outside it can only come from a damaged file.
    static let plausible = Date(timeIntervalSince1970: 946_684_800)...Date(timeIntervalSince1970: 4_102_444_800)

    /// "PT" is US Pacific Time, which follows daylight saving. Every other announced zone is a fixed offset.
    static func timeZone(_ zone: String) -> TimeZone {
        (zone.trimmed.uppercased() == "PT" ? TimeZone(identifier: "America/Los_Angeles") : TimeZone(secondsFromGMT: offset(zone))) ?? .gmt
    }

    /// Converts "AoE", "UTC", "UTC-8" or "UTC+5:30" to an offset in seconds.
    /// Unknown zones count as UTC, which is earlier than AoE, so a deadline is never shown too late.
    static func offset(_ zone: String) -> Int {
        let z = zone.uppercased().replacingOccurrences(of: " ", with: "")
        if z == "AOE" { return -12 * 3600 }
        guard z.hasPrefix("UTC") || z.hasPrefix("GMT") else { return 0 }
        let rest = z.dropFirst(3)
        guard let sign = rest.first, sign == "+" || sign == "-" else { return 0 }
        let parts = rest.dropFirst().split(separator: ":").map { Int($0) ?? 0 }, hours = parts.first ?? 0, minutes = parts.count > 1 ? parts[1] : 0
        guard (0...14).contains(hours), (0...59).contains(minutes) else { return 0 }     // No real zone is further from UTC
        let secs = hours * 3600 + minutes * 60
        return sign == "-" ? -secs : secs
    }

    /// Converts an offset in seconds to "UTC", "UTC+9" or "UTC+5:30".
    static func zoneText(_ seconds: Int) -> String {
        guard seconds != 0 else { return "UTC" }
        let m = abs(seconds) / 60
        return "UTC\(seconds < 0 ? "-" : "+")\(m / 60)" + (m % 60 == 0 ? "" : String(format: ":%02d", m % 60))
    }

    /// Shows equal zones under one name: "UTC-12" as "AoE" and "UTC+0" as "UTC".
    static func zoneName(_ zone: String) -> String {
        switch zone.uppercased() {
        case "UTC-12", "AOE": "AoE"
        case "UTC+0", "UTC-0": "UTC"
        default: zone
        }
    }

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    /// Splits "2027-01-22 23:59:59" into numbers. Returns nil unless it starts with a plausible date.
    private static func numbers(_ text: String) -> [Int]? {
        let parts = text.split(whereSeparator: { "- :T".contains($0) }), n = parts.compactMap { Int($0) }
        guard n.count == parts.count, n.count >= 3, (2000...2100).contains(n[0]), (1...12).contains(n[1]), (1...31).contains(n[2]) else { return nil }
        return n
    }

    /// Parses "2027-01-22 23:59:59". Without a time, uses the end of the day. Returns nil for values such as TBD.
    static func parse(_ text: String, zone: String) -> Date? {
        guard let n = numbers(text) else { return nil }
        let time = n.count >= 5 ? (n[3], n[4], n.count > 5 ? n[5] : 0) : (23, 59, 59)
        let cal = calendar(timeZone(zone))
        let parts = DateComponents(year: n[0], month: n[1], day: n[2], hour: time.0, minute: time.1, second: time.2)
        guard let d = cal.date(from: parts), cal.component(.day, from: d) == n[2] else { return nil }   // Rejects February 31
        return d
    }

    /// Moves a date by whole days and keeps the time of day in its zone, even across a daylight saving change.
    static func shift(_ date: Date, days: Int, zone: String) -> Date {
        calendar(timeZone(zone)).date(byAdding: .day, value: days, to: date) ?? date.addingTimeInterval(Double(days) * 86400)
    }

    /// Date-only milestones are set to local noon so the announced day never shifts.
    static func parseDay(_ text: String, local: TimeZone) -> Date? {
        let day = String(text.prefix(10))
        guard parse(day, zone: "UTC") != nil, let n = numbers(day) else { return nil }
        return calendar(local).date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: 12))
    }

    /// Days left on the local calendar (0 for today).
    static func daysLeft(to date: Date, from now: Date, local: TimeZone = .current) -> Int {
        let cal = calendar(local)
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day ?? 0
    }

    /// "30d 5h", then "5h" on the last day and "40m" in the last hour. Date-only milestones have no time, so they show "30d", then "Today".
    static func timeLeft(_ m: Milestone, now: Date, local: TimeZone = .current) -> String {
        if m.kind.dateOnly {
            let days = daysLeft(to: m.date, from: now, local: local)
            return days > 0 ? "\(days)d" : (days == 0 ? "Today" : "passed")
        }
        let seconds = Int(m.date.timeIntervalSince(now)), days = seconds / 86400, hours = seconds / 3600
        guard seconds >= 0 else { return "passed" }
        return days > 0 ? "\(days)d \(hours % 24)h" : (hours > 0 ? "\(hours)h" : "\(seconds / 60)m")
    }

    /// First day of a range such as "June 21-25, 2027", or nil if it has no date.
    static func opening(_ text: String, year: Int, local: TimeZone) -> Date? {
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let r = text.range(of: #"[A-Za-z]{3,9}\.? \d{1,2}(?!\d)"#, options: .regularExpression) else { return nil }
        let parts = text[r].split(separator: " ")
        guard let m = months.firstIndex(of: String(parts[0].lowercased().prefix(3))), let d = Int(parts[1]) else { return nil }
        let y = text.range(of: #"20\d\d"#, options: .regularExpression).flatMap { Int(text[$0]) } ?? year
        return parseDay(String(format: "%04d-%02d-%02d", y, m + 1, d), local: local)
    }
}
