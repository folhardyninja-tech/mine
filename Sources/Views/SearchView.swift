import SwiftUI

struct SearchView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @Binding var searchText: String
    @State private var filter: SearchFilter = .songs
    @State private var results: [Track] = []
    @State private var isSearching = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SearchFilter.allCases) { f in
                        Button(f.rawValue) {
                            filter = f
                            Task { await runSearch() }
                        }
                        .font(VoxtronaFont.body(13, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .glassEffect(filter == f ? .regular.tint(audio.palette.primary.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)
                        .buttonStyle(.plain)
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

                if isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else {
                    ForEach(results) { track in
                        Button {
                            audio.play(track, queue: results, store: store)
                        } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: track.artworkURL) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.1))
                                }
                                .frame(width: 48, height: 48)
                                .clipShape(.rect(cornerRadius: 8, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title).font(VoxtronaFont.body(15, weight: .semibold)).lineLimit(1)
                                    Text(track.artist).font(VoxtronaFont.body(13)).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .background(AmbientBackdrop(palette: audio.palette, intensity: 0.3))
        .navigationTitle("Search")
        .onSubmit(of: .search) {
            store.addSearchHistory(searchText)
            Task { await runSearch() }
        }
        .onChange(of: searchText) { _, val in
            if val.trimmingCharacters(in: .whitespaces).count >= 3 {
                Task { await runSearch() }
            } else if val.isEmpty {
                results = []
            }
        }
    }

    private func runSearch() async {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        results = (try? await InnerTubeClient.shared.search(query: q, filter: filter)) ?? []
        isSearching = false
    }
}
