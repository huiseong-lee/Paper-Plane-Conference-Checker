import Foundation

/// Calendar (.ics) export.
enum ICS {
    static func export(_ items: [Milestone], stamp: Date) -> String {
        let time = formatter("yyyyMMdd'T'HHmmss'Z'", TimeZone(identifier: "UTC")!), day = formatter("yyyyMMdd", .current)
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//PaperPlane//EN", "CALSCALE:GREGORIAN",
                     "X-WR-CALNAME:Paper Plane"]
        for m in items {
            let mark = m.certainty == .estimated ? "[Estimated] " : ""
            // The UID keeps the app's first name, so importing again updates events instead of duplicating them
            lines += ["BEGIN:VEVENT", "UID:\(m.id)@paperdeadlines", "DTSTAMP:\(time.string(from: stamp))"]
            if m.kind.dateOnly {
                lines.append("DTSTART;VALUE=DATE:\(day.string(from: m.date))")
            } else {
                // A 30-minute event that ends at the deadline
                lines += ["DTSTART:\(time.string(from: m.date.addingTimeInterval(-1800)))", "DTEND:\(time.string(from: m.date))"]
            }
            lines += ["SUMMARY:\(escape(mark + m.title))",
                      "DESCRIPTION:\(escape("Announced time zone: " + m.zone + (m.note.map { "\n" + $0 } ?? "")))", "END:VEVENT"]
        }
        lines.append("END:VCALENDAR")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    private static func formatter(_ format: String, _ zone: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = format
        return f
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\n", with: "\\n")
    }

    /// RFC 5545: at most 75 bytes per line.
    static func fold(_ line: String) -> String {
        var out = "", width = 0
        for ch in line {
            let n = String(ch).utf8.count
            if width + n > 74 { out += "\r\n "; width = 1 }
            out.append(ch); width += n
        }
        return out
    }
}
