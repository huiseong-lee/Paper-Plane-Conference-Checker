import Foundation

/// Conference identifier. Names and other details live in `ConfInfo` and are looked up through `registry`.
struct Conf: RawRepresentable, Codable, Hashable, Identifiable {
    let rawValue: String          // Used as the storage key, cache file name and milestone id prefix
    var id: String { rawValue }
    init(rawValue: String) { self.rawValue = rawValue }
    private init(_ s: String) { rawValue = s }

    static let icml = Conf("icml"), siggraph = Conf("siggraph"), siggraphasia = Conf("siggraphasia"), iccv = Conf("iccv"), eccv = Conf("eccv")
    static let sgp = Conf("sgp"), neurips = Conf("neurips"), iclr = Conf("iclr"), cvpr = Conf("cvpr"), aaai = Conf("aaai")

    /// Change only on the main thread.
    static var registry: [Conf: ConfInfo] = index(ConfInfo.builtin)
    static func index(_ infos: [ConfInfo]) -> [Conf: ConfInfo] { Dictionary(infos.map { ($0.conf, $0) }, uniquingKeysWith: { a, _ in a }) }

    var name: String { Conf.registry[self]?.name ?? rawValue }
    var fullName: String { Conf.registry[self]?.fullName ?? "" }
}

/// A category the user can create and edit.
struct Category: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var color: Int                // Index into Theme.palette
    var displayName: String { name.ifEmpty("Untitled") }

    static let defaults = [Category(id: "ml", name: "AI / ML", color: 0), Category(id: "vision", name: "Vision", color: 1),
                           Category(id: "graphics", name: "Graphics", color: 2)]
}

/// Dates of a manually entered conference, as "yyyy-MM-dd HH:mm:ss" strings in the announced time zone. Empty means not set.
struct ManualDates: Codable, Equatable {
    var year: Int
    var link = "", place = "", zone = "AoE"
    var abstract = "", paper = "", decision = "", opening = ""
}

struct ConfInfo: Codable, Identifiable, Equatable {
    var conf: Conf
    var name: String
    var fullName: String
    var category: String?         // Category.id
    var path: String?             // Path in ccf-deadlines; nil for manually entered conferences
    var period = 1                // Years between editions
    var manual: ManualDates?
    var id: String { conf.rawValue }

    var remoteURL: URL? { path.flatMap(Self.remoteURL) }
    static func remoteURL(_ path: String) -> URL? { URL(string: "https://raw.githubusercontent.com/ccfddl/ccf-deadlines/main/conference/\(path)") }

    /// A new conference with dates entered by the user.
    static func custom(name: String, category: String?) -> ConfInfo {
        ConfInfo(conf: Conf(rawValue: "my-" + UUID().uuidString.prefix(8).lowercased()), name: name, fullName: "",
                 category: category, path: nil, manual: ManualDates(year: Date.currentYear + 1))
    }

    static let builtin = [
        ConfInfo(conf: .icml, name: "ICML", fullName: "International Conference on Machine Learning", category: "ml", path: "AI/icml.yml"),
        ConfInfo(conf: .siggraph, name: "SIGGRAPH", fullName: "ACM SIGGRAPH Conference", category: "graphics", path: "CG/sig.yml"),
        ConfInfo(conf: .siggraphasia, name: "SIGGRAPH Asia", fullName: "ACM SIGGRAPH Conference in Asia", category: "graphics", path: "CG/siga.yml"),
        ConfInfo(conf: .iccv, name: "ICCV", fullName: "International Conference on Computer Vision", category: "vision", path: "AI/iccv.yml", period: 2),
        ConfInfo(conf: .eccv, name: "ECCV", fullName: "European Conference on Computer Vision", category: "vision", path: "AI/eccv.yml", period: 2),
        ConfInfo(conf: .sgp, name: "SGP", fullName: "Eurographics Symposium on Geometry Processing", category: "graphics", path: "CG/sgp.yml"),
        ConfInfo(conf: .neurips, name: "NeurIPS", fullName: "Conference on Neural Information Processing Systems", category: "ml", path: "AI/nips.yml"),
        ConfInfo(conf: .iclr, name: "ICLR", fullName: "International Conference on Learning Representations", category: "ml", path: "AI/iclr.yml"),
        ConfInfo(conf: .cvpr, name: "CVPR", fullName: "Conference on Computer Vision and Pattern Recognition", category: "vision", path: "AI/cvpr.yml"),
        ConfInfo(conf: .aaai, name: "AAAI", fullName: "AAAI Conference on Artificial Intelligence", category: "ml", path: "AI/aaai.yml"),
    ]
}
