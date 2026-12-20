import Foundation

actor StreamCacheManager {
    static let shared = StreamCacheManager()
    private let maxCacheBytes: Int64 = 350 * 1024 * 1024

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 120
        return URLSession(configuration: cfg)
    }()

    func cachedFileURL(for trackId: String, ext: String, sourceTag: String) -> URL? {
        let safeId = trackId.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        let safeTag = sourceTag.filter { $0.isLetter || $0.isNumber }
        let url = PersistenceStore.streamCacheDirectory
            .appendingPathComponent("\(safeId)_\(safeTag).\(ext)")
        guard FileManager.default.fileExists(atPath: url.path),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64, size > 16_384 else {
            return nil
        }
        return url
    }

    func fetchToCache(trackId: String, info: StreamInfo) async throws -> URL {
        let ext = info.fileExtension.isEmpty ? "m4a" : info.fileExtension
        let tag = info.isLossless ? "lossless" : "\(max(48, info.bitrate / 1000))k"
        if let existing = cachedFileURL(for: trackId, ext: ext, sourceTag: tag) {
            return existing
        }

        let safeId = trackId.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        let dst = PersistenceStore.streamCacheDirectory
            .appendingPathComponent("\(safeId)_\(tag).\(ext)")

        var req = URLRequest(url: info.url)
        req.setValue("com.google.ios.youtubemusic/7.27.52 (iPhone; U; CPU iOS 26_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")

        let (tmpURL, response) = try await session.download(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            try? FileManager.default.removeItem(at: tmpURL)
            throw URLError(.badServerResponse)
        }
        let attrs = try FileManager.default.attributesOfItem(atPath: tmpURL.path)
        let size = (attrs[.size] as? Int64) ?? 0
        guard size > 16_384 else {
            try? FileManager.default.removeItem(at: tmpURL)
            throw URLError(.cannotDecodeContentData)
        }

        try? FileManager.default.removeItem(at: dst)
        try FileManager.default.moveItem(at: tmpURL, to: dst)
        pruneIfNeeded()
        return dst
    }

    private func pruneIfNeeded() {
        let fm = FileManager.default
        let dir = PersistenceStore.streamCacheDirectory
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return }

        var entries: [(URL, Int64, Date)] = urls.compactMap { url in
            guard let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { return nil }
            return (url, Int64(vals.fileSize ?? 0), vals.contentModificationDate ?? .distantPast)
        }
        var total = entries.reduce(Int64(0)) { $0 + $1.1 }
        if total <= maxCacheBytes { return }

        entries.sort { $0.2 < $1.2 }
        for (url, size, _) in entries {
            try? fm.removeItem(at: url)
            total -= size
            if total <= maxCacheBytes * 3 / 4 { break }
        }
    }
}
