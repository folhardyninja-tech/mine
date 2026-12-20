import SwiftUI
import AVKit

struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.activeTintColor = .systemPink
        view.tintColor = .white
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

enum PlayerPane: String, CaseIterable, Identifiable {
    case song = "Song"
    case lyrics = "Lyrics"
    case queue = "Up Next"
    var id: String { rawValue }
}

struct FullPlayerView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pane: PlayerPane = .song
    @State private var showConsole = false
    @State private var isDragging = false
    @State private var dragValue: Double = 0
    @State private var isDownloading = false
    @State private var statusToast: String?

    var body: some View {
        ZStack {
            AmbientBackdrop(palette: audio.palette, intensity: 0.88)
                .backgroundExtensionEffect()

            VStack(spacing: 16) {
                Capsule()
                    .fill(.white.opacity(0.35))
                    .frame(width: 40, height: 5)
                    .padding(.top, 10)
                    .onTapGesture { dismiss() }

                // Liquid Glass Pane Switcher (YouTube Music style)
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 4) {
                        ForEach(PlayerPane.allCases) { p in
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { pane = p }
                            } label: {
                                Text(p.rawValue)
                                    .font(VoxtronaFont.body(12.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(pane == p ? 1 : 0.65))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                            }
                            .glassEffect(
                                pane == p
                                    ? .regular.tint(.white.opacity(0.22)).interactive()
                                    : .regular.interactive(),
                                in: .capsule
                            )
                            .buttonStyle(.plain)
                        }
                    }
                }

                Group {
                    switch pane {
                    case .song: artworkView
                    case .lyrics: SyncedLyricsView()
                    case .queue: queuePane
                    }
                }
                .frame(maxHeight: 340)

                trackHeader

                // Tappable Codec + Spatial Badge Strip
                HStack(spacing: 8) {
                    Button { showConsole = true } label: {
                        FormatBadge(
                            text: audio.activeStreamLabel,
                            symbol: audio.isCurrentLossless ? "waveform" : "antenna.radiowaves.left.and.right",
                            highlighted: audio.isCurrentLossless
                        )
                    }
                    .buttonStyle(.plain)

                    if let spBadge = audio.activeSpatialBadge {
                        Button { showConsole = true } label: {
                            FormatBadge(
                                text: spBadge,
                                symbol: audio.console.spatialProfile.symbolName,
                                tint: audio.palette.primary
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if audio.isUsingRealDSP {
                        FormatBadge(text: "DSP ON", symbol: "slider.horizontal.3", tint: .green)
                    }

                    Spacer()
                }

                scrubberView
                transportControls
                utilityGlassBar

                if let msg = audio.bufferingMessage ?? audio.errorMessage ?? statusToast {
                    Text(msg)
                        .font(VoxtronaFont.body(11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showConsole) {
            AudioConsoleSheet()
        }
    }

    private var artworkView: some View {
        AsyncImage(url: audio.currentTrack?.artworkURL) { img in
            img.resizable().scaledToFill()
        } placeholder: {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.white.opacity(0.1))
                .overlay(Image("voxtrona_logo").resizable().scaledToFit().frame(width: 96).opacity(0.45))
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .scaleEffect(audio.isPlaying ? 1.0 : 0.92)
        .shadow(color: .black.opacity(0.45), radius: 28, y: 18)
        .animation(.spring(response: 0.45, dampingFraction: 0.72), value: audio.isPlaying)
    }

    private var queuePane: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(audio.queue) { t in
                    Button {
                        audio.play(t, store: store)
                    } label: {
                        HStack(spacing: 12) {
                            AsyncImage(url: t.artworkURL) { img in
                                img.resizable().scaledToFill()
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
                            }
                            .frame(width: 44, height: 44)
                            .clipShape(.rect(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(VoxtronaFont.body(14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                                Text(t.artist).font(VoxtronaFont.body(12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                            }
                            Spacer()
                            if audio.currentTrack?.id == t.id {
                                EqualizerBarsView(isPlaying: audio.isPlaying, tint: audio.palette.primary)
                            }
                        }
                        .padding(8)
                        .voxtronaGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private var trackHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(audio.currentTrack?.title ?? "Nothing Playing")
                    .font(VoxtronaFont.display(22, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(audio.currentTrack?.artist ?? "")
                    .font(VoxtronaFont.body(15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            Spacer()
            if let track = audio.currentTrack {
                Button {
                    store.toggleFavorite(track)
                } label: {
                    Image(systemName: store.isFavorite(track) ? "heart.fill" : "heart")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(store.isFavorite(track) ? .pink : .white)
                        .frame(width: 42, height: 42)
                }
                .glassEffect(.regular.interactive(), in: .circle)
            }
        }
    }

    private var scrubberView: some View {
        let maxD = max(audio.duration, 1)
        let current = isDragging ? dragValue : audio.currentTime
        return VStack(spacing: 6) {
            Slider(value: Binding(
                get: { min(current, maxD) },
                set: { dragValue = $0; isDragging = true }
            ), in: 0...maxD) { editing in
                if !editing {
                    audio.seek(to: dragValue)
                    isDragging = false
                }
            }
            .tint(.white)

            HStack {
                Text(format(current))
                Spacer()
                if !audio.activeSourceName.isEmpty {
                    Text(audio.activeSourceName)
                        .font(VoxtronaFont.body(10.5))
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                Text("-" + format(max(0, maxD - current)))
            }
            .font(VoxtronaFont.body(11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.7))
        }
    }

    private var transportControls: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 16) {
                Button { audio.isShuffled.toggle() } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(audio.isShuffled ? audio.palette.primary : .white)
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                Button { audio.previous() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 24))
                        .frame(width: 54, height: 54)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                Button { audio.togglePlayPause() } label: {
                    if audio.isBuffering {
                        ProgressView().tint(.white).frame(width: 72, height: 72)
                    } else {
                        Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30, weight: .bold))
                            .frame(width: 72, height: 72)
                    }
                }
                .glassEffect(.regular.tint(audio.palette.primary.opacity(0.42)).interactive(), in: .circle)

                Button { audio.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 24))
                        .frame(width: 54, height: 54)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                Button { audio.repeatMode = audio.repeatMode.next } label: {
                    Image(systemName: audio.repeatMode.systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(audio.repeatMode == .off ? .white : audio.palette.primary)
                        .frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: .circle)
            }
        }
        .foregroundStyle(.white)
    }

    private var utilityGlassBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring) { pane = (pane == .lyrics ? .song : .lyrics) }
                } label: {
                    Label("Lyrics", systemImage: "quote.bubble")
                        .font(VoxtronaFont.body(13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .glassEffect(pane == .lyrics ? .regular.tint(audio.palette.primary.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)

                Button { showConsole = true } label: {
                    Label("Spatial / EQ", systemImage: "airpodspro")
                        .font(VoxtronaFont.body(13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .glassEffect(audio.console.spatialProfile != .off ? .regular.tint(audio.palette.primary.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)

                if let track = audio.currentTrack, !track.isLocal {
                    Button {
                        Task { await downloadCurrent(track) }
                    } label: {
                        if isDownloading {
                            ProgressView().tint(.white).frame(width: 40, height: 40)
                        } else {
                            Image(systemName: store.isDownloaded(track.id) != nil ? "checkmark.circle.fill" : "arrow.down.circle")
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: 40, height: 40)
                        }
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                }

                AirPlayRoutePicker()
                    .frame(width: 40, height: 40)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
        }
        .foregroundStyle(.white)
    }

    private func downloadCurrent(_ track: Track) async {
        guard !isDownloading, store.isDownloaded(track.id) == nil else { return }
        isDownloading = true
        do {
            let item = try await DownloadManager.shared.downloadTrack(
                track,
                quality: store.streamingQuality,
                addonURL: store.losslessAddonURL,
                addonToken: store.losslessAddonToken
            )
            store.registerDownload(item)
            statusToast = "Tersimpan offline (\(item.track.formatLabel ?? "Audio"))."
        } catch {
            statusToast = "Download gagal: \(error.localizedDescription)"
        }
        isDownloading = false
    }

    private func format(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct SyncedLyricsView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if let lyrics = audio.lyrics, !lyrics.lines.isEmpty {
                    let adjusted = audio.currentTime + store.lyricsOffsetSeconds
                    let active = lyrics.lines.lastIndex(where: { $0.timestamp <= adjusted }) ?? 0
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(lyrics.lines.enumerated()), id: \.element.id) { idx, line in
                            Text(line.text)
                                .font(VoxtronaFont.display(idx == active ? 24 : 19, weight: idx == active ? .bold : .medium))
                                .foregroundStyle(.white.opacity(idx == active ? 1 : 0.4))
                                .blur(radius: idx == active ? 0 : 0.6)
                                .id(line.id)
                                .onTapGesture {
                                    if lyrics.isSynced { audio.seek(to: max(0, line.timestamp - store.lyricsOffsetSeconds)) }
                                }
                        }
                        Text("Source: \(lyrics.provider.rawValue)")
                            .font(VoxtronaFont.body(11))
                            .foregroundStyle(.white.opacity(0.45))
                            .padding(.top, 12)
                    }
                    .padding(.vertical, 20)
                    .onChange(of: active) { _, idx in
                        if idx < lyrics.lines.count {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                proxy.scrollTo(lyrics.lines[idx].id, anchor: .center)
                            }
                        }
                    }
                } else {
                    Text("Lirik belum tersedia untuk lagu ini")
                        .font(VoxtronaFont.body(15))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 80)
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
    }
}
