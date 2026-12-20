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
    case low = "Low"
    case medium = "Medium"
    case lossless = "Lossless with Dolby OptiView"
    case high = "High (YT Premium)"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .auto: return "Adaptive HLS / kualitas terbaik"
        case .low: return "48 kbps AAC · hemat kuota"
        case .medium: return "128 kbps AAC"
        case .lossless: return "Addon FLAC/ALAC + OptiView DSP, fallback YT"
        case .high: return "256 kbps AAC (butuh cookie YT Premium)"
        }
    }

    var shortBadge: String {
        switch self {
        case .auto: return "AUTO"
        case .low: return "48K"
        case .medium: return "128K"
        case .lossless: return "LOSSLESS"
        case .high: return "256K"
        }
    }

    var maxBitrateKbps: Int {
        switch self {
        case .auto: return 320
        case .low: return 64
        case .medium: return 145
        case .high: return 320
        case .lossless: return 4000
        }
    }
}

enum SpatialAudioProfile: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case dolbyAtmos = "Dolby Atmos"
    case dolbyResonance = "Dolby Resonance"
    case diracLive = "DIRAC LIVE"
    case dtsX = "dts:X Ultra"
    case meridian = "Meridian"
    case thx = "THX"
    case hrtf = "Personal HRTF"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .off: return "Stereo langsung tanpa pemrosesan ruang"
        case .dolbyAtmos: return "Panggung lebar, airy, high terangkat"
        case .dolbyResonance: return "Ruang virtual 7.1.2, bass tetap terkendali"
        case .diracLive: return "Flat & terkoreksi untuk referensi studio"
        case .dtsX: return "Skala bioskop 7.1.2 & impact low-end"
        case .meridian: return "Hangat, dekat, intim tanpa halo berlebih"
        case .thx: return "Dinamika presisi & transient punchy"
        case .hrtf: return "Binaural delay adaptif sesuai lebar kepala"
        }
    }

    var badgeText: String? {
        switch self {
        case .off: return nil
        case .dolbyAtmos: return "ATMOS"
        case .dolbyResonance: return "RESONANCE"
        case .diracLive: return "DIRAC"
        case .dtsX: return "DTS:X"
        case .meridian: return "MERIDIAN"
        case .thx: return "THX"
        case .hrtf: return "HRTF"
        }
    }

    var symbolName: String {
        switch self {
        case .off: return "speaker.wave.2"
        case .dolbyAtmos: return "dot.radiowaves.left.and.right"
        case .dolbyResonance: return "hifispeaker.2.fill"
        case .diracLive: return "waveform.path.ecg"
        case .dtsX: return "cube.transparent.fill"
        case .meridian: return "dial.medium.fill"
        case .thx: return "bolt.horizontal.circle.fill"
        case .hrtf: return "airpodspro"
        }
    }

    // Bass-safe voicing + headroom rules so no profile distorts past mid volume
    var lowGainDb: Float {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return 1.2
        case .dolbyResonance: return 2.8
        case .diracLive: return 0.4
        case .dtsX: return 3.2
        case .meridian: return 1.8
        case .thx: return 2.0
        case .hrtf: return 1.0
        }
    }

    var midGainDb: Float {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return -0.8
        case .dolbyResonance: return -1.2
        case .diracLive: return 0.0
        case .dtsX: return -1.5
        case .meridian: return 1.1
        case .thx: return 0.3
        case .hrtf: return -0.5
        }
    }

    var presenceGainDb: Float {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return 1.8
        case .dolbyResonance: return 1.4
        case .diracLive: return 0.6
        case .dtsX: return 1.6
        case .meridian: return 0.4
        case .thx: return 1.5
        case .hrtf: return 2.0
        }
    }

    var airGainDb: Float {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return 3.0
        case .dolbyResonance: return 2.2
        case .diracLive: return 0.8
        case .dtsX: return 2.4
        case .meridian: return -0.6
        case .thx: return 1.8
        case .hrtf: return 2.6
        }
    }

    var autoHeadroomDb: Float {
        switch self {
        case .off: return 0.0
        case .dolbyAtmos: return -2.5
        case .dolbyResonance: return -3.2
        case .diracLive: return -1.2
        case .dtsX: return -3.8
        case .meridian: return -1.8
        case .thx: return -2.6
        case .hrtf: return -2.4
        }
    }

    var roomWetDry: Float {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return 16
        case .dolbyResonance: return 24
        case .diracLive: return 5
        case .dtsX: return 28
        case .meridian: return 7
        case .thx: return 13
        case .hrtf: return 19
        }
    }

    var delayTimeMs: Double {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return 16.0
        case .dolbyResonance: return 21.0
        case .diracLive: return 4.0
        case .dtsX: return 24.0
        case .meridian: return 7.0
        case .thx: return 12.0
        case .hrtf: return 15.0
        }
    }

    var delayMix: Float {
        switch self {
        case .off: return 0
        case .dolbyAtmos: return 14
        case .dolbyResonance: return 18
        case .diracLive: return 4
        case .dtsX: return 20
        case .meridian: return 6
        case .thx: return 11
        case .hrtf: return 17
        }
    }

    var delayLowPassHz: Float {
        switch self {
        case .off: return 6000
        case .dolbyAtmos: return 9000
        case .dolbyResonance: return 6800
        case .diracLive: return 10000
        case .dtsX: return 5800
        case .meridian: return 4800
        case .thx: return 7500
        case .hrtf: return 8200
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

struct ChipFilter: Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var params: String? = nil
    var fallbackQuery: String? = nil

    static let defaults: [ChipFilter] = [
        ChipFilter(id: "all", title: "All"),
        ChipFilter(id: "indonesia", title: "Indonesia Hits", fallbackQuery: "Top Hits Indonesia 2026"),
        ChipFilter(id: "energize", title: "Energize", fallbackQuery: "Energize workout music"),
        ChipFilter(id: "relax", title: "Relax", fallbackQuery: "Chill relax acoustic playlist"),
        ChipFilter(id: "focus", title: "Focus", fallbackQuery: "Focus lo-fi instrumental"),
        ChipFilter(id: "workout", title: "Workout", fallbackQuery: "Workout gym hits"),
        ChipFilter(id: "party", title: "Party", fallbackQuery: "Party dance hits")
    ]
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

struct CollectionRoute: Identifiable, Hashable, Sendable {
    var id: String { browseId }
    let browseId: String
    let title: String
    let subtitle: String
    let artworkURL: URL?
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
        case .playlist(let p):
            if !p.description.isEmpty { return p.description }
            return p.tracks.isEmpty ? "Playlist" : "\(p.tracks.count) songs"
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

    var collectionRoute: CollectionRoute? {
        switch self {
        case .track: return nil
        case .album(let a):
            return CollectionRoute(browseId: a.id, title: a.title, subtitle: subtitle, artworkURL: a.artworkURL)
        case .playlist(let p):
            return CollectionRoute(browseId: p.id, title: p.name, subtitle: subtitle, artworkURL: p.artworkURL)
        case .artist(let ar):
            return CollectionRoute(browseId: ar.id, title: ar.name, subtitle: subtitle, artworkURL: ar.artworkURL)
        }
    }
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
    var isLossless: Bool = false
    var sourceName: String = "YouTube Music"
    var codecLabel: String = "AAC"
    var fileExtension: String = "m4a"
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
    var spatialProfile: SpatialAudioProfile = .off
    var optiViewEnabled: Bool = false
    var hrtfHeadWidthMm: Float = 155.0
    var autoBufferForDSP: Bool = true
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

    var needsDSP: Bool {
        spatialProfile != .off ||
        optiViewEnabled ||
        eqEnabled ||
        reverbSpace != .off ||
        abs(warmth) > 0.01 ||
        abs(pitchSemitones) > 0.01 ||
        abs(speed - 1.0) > 0.01
    }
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
        CollabPack(id: "vanilla", name: "YT Glass", subtitle: "Obsidian & Crimson", assetName: "collab_cover_vanilla", primaryHex: "#FF3B5C", secondaryHex: "#6D5EF5", backgroundHex: "#08080A"),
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
        case .primary: return [Color(hex: "#1A1A1D"), Color(hex: "#FF3B5C")]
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
