import SwiftUI

struct ExploreView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @State private var exploreShelves: [HomeShelf] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Liquid Glass Themes")
                        .font(VoxtronaFont.display(20, weight: .bold))
                        .padding(.horizontal)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 12) {
                            ForEach(CollabPack.all) { pack in
                                Button {
                                    store.activeCollabId = pack.id
                                    store.save()
                                    withAnimation(.easeInOut(duration: 0.35)) {
                                        audio.palette = .from(collab: pack)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Image(pack.assetName)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 150, height: 96)
                                            .clipped()
                                            .clipShape(.rect(cornerRadius: 14, style: .continuous))
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(pack.name)
                                                    .font(VoxtronaFont.body(13, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text(pack.subtitle)
                                                    .font(VoxtronaFont.body(10))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            if store.activeCollabId == pack.id {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(Color(hex: pack.primaryHex))
                                            }
                                        }
                                    }
                                    .padding(8)
                                    .frame(width: 166)
                                    .voxtronaGlassCard(cornerRadius: 18, tint: Color(hex: pack.primaryHex), interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                if isLoading && exploreShelves.isEmpty {
                    ProgressView("Memuat Explore YouTube Music...")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 36)
                } else if let errorMessage, exploreShelves.isEmpty {
                    VStack(spacing: 10) {
                        Text(errorMessage).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button("Coba lagi") { Task { await load() } }.buttonStyle(.glass)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }

                ForEach(exploreShelves) { shelf in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(shelf.title)
                            .font(VoxtronaFont.display(19, weight: .bold))
                            .padding(.horizontal)
                        ForEach(shelf.items.prefix(8)) { item in
                            if case .track(let track) = item {
                                Button {
                                    let list = shelf.items.compactMap { entry -> Track? in
                                        if case .track(let t) = entry { return t }
                                        return nil
                                    }
                                    audio.play(track, queue: list, store: store)
                                } label: {
                                    exploreRow(title: track.title, subtitle: track.artist, artworkURL: track.artworkURL, icon: "play.fill")
                                }
                                .buttonStyle(.plain)
                            } else if let route = item.collectionRoute {
                                NavigationLink(value: route) {
                                    exploreRow(title: item.title, subtitle: item.subtitle, artworkURL: item.artworkURL, icon: "chevron.right")
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.35))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Explore")
        .navigationDestination(for: CollectionRoute.self) { route in
            CollectionDetailView(route: route)
        }
        .task {
            if exploreShelves.isEmpty { await load() }
        }
        .refreshable {
            await load()
        }
    }

    private func exploreRow(title: String, subtitle: String, artworkURL: URL?, icon: String) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: artworkURL) { $0.resizable().scaledToFill() } placeholder: {
                RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(VoxtronaFont.body(14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Text(subtitle).font(VoxtronaFont.body(12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: icon).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 3)
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            exploreShelves = try await InnerTubeClient.shared.fetchExplore()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
