import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @State private var showImporter = false
    @State private var showNewPlaylist = false
    @State private var showPlaylistImport = false
    @State private var newPlaylistName = ""
    @State private var importLink = ""
    @State private var statusText: String?
    @State private var isSyncingYT = false

    var body: some View {
        List {
            Section("Actions") {
                if store.hasSignedInCookie {
                    Button {
                        Task { await syncLikedMusic() }
                    } label: {
                        HStack {
                            Label("Sync YT Music Liked Songs", systemImage: "arrow.triangle.2.circlepath")
                            Spacer()
                            if isSyncingYT { ProgressView().controlSize(.small) }
                        }
                    }
                }
                Button { showImporter = true } label: {
                    Label("Import Audio File (FLAC / ALAC / WAV / M4A)", systemImage: "folder.badge.plus")
                }
                Button { showNewPlaylist = true } label: {
                    Label("New Playlist", systemImage: "plus.rectangle.on.rectangle")
                }
                Button { showPlaylistImport = true } label: {
                    Label("Import Spotify / Apple Link", systemImage: "link.badge.plus")
                }
            }

            if let statusText {
                Section {
                    Text(statusText).font(.footnote).foregroundStyle(.secondary)
                }
            }

            if !store.favorites.isEmpty {
                Section("Favorites (\(store.favorites.count))") {
                    ForEach(store.favorites) { track in
                        Button {
                            audio.play(track, queue: store.favorites, store: store)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(track.title).font(VoxtronaFont.body(15, weight: .semibold)).lineLimit(1)
                                    Text(track.artist).font(VoxtronaFont.body(12)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "heart.fill").foregroundStyle(.pink).font(.caption)
                            }
                        }
                    }
                }
            }

            if !store.downloads.isEmpty {
                Section("Offline & Local Hi-Res (\(store.downloads.count))") {
                    ForEach(store.downloads) { item in
                        Button {
                            audio.play(item.track, store: store)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.track.title).font(VoxtronaFont.body(15, weight: .semibold)).lineLimit(1)
                                    Text("\(item.track.artist) · \(ByteCountFormatter.string(fromByteCount: item.bytesTotal, countStyle: .file))")
                                        .font(VoxtronaFont.body(12)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if let fmt = item.track.formatLabel {
                                    FormatBadge(text: fmt, symbol: nil, highlighted: fmt.contains("FLAC") || fmt.contains("ALAC") || fmt.contains("LOSSLESS"))
                                }
                            }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) {
                                store.removeDownload(item.id)
                            }
                        }
                    }
                }
            }

            if !store.playlists.isEmpty {
                Section("Playlists") {
                    ForEach(store.playlists) { pl in
                        NavigationLink {
                            List(pl.tracks) { t in
                                Button {
                                    audio.play(t, queue: pl.tracks, store: store)
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(t.title).font(VoxtronaFont.body(15, weight: .semibold))
                                        Text(t.artist).font(VoxtronaFont.body(12)).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .navigationTitle(pl.name)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(pl.name).font(VoxtronaFont.body(15, weight: .semibold))
                                Text("\(pl.tracks.count) tracks")
                                    .font(VoxtronaFont.body(12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if !audio.queue.isEmpty {
                Section("Up Next Queue") {
                    ForEach(audio.queue) { t in
                        Button {
                            audio.play(t, store: store)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(t.title).lineLimit(1)
                                    Text(t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if audio.currentTrack?.id == t.id {
                                    EqualizerBarsView(isPlaying: audio.isPlaying, tint: audio.palette.primary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.3))
        .navigationTitle("Library")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio]) { res in
            guard case .success(let url) = res, url.startAccessingSecurityScopedResource() else { return }
            defer { url.stopAccessingSecurityScopedResource() }
            let dst = PersistenceStore.downloadsDirectory.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: dst)
            try? FileManager.default.copyItem(at: url, to: dst)
            let ext = url.pathExtension.uppercased()
            let track = Track(
                id: UUID().uuidString,
                title: url.deletingPathExtension().lastPathComponent,
                artist: "Local Audio",
                duration: 0,
                isLocal: true,
                localFileName: url.lastPathComponent,
                formatLabel: ext.isEmpty ? "LOCAL" : ext
            )
            let item = DownloadItem(
                id: track.id,
                track: track,
                audioFileName: url.lastPathComponent,
                lyricsFileName: nil,
                bytesTotal: (try? FileManager.default.attributesOfItem(atPath: dst.path)[.size] as? Int64) ?? 0,
                downloadedAt: Date()
            )
            store.registerDownload(item)
            audio.play(track, store: store)
        }
        .alert("New Playlist", isPresented: $showNewPlaylist) {
            TextField("Playlist name", text: $newPlaylistName)
            Button("Create") {
                _ = store.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Import Playlist Link", isPresented: $showPlaylistImport) {
            TextField("Spotify or Apple Music URL", text: $importLink)
            Button("Import") {
                let raw = importLink
                importLink = ""
                Task {
                    statusText = "Importing playlist..."
                    do {
                        let pl = try await PlaylistImporterService.shared.importFromURL(raw)
                        store.playlists.insert(pl, at: 0)
                        store.save()
                        statusText = "Imported \(pl.name) (\(pl.tracks.count) tracks matched)."
                    } catch {
                        statusText = "Import failed: \(error.localizedDescription)"
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func syncLikedMusic() async {
        isSyncingYT = true
        statusText = "Menyinkronkan Liked Songs..."
        do {
            let liked = try await InnerTubeClient.shared.fetchLikedLibrary()
            var added = 0
            for t in liked.reversed() where !store.isFavorite(t) {
                store.favorites.insert(t, at: 0)
                added += 1
            }
            store.save()
            statusText = "Sinkronisasi selesai: \(liked.count) lagu ditemukan (\(added) baru)."
        } catch {
            statusText = "Gagal sinkron: \(error.localizedDescription)"
        }
        isSyncingYT = false
    }
}
