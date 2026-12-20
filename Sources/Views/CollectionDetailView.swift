import SwiftUI

struct CollectionDetailView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    let route: CollectionRoute

    @State private var tracks: [Track] = []
    @State private var isLoading = true
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                AsyncImage(url: route.artworkURL) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.white.opacity(0.1))
                        .overlay(Image(systemName: "music.note.list").font(.largeTitle).foregroundStyle(.secondary))
                }
                .frame(width: 210, height: 210)
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
                .padding(.top, 12)

                VStack(spacing: 4) {
                    Text(route.title)
                        .font(VoxtronaFont.display(22, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text(route.subtitle)
                        .font(VoxtronaFont.body(14))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal)

                if !tracks.isEmpty {
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            Button {
                                audio.isShuffled = false
                                audio.play(tracks[0], queue: tracks, store: store)
                            } label: {
                                Label("Play All", systemImage: "play.fill")
                                    .font(VoxtronaFont.body(15, weight: .semibold))
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 12)
                            }
                            .glassEffect(.regular.tint(audio.palette.primary.opacity(0.4)).interactive(), in: .capsule)

                            Button {
                                audio.isShuffled = true
                                let pick = tracks.randomElement() ?? tracks[0]
                                audio.play(pick, queue: tracks, store: store)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(VoxtronaFont.body(15, weight: .semibold))
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 12)
                            }
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                    }
                    .foregroundStyle(.white)
                }

                if isLoading {
                    ProgressView("Memuat daftar lagu...")
                        .padding(.top, 40)
                } else if let errorText {
                    VStack(spacing: 10) {
                        Text(errorText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Coba lagi") { Task { await load() } }
                            .buttonStyle(.glass)
                    }
                    .padding(.top, 30)
                } else if tracks.isEmpty {
                    ContentUnavailableView("Belum ada lagu", systemImage: "music.note", description: Text("Coba buka koleksi lain dari YouTube Music."))
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                            Button {
                                audio.play(track, queue: tracks, store: store)
                            } label: {
                                HStack(spacing: 12) {
                                    Text("\(idx + 1)")
                                        .font(VoxtronaFont.body(13, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24)
                                    AsyncImage(url: track.artworkURL ?? route.artworkURL) { img in
                                        img.resizable().scaledToFill()
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
                                    }
                                    .frame(width: 46, height: 46)
                                    .clipShape(.rect(cornerRadius: 8, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(track.title)
                                            .font(VoxtronaFont.body(15, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(track.artist)
                                            .font(VoxtronaFont.body(12))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if audio.currentTrack?.id == track.id {
                                        EqualizerBarsView(isPlaying: audio.isPlaying, tint: audio.palette.primary)
                                    } else if track.duration > 0 {
                                        Text(track.formattedDuration)
                                            .font(.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 100)
                }
            }
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.45))
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        errorText = nil
        do {
            tracks = try await InnerTubeClient.shared.fetchCollection(browseId: route.browseId)
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
    }
}
