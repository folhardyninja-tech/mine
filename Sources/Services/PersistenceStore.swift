import Foundation
import Observation

@MainActor
@Observable
final class PersistenceStore {
    var favorites: [Track] = []
    var playlists: [Playlist] = []
    var history: [Track] = []
    var searchHistory: [String] = []
    var downloads: [DownloadItem] = []
    var stats: ListeningStats = ListeningStats()
    var streamingQuality: AudioQuality = .auto
    var sponsorBlockEnabled: Bool = true
    var activeCollabId: String = "vanilla"
    var selectedIcon: AppIconVariant = .primary
    var lyricsOffsetSeconds: Double = 0.0
    var primaryLyricsProvider: LyricsProvider = .lrclib
    var userCookie: String = ""

    private let storeURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    struct Snapshot: Codable {
        var favorites: [Track]
        var playlists: [Playlist]
        var history: [Track]
        var searchHistory: [String]
        var downloads: [DownloadItem]
        var stats: ListeningStats
        var streamingQuality: AudioQuality
        var sponsorBlockEnabled: Bool
        var activeCollabId: String
        var selectedIconRaw: String
        var lyricsOffsetSeconds: Double
        var primaryLyricsProvider: LyricsProvider
        var userCookie: String
    }

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoxtronaData", isDirectory: true)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        self.storeURL = support.appendingPathComponent("state.json")
        load()
    }

    nonisolated static var downloadsDirectory: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoxtronaDownloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let snap = try? decoder.decode(Snapshot.self, from: data) else {
            return
        }
        favorites = snap.favorites
        playlists = snap.playlists
        history = snap.history
        searchHistory = snap.searchHistory
        downloads = snap.downloads
        stats = snap.stats
        streamingQuality = snap.streamingQuality
        sponsorBlockEnabled = snap.sponsorBlockEnabled
        activeCollabId = snap.activeCollabId
        selectedIcon = AppIconVariant(rawValue: snap.selectedIconRaw) ?? .primary
        lyricsOffsetSeconds = snap.lyricsOffsetSeconds
        primaryLyricsProvider = snap.primaryLyricsProvider
        userCookie = snap.userCookie
    }

    func save() {
        let snap = Snapshot(
            favorites: favorites,
            playlists: playlists,
            history: history,
            searchHistory: searchHistory,
            downloads: downloads,
            stats: stats,
            streamingQuality: streamingQuality,
            sponsorBlockEnabled: sponsorBlockEnabled,
            activeCollabId: activeCollabId,
            selectedIconRaw: selectedIcon.rawValue,
            lyricsOffsetSeconds: lyricsOffsetSeconds,
            primaryLyricsProvider: primaryLyricsProvider,
            userCookie: userCookie
        )
        if let data = try? encoder.encode(snap) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }

    func isFavorite(_ track: Track) -> Bool {
        favorites.contains(where: { $0.id == track.id })
    }

    func toggleFavorite(_ track: Track) {
        if let idx = favorites.firstIndex(where: { $0.id == track.id }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(track, at: 0)
        }
        save()
    }

    func recordPlay(_ track: Track) {
        var entry = track
        entry.lastPlayedAt = Date()
        history.removeAll(where: { $0.id == track.id })
        history.insert(entry, at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
        stats.totalPlays += 1
        stats.totalSeconds += max(0, track.duration)
        stats.artistPlayCounts[track.artist, default: 0] += 1
        stats.trackPlayCounts[track.id, default: 0] += 1
        save()
    }

    func addSearchHistory(_ term: String) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchHistory.removeAll(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame })
        searchHistory.insert(trimmed, at: 0)
        if searchHistory.count > 20 { searchHistory = Array(searchHistory.prefix(20)) }
        save()
    }

    func createPlaylist(name: String, description: String = "", collaborative: Bool = false) -> Playlist {
        let pl = Playlist(
            id: UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "New Playlist" : name,
            description: description,
            tracks: [],
            isCollaborative: collaborative,
            inviteCode: collaborative ? String(UUID().uuidString.prefix(8)) : nil
        )
        playlists.insert(pl, at: 0)
        save()
        return pl
    }

    func addTrack(_ track: Track, to playlistId: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        if !playlists[idx].tracks.contains(where: { $0.id == track.id }) {
            playlists[idx].tracks.append(track)
            playlists[idx].updatedAt = Date()
            save()
        }
    }

    func isDownloaded(_ trackId: String) -> DownloadItem? {
        downloads.first(where: { $0.id == trackId })
    }

    func registerDownload(_ item: DownloadItem) {
        downloads.removeAll(where: { $0.id == item.id })
        downloads.insert(item, at: 0)
        save()
    }

    func removeDownload(_ trackId: String) {
        guard let item = downloads.first(where: { $0.id == trackId }) else { return }
        let audioURL = Self.downloadsDirectory.appendingPathComponent(item.audioFileName)
        try? FileManager.default.removeItem(at: audioURL)
        downloads.removeAll(where: { $0.id == trackId })
        save()
    }
}
