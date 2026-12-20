import Foundation
import JavaScriptCore

actor NsigSolverService {
    static let shared = NsigSolverService()
    private var context: JSContext?
    private var cachedPlayerURL: String?
    private var cachedPreprocessed: String?

    private func ensureContext() throws -> JSContext {
        if let context { return context }
        guard let ctx = JSContext() else {
            throw URLError(.cannotDecodeContentData)
        }
        ctx.exceptionHandler = { _, exc in
            print("[NsigSolver] JS error:", exc?.toString() ?? "unknown")
        }
        let scripts = [
            "polyfill",
            "meriyah-6.1.4.min",
            "astring-1.9.0.min",
            "yt.solver.core"
        ]
        for baseName in scripts {
            guard let url = Bundle.main.url(forResource: baseName, withExtension: "js", subdirectory: "nsigsolver") else {
                continue
            }
            let src = try String(contentsOf: url, encoding: .utf8)
            ctx.evaluateScript(src)
        }
        self.context = ctx
        return ctx
    }

    func fetchLatestPlayerJSURL() async -> String? {
        guard let apiURL = URL(string: "https://www.youtube.com/iframe_api"),
              let (data, _) = try? await URLSession.shared.data(from: apiURL),
              let html = String(data: data, encoding: .utf8),
              let regex = try? NSRegularExpression(pattern: #"player\\?/([a-f0-9]{8})\\?/"#),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        let hash = String(html[range])
        return "https://www.youtube.com/s/player/\(hash)/player_ias.vflset/en_US/base.js"
    }

    func solve(playerJSURL: String, nChallenges: [String], sigChallenges: [String] = []) async throws -> (n: [String: String], sig: [String: String]) {
        let ctx = try ensureContext()
        var requests: [[String: Any]] = []
        if !nChallenges.isEmpty { requests.append(["type": "n", "challenges": nChallenges]) }
        if !sigChallenges.isEmpty { requests.append(["type": "sig", "challenges": sigChallenges]) }
        guard !requests.isEmpty else { return ([:], [:]) }

        var payload: [String: Any]
        if cachedPlayerURL == playerJSURL, let pre = cachedPreprocessed {
            payload = ["type": "preprocessed", "preprocessed_player": pre, "requests": requests]
        } else {
            guard let url = URL(string: playerJSURL) else { throw URLError(.badURL) }
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let playerJS = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeRawData) }
            payload = ["type": "player", "player": playerJS, "requests": requests, "output_preprocessed": true]
        }

        let inputJSON = try JSONSerialization.data(withJSONObject: payload)
        guard let inputString = String(data: inputJSON, encoding: .utf8),
              let resultVal = ctx.evaluateScript("JSON.stringify(jsc(\(inputString)))"),
              let resultStr = resultVal.toString(),
              let outData = resultStr.data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: outData) as? [String: Any] else {
            return ([:], [:])
        }

        if let pre = obj["preprocessed_player"] as? String {
            cachedPlayerURL = playerJSURL
            cachedPreprocessed = pre
        }

        var nOut: [String: String] = [:]
        var sigOut: [String: String] = [:]
        let responses = (obj["responses"] as? [[String: Any]]) ?? []
        for (idx, req) in requests.enumerated() where idx < responses.count {
            let res = responses[idx]
            guard res["type"] as? String == "result",
                  let map = res["data"] as? [String: String] else { continue }
            if req["type"] as? String == "n" {
                nOut = map
            } else {
                sigOut = map
            }
        }
        return (nOut, sigOut)
    }
}
