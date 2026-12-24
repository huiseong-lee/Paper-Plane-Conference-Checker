import Foundation

/// Conference dates from ccf-deadlines. Downloads are cached on disk, and the copies in the app are used until then.
@MainActor
final class DateSource {
    private(set) var yaml: [Conf: String] = [:]
    private let cache: URL
    /// Reused for every download, because each new session adds memory that isn't fully given back.
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 60      // The request timeout restarts with every byte, so a very slow server needs this one
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    init(cache: URL) {
        self.cache = cache
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
    }

    private func cacheFile(_ conf: Conf) -> URL { cache.appendingPathComponent("\(conf.rawValue).yml") }

    func loadSaved(_ conf: Conf) {
        let bundled = Bundle.main.url(forResource: conf.rawValue, withExtension: "yml", subdirectory: "seed")
        yaml[conf] = [cacheFile(conf), bundled].compactMap { $0 }.lazy.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.first
    }

    /// Downloads and caches dates. Returns the conferences that failed.
    func download(_ infos: [ConfInfo]) async -> [ConfInfo] {
        let fetched = await withTaskGroup(of: (Conf, String?).self) { [session] group in
            for info in infos { group.addTask { (info.conf, await Self.fetch(info.remoteURL, session)) } }
            var out: [Conf: String] = [:]
            for await (conf, text) in group { out[conf] = text }
            return out
        }
        for (conf, text) in fetched {
            yaml[conf] = text
            try? text.write(to: cacheFile(conf), atomically: true, encoding: .utf8)
        }
        return infos.filter { fetched[$0.conf] == nil }
    }

    /// Checks which conferences ccf-deadlines has now, and downloads only the files of new ones. Returns nil if the list couldn't be read.
    func updateCatalog(known: [Catalog.Row]) async -> [Catalog.Row]? {
        let url = URL(string: "https://api.github.com/repos/ccfddl/ccf-deadlines/git/trees/main:conference?recursive=1")
        guard let data = await Self.data(url, session), let paths = Catalog.paths(listing: data),
              paths.count > known.count / 2 else { return nil }      // A list that suddenly shrinks is more likely an error
        let new = paths.subtracting(known.map(\.path)).sorted().prefix(50)
        let found = await withTaskGroup(of: Catalog.Row?.self) { [session] group in
            for path in new { group.addTask { await Self.fetch(ConfInfo.remoteURL(path), session).flatMap { Catalog.row(path: path, yaml: $0) } } }
            var out: [Catalog.Row] = []
            for await row in group { if let row { out.append(row) } }
            return out
        }
        return known.filter { paths.contains($0.path) } + found.sorted { $0.path < $1.path }
    }

    private nonisolated static func data(_ url: URL?, _ session: URLSession) async -> Data? {
        guard let url, let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Returns nil unless the response really contains conference dates.
    private nonisolated static func fetch(_ url: URL?, _ session: URLSession) async -> String? {
        guard let data = await data(url, session), let text = String(data: data, encoding: .utf8), !CCF.parse(text).isEmpty else { return nil }
        return text
    }
}
