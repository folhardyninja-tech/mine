import Foundation
import SwiftUI

enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case home, explore, library, search
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return "Home"
        case .explore: return "Explore"
        case .library: return "Library"
        case .search: return "Search"
        }
    }
}

enum RepeatMode: String, Codable, CaseIterable, Sendable {
    case off, all, one
    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
    var systemImage: String {
        self == .one ? "repeat.1" : "repeat"
    }
}

enum AudioQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "Auto"
    case low = "Low · 48 kbps"
    case medium = "Medium · 128 kbps"
    case high = "High · 256 kbps"
    case lossless = "Lossless · Hi-Res"

    var id: String { rawValue }

    var maxBitrateKbps: Int {
        switch self {
        case .auto: return 256
        case .low: return 64
        case .medium: return 140
        case .high: return 320
        case .lossless: return 2500
        }
    }
}

enum LyricsProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case lrclib = "LRCLIB"
    case simpMusic = "SimpMusic"
    case kugou = "KuGou"
    case youtube = "YouTube"
    case voxtrona = "Voxtrona"
    var id: String { rawValue }
}

enum SearchFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"
    var id: String { rawValue }

    var innerTubeParams: String? {
        switch self {
        case .all: return nil
        case .songs: return "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D"
        case .albums: return "EgWKAQIYAWoKEAkQBRAKEAMQBA%3D%3D"
        case .artists: return "EgWKAQIgAWoKEAkQBRAKEAMQBA%3D%3D"
        case .playlists: return "EgWKAQIoAWoKEAkQBRAKEAMQBA%3D%3D"
        }
    }
}

struct Track: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var title: String
    var artist: String
    var artistId: String?
    var album: String?
    var albumId: String?
    var duration: TimeInterval
    var artworkURL: URL?
    var isLocal: Bool = false
    var localFileName: String?
    var isExplicit: Bool = false
    var formatLabel: String?
    var addedBy: String?
    var playCount: Int = 0
    var lastPlayedAt: Date?

    var formattedDuration: String {
        guard duration.isFinite, duration > 0 else { return "0:00" }
        let total = Int(duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct AlbumRef: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var title: String
    var artist: String
    var year: String?
    var artworkURL: URL?
    var tracks: [Track] = []
}

struct ArtistRef: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var name: String
    var subscribers: String?
    var artworkURL: URL?
    var isSubscribed: Bool = false
}

struct Playlist: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var name: String
    var description: String
    var artworkURL: URL?
    var localCoverAsset: String?
    var tracks: [Track]
    var isYouTube: Bool = false
    var isCollaborative: Bool = false
    var inviteCode: String?
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var inviteURL: URL? {
        guard isCollaborative else { return nil }
        let jct = inviteCode ?? id
        return URL(string: "https://music.youtube.com/playlist?list=\(id)&jct=\(jct)")
    }
}

struct HomeShelf: Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var subtitle: String?
    var items: [ShelfItem]
}

enum ShelfItem: Identifiable, Hashable, Sendable {
    case track(Track)
    case album(AlbumRef)
    case artist(ArtistRef)
    case playlist(Playlist)

    var id: String {
        switch self {
        case .track(let t): return "t_\(t.id)"
        case .album(let a): return "al_\(a.id)"
        case .artist(let ar): return "ar_\(ar.id)"
        case .playlist(let p): return "pl_\(p.id)"
        }
    }

    var title: String {
        switch self {
        case .track(let t): return t.title
        case .album(let a): return a.title
        case .artist(let ar): return ar.name
        case .playlist(let p): return p.name
        }
    }

    var subtitle: String {
        switch self {
        case .track(let t): return t.artist
        case .album(let a): return a.year.map { "\(a.artist) · \($0)" } ?? a.artist
        case .artist(let ar): return ar.subscribers ?? "Artist"
        case .playlist(let p): return p.description.isEmpty ? "\(p.tracks.count) songs" : p.description
        }
    }

    var artworkURL: URL? {
        switch self {
        case .track(let t): return t.artworkURL
        case .album(let a): return a.artworkURL
        case .artist(let ar): return ar.artworkURL
        case .playlist(let p): return p.artworkURL
        }
    }
}

struct SearchBundle: Sendable {
    var songs: [Track] = []
    var albums: [AlbumRef] = []
    var artists: [ArtistRef] = []
    var playlists: [Playlist] = []
}

struct LyricsLine: Identifiable, Hashable, Codable, Sendable {
    var id: UUID = UUID()
    var timestamp: TimeInterval
    var text: String
    var translation: String?
}

struct LyricsResult: Codable, Sendable {
    var provider: LyricsProvider
    var lines: [LyricsLine]
    var isSynced: Bool
}

struct SponsorSegment: Identifiable, Codable, Sendable {
    let id: String
    let start: TimeInterval
    let end: TimeInterval
    let category: String
}

struct StreamInfo: Sendable {
    let url: URL
    let mimeType: String
    let bitrate: Int
    let label: String
    let isHLS: Bool
}

enum EqualizerPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal = "Normal"
    case pop = "Pop"
    case rock = "Rock"
    case jazz = "Jazz"
    case classical = "Classical"
    case dance = "Dance"
    case hipHop = "Hip Hop"
    case folk = "Folk"
    case heavyMetal = "Heavy Metal"
    case custom = "Custom"

    var id: String { rawValue }
    static let frequencies: [Float] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

    var gains: [Float] {
        switch self {
        case .normal, .custom: return Array(repeating: 0, count: 10)
        case .pop: return [-1, 1.5, 3, 2, 0.5, -0.5, 1.5, 2.5, 2, 1]
        case .rock: return [4, 3, 1.5, -1, -1.5, 0.5, 2.5, 3.5, 3, 2]
        case .jazz: return [2.5, 2, 1, 1.5, -1, -1, 0, 1.5, 2.5, 3]
        case .classical: return [3, 2, 1, 0, 0, 0, -1, 1.5, 2.5, 3.5]
        case .dance: return [5, 4, 2, 0, -1, 1, 2.5, 3, 2, 1.5]
        case .hipHop: return [5.5, 4.5, 2, 0.5, -1, -0.5, 1.5, 2.5, 2, 1]
        case .folk: return [1.5, 1, 0.5, 1.5, 2, 1, 0.5, 1.5, 1, 0.5]
        case .heavyMetal: return [4.5, 3.5, 1, -2, -2.5, 0.5, 3, 4, 3.5, 2.5]
        }
    }
}

enum ReverbSpace: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case room = "Small Room"
    case hall = "Hall"
    case plate = "Plate"
    case cathedral = "Cathedral"
    var id: String { rawValue }
}

enum CrossfadeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case simple = "Crossfade"
    case automix = "Automix"
    var id: String { rawValue }
}

struct AudioConsoleState: Codable, Equatable, Sendable {
    var eqEnabled: Bool = false
    var preset: EqualizerPreset = .normal
    var bandGains: [Float] = EqualizerPreset.normal.gains
    var headroomDb: Float = 0.0
    var reverbSpace: ReverbSpace = .off
    var reverbMix: Float = 22.0
    var warmth: Float = 0.0
    var speed: Float = 1.0
    var pitchSemitones: Float = 0.0
    var rainVolume: Float = 0.0
    var vinylVolume: Float = 0.0
    var windVolume: Float = 0.0
    var crossfadeMode: CrossfadeMode = .off
    var crossfadeSeconds: Double = 4.0
    var skipSilence: Bool = false
    var volumeNormalization: Bool = true
}

struct CollabPack: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let assetName: String
    let primaryHex: String
    let secondaryHex: String
    let backgroundHex: String

    static let all: [CollabPack] = [
        CollabPack(id: "vanilla", name: "Voxtrona", subtitle: "Obsidian & Cyan", assetName: "collab_cover_vanilla", primaryHex: "#3FC8FE", secondaryHex: "#6D5EF5", backgroundHex: "#08090D"),
        CollabPack(id: "cyberpunk", name: "Night City", subtitle: "Neon Yellow & Magenta", assetName: "collab_cover_cyberpunk", primaryHex: "#FCEE0A", secondaryHex: "#FF0055", backgroundHex: "#0A0812"),
        CollabPack(id: "tron", name: "Grid", subtitle: "Electric Cyan & Amber", assetName: "collab_cover_tron", primaryHex: "#00E5FF", secondaryHex: "#FF6D00", backgroundHex: "#03090E"),
        CollabPack(id: "bleach", name: "Soul", subtitle: "Teal & Ember", assetName: "collab_cover_bleach", primaryHex: "#00D1B2", secondaryHex: "#FF8C42", backgroundHex: "#070B0E"),
        CollabPack(id: "dmc", name: "Crimson", subtitle: "Ruby & Steel", assetName: "collab_cover_dmc", primaryHex: "#E63946", secondaryHex: "#A8DADC", backgroundHex: "#0C0708"),
        CollabPack(id: "fgo", name: "Astral", subtitle: "Royal Blue & Gold", assetName: "collab_cover_fgo", primaryHex: "#4EA8DE", secondaryHex: "#FFD166", backgroundHex: "#060913"),
        CollabPack(id: "harrypotter", name: "Velvet", subtitle: "Gold & Burgundy", assetName: "collab_cover_harrypotter", primaryHex: "#E9C46A", secondaryHex: "#9B2226", backgroundHex: "#0D0807"),
        CollabPack(id: "lotm", name: "Crimson Fog", subtitle: "Silver & Violet", assetName: "collab_cover_lotm", primaryHex: "#C77DFF", secondaryHex: "#90E0EF", backgroundHex: "#08070E"),
        CollabPack(id: "riot", name: "Pulse", subtitle: "Coral & Indigo", assetName: "collab_cover_riot", primaryHex: "#FF5E7E", secondaryHex: "#5E60CE", backgroundHex: "#090710"),
        CollabPack(id: "transformers", name: "Alloy", subtitle: "Chrome Blue & Orange", assetName: "collab_cover_transformers", primaryHex: "#3A86FF", secondaryHex: "#FB5607", backgroundHex: "#07090F"),
    ]

    static func find(_ id: String) -> CollabPack {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

enum AppIconVariant: String, CaseIterable, Identifiable, Sendable {
    case primary = "Primary"
    case classic = "Classic"
    case clear = "Clear"
    case cyan = "Cyan"
    case ember = "Ember"
    case midnight = "Midnight"
    case silver = "Silver"
    case violet = "Violet"

    var id: String { rawValue }

    var alternateIconName: String? {
        self == .primary ? nil : "Icon\(rawValue)"
    }

    var previewColors: [Color] {
        switch self {
        case .primary: return [Color(hex: "#1A1A1D"), Color(hex: "#3FC8FE")]
        case .classic: return [Color(hex: "#0A0A0C"), Color(hex: "#FFFFFF")]
        case .clear: return [Color(hex: "#333A48"), Color(hex: "#D9E4F5")]
        case .cyan: return [Color(hex: "#042636"), Color(hex: "#00E5FF")]
        case .ember: return [Color(hex: "#2D0F07"), Color(hex: "#FF6B35")]
        case .midnight: return [Color(hex: "#02040C"), Color(hex: "#5B6CFF")]
        case .silver: return [Color(hex: "#2A2A2E"), Color(hex: "#C8CCD4")]
        case .violet: return [Color(hex: "#1B0C34"), Color(hex: "#B57BFF")]
        }
    }
}

struct DownloadItem: Identifiable, Codable, Sendable {
    let id: String
    var track: Track
    var audioFileName: String
    var lyricsFileName: String?
    var bytesTotal: Int64
    var downloadedAt: Date
}

struct ListeningStats: Codable, Sendable {
    var totalPlays: Int = 0
    var totalSeconds: TimeInterval = 0
    var artistPlayCounts: [String: Int] = [:]
    var trackPlayCounts: [String: Int] = [:]

    var earnedBadges: [String] {
        var out: [String] = ["Voxtrona Listener"]
        if totalPlays >= 5000 { out.append("Collector") }
        if totalPlays > 0 && (totalSeconds / Double(totalPlays)) >= 210 { out.append("Deep Diver") }
        if artistPlayCounts.count >= 40 { out.append("Explorer") }
        if artistPlayCounts.count >= 7 { out.append("Eclectic") }
        return out
    }
}
