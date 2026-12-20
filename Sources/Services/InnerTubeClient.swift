import Foundation
import CryptoKit

struct InnerTubeError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

actor InnerTubeClient {
    static let shared = InnerTubeClient()
    private let baseURL = URL(string: "https://music.youtube.com/youtubei/v1")!
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 18
        cfg.httpAdditionalHeaders = ["Accept-Language": "id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7"]
        return URLSession(configuration: cfg)
    }()

    private var userCookie: String?
    private var cachedVisitorData: String?
    private var lastVisitorFetch: Date?

    func setCookie(_ cookie: String?) {
        let trimmed = cookie?.trimmingCharacters(in: .whitespacesAndNewlines)
        userCookie = (trimmed?.isEmpty == true) ? nil : trimmed
    }

    private struct ClientProfile {
        let name: String
        let version: String
        let userAgent: String
        let headerId: String
        let extraContext: [String: Any]
    }

    private let webRemix = ClientProfile(
        name: "WEB_REMIX",
        version: "1.20261110.01.00",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        headerId: "67",
        extraContext: [
            "platform": "DESKTOP",
            "clientFormFactor": "UNKNOWN_FORM_FACTOR"
        ]
    )

    private let iosMusic = ClientProfile(
        name: "IOS_MUSIC",
        version: "8.24.2",
        userAgent: "com.google.ios.youtubemusic/8.24.2 (iPhone16,1; U; CPU iOS 18_6 like Mac OS X)",
        headerId: "26",
        extraContext: [
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,1",
            "osName": "iPhone",
            "osVersion": "18.6.0.22G86",
            "clientFormFactor": "SMALL_FORM_FACTOR"
        ]
    )

    private let androidVR = ClientProfile(
        name: "ANDROID_VR",
        version: "1.61.48",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        headerId: "28",
        extraContext: [
            "deviceMake": "Oculus",
            "deviceModel": "Quest 3",
            "osName": "Android",
            "osVersion": "12L",
            "androidSdkVersion": 32
        ]
    )

    private func ensureVisitorData(forceRefresh: Bool = false) async -> String? {
        if !forceRefresh,
           let cached = cachedVisitorData,
           let last = lastVisitorFetch,
           Date().timeIntervalSince(last) < 3600 {
            return cached
        }
        guard let url = URL(string: "https://music.youtube.com/sw.js_data") else { return cachedVisitorData }
        var req = URLRequest(url: url)
        req.setValue(webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        if let cookie = userCookie { req.setValue(cookie, forHTTPHeaderField: "Cookie") }

        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let raw = String(data: data, encoding: .utf8) else {
            return cachedVisitorData
        }

        if let regex = try? NSRegularExpression(pattern: #"Cg[t|s][a-zA-Z0-9_%-]{18,}"#),
           let match = regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
           let range = Range(match.range, in: raw) {
            let token = String(raw[range]).removingPercentEncoding ?? String(raw[range])
            cachedVisitorData = token
            lastVisitorFetch = Date()
            return token
        }
        return cachedVisitorData
    }

    private func makeSAPISIDHashHeader(cookie: String) -> String? {
        var sapisid: String?
        let parts = cookie.split(separator: ";")
        for part in parts {
            let kv = part.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            let key = String(kv[0])
            if key == "SAPISID" || key == "__Secure-3PAPISID" {
                sapisid = String(kv[1])
                if key == "SAPISID" { break }
            }
        }
        guard let sid = sapisid, !sid.isEmpty else { return nil }
        let origin = "https://music.youtube.com"
        let ts = Int(Date().timeIntervalSince1970)
        let input = "\(ts) \(sid) \(origin)"
        let digest = Insecure.SHA1.hash(data: Data(input.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(ts)_\(hex)"
    }

    private func post(endpoint: String, body: [String: Any], client: ClientProfile, forceVisitorRefresh: Bool = false) async throws -> (json: [String: Any], status: Int) {
        let visitor = await ensureVisitorData(forceRefresh: forceVisitorRefresh)
        guard var comps = URLComponents(url: baseURL.appendingPathComponent(endpoint), resolvingAgainstBaseURL: false) else {
            throw InnerTubeError(message: "URL endpoint tidak valid.")
        }
        comps.queryItems = [URLQueryItem(name: "prettyPrint", value: "false")]
        guard let url = comps.url else { throw InnerTubeError(message: "URL gagal dibuat.") }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "X-Origin")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        req.setValue("1", forHTTPHeaderField: "X-Goog-Api-Format-Version")
        req.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(client.headerId, forHTTPHeaderField: "X-YouTube-Client-Name")
        req.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let visitor {
            req.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        if let cookie = userCookie, !cookie.isEmpty {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
            req.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
            if let auth = makeSAPISIDHashHeader(cookie: cookie) {
                req.setValue(auth, forHTTPHeaderField: "Authorization")
            }
        }

        var clientDict = client.extraContext
        clientDict["clientName"] = client.name
        clientDict["clientVersion"] = client.version
        clientDict["hl"] = Locale.current.language.languageCode?.identifier ?? "id"
        clientDict["gl"] = Locale.current.region?.identifier ?? "ID"
        clientDict["utcOffsetMinutes"] = TimeZone.current.secondsFromGMT() / 60
        if let visitor {
            clientDict["visitorData"] = visitor
        }

        var fullBody = body
        fullBody["context"] = [
            "client": clientDict,
            "user": ["lockedSafetyMode": false],
            "request": ["useSsl": true]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: fullBody)

        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw InnerTubeError(message: "YouTube Music mengembalikan HTTP \(status).")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InnerTubeError(message: "Respons YouTube Music tidak bisa dibaca.")
        }
        return (json, status)
    }

    func fetchHome(params: String? = nil) async throws -> (shelves: [HomeShelf], chips: [ChipFilter]) {
        var body: [String: Any] = ["browseId": "FEmusic_home"]
        if let params, !params.isEmpty { body["params"] = params }

        var res = try await post(endpoint: "browse", body: body, client: webRemix)
        var shelves = extractShelves(from: res.json)
        var chips = extractChips(from: res.json)

        if shelves.isEmpty {
            res = try await post(endpoint: "browse", body: body, client: webRemix, forceVisitorRefresh: true)
            shelves = extractShelves(from: res.json)
            if chips.isEmpty { chips = extractChips(from: res.json) }
        }
        if shelves.isEmpty, params == nil {
            let explore = try await post(endpoint: "browse", body: ["browseId": "FEmusic_explore"], client: webRemix)
            shelves = extractShelves(from: explore.json)
        }
        return (shelves, chips)
    }

    func fetchExplore() async throws -> [HomeShelf] {
        let res = try await post(endpoint: "browse", body: ["browseId": "FEmusic_explore"], client: webRemix)
        return extractShelves(from: res.json)
    }

    func fetchLikedLibrary() async throws -> [Track] {
        let res = try await post(endpoint: "browse", body: ["browseId": "FEmusic_liked_videos"], client: webRemix)
        return extractTracks(from: res.json)
    }

    func fetchCollection(browseId: String) async throws -> [Track] {
        let normalizedId = browseId.hasPrefix("PL") ? "VL\(browseId)" : browseId
        let res = try await post(endpoint: "browse", body: ["browseId": normalizedId], client: webRemix)
        let tracks = extractTracks(from: res.json)
        if !tracks.isEmpty { return tracks }
        // Fallback: if browseId is an artist or mixed shelf, pull tracks from shelves
        return extractShelves(from: res.json).flatMap { shelf in
            shelf.items.compactMap { item -> Track? in
                if case .track(let t) = item { return t }
                return nil
            }
        }
    }

    func search(query: String, filter: SearchFilter) async throws -> [ShelfItem] {
        var body: [String: Any] = ["query": query]
        if let params = filter.innerTubeParams { body["params"] = params }
        let res = try await post(endpoint: "search", body: body, client: webRemix)
        if filter == .songs {
            return extractTracks(from: res.json).map { .track($0) }
        }
        let items = extractShelfItems(from: res.json)
        if !items.isEmpty { return items }
        return extractTracks(from: res.json).map { .track($0) }
    }

    func fetchUpNext(videoId: String) async throws -> [Track] {
        let res = try await post(endpoint: "next", body: ["videoId": videoId, "isAudioOnly": true], client: webRemix)
        return extractTracks(from: res.json).filter { $0.id != videoId }
    }

    func testConnection() async -> String {
        do {
            let visitor = await ensureVisitorData(forceRefresh: true)
            let hasAuth = (userCookie.flatMap { makeSAPISIDHashHeader(cookie: $0) }) != nil
            let res = try await post(endpoint: "browse", body: ["browseId": "FEmusic_home"], client: webRemix)
            let shelves = extractShelves(from: res.json)
            let totalItems = shelves.reduce(0) { $0 + $1.items.count }
            let authLabel = hasAuth ? "SAPISIDHASH aktif" : "Guest mode"
            let visLabel = visitor != nil ? "visitorData OK" : "visitorData kosong"
            return "HTTP \(res.status) · \(authLabel) · \(visLabel) · \(shelves.count) rak (\(totalItems) item)."
        } catch {
            return "Gagal: \(error.localizedDescription)"
        }
    }

    func fetchPlayer(videoId: String, quality: AudioQuality) async throws -> StreamInfo {
        let clients = [iosMusic, androidVR, webRemix]
        var lastError = "Stream tidak tersedia."

        for client in clients {
            do {
                let res = try await post(endpoint: "player", body: [
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true,
                    "playbackContext": [
                        "contentPlaybackContext": ["signatureTimestamp": 20073]
                    ]
                ], client: client)

                if let status = (res.json["playabilityStatus"] as? [String: Any])?["status"] as? String,
                   status != "OK" {
                    let reason = (res.json["playabilityStatus"] as? [String: Any])?["reason"] as? String ?? status
                    lastError = reason
                    continue
                }

                guard let streaming = res.json["streamingData"] as? [String: Any] else { continue }
                let adaptive = (streaming["adaptiveFormats"] as? [[String: Any]]) ?? []
                let mp4Audio = adaptive
                    .filter { ($0["mimeType"] as? String ?? "").hasPrefix("audio/mp4") }
                    .sorted { ($0["bitrate"] as? Int ?? 0) > ($1["bitrate"] as? Int ?? 0) }

                let cap = quality.maxBitrateKbps * 1000
                let selected: [String: Any]?
                switch quality {
                case .low:
                    selected = mp4Audio.last
                case .medium:
                    selected = mp4Audio.first(where: { ($0["bitrate"] as? Int ?? 0) <= 145_000 }) ?? mp4Audio.last
                case .high, .lossless:
                    selected = mp4Audio.first
                case .auto:
                    selected = mp4Audio.first(where: { ($0["bitrate"] as? Int ?? 0) <= cap }) ?? mp4Audio.first
                }

                if let fmt = selected {
                    let itag = (fmt["itag"] as? Int) ?? 0
                    let brKbps = max(32, (fmt["bitrate"] as? Int ?? 128_000) / 1000)
                    let label: String
                    if itag == 141 || brKbps >= 220 {
                        label = "AAC 256K YT"
                    } else if itag == 140 || brKbps >= 100 {
                        label = "AAC \(brKbps)K YT"
                    } else {
                        label = "AAC \(brKbps)K"
                    }
                    let mime = (fmt["mimeType"] as? String) ?? "audio/mp4"

                    if let rawURL = fmt["url"] as? String,
                       let resolved = await solveNParamIfNeeded(urlString: rawURL) {
                        return StreamInfo(
                            url: resolved,
                            mimeType: mime,
                            bitrate: brKbps * 1000,
                            label: label,
                            isHLS: false,
                            isLossless: false,
                            sourceName: "YouTube Music",
                            codecLabel: "AAC",
                            fileExtension: "m4a"
                        )
                    }

                    if let cipher = (fmt["signatureCipher"] as? String) ?? (fmt["cipher"] as? String),
                       let resolved = await resolveCipher(cipher) {
                        return StreamInfo(
                            url: resolved,
                            mimeType: mime,
                            bitrate: brKbps * 1000,
                            label: label,
                            isHLS: false,
                            isLossless: false,
                            sourceName: "YouTube Music",
                            codecLabel: "AAC",
                            fileExtension: "m4a"
                        )
                    }
                }

                if let hls = streaming["hlsManifestUrl"] as? String,
                   let url = URL(string: hls) {
                    return StreamInfo(
                        url: url,
                        mimeType: "application/x-mpegURL",
                        bitrate: 256_000,
                        label: "HLS YT",
                        isHLS: true,
                        isLossless: false,
                        sourceName: "YouTube Music",
                        codecLabel: "HLS",
                        fileExtension: "m3u8"
                    )
                }
            } catch {
                lastError = error.localizedDescription
            }
        }
        throw InnerTubeError(message: lastError)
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

    // MARK: - Complete InnerTube Parsers

    private func extractChips(from root: Any) -> [ChipFilter] {
        var chips: [ChipFilter] = []
        var seen = Set<String>()
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let chip = dict["chipCloudChipRenderer"] as? [String: Any],
                   let title = joinedRunText(chip["text"])?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !title.isEmpty,
                   seen.insert(title).inserted {
                    let browse = (chip["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any]
                    let params = browse?["params"] as? String
                    chips.append(ChipFilter(id: "chip_\(chips.count)_\(title)", title: title, params: params, fallbackQuery: title))
                }
                for value in dict.values { walk(value) }
            } else if let arr = node as? [Any] {
                for el in arr { walk(el) }
            }
        }
        walk(root)
        return chips
    }

    private func extractShelves(from root: Any) -> [HomeShelf] {
        var shelves: [HomeShelf] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let shelf = dict["musicCarouselShelfRenderer"] as? [String: Any] {
                    let header = shelf["header"] as? [String: Any]
                    let basic = header?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]
                    let title = joinedRunText(basic?["title"]) ?? "Featured"
                    let contents = (shelf["contents"] as? [Any]) ?? []
                    let items = extractShelfItems(from: contents)
                    if !items.isEmpty {
                        shelves.append(HomeShelf(id: "\(title)_\(shelves.count)", title: title, items: items))
                    }
                    return
                }
                if let shelf = dict["musicShelfRenderer"] as? [String: Any] {
                    let title = joinedRunText(shelf["title"]) ?? "Quick picks"
                    let contents = (shelf["contents"] as? [Any]) ?? []
                    let items = extractShelfItems(from: contents)
                    if !items.isEmpty {
                        shelves.append(HomeShelf(id: "\(title)_\(shelves.count)", title: title, items: items))
                    }
                    return
                }
                if let grid = dict["gridRenderer"] as? [String: Any] {
                    let header = (grid["header"] as? [String: Any])?["gridHeaderRenderer"] as? [String: Any]
                    let title = joinedRunText(header?["title"]) ?? "Discover"
                    let contents = (grid["items"] as? [Any]) ?? []
                    let items = extractShelfItems(from: contents)
                    if !items.isEmpty {
                        shelves.append(HomeShelf(id: "\(title)_\(shelves.count)", title: title, items: items))
                    }
                    return
                }
                for value in dict.values { walk(value) }
            } else if let arr = node as? [Any] {
                for element in arr { walk(element) }
            }
        }
        walk(root)
        return shelves
    }

    private func extractShelfItems(from root: Any) -> [ShelfItem] {
        var found: [ShelfItem] = []
        var seen = Set<String>()
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let card = dict["musicTwoRowItemRenderer"] as? [String: Any],
                   let item = parseTwoRowItem(card),
                   seen.insert(item.id).inserted {
                    found.append(item)
                    return
                }
                if let row = dict["musicResponsiveListItemRenderer"] as? [String: Any],
                   let item = parseResponsiveRow(row),
                   seen.insert(item.id).inserted {
                    found.append(item)
                    return
                }
                if let topCard = dict["musicCardShelfRenderer"] as? [String: Any],
                   let item = parseCardShelf(topCard),
                   seen.insert(item.id).inserted {
                    found.append(item)
                }
                for value in dict.values { walk(value) }
            } else if let arr = node as? [Any] {
                for element in arr { walk(element) }
            }
        }
        walk(root)
        return Array(found.prefix(40))
    }

    private func extractTracks(from root: Any) -> [Track] {
        var found: [Track] = []
        var seen = Set<String>()
        for item in extractShelfItems(from: root) {
            if case .track(let t) = item, seen.insert(t.id).inserted {
                found.append(t)
            }
        }
        if !found.isEmpty { return found }
        // Backup for playlistPanelVideoRenderer (Up Next endpoint!)
        func walkPanel(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let panel = dict["playlistPanelVideoRenderer"] as? [String: Any],
                   let vid = panel["videoId"] as? String,
                   !vid.isEmpty,
                   let title = joinedRunText(panel["title"]),
                   seen.insert(vid).inserted {
                    let artist = cleanArtistSubtitle(joinedRunText(panel["shortBylineText"]) ?? joinedRunText(panel["longBylineText"]))
                    let thumb = bestThumb(panel["thumbnail"])
                    let durText = joinedRunText(panel["lengthText"])
                    found.append(Track(id: vid, title: title, artist: artist, duration: parseDuration(durText), artworkURL: thumb))
                    return
                }
                for value in dict.values { walkPanel(value) }
            } else if let arr = node as? [Any] {
                for el in arr { walkPanel(el) }
            }
        }
        walkPanel(root)
        return Array(found.prefix(50))
    }

    private func parseTwoRowItem(_ d: [String: Any]) -> ShelfItem? {
        guard let title = joinedRunText(d["title"]), !title.isEmpty else { return nil }
        let rawSub = joinedRunText(d["subtitle"]) ?? ""
        let subtitle = cleanArtistSubtitle(rawSub)
        let thumb = bestThumb(d["thumbnailRenderer"] ?? d["thumbnail"])
        let nav = d["navigationEndpoint"] as? [String: Any]

        if let watchId = (nav?["watchEndpoint"] as? [String: Any])?["videoId"] as? String, !watchId.isEmpty {
            return .track(Track(id: watchId, title: title, artist: subtitle, duration: 0, artworkURL: thumb))
        }
        if let overlayVid = findWatchVideoId(in: d["thumbnailOverlay"]), !overlayVid.isEmpty {
            return .track(Track(id: overlayVid, title: title, artist: subtitle, duration: 0, artworkURL: thumb))
        }
        if let browse = nav?["browseEndpoint"] as? [String: Any],
           let bid = browse["browseId"] as? String, !bid.isEmpty {
            let lowSub = rawSub.lowercased()
            if bid.hasPrefix("MPRE") || lowSub.contains("album") || lowSub.contains("single") || lowSub.contains("ep") {
                return .album(AlbumRef(id: bid, title: title, artist: subtitle, artworkURL: thumb))
            }
            if bid.hasPrefix("UC") {
                return .artist(ArtistRef(id: bid, name: title, subscribers: subtitle, artworkURL: thumb))
            }
            return .playlist(Playlist(id: bid, name: title, description: subtitle, artworkURL: thumb, tracks: [], isYouTube: true))
        }
        return nil
    }

    private func parseResponsiveRow(_ d: [String: Any]) -> ShelfItem? {
        guard let title = flexColumnText(d["flexColumns"], index: 0), !title.isEmpty else { return nil }
        let rawSub = flexColumnText(d["flexColumns"], index: 1) ?? ""
        let subtitle = cleanArtistSubtitle(rawSub)
        let thumb = bestThumb(d["thumbnail"])
        let durText = fixedColumnText(d["fixedColumns"], index: 0) ?? extractDurationFromSubtitle(rawSub)
        let duration = parseDuration(durText)

        let playlistVid = (d["playlistItemData"] as? [String: Any])?["videoId"] as? String
        let overlayVid = findWatchVideoId(in: d["overlay"])
        let navVid = ((d["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String
        let flex0Vid = findWatchVideoId(in: d["flexColumns"])

        if let vid = [playlistVid, overlayVid, navVid, flex0Vid].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
            return .track(Track(id: vid, title: title, artist: subtitle, duration: duration, artworkURL: thumb))
        }

        if let browse = (d["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any],
           let bid = browse["browseId"] as? String, !bid.isEmpty {
            let lowSub = rawSub.lowercased()
            if bid.hasPrefix("MPRE") || lowSub.contains("album") || lowSub.contains("single") || lowSub.contains("ep") {
                return .album(AlbumRef(id: bid, title: title, artist: subtitle, artworkURL: thumb))
            }
            if bid.hasPrefix("UC") {
                return .artist(ArtistRef(id: bid, name: title, subscribers: subtitle, artworkURL: thumb))
            }
            return .playlist(Playlist(id: bid, name: title, description: subtitle, artworkURL: thumb, tracks: [], isYouTube: true))
        }
        return nil
    }

    private func parseCardShelf(_ d: [String: Any]) -> ShelfItem? {
        guard let title = joinedRunText(d["title"]), !title.isEmpty else { return nil }
        let rawSub = joinedRunText(d["subtitle"]) ?? ""
        let subtitle = cleanArtistSubtitle(rawSub)
        let thumb = bestThumb(d["thumbnail"])
        if let vid = findWatchVideoId(in: d["onTap"]) ?? findWatchVideoId(in: d["thumbnailOverlay"]) {
            return .track(Track(id: vid, title: title, artist: subtitle, duration: parseDuration(extractDurationFromSubtitle(rawSub)), artworkURL: thumb))
        }
        if let browse = (d["onTap"] as? [String: Any])?["browseEndpoint"] as? [String: Any],
           let bid = browse["browseId"] as? String, !bid.isEmpty {
            return .playlist(Playlist(id: bid, name: title, description: subtitle, artworkURL: thumb, tracks: [], isYouTube: true))
        }
        return nil
    }

    private func findWatchVideoId(in node: Any?) -> String? {
        guard let node else { return nil }
        if let d = node as? [String: Any] {
            if let we = d["watchEndpoint"] as? [String: Any], let vid = we["videoId"] as? String, !vid.isEmpty {
                return vid
            }
            for v in d.values {
                if let hit = findWatchVideoId(in: v) { return hit }
            }
        } else if let arr = node as? [Any] {
            for el in arr {
                if let hit = findWatchVideoId(in: el) { return hit }
            }
        }
        return nil
    }

    private func flexColumnText(_ node: Any?, index: Int) -> String? {
        guard let cols = node as? [[String: Any]], index < cols.count,
              let renderer = cols[index]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any] else {
            return nil
        }
        return joinedRunText(renderer["text"])
    }

    private func fixedColumnText(_ node: Any?, index: Int) -> String? {
        guard let cols = node as? [[String: Any]], index < cols.count,
              let renderer = cols[index]["musicResponsiveListItemFixedColumnRenderer"] as? [String: Any] else {
            return nil
        }
        return joinedRunText(renderer["text"])
    }

    private func joinedRunText(_ node: Any?) -> String? {
        guard let dict = node as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String, !simple.isEmpty { return simple }
        guard let runs = dict["runs"] as? [[String: Any]] else { return nil }
        let joined = runs.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    private func cleanArtistSubtitle(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "YouTube Music" }
        let segments = raw.components(separatedBy: " • ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let ignoreExact = Set(["song", "video", "lagu", "album", "single", "ep", "playlist", "artist", "artis"])
        let filtered = segments.filter { seg in
            let l = seg.lowercased()
            if ignoreExact.contains(l) { return false }
            if l.contains("views") || l.contains("plays") || l.contains("ditonton") || l.contains("diputar") { return false }
            if parseDuration(seg) > 0 && seg.contains(":") && seg.count <= 8 { return false }
            return true
        }
        return filtered.first ?? segments.first ?? "YouTube Music"
    }

    private func extractDurationFromSubtitle(_ raw: String) -> String? {
        let parts = raw.components(separatedBy: " • ").map { $0.trimmingCharacters(in: .whitespaces) }
        return parts.last(where: { $0.contains(":") && parseDuration($0) > 0 })
    }

    private func parseDuration(_ text: String?) -> TimeInterval {
        guard let text else { return 0 }
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Double($0) }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        return 0
    }

    private func bestThumb(_ node: Any?) -> URL? {
        var best: (Int, String)?
        func walk(_ n: Any?) {
            if let d = n as? [String: Any] {
                if let u = d["url"] as? String {
                    let w = (d["width"] as? Int) ?? 0
                    if best == nil || w > best!.0 { best = (w, u) }
                }
                for v in d.values { walk(v) }
            } else if let arr = n as? [Any] {
                for el in arr { walk(el) }
            }
        }
        walk(node)
        guard var raw = best?.1 else { return nil }
        if raw.hasPrefix("//") { raw = "https:" + raw }
        if raw.contains("lh3.googleusercontent.com") || raw.contains("yt3.ggpht.com") {
            if let range = raw.range(of: #"=w\d+-h\d+[^&]*"#, options: .regularExpression) {
                raw.replaceSubrange(range, with: "=w544-h544-l90-rj")
            }
        }
        return URL(string: raw)
    }
}
