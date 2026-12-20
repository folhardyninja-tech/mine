import Foundation

actor InnerTubeClient {
    static let shared = InnerTubeClient()
    private let baseURL = URL(string: "https://music.youtube.com/youtubei/v1")!
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        return URLSession(configuration: cfg)
    }()

    // FILL: Paste YouTube Music session cookie (plus SAPISIDHASH authorization if needed) to sync personal library.
    private var userCookie: String?

    func setCookie(_ cookie: String?) {
        userCookie = cookie?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct ClientProfile {
        let name: String
        let version: String
        let userAgent: String
        let headerId: String
    }

    private let webRemix = ClientProfile(
        name: "WEB_REMIX",
        version: "1.20250310.01.00",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        headerId: "67"
    )

    private let iosMusic = ClientProfile(
        name: "IOS_MUSIC",
        version: "7.27.52",
        userAgent: "com.google.ios.youtubemusic/7.27.52 (iPhone; U; CPU iOS 26_0 like Mac OS X)",
        headerId: "26"
    )

    private let androidVR = ClientProfile(
        name: "ANDROID_VR",
        version: "1.60.19",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12)",
        headerId: "28"
    )

    private func post(endpoint: String, body: [String: Any], client: ClientProfile) async throws -> [String: Any] {
        var req = URLRequest(url: baseURL.appendingPathComponent(endpoint))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        req.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(client.headerId, forHTTPHeaderField: "X-YouTube-Client-Name")
        req.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let cookie = userCookie, !cookie.isEmpty {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
        }

        var fullBody = body
        fullBody["context"] = [
            "client": [
                "clientName": client.name,
                "clientVersion": client.version,
                "hl": Locale.current.language.languageCode?.identifier ?? "en",
                "gl": Locale.current.region?.identifier ?? "ID"
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: fullBody)
        let (data, _) = try await session.data(for: req)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    func fetchHome() async throws -> [HomeShelf] {
        let json = try await post(endpoint: "browse", body: ["browseId": "FEmusic_home"], client: webRemix)
        return extractShelves(from: json)
    }

    func fetchExplore() async throws -> [HomeShelf] {
        let json = try await post(endpoint: "browse", body: ["browseId": "FEmusic_explore"], client: webRemix)
        return extractShelves(from: json)
    }

    func search(query: String, filter: SearchFilter) async throws -> [Track] {
        var body: [String: Any] = ["query": query]
        if let params = filter.innerTubeParams { body["params"] = params }
        let json = try await post(endpoint: "search", body: body, client: webRemix)
        return extractTracks(from: json)
    }

    func fetchUpNext(videoId: String) async throws -> [Track] {
        let json = try await post(endpoint: "next", body: ["videoId": videoId, "isAudioOnly": true], client: webRemix)
        return extractTracks(from: json).filter { $0.id != videoId }
    }

    func fetchPlayer(videoId: String, quality: AudioQuality) async throws -> StreamInfo {
        let clients = [iosMusic, androidVR, webRemix]
        for client in clients {
            guard let json = try? await post(endpoint: "player", body: [
                "videoId": videoId,
                "contentCheckOk": true,
                "racyCheckOk": true
            ], client: client),
                  let streaming = json["streamingData"] as? [String: Any] else {
                continue
            }

            if let hls = streaming["hlsManifestUrl"] as? String,
               let url = URL(string: hls),
               quality == .auto {
                return StreamInfo(url: url, mimeType: "application/x-mpegURL", bitrate: 256_000, label: "HLS AUDIO", isHLS: true)
            }

            let adaptive = (streaming["adaptiveFormats"] as? [[String: Any]]) ?? []
            let mp4Audio = adaptive
                .filter { ($0["mimeType"] as? String ?? "").hasPrefix("audio/mp4") }
                .sorted { ($0["bitrate"] as? Int ?? 0) > ($1["bitrate"] as? Int ?? 0) }
            let cap = quality.maxBitrateKbps * 1000
            guard let fmt = mp4Audio.first(where: { ($0["bitrate"] as? Int ?? 0) <= cap }) ?? mp4Audio.last else {
                continue
            }

            let brKbps = max(32, (fmt["bitrate"] as? Int ?? 128_000) / 1000)
            let label = brKbps >= 240 ? "HIGH QUALITY" : (brKbps >= 120 ? "AAC \(brKbps)K" : "DATA SAVER")
            let mime = (fmt["mimeType"] as? String) ?? "audio/mp4"

            if let rawURL = fmt["url"] as? String, let resolved = await solveNParamIfNeeded(urlString: rawURL) {
                return StreamInfo(url: resolved, mimeType: mime, bitrate: brKbps * 1000, label: label, isHLS: false)
            }

            if let cipher = fmt["signatureCipher"] as? String ?? fmt["cipher"] as? String,
               let resolved = await resolveCipher(cipher) {
                return StreamInfo(url: resolved, mimeType: mime, bitrate: brKbps * 1000, label: label, isHLS: false)
            }
        }
        throw URLError(.resourceUnavailable)
    }

    private func solveNParamIfNeeded(urlString: String) async -> URL? {
        guard var comps = URLComponents(string: urlString) else { return nil }
        guard let nItem = comps.queryItems?.first(where: { $0.name == "n" }),
              let nVal = nItem.value, !nVal.isEmpty else {
            return comps.url
        }
        if let playerJS = await NsigSolverService.shared.fetchLatestPlayerJSURL(),
           let solved = try? await NsigSolverService.shared.solve(playerJSURL: playerJS, nChallenges: [nVal]),
           let newN = solved.n[nVal], !newN.isEmpty {
            comps.queryItems = comps.queryItems?.map { item in
                item.name == "n" ? URLQueryItem(name: "n", value: newN) : item
            }
        }
        return comps.url
    }

    private func resolveCipher(_ cipher: String) async -> URL? {
        let pairs = cipher.split(separator: "&").reduce(into: [String: String]()) { acc, part in
            let kv = part.split(separator: "=", maxSplits: 1)
            if kv.count == 2 {
                let k = String(kv[0])
                let v = String(kv[1]).removingPercentEncoding ?? String(kv[1])
                acc[k] = v
            }
        }
        guard let base = pairs["url"], let sig = pairs["s"],
              let playerJS = await NsigSolverService.shared.fetchLatestPlayerJSURL(),
              var comps = URLComponents(string: base) else {
            return nil
        }
        let sp = pairs["sp"] ?? "signature"
        var nChallenges: [String] = []
        if let nVal = comps.queryItems?.first(where: { $0.name == "n" })?.value {
            nChallenges = [nVal]
        }
        guard let solved = try? await NsigSolverService.shared.solve(playerJSURL: playerJS, nChallenges: nChallenges, sigChallenges: [sig]),
              let decodedSig = solved.sig[sig] else {
            return nil
        }
        var items = comps.queryItems ?? []
        items.append(URLQueryItem(name: sp, value: decodedSig))
        if let nOrig = nChallenges.first, let nNew = solved.n[nOrig] {
            items = items.map { $0.name == "n" ? URLQueryItem(name: "n", value: nNew) : $0 }
        }
        comps.queryItems = items
        return comps.url
    }

    private func extractTracks(from root: Any) -> [Track] {
        var found: [Track] = []
        var seen = Set<String>()
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let vid = dict["videoId"] as? String, !seen.contains(vid),
                   let title = firstRunText(dict["title"]) ?? flexColumnText(dict["flexColumns"], index: 0) {
                    seen.insert(vid)
                    let artist = firstRunText(dict["subtitle"]) ?? flexColumnText(dict["flexColumns"], index: 1) ?? "Unknown Artist"
                    let thumb = bestThumb(dict["thumbnailRenderer"] ?? dict["thumbnail"])
                    found.append(Track(id: vid, title: title, artist: artist, duration: 0, artworkURL: thumb))
                }
                for value in dict.values { walk(value) }
            } else if let arr = node as? [Any] {
                for element in arr { walk(element) }
            }
        }
        walk(root)
        return Array(found.prefix(40))
    }

    private func extractShelves(from root: Any) -> [HomeShelf] {
        var shelves: [HomeShelf] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let shelf = dict["musicCarouselShelfRenderer"] as? [String: Any] {
                    let header = shelf["header"] as? [String: Any]
                    let basic = header?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]
                    let title = firstRunText(basic?["title"]) ?? "Featured"
                    let contents = (shelf["contents"] as? [Any]) ?? []
                    let tracks = extractTracks(from: contents)
                    if !tracks.isEmpty {
                        shelves.append(HomeShelf(id: "\(title)_\(shelves.count)", title: title, items: tracks.map { .track($0) }))
                    }
                } else if let shelf = dict["musicShelfRenderer"] as? [String: Any] {
                    let title = firstRunText(shelf["title"]) ?? "Top Picks"
                    let contents = (shelf["contents"] as? [Any]) ?? []
                    let tracks = extractTracks(from: contents)
                    if !tracks.isEmpty {
                        shelves.append(HomeShelf(id: "\(title)_\(shelves.count)", title: title, items: tracks.map { .track($0) }))
                    }
                }
                for value in dict.values { walk(value) }
            } else if let arr = node as? [Any] {
                for element in arr { walk(element) }
            }
        }
        walk(root)
        return shelves
    }

    private func flexColumnText(_ node: Any?, index: Int) -> String? {
        guard let cols = node as? [[String: Any]], index < cols.count,
              let renderer = cols[index]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any] else {
            return nil
        }
        return firstRunText(renderer["text"])
    }

    private func firstRunText(_ node: Any?) -> String? {
        guard let dict = node as? [String: Any],
              let runs = dict["runs"] as? [[String: Any]] else {
            return nil
        }
        return runs.compactMap { $0["text"] as? String }.first
    }

    private func bestThumb(_ node: Any?) -> URL? {
        var best: (Int, URL)?
        func walk(_ n: Any?) {
            if let d = n as? [String: Any] {
                if let u = d["url"] as? String, let w = d["width"] as? Int, let url = URL(string: u) {
                    if best == nil || w > best!.0 { best = (w, url) }
                }
                for v in d.values { walk(v) }
            } else if let arr = n as? [Any] {
                for el in arr { walk(el) }
            }
        }
        walk(node)
        return best?.1
    }
}
