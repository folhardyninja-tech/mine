import Foundation

actor LyricsService {
    static let shared = LyricsService()

    func fetchLyrics(for track: Track, preferred: LyricsProvider = .lrclib) async -> LyricsResult? {
        var order: [LyricsProvider] = [preferred, .lrclib, .simpMusic, .kugou, .youtube]
        var seen = Set<LyricsProvider>()
        order = order.filter { seen.insert($0).inserted }

        for provider in order {
            switch provider {
            case .lrclib:
                if let res = try? await fetchLRCLib(track: track) { return res }
            case .simpMusic:
                if let res = try? await fetchSimpMusic(videoId: track.id) { return res }
            case .kugou, .youtube, .voxtrona:
                continue // FILL: add KuGou hash lookup / YouTube timedtext parser when needed.
            }
        }
        return nil
    }

    private func fetchLRCLib(track: Track) async throws -> LyricsResult? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        comps?.queryItems = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        guard let url = comps?.url else { return nil }
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let synced = obj["syncedLyrics"] as? String, !synced.isEmpty {
            return LyricsResult(provider: .lrclib, lines: parseLRC(synced), isSynced: true)
        }
        if let plain = obj["plainLyrics"] as? String, !plain.isEmpty {
            let lines = plain.components(separatedBy: .newlines).map { LyricsLine(timestamp: 0, text: $0) }
            return LyricsResult(provider: .lrclib, lines: lines, isSynced: false)
        }
        return nil
    }

    private func fetchSimpMusic(videoId: String) async throws -> LyricsResult? {
        guard let url = URL(string: "https://api-lyrics.simpmusic.org/v1/\(videoId)") else { return nil }
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["data"] as? [[String: Any]],
              let first = list.first else { return nil }
        if let synced = first["syncedLyrics"] as? String, !synced.isEmpty {
            return LyricsResult(provider: .simpMusic, lines: parseLRC(synced), isSynced: true)
        }
        return nil
    }

    private func parseLRC(_ raw: String) -> [LyricsLine] {
        guard let regex = try? NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\](.*)"#) else {
            return raw.components(separatedBy: .newlines).map { LyricsLine(timestamp: 0, text: $0) }
        }
        return raw.components(separatedBy: .newlines).compactMap { line in
            let range = NSRange(line.startIndex..., in: line)
            guard let m = regex.firstMatch(in: line, range: range),
                  let mr = Range(m.range(at: 1), in: line),
                  let sr = Range(m.range(at: 2), in: line),
                  let tr = Range(m.range(at: 3), in: line),
                  let mins = Double(line[mr]),
                  let secs = Double(line[sr]) else { return nil }
            let text = line[tr].trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : LyricsLine(timestamp: mins * 60 + secs, text: text)
        }
    }
}

actor SponsorBlockClient {
    static let shared = SponsorBlockClient()

    func fetchSegments(videoId: String) async -> [SponsorSegment] {
        var comps = URLComponents(string: "https://api.sponsor.ajay.app/api/skipSegments")
        comps?.queryItems = [
            URLQueryItem(name: "videoID", value: videoId),
            URLQueryItem(name: "categories", value: #"["music_offtopic","intro","outro"]"#)
        ]
        guard let url = comps?.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return arr.compactMap { item in
            guard let seg = item["segment"] as? [Double], seg.count == 2,
                  let uuid = item["UUID"] as? String,
                  let cat = item["category"] as? String else { return nil }
            return SponsorSegment(id: uuid, start: seg[0], end: seg[1], category: cat)
        }
    }
}
