import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(PersistenceStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var iconError: String?
    @State private var connectionResult: String?
    @State private var isTestingYT = false
    @State private var addonResult: String?
    @State private var isTestingAddon = false
    @State private var cacheBytes: Int64 = 0

    var body: some View {
        @Bindable var store = store
        @Bindable var audio = audio

        NavigationStack {
            Form {
                // 1. Audio Quality (mirroring Voxtrona Android v5.2.7058)
                Section {
                    ForEach([AudioQuality.medium, .lossless, .high, .auto, .low]) { q in
                        Button {
                            store.streamingQuality = q
                            if q == .lossless {
                                audio.console.optiViewEnabled = true
                                audio.applyConsole()
                            }
                            store.save()
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(q.rawValue)
                                        .font(VoxtronaFont.body(15, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(q.subtitle)
                                        .font(VoxtronaFont.body(12))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.streamingQuality == q {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(audio.palette.primary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Audio Quality")
                } footer: {
                    Text("YouTube Music sendiri maksimal mengirim AAC ~128 kbps (Gratis) atau ~256 kbps (Premium). Mode 'Lossless with Dolby OptiView' otomatis menarik FLAC/ALAC dari Lossless Addon di bawah, dan fallback ke AAC YouTube Music jika tidak tersedia.")
                }

                // 2. Lossless Addon Endpoint
                Section {
                    TextField("https://server-addon-kamu.tld", text: $store.losslessAddonURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Bearer Token (opsional)", text: $store.losslessAddonToken)
                    HStack {
                        Button("Simpan Addon") {
                            store.save()
                            addonResult = "Pengaturan addon disimpan."
                        }
                        Spacer()
                        Button {
                            Task { await testAddon() }
                        } label: {
                            if isTestingAddon { ProgressView().controlSize(.small) } else { Text("Test Addon") }
                        }
                    }
                    if let addonResult {
                        Text(addonResult).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Lossless Addon Server (FLAC / ALAC)")
                } footer: {
                    Text("Mendukung endpoint JSON GET /stream?title=...&artist=...&videoId=... yang mengembalikan {\"url\": \"...flac\", \"codec\": \"FLAC\", \"bitDepth\": 24, \"sampleRate\": 96000}. Mendukung server lokal HTTP maupun HTTPS.")
                }

                // 3. Spatial Audio (mirroring Android choices directly in Settings!)
                Section {
                    ForEach(SpatialAudioProfile.allCases) { sp in
                        Button {
                            audio.console.spatialProfile = sp
                            audio.applyConsole()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: sp.symbolName)
                                    .foregroundStyle(audio.console.spatialProfile == sp ? audio.palette.primary : .secondary)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sp.rawValue)
                                        .font(VoxtronaFont.body(15, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(sp.subtitle)
                                        .font(VoxtronaFont.body(12))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if audio.console.spatialProfile == sp {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(audio.palette.primary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Toggle("Auto-buffer streaming untuk Spatial & EQ", isOn: $audio.console.autoBufferForDSP)
                } header: {
                    Text("Spatial Audio")
                }

                // 4. YouTube Music Account & Connection Diagnostics
                Section {
                    HStack {
                        Text("Status Akun")
                        Spacer()
                        Text(store.hasSignedInCookie ? "Signed in (SAPISIDHASH)" : "Guest Mode")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.hasSignedInCookie ? .green : .secondary)
                    }
                    SecureField("Paste Cookie music.youtube.com (berisi SAPISID)", text: $store.userCookie)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        Button("Apply Cookie") {
                            store.save()
                            Task {
                                await InnerTubeClient.shared.setCookie(store.userCookie)
                                await testYTConnection()
                            }
                        }
                        Spacer()
                        Button {
                            Task { await testYTConnection() }
                        } label: {
                            if isTestingYT { ProgressView().controlSize(.small) } else { Text("Test Connection") }
                        }
                    }
                    if let connectionResult {
                        Text(connectionResult).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("YouTube Music Account")
                } footer: {
                    Text("Opsional. Guest mode tetap bisa memuat feed & search publik. Cookie yang menyertakan SAPISID dibutuhkan untuk sinkron Liked Songs dan stream 256 kbps YT Premium.")
                }

                // 5. Playback & Lyrics
                Section("Playback & Lyrics") {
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

                // 6. Stream Cache
                Section("DSP Stream Cache") {
                    HStack {
                        Text("Ukuran Cache")
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file))
                            .foregroundStyle(.secondary)
                    }
                    Button("Bersihkan Cache Streaming", role: .destructive) {
                        store.clearStreamCache()
                        cacheBytes = store.streamCacheSizeBytes()
                    }
                }

                // 7. App Icon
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
                    LabeledContent("App", value: "Voxtrona Music (YT Glass)")
                    LabeledContent("Version", value: "5.2.7058 · Liquid Glass v2")
                }
            }
            .onAppear { cacheBytes = store.streamCacheSizeBytes() }
            .onChange(of: store.sponsorBlockEnabled) { _, _ in store.save() }
            .onChange(of: store.primaryLyricsProvider) { _, _ in store.save() }
            .onChange(of: store.lyricsOffsetSeconds) { _, _ in store.save() }
            .onChange(of: audio.console) { _, _ in audio.applyConsole() }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func testYTConnection() async {
        isTestingYT = true
        await InnerTubeClient.shared.setCookie(store.userCookie)
        connectionResult = await InnerTubeClient.shared.testConnection()
        isTestingYT = false
    }

    private func testAddon() async {
        isTestingAddon = true
        store.save()
        addonResult = await LosslessAddonService.shared.testAddon(baseURLString: store.losslessAddonURL, token: store.losslessAddonToken)
        isTestingAddon = false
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
