import Foundation

/// A ready-made category. Choosing one creates a `Category` with the same id, which also filters the catalog.
struct Topic: Identifiable {
    let id: String, name: String

    static let all = [
        Topic(id: "ml", name: "AI / ML"), Topic(id: "vision", name: "Vision"), Topic(id: "graphics", name: "Graphics"), Topic(id: "nlp", name: "NLP"),
        Topic(id: "robotics", name: "Robotics"), Topic(id: "speech", name: "Speech & Signal"), Topic(id: "multimedia", name: "Multimedia"),
        Topic(id: "visualization", name: "Visualization"), Topic(id: "hci", name: "HCI"), Topic(id: "data", name: "Data & Web"),
        Topic(id: "security", name: "Security"), Topic(id: "systems", name: "Systems & Architecture"), Topic(id: "networks", name: "Networks"),
        Topic(id: "software", name: "Software & PL"), Topic(id: "theory", name: "Theory"), Topic(id: "bio", name: "Bio & Medical"),
        Topic(id: "other", name: "Interdisciplinary"),
    ]
    static func find(_ id: String) -> Topic? { all.first { $0.id == id } }
}

/// A conference from the full ccf-deadlines list.
struct CatalogEntry: Identifiable, Equatable {
    let info: ConfInfo
    let topics: [String]          // Topic ids; the first is the main one
    var id: String { info.id }
}

/// The searchable list. It starts from Resources/catalog.json (made by Tools/catalog.py) and follows the files on ccf-deadlines.
enum Catalog {
    struct Row: Codable, Equatable {
        let name, full, path: String
        let period: Int
        let topics: [String]

        /// "AI/acl.yml" becomes "AI-acl".
        var conf: Conf { Conf(rawValue: path.replacingOccurrences(of: ".yml", with: "").replacingOccurrences(of: "/", with: "-")) }
    }

    static func rows(_ data: Data?) -> [Row] { data.flatMap { try? JSONDecoder().decode([Row].self, from: $0) } ?? [] }

    static func entries(_ rows: [Row]) -> [CatalogEntry] {
        let builtin = Dictionary(uniqueKeysWithValues: ConfInfo.builtin.map { ($0.path!, $0) })
        return rows.map { row in
            var info = builtin[row.path] ?? ConfInfo(conf: row.conf, name: row.name, fullName: row.full, path: row.path, period: row.period)
            info.category = nil
            return CatalogEntry(info: info, topics: row.topics)
        }.sorted { $0.info.name.localizedStandardCompare($1.info.name) == .orderedAscending }
    }

    // MARK: Updates

    /// Adds the conferences found by updates to the ones in the app, whose names and topics were checked by hand.
    static func combine(_ bundled: [Row], found: [Row]) -> [Row] {
        let paths = Set(bundled.map(\.path))
        return bundled + found.filter { !paths.contains($0.path) }
    }

    /// Conference files in GitHub's listing of the folder, such as "AI/acl.yml". Returns nil if the listing is damaged or incomplete.
    static func paths(listing: Data) -> Set<String>? {
        struct Listing: Decodable {
            struct File: Decodable { let path: String }
            let tree: [File], truncated: Bool
        }
        guard let l = try? JSONDecoder().decode(Listing.self, from: listing), !l.truncated else { return nil }
        // The path becomes part of a file name, so only plain names are accepted
        return Set(l.tree.map(\.path).filter { $0.range(of: #"^[A-Za-z]+/[A-Za-z0-9&+_-][A-Za-z0-9&+_.-]*\.yml$"#, options: .regularExpression) != nil })
    }

    /// Describes a new conference from its file. Its topic follows from the folder.
    static func row(path: String, yaml: String) -> Row? {
        let years = Set(CCF.parse(yaml).map(\.year)).sorted(), gaps = zip(years, years.dropFirst()).map { $1 - $0 }.suffix(3)
        guard !years.isEmpty, let name = CCF.header("title", in: yaml), !name.isEmpty else { return nil }
        let topics = ["AI": "ml", "CG": "graphics", "DB": "data", "DS": "systems", "NW": "networks", "SC": "security", "SE": "software", "HI": "hci", "CT": "theory"]
        return Row(name: name, full: CCF.header("description", in: yaml) ?? "", path: path, period: (gaps.min() ?? 1) >= 2 ? 2 : 1,
                   topics: [topics[String(path.prefix { $0 != "/" })] ?? "other"])
    }

    /// Conferences in a category. User-made categories have no criteria, so they return everything.
    static func filter(_ all: [CatalogEntry], category: String?) -> [CatalogEntry] {
        guard let topic = category.flatMap(Topic.find) else { return all }
        return all.filter { $0.topics.contains(topic.id) }
    }

    /// Ranked by exact name, name prefix, name match, then full name match.
    static func search(_ all: [CatalogEntry], _ query: String) -> [CatalogEntry] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty else { return all }
        func rank(_ info: ConfInfo) -> Int? {
            let name = info.name.lowercased()
            if name == q { return 0 }
            if name.hasPrefix(q) { return 1 }
            if name.contains(q) { return 2 }
            return info.fullName.lowercased().contains(q) ? 3 : nil
        }
        let ranked = all.map { (rank: rank($0.info), entry: $0) }
        return (0...3).flatMap { r in ranked.filter { $0.rank == r }.map(\.entry) }
    }
}
