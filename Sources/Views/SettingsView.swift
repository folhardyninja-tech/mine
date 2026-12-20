import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(PersistenceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var iconError: String?

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section("Playback") {
                    Picker("Streaming Quality", selection: $store.streamingQuality) {
                        ForEach(AudioQuality.allCases) { q in
                            Text(q.rawValue).tag(q)
                        }
                    }
                    Toggle("SponsorBlock Skip", isOn: $store.sponsorBlockEnabled)
                    Picker("Primary Lyrics Source", selection: $store.primaryLyricsProvider) {
                        ForEach([LyricsProvider.lrclib, .simpMusic, .kugou, .youtube]) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Lyrics Timing Offset")
                            Spacer()
                            Text(String(format: "%+.1fs", store.lyricsOffsetSeconds))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $store.lyricsOffsetSeconds, in: -5...5, step: 0.1)
                    }
                }

                Section("Account Cookie (Optional)") {
                    SecureField("Paste YouTube Music Cookie", text: $store.userCookie)
                    Button("Apply Cookie") {
                        store.save()
                        Task { await InnerTubeClient.shared.setCookie(store.userCookie) }
                    }
                }

                Section("App Icon") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 12) {
                        ForEach(AppIconVariant.allCases) { variant in
                            Button {
                                applyIcon(variant)
                            } label: {
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(LinearGradient(colors: variant.previewColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 56, height: 56)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(store.selectedIcon == variant ? Color.white : Color.clear, lineWidth: 2)
                                        )
                                    Text(variant.rawValue).font(.caption2).lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                    if let iconError {
                        Text(iconError).font(.caption).foregroundStyle(.red)
                    }
                }

                Section("Listening Stats") {
                    LabeledContent("Total Plays", value: "\(store.stats.totalPlays)")
                    LabeledContent("Artists Heard", value: "\(store.stats.artistPlayCounts.count)")
                    LabeledContent("Badges", value: store.stats.earnedBadges.joined(separator: ", "))
                }

                Section("About") {
                    LabeledContent("App", value: "Voxtrona Music")
                    LabeledContent("Version", value: "5.2.7058 (iOS Liquid Glass)")
                }
            }
            .onChange(of: store.streamingQuality) { _, _ in store.save() }
            .onChange(of: store.sponsorBlockEnabled) { _, _ in store.save() }
            .onChange(of: store.primaryLyricsProvider) { _, _ in store.save() }
            .onChange(of: store.lyricsOffsetSeconds) { _, _ in store.save() }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func applyIcon(_ variant: AppIconVariant) {
        iconError = nil
        UIApplication.shared.setAlternateIconName(variant.alternateIconName) { err in
            Task { @MainActor in
                if let err {
                    iconError = err.localizedDescription
                } else {
                    store.selectedIcon = variant
                    store.save()
                }
            }
        }
    }
}
