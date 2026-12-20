import SwiftUI

struct HomeView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @Binding var showSettings: Bool

    @State private var shelves: [HomeShelf] = []
    @State private var chips: [ChipFilter] = ChipFilter.defaults
    @State private var selectedChip: ChipFilter = ChipFilter.defaults[0]
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                // YouTube Music Liquid Glass Mood Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(chips) { chip in
                                Button {
                                    guard selectedChip.id != chip.id else { return }
                                    selectedChip = chip
                                    Task { await reload(for: chip) }
                                } label: {
                                    Text(chip.title)
                                        .font(VoxtronaFont.body(13, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                }
                                .glassEffect(
                                    selectedChip.id == chip.id
                                        ? .regular.tint(audio.palette.primary.opacity(0.45)).interactive()
                                        : .regular.interactive(),
                                    in: .capsule
                                )
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                // Active Mode Status Strip
                if store.streamingQuality == .lossless || audio.console.spatialProfile != .off {
                    HStack(spacing: 8) {
                        if store.streamingQuality == .lossless {
                            FormatBadge(
                                text: store.hasLosslessAddon ? "LOSSLESS + OPTIVIEW" : "OPTIVIEW · ADDON OFF",
                                symbol: "waveform",
                                highlighted: store.hasLosslessAddon
                            )
                        }
                        if let badge = audio.console.spatialProfile.badgeText {
                            FormatBadge(text: badge, symbol: audio.console.spatialProfile.symbolName, tint: audio.palette.primary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal)
                }

                if !store.history.isEmpty && selectedChip.id == "all" {
                    quickPicksRowSection(title: "Listen again", tracks: Array(store.history.prefix(10)))
                }

                ForEach(Array(shelves.enumerated()), id: \.element.id) { idx, shelf in
                    if idx == 0 && shelf.items.allSatisfy({ if case .track = $0 { return true }; return false }) {
                        let tracks = shelf.items.compactMap { entry -> Track? in
                            if case .track(let t) = entry { return t }
                            return nil
                        }
                        quickPicksListSection(title: shelf.title, tracks: tracks)
                    } else {
                        shelfCarousel(shelf: shelf)
                    }
                }

                if isLoading && shelves.isEmpty {
                    VStack(spacing: 14) {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("Menghubungkan ke YouTube Music...")
                            .font(VoxtronaFont.body(14))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
                } else if let errorMessage, shelves.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 36))
                            .foregroundStyle(audio.palette.primary)
                        Text("Gagal memuat beranda YouTube Music")
                            .font(VoxtronaFont.display(17, weight: .bold))
                        Text(errorMessage)
                            .font(VoxtronaFont.body(13))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 10) {
                            Button("Coba lagi") { Task { await reload(for: selectedChip) } }
                                .buttonStyle(.glass)
                            Button("Buka Settings") { showSettings = true }
                                .buttonStyle(.glass)
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity)
                    .voxtronaGlassCard(cornerRadius: 24)
                    .padding(.horizontal)
                    .padding(.top, 28)
                } else if shelves.isEmpty && store.history.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("Beranda belum terisi")
                            .font(VoxtronaFont.display(17, weight: .bold))
                        Text("Tarik ke bawah atau buka tab Search untuk mencari lagu YouTube Music.")
                            .font(VoxtronaFont.body(13))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Muat ulang") { Task { await reload(for: selectedChip) } }
                            .buttonStyle(.glass)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.42))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationDestination(for: CollectionRoute.self) { route in
            CollectionDetailView(route: route)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                YTMusicBrandMark(accent: audio.palette.primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: store.hasSignedInCookie ? "person.crop.circle.fill" : "gearshape.fill")
                }
                .buttonStyle(.glass)
            }
        }
        .task {
            if shelves.isEmpty { await reload(for: selectedChip) }
        }
        .refreshable {
            await reload(for: selectedChip)
        }
    }

    private func quickPicksRowSection(title: String, tracks: [Track]) -> some View {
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
                            mediaCard(title: track.title, subtitle: track.artist, artworkURL: track.artworkURL, isCircle: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func quickPicksListSection(title: String, tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(VoxtronaFont.display(20, weight: .bold))
                .padding(.horizontal)

            let pages = stride(from: 0, to: min(tracks.count, 16), by: 4).map {
                Array(tracks[$0..<min($0 + 4, tracks.count)])
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { _, group in
                        VStack(spacing: 6) {
                            ForEach(group) { track in
                                Button {
                                    audio.play(track, queue: tracks, store: store)
                                } label: {
                                    HStack(spacing: 12) {
                                        AsyncImage(url: track.artworkURL) { img in
                                            img.resizable().scaledToFill()
                                        } placeholder: {
                                            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
                                        }
                                        .frame(width: 48, height: 48)
                                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(track.title)
                                                .font(VoxtronaFont.body(14, weight: .semibold))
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
                                        } else {
                                            Menu {
                                                Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                                                    audio.playNextInQueue(track)
                                                }
                                                Button(store.isFavorite(track) ? "Remove Favorite" : "Add to Favorites", systemImage: "heart") {
                                                    store.toggleFavorite(track)
                                                }
                                            } label: {
                                                Image(systemName: "ellipsis")
                                                    .foregroundStyle(.secondary)
                                                    .frame(width: 28, height: 28)
                                            }
                                        }
                                    }
                                    .padding(.vertical, 4)
                                    .padding(.horizontal, 8)
                                    .frame(width: 300)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                        .voxtronaGlassCard(cornerRadius: 20)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func shelfCarousel(shelf: HomeShelf) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(shelf.title)
                .font(VoxtronaFont.display(20, weight: .bold))
                .padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(shelf.items) { item in
                        if case .track(let t) = item {
                            Button {
                                let shelfTracks = shelf.items.compactMap { entry -> Track? in
                                    if case .track(let tr) = entry { return tr }
                                    return nil
                                }
                                audio.play(t, queue: shelfTracks, store: store)
                            } label: {
                                mediaCard(title: item.title, subtitle: item.subtitle, artworkURL: item.artworkURL, isCircle: false)
                            }
                            .buttonStyle(.plain)
                        } else if let route = item.collectionRoute {
                            NavigationLink(value: route) {
                                let isArtist = { if case .artist = item { return true }; return false }()
                                mediaCard(title: item.title, subtitle: item.subtitle, artworkURL: item.artworkURL, isCircle: isArtist)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func mediaCard(title: String, subtitle: String, artworkURL: URL?, isCircle: Bool) -> some View {
        VStack(alignment: isCircle ? .center : .leading, spacing: 7) {
            AsyncImage(url: artworkURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: isCircle ? 74 : 16, style: .continuous)
                    .fill(.white.opacity(0.1))
                    .overlay(Image(systemName: isCircle ? "person.fill" : "music.note").foregroundStyle(.secondary))
            }
            .frame(width: 148, height: 148)
            .clipShape(.rect(cornerRadius: isCircle ? 74 : 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: isCircle ? 74 : 16, style: .continuous)
                    .stroke(.white.opacity(0.1), lineWidth: 0.7)
            )
            Text(title)
                .font(VoxtronaFont.body(14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(subtitle)
                .font(VoxtronaFont.body(12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 148, alignment: isCircle ? .center : .leading)
    }

    private func reload(for chip: ChipFilter) async {
        isLoading = true
        errorMessage = nil
        do {
            if chip.id == "all" {
                let home = try await InnerTubeClient.shared.fetchHome()
                shelves = home.shelves
                if !home.chips.isEmpty {
                    chips = [ChipFilter.defaults[0]] + home.chips.prefix(8)
                }
            } else if let params = chip.params, !params.isEmpty {
                let home = try await InnerTubeClient.shared.fetchHome(params: params)
                shelves = home.shelves
            } else if let q = chip.fallbackQuery {
                let items = try await InnerTubeClient.shared.search(query: q, filter: .songs)
                shelves = items.isEmpty ? [] : [HomeShelf(id: "chip_\(chip.id)", title: chip.title, items: items)]
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
