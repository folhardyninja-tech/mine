import Foundation
import UserNotifications

actor DownloadManager {
    static let shared = DownloadManager()

    func downloadTrack(_ track: Track, quality: AudioQuality, addonURL: String = "", addonToken: String? = nil) async throws -> DownloadItem {
        var resolved: StreamInfo?
        if quality == .lossless && !addonURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            resolved = await LosslessAddonService.shared.resolve(track: track, baseURLString: addonURL, token: addonToken)
        }
        let info: StreamInfo
        if let resolved {
            info = resolved
        } else {
            info = try await InnerTubeClient.shared.fetchPlayer(videoId: track.id, quality: quality)
        }
        guard !info.isHLS else {
            throw URLError(.unsupportedURL)
        }
        let (tempURL, response) = try await URLSession.shared.download(from: info.url)
        let ext = info.fileExtension.isEmpty ? "m4a" : info.fileExtension
        let fileName = "\(track.id).\(ext)"
        let dstURL = PersistenceStore.downloadsDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: dstURL)
        try FileManager.default.moveItem(at: tempURL, to: dstURL)

        var bytes = response.expectedContentLength
        if bytes <= 0, let attrs = try? FileManager.default.attributesOfItem(atPath: dstURL.path),
           let size = attrs[.size] as? Int64 {
            bytes = size
        }

        var localTrack = track
        localTrack.isLocal = true
        localTrack.localFileName = fileName
        localTrack.formatLabel = info.label

        notifyCompletion(title: track.title, label: info.label)
        return DownloadItem(
            id: track.id,
            track: localTrack,
            audioFileName: fileName,
            lyricsFileName: nil,
            bytesTotal: max(0, bytes),
            downloadedAt: Date()
        )
    }

    private func notifyCompletion(title: String, label: String) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "Downloaded (\(label))"
        content.body = "\(title) siap diputar offline dengan Spatial Audio & EQ."
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(req)
    }
}
