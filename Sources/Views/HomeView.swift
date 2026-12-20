import SwiftUI

struct HomeView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @Binding var showSettings: Bool
    @State private var shelves: [HomeShelf] = []
    @State private var isLoading = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if !store.history.isEmpty {
                    shelfSection(title: "Recently Played", tracks: Array(store.history.prefix(12)))
                }

                ForEach(shelves) { shelf in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(shelf.title)
                            .font(VoxtronaFont.display(20, weight: .bold))
                            .padding(.horizontal)
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 14) {
                                ForEach(shelf.items) { item in
                                    Button {
                                        if case .track(let t) = item {
                                            let shelfTracks = shelf.items.compactMap { entry -> Track? in
                                                if case .track(let tr) = entry { return tr }
                                                return nil
                                            }
                                            audio.play(t, queue: shelfTracks, store: store)
                                        }
                                    } label: {
                                        trackCard(title: item.title, subtitle: item.subtitle, artworkURL: item.artworkURL)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                if shelves.isEmpty && store.history.isEmpty {
                    if isLoading {
                        ProgressView("Loading YouTube Music feed...")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    } else {
                        ContentUnavailableView(
                            "Feed kosong",
                            systemImage: "music.note",
                            description: Text("Tarik ke bawah untuk memuat beranda YouTube Music.")
                        )
                    }
                }
            }
            .padding(.vertical)
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.35))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Voxtrona")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                }
                .buttonStyle(.glass)
            }
        }
        .task {
            if shelves.isEmpty { await reload() }
        }
        .refreshable {
            await reload()
        }
    }

    private func shelfSection(title: String, tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(VoxtronaFont.display(20, weight: .bold))
                .padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(tracks) { track in
                        Button {
                            audio.play(track, queue: tracks, store: store)
                        } label: {
                            trackCard(title: track.title, subtitle: track.artist, artworkURL: track.artworkURL)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func trackCard(title: String, subtitle: String, artworkURL: URL?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: artworkURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.1))
                    .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
            }
            .frame(width: 148, height: 148)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            Text(title)
                .font(VoxtronaFont.body(14, weight: .semibold))
                .lineLimit(1)
            Text(subtitle)
                .font(VoxtronaFont.body(12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 148, alignment: .leading)
    }

    private func reload() async {
        isLoading = true
        if let loaded = try? await InnerTubeClient.shared.fetchHome(), !loaded.isEmpty {
            shelves = loaded
        }
        isLoading = false
    }
}
