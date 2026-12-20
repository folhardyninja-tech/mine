import SwiftUI

struct SearchView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @Binding var searchText: String
    @State private var filter: SearchFilter = .songs
    @State private var results: [ShelfItem] = []
    @State private var isSearching = false
    @State private var errorText: String?
    @State private var debounceTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(SearchFilter.allCases) { f in
                            Button(f.rawValue) {
                                filter = f
                                Task { await runSearch() }
                            }
                            .font(VoxtronaFont.body(13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .glassEffect(
                                filter == f
                                    ? .regular.tint(audio.palette.primary.opacity(0.42)).interactive()
                                    : .regular.interactive(),
                                in: .capsule
                            )
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }

            List {
                if searchText.isEmpty && !store.searchHistory.isEmpty {
                    Section("Recent Searches") {
                        ForEach(store.searchHistory, id: \.self) { term in
                            Button(term) {
                                searchText = term
                                Task { await runSearch() }
                            }
                        }
                    }
                }

                if let errorText {
                    Section {
                        Text(errorText).font(.footnote).foregroundStyle(.orange)
                    }
                }

                if isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(results) { item in
                        if case .track(let track) = item {
                            Button {
                                let tracks = results.compactMap { entry -> Track? in
                                    if case .track(let t) = entry { return t }
                                    return nil
                                }
                                audio.play(track, queue: tracks, store: store)
                            } label: {
                                rowContent(title: track.title, subtitle: track.artist, artworkURL: track.artworkURL, duration: track.duration > 0 ? track.formattedDuration : nil)
                            }
                        } else if let route = item.collectionRoute {
                            NavigationLink(value: route) {
                                rowContent(title: item.title, subtitle: item.subtitle, artworkURL: item.artworkURL, duration: nil)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.3))
        .navigationTitle("Search")
        .navigationDestination(for: CollectionRoute.self) { route in
            CollectionDetailView(route: route)
        }
        .onSubmit(of: .search) {
            store.addSearchHistory(searchText)
            debounceTask?.cancel()
            Task { await runSearch() }
        }
        .onChange(of: searchText) { _, val in
            debounceTask?.cancel()
            let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                results = []
                errorText = nil
                return
            }
            guard trimmed.count >= 2 else { return }
            debounceTask = Task {
                try? await Task.sleep(for: .milliseconds(380))
                guard !Task.isCancelled else { return }
                await runSearch()
            }
        }
    }

    private func rowContent(title: String, subtitle: String, artworkURL: URL?, duration: String?) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: artworkURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.1))
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(VoxtronaFont.body(15, weight: .semibold)).lineLimit(1)
                Text(subtitle).font(VoxtronaFont.body(13)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let duration {
                Text(duration).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func runSearch() async {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        errorText = nil
        do {
            results = try await InnerTubeClient.shared.search(query: q, filter: filter)
        } catch {
            errorText = "Pencarian gagal: \(error.localizedDescription)"
        }
        isSearching = false
    }
}
