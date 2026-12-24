import Foundation

/// Small parser for the ccf-deadlines file layout only, so no YAML library is needed.
enum CCF {
    struct RawEdition {
        var year = 0
        var link = "", zone = "AoE", date = "", place = ""
        var timeline: [[String: String]] = []
    }

    static func parse(_ yaml: String) -> [RawEdition] {
        var out: [RawEdition] = []
        for rawLine in yaml.components(separatedBy: .newlines) {
            var line = rawLine.trimmed
            if line.isEmpty || line.hasPrefix("#") { continue }
            let isItem = line.hasPrefix("- ")
            if isItem { line = String(line.dropFirst(2)).trimmed }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon])
            let value = clean(String(line[line.index(after: colon)...]))
            if key == "year", isItem {
                out.append(RawEdition(year: Int(value) ?? 0))
                continue
            }
            guard let last = out.indices.last else { continue }
            switch key {
            case "link": out[last].link = value
            case "timezone": out[last].zone = value
            case "date": out[last].date = value
            case "place": out[last].place = value
            case "abstract_deadline", "deadline", "rebuttal_deadline", "decision_deadline", "comment":
                if isItem || out[last].timeline.isEmpty { out[last].timeline.append([:]) }
                out[last].timeline[out[last].timeline.count - 1][key] = value
            default: break
            }
        }
        return out.filter { (2000...2100).contains($0.year) }
    }

    /// A value from the top of the file, such as "title" or "description".
    static func header(_ key: String, in yaml: String) -> String? {
        for line in yaml.components(separatedBy: .newlines) {
            let l = line.trimmed, text = l.hasPrefix("- ") ? String(l.dropFirst(2)).trimmed : l
            if text.hasPrefix("confs:") { return nil }
            if text.hasPrefix(key + ":") { return clean(String(text.dropFirst(key.count + 1))) }
        }
        return nil
    }

    private static func clean(_ s: String) -> String {
        let t = s.trimmed
        if let q = t.first, q == "'" || q == "\"" {
            let body = t.dropFirst()
            return String(body.prefix(upTo: body.lastIndex(of: q) ?? body.endIndex))
        }
        if let r = t.range(of: " #") { return String(t[..<r.lowerBound]).trimmed }
        return t
    }

    private static let fields: [(key: String, kind: Kind)] = [
        ("abstract_deadline", .abstract), ("deadline", .paper), ("rebuttal_deadline", .rebuttal), ("decision_deadline", .decision),
    ]

    static func editions(_ conf: Conf, yaml: String, local: TimeZone) -> [Edition] {
        let listed = parse(yaml).map { raw in
            var milestones = raw.timeline.enumerated().flatMap { i, entry in
                fields.compactMap { key, kind in
                    entry[key].flatMap { Milestone(conf: conf, year: raw.year, round: i + 1, kind: kind, text: $0, zone: raw.zone, local: local) }
                }
            }
            if let day = When.opening(raw.date, year: raw.year, local: local) {
                milestones.append(Milestone(conf: conf, year: raw.year, kind: .opening, label: Kind.opening.label, date: day, zone: When.zoneName(raw.zone)))
            }
            return Edition(conf: conf, year: raw.year, dateText: raw.date, place: raw.place, link: URL(string: raw.link), milestones: milestones)
        }
        return listed.reduce(into: []) { out, next in
            guard let i = out.firstIndex(where: { $0.year == next.year }) else { return out.append(next) }
            // A year listed twice: count its dates as further rounds, so ids stay unique and no deadline is lost
            let rounds = out[i].milestones.map(\.round).max() ?? 0
            out[i].addMissing(next.milestones.map { m in
                var m = m
                if m.kind != .opening { m.round += rounds }
                return m
            })
        }
    }
}
