import SwiftUI

struct ExploreView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @State private var exploreShelves: [HomeShelf] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Collab Themes")
                        .font(VoxtronaFont.display(20, weight: .bold))
                        .padding(.horizontal)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 14)], spacing: 14) {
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
                                        .frame(height: 118)
                                        .clipped()
                                        .clipShape(.rect(cornerRadius: 16, style: .continuous))
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pack.name)
                                                .font(VoxtronaFont.body(14, weight: .bold))
                                                .lineLimit(1)
                                            Text(pack.subtitle)
                                                .font(VoxtronaFont.body(11))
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
                                .padding(10)
                                .voxtronaGlassCard(cornerRadius: 20, tint: Color(hex: pack.primaryHex), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }

                ForEach(exploreShelves) { shelf in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(shelf.title)
                            .font(VoxtronaFont.display(18, weight: .bold))
                            .padding(.horizontal)
                        ForEach(shelf.items.prefix(6)) { item in
                            if case .track(let track) = item {
                                Button {
                                    audio.play(track, store: store)
                                } label: {
                                    HStack(spacing: 12) {
                                        AsyncImage(url: track.artworkURL) { $0.resizable().scaledToFill() } placeholder: {
                                            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
                                        }
                                        .frame(width: 46, height: 46)
                                        .clipShape(.rect(cornerRadius: 8))
                                        VStack(alignment: .leading) {
                                            Text(track.title).font(VoxtronaFont.body(14, weight: .semibold)).lineLimit(1)
                                            Text(track.artist).font(VoxtronaFont.body(12)).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "play.fill").font(.caption)
                                    }
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.vertical)
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.35))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Explore")
        .task {
            if exploreShelves.isEmpty {
                exploreShelves = (try? await InnerTubeClient.shared.fetchExplore()) ?? []
            }
        }
    }
}
