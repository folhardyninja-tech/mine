import Foundation

actor LosslessAddonService {
    static let shared = LosslessAddonService()

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 12
        return URLSession(configuration: cfg)
    }()

    /// Resolves a Lossless/Hi-Res stream URL from a user-configured addon server.
    /// Expected JSON response (any one of):
    /// - {"url": "https://.../track.flac", "codec": "FLAC", "bitDepth": 24, "sampleRate": 96000}
    /// - {"streamUrl": "...", "codec": "ALAC", "bitrate": 1411000}
    /// - {"data": {"url": "...", ...}} or {"items": [{"url": "...", ...}]}
    func resolve(track: Track, baseURLString: String, token: String?) async -> StreamInfo? {
        let cleaned = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !cleaned.isEmpty,
              let base = URL(string: cleaned),
              let scheme = base.scheme, (scheme == "https" || scheme == "http") else {
            return nil
        }

        let queryItems: [URLQueryItem] = [
            URLQueryItem(name: "title", value: track.title),
            URLQueryItem(name: "artist", value: track.artist),
            URLQueryItem(name: "videoId", value: track.id),
            URLQueryItem(name: "duration", value: track.duration > 0 ? "\(Int(track.duration.rounded()))" : nil),
            URLQueryItem(name: "quality", value: "lossless")
        ].filter { $0.value != nil }

        let candidatePaths = ["stream", "search"]
        for path in candidatePaths {
            guard var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
                continue
            }
            comps.queryItems = path == "search"
                ? [URLQueryItem(name: "q", value: "\(track.artist) - \(track.title)")]
                : queryItems
            guard let url = comps.url else { continue }

            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let t = token?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
            }

            guard let (data, resp) = try? await session.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            if let info = parseStreamInfo(from: obj, host: base.host ?? "Addon") {
                return info
            }
        }
        return nil
    }

    func testAddon(baseURLString: String, token: String?) async -> String {
        let cleaned = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !cleaned.isEmpty, let base = URL(string: cleaned) else {
            return "URL addon tidak valid."
        }
        var req = URLRequest(url: base)
        req.timeoutInterval = 8
        if let t = token?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, resp) = try await session.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let size = data.count
            if (200...299).contains(code) {
                return "Addon terhubung (HTTP \(code), \(size) B)."
            } else {
                return "Addon merespons HTTP \(code). Pastikan endpoint /stream tersedia."
            }
        } catch {
            return "Gagal terhubung ke addon: \(error.localizedDescription)"
        }
    }

    private func parseStreamInfo(from root: [String: Any], host: String) -> StreamInfo? {
        let candidateDict: [String: Any]
        if let dataObj = root["data"] as? [String: Any] {
            candidateDict = dataObj
        } else if let items = root["items"] as? [[String: Any]], let first = items.first {
            candidateDict = first
        } else if let tracks = root["tracks"] as? [[String: Any]], let first = tracks.first {
            candidateDict = first
        } else {
            candidateDict = root
        }

        let rawURL = (candidateDict["url"] as? String)
            ?? (candidateDict["streamUrl"] as? String)
            ?? (candidateDict["audioUrl"] as? String)
            ?? (candidateDict["flacUrl"] as? String)
        guard let urlStr = rawURL, let url = URL(string: urlStr) else { return nil }

        let codecRaw = ((candidateDict["codec"] as? String) ?? (candidateDict["format"] as? String) ?? "").uppercased()
        let lowerURL = urlStr.lowercased()
        let isFLAC = codecRaw.contains("FLAC") || lowerURL.contains(".flac")
        let isALAC = codecRaw.contains("ALAC") || lowerURL.contains("alac")
        let isWAV = codecRaw.contains("WAV") || lowerURL.contains(".wav")
        let isHiResLossless = isFLAC || isALAC || isWAV || codecRaw.contains("LOSSLESS")

        let bitDepth = (candidateDict["bitDepth"] as? Int) ?? (candidateDict["bit_depth"] as? Int)
        let sampleRate = (candidateDict["sampleRate"] as? Int) ?? (candidateDict["sample_rate"] as? Int)
        let bitrate = (candidateDict["bitrate"] as? Int) ?? (isHiResLossless ? 1_411_000 : 320_000)

        let codecLabel: String
        let ext: String
        let mime: String
        if isFLAC {
            codecLabel = "FLAC"; ext = "flac"; mime = "audio/flac"
        } else if isALAC {
            codecLabel = "ALAC"; ext = "m4a"; mime = "audio/mp4"
        } else if isWAV {
            codecLabel = "WAV"; ext = "wav"; mime = "audio/wav"
        } else if lowerURL.contains(".mp3") || codecRaw.contains("MP3") {
            codecLabel = "MP3"; ext = "mp3"; mime = "audio/mpeg"
        } else {
            codecLabel = codecRaw.isEmpty ? "M4A" : codecRaw
            ext = "m4a"
            mime = "audio/mp4"
        }

        var label = codecLabel
        if let bd = bitDepth, let sr = sampleRate, sr > 0 {
            let khz = sr % 1000 == 0 ? "\(sr / 1000)" : String(format: "%.1f", Double(sr) / 1000.0)
            label = "\(codecLabel) \(bd)/\(khz)"
        } else if isHiResLossless {
            label = "LOSSLESS \(codecLabel)"
        } else {
            label = "\(codecLabel) \(max(64, bitrate / 1000))K"
        }

        return StreamInfo(
            url: url,
            mimeType: mime,
            bitrate: bitrate,
            label: label,
            isHLS: lowerURL.contains(".m3u8"),
            isLossless: isHiResLossless,
            sourceName: host,
            codecLabel: codecLabel,
            fileExtension: ext
        )
    }
}
