import SwiftUI

struct RootTabView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @State private var selectedTab: AppTab = .home
    @State private var searchText = ""
    @State private var showFullPlayer = false
    @State private var showSettings = false

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack { HomeView(showSettings: $showSettings) }
            }
            Tab("Explore", systemImage: "safari.fill", value: AppTab.explore) {
                NavigationStack { ExploreView() }
            }
            Tab("Library", systemImage: "music.note.list", value: AppTab.library) {
                NavigationStack { LibraryView() }
            }
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                NavigationStack { SearchView(searchText: $searchText) }
                    .searchable(text: $searchText, prompt: "Songs, artists, albums, playlists")
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: audio.currentTrack != nil) {
            if let track = audio.currentTrack {
                MiniPlayerAccessory(track: track) { showFullPlayer = true }
            }
        }
        .tint(audio.palette.primary)
        .fullScreenCover(isPresented: $showFullPlayer) {
            FullPlayerView()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .onAppear {
            audio.palette = .from(collab: CollabPack.find(store.activeCollabId))
            audio.attach(store: store)
            Task { await InnerTubeClient.shared.setCookie(store.userCookie) }
        }
    }
}
