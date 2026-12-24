import Foundation

enum Kind: String, Codable, CaseIterable {
    case abstract, paper, rebuttal, decision, opening

    var label: String {
        switch self {
        case .abstract: "Abstract Submission"
        case .paper: "Paper Submission"
        case .rebuttal: "Rebuttal Submission"
        case .decision: "Final Decisions"
        case .opening: "Conference Opening"
        }
    }
    /// Dates announced without a time.
    var dateOnly: Bool { self == .decision || self == .opening }
    /// Deadlines for submitting a new paper.
    var isSubmission: Bool { self == .abstract || self == .paper }
}

enum Certainty: String { case confirmed, estimated, edited }

struct Milestone: Identifiable, Equatable {
    var conf: Conf
    var year: Int
    var round = 1             // Starts at 1
    var kind: Kind
    var label: String
    var date: Date
    var zone: String          // Announced time zone, such as "AoE" or "UTC-8"
    var certainty = Certainty.confirmed
    var note: String?

    var id: String {
        "\(conf.rawValue)-\(year)-\(kind.rawValue)" + (round > 1 ? "-r\(round)" : "")
    }
    var title: String { "\(conf.name) \(year) \(label)" }
}

extension Milestone {
    /// Creates a milestone from an announced date, or nil if the date is missing or not decided yet.
    init?(conf: Conf, year: Int, round: Int = 1, kind: Kind, text: String, zone: String, local: TimeZone) {
        guard let date = kind.dateOnly ? When.parseDay(text, local: local) : When.parse(text, zone: zone) else { return nil }
        self.init(conf: conf, year: year, round: round, kind: kind, label: kind.label, date: date, zone: When.zoneName(zone))
    }
}

extension Sequence where Element == Milestone {
    var earliest: Milestone? { self.min { $0.date < $1.date } }
}

struct Edition: Identifiable, Equatable {
    var conf: Conf
    var year: Int
    var dateText: String
    var place: String
    var link: URL?
    var milestones: [Milestone]
    var id: String { "\(conf.rawValue)-\(year)" }
    var name: String { "\(conf.name) \(year)" }
    var papers: [Milestone] { milestones.filter { $0.kind == .paper } }

    /// Adds only the milestones that are not listed yet.
    mutating func addMissing(_ more: [Milestone]) {
        let known = Set(milestones.map(\.id))
        milestones += more.filter { !known.contains($0.id) }
    }
}
