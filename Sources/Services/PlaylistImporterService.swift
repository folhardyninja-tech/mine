import Foundation

actor PlaylistImporterService {
    static let shared = PlaylistImporterService()

    func importFromURL(_ urlString: String) async throws -> Playlist {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw URLError(.badURL)
        }
        let (data, _) = try await URLSession.shared.data(from: url)
        let html = String(data: data, encoding: .utf8) ?? ""
        let pageTitle = extractMeta(property: "og:title", in: html) ?? "Imported Playlist"

        // FILL: For full Spotify track lists beyond public OG/embed metadata, wire Spotify partner token auth here.
        let candidates = extractEmbedTitles(from: html)
        var matchedTracks: [Track] = []
        for q in candidates.prefix(25) {
            if let hit = try? await InnerTubeClient.shared.search(query: q, filter: .songs).first {
                matchedTracks.append(hit)
            }
        }
        return Playlist(
            id: UUID().uuidString,
            name: pageTitle,
            description: "Imported from \(url.host ?? "link")",
            tracks: matchedTracks
        )
    }

    private func extractMeta(property: String, in html: String) -> String? {
        let pattern = #"<meta[^>]+property="\#(property)"[^>]+content="([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return String(html[range])
    }

    private func extractEmbedTitles(from html: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #""title":"([^"]{3,80})""#) else {
            return []
        }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
        var seen = Set<String>()
        return matches.compactMap { m in
            guard let r = Range(m.range(at: 1), in: html) else { return nil }
            let val = String(html[r])
            return seen.insert(val).inserted ? val : nil
        }
    }
}
