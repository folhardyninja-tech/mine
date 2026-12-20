import SwiftUI

@main
struct VoxtronaMusicApp: App {
    @State private var audio = VoxtronaAudioEngine()
    @State private var store = PersistenceStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(audio)
                .environment(store)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    handleDeepLink(url)
                }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let videoId = comps.queryItems?.first(where: { $0.name == "v" })?.value
            ?? (url.host == "youtu.be" ? url.pathComponents.dropFirst().first : nil)
        guard let id = videoId, !id.isEmpty else { return }
        let track = Track(id: id, title: "YouTube Track", artist: "Loading...", duration: 0)
        audio.play(track, store: store)
    }
}
