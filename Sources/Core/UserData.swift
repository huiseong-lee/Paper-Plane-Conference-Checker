import Foundation

enum PaperStatus: String, Codable, CaseIterable, Identifiable {
    case idea, experimenting, writing, submitted, rebuttal, accepted, rejected
    var id: String { rawValue }
    var label: String {
        switch self {
        case .idea: "Idea"
        case .experimenting: "Experiments"
        case .writing: "Writing"
        case .submitted: "Submitted"
        case .rebuttal: "Rebuttal"
        case .accepted: "Accepted"
        case .rejected: "Rejected"
        }
    }
    /// Whether a date matters to a paper at this stage: submission deadlines before it is submitted, review dates after.
    func tracks(_ kind: Kind) -> Bool {
        switch self {
        case .idea, .experimenting, .writing: kind.isSubmission
        case .submitted, .rebuttal: !kind.isSubmission
        case .accepted: kind == .opening
        case .rejected: false
        }
    }
}

struct PaperTask: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false
}

struct Paper: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    var conf: Conf = .icml
    var year = 2027
    var round = 1
    var status: PaperStatus = .idea
    var memo = ""
    var tasks: [PaperTask] = []
}

struct UserData: Codable, Equatable {
    /// Days before a deadline that can be chosen for reminders. 0 means 3 hours before.
    static let reminderDays = [30, 14, 7, 3, 1, 0]

    var papers: [Paper] = []
    var hidden: Set<Conf> = []
    var starred: Set<Conf> = []
    var overrides: [String: Date] = [:]          // Dates edited by the user, by milestone id
    var notify = false
    var notifyDays = Set(reminderDays)
    var showEstimated = true
    var menuConf: Conf?                          // Conference shown in the menu bar; nil means the nearest deadline
    var confs = ConfInfo.builtin
    var categories = Category.defaults

    init() {}

    /// Files from earlier versions may lack some keys, which then keep their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, or fallback: T) throws -> T { try c.decodeIfPresent(T.self, forKey: key) ?? fallback }
        papers = try read(.papers, or: papers)
        hidden = try read(.hidden, or: hidden)
        starred = try read(.starred, or: starred)
        overrides = try read(.overrides, or: overrides).filter { When.plausible.contains($0.value) }
        notify = try read(.notify, or: notify)
        notifyDays = try read(.notifyDays, or: notifyDays).intersection(Self.reminderDays)
        showEstimated = try read(.showEstimated, or: showEstimated)
        menuConf = try c.decodeIfPresent(Conf.self, forKey: .menuConf)
        confs = try read(.confs, or: confs)
        categories = try read(.categories, or: categories)
    }

    /// Follows the "Estimated dates" setting.
    func shows(_ m: Milestone) -> Bool { showEstimated || m.certainty != .estimated }

    func category(of conf: Conf) -> Category? { confs[id: conf.id]?.category.flatMap { categories[id: $0] } }

    /// A conference with papers attached can't be removed.
    func canRemove(_ conf: Conf) -> Bool { !papers.contains { $0.conf == conf } }

    mutating func remove(_ conf: Conf) {
        guard canRemove(conf) else { return }
        confs[id: conf.id] = nil
        hidden.remove(conf)
        starred.remove(conf)
        if menuConf == conf { menuConf = nil }
        clearOverrides(conf)
    }

    /// Forgets the edited dates of a conference. Ids look like "icml-2027-paper", so "-2" is where the year starts.
    mutating func clearOverrides(_ conf: Conf) { overrides = overrides.filter { !$0.key.hasPrefix(conf.rawValue + "-2") } }

    /// Adds a category in the least used color. Does nothing if it already exists.
    mutating func addCategory(id: String = UUID().uuidString, name: String, colors: Int) {
        guard categories[id: id] == nil else { return }
        func uses(_ color: Int) -> Int { categories.filter { $0.color == color }.count }
        let color = (0..<colors).min { uses($0) < uses($1) } ?? 0
        categories.append(Category(id: id, name: name, color: color))
    }

    mutating func remove(category id: String) {
        categories[id: id] = nil
        for i in confs.indices where confs[i].category == id { confs[i].category = nil }
    }
}
