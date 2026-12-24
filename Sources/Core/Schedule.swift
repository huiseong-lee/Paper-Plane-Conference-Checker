import Foundation

/// Builds the list of editions and compares it before and after an update.
enum Schedule {
    /// Combines ccf data, estimates and user edits.
    static func build(yaml: [Conf: String], confs: [ConfInfo] = ConfInfo.builtin, overrides: [String: Date] = [:],
                      now: Date, local: TimeZone = .current) -> [Edition] {
        confs.flatMap { info in
            if let dates = info.manual { return [manual(info.conf, dates, local: local)] }
            var editions = CCF.editions(info.conf, yaml: yaml[info.conf] ?? "", local: local)
            addEstimate(&editions, period: info.period, now: now)
            return editions
        }
        .map { finish($0, overrides: overrides) }
        .sorted { ($0.conf.rawValue, $0.year) < ($1.conf.rawValue, $1.year) }
    }

    /// Edition for a manually entered conference.
    private static func manual(_ conf: Conf, _ d: ManualDates, local: TimeZone) -> Edition {
        let rows: [(Kind, String)] = [(.abstract, d.abstract), (.paper, d.paper), (.decision, d.decision), (.opening, d.opening)]
        return Edition(conf: conf, year: d.year, dateText: "", place: d.place, link: URL(string: d.link), milestones: rows.compactMap { kind, text in
            Milestone(conf: conf, year: d.year, kind: kind, text: text, zone: d.zone, local: local)
        })
    }

    /// Fills the gaps of the edition of the same year, or adds the edition if there is none.
    private static func merge(_ extra: Edition, into editions: inout [Edition]) {
        guard let i = editions.firstIndex(where: { $0.year == extra.year }) else { return editions.append(extra) }
        editions[i].addMissing(extra.milestones)
        if editions[i].place.isEmpty { editions[i].place = extra.place }
    }

    /// If the next deadline is not announced yet, estimates it by moving the last edition to the same weekday.
    private static func addEstimate(_ editions: inout [Edition], period: Int, now: Date) {
        guard !editions.contains(where: { $0.papers.contains { $0.date > now } }),
              let last = editions.filter({ !$0.papers.isEmpty }).max(by: { $0.year < $1.year }) else { return }
        for step in 1...6 {
            let years = step * min(max(period, 1), 10)
            let shifted = last.milestones.filter(\.kind.isSubmission).map { m -> Milestone in
                var m = m
                m.year += years
                m.date = When.shift(m.date, days: years * 364, zone: m.zone)
                m.certainty = .estimated
                m.note = "Not announced yet. Estimated from the \(last.name) schedule."
                return m
            }
            let next = Edition(conf: last.conf, year: last.year + years, dateText: "", place: "", link: last.link, milestones: shifted)
            if next.papers.contains(where: { $0.date > now }) { return merge(next, into: &editions) }
        }
    }

    /// Numbers the rounds if there are several, applies the user's own dates and sorts.
    private static func finish(_ edition: Edition, overrides: [String: Date]) -> Edition {
        var edition = edition
        let hasRounds = edition.milestones.contains { $0.round > 1 }
        for i in edition.milestones.indices {
            let m = edition.milestones[i]
            if hasRounds, m.kind != .opening { edition.milestones[i].label += " R\(m.round)" }
            if let date = overrides[m.id] {
                edition.milestones[i].date = date
                edition.milestones[i].certainty = .edited
            }
        }
        edition.milestones.sort { $0.date < $1.date }
        return edition
    }

    /// Paper deadline shown in the menu bar.
    /// A chosen conference always shows its next deadline, even if it is hidden or estimated.
    static func menuMilestone(_ editions: [Edition], user: UserData, now: Date) -> Milestone? {
        editions.flatMap(\.milestones).filter { m in
            guard m.kind == .paper, m.date > now else { return false }
            if let pick = user.menuConf { return m.conf == pick }
            return !user.hidden.contains(m.conf) && user.shows(m)
        }.earliest
    }

    /// "ICML 30d 5h"
    static func menuTitle(_ m: Milestone, now: Date, local: TimeZone = .current) -> String {
        "\(m.conf.name) \(When.timeLeft(m, now: now, local: local))"
    }

    /// Upcoming deadlines that were moved or newly confirmed by an update.
    static func changes(from old: [Edition], to new: [Edition], now: Date) -> [String] {
        let before = Dictionary(old.flatMap(\.milestones).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return new.flatMap(\.milestones).compactMap { m in
            guard m.date > now, m.certainty != .estimated, m.certainty != .edited else { return nil }
            guard let b = before[m.id] else { return m.kind.isSubmission ? "\(m.title) announced" : nil }
            if b.certainty == .estimated { return "\(m.title) confirmed" }
            return b.date != m.date && b.certainty != .edited ? "\(m.title) date changed" : nil
        }
    }
}
