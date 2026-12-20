import SwiftUI

struct AudioConsoleSheet: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var audio = audio
        NavigationStack {
            Form {
                Section("10-Band Equalizer (Offline / Local DSP)") {
                    Toggle("Enable EQ", isOn: $audio.console.eqEnabled)
                    Picker("Preset", selection: $audio.console.preset) {
                        ForEach(EqualizerPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .onChange(of: audio.console.preset) { _, p in
                        if p != .custom {
                            audio.console.bandGains = p.gains
                        }
                        audio.applyConsole()
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(0..<10, id: \.self) { i in
                                VStack(spacing: 6) {
                                    Text(String(format: "%+.0f", audio.console.bandGains[i]))
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                    Slider(value: Binding(
                                        get: { audio.console.bandGains[i] },
                                        set: { val in
                                            audio.console.bandGains[i] = val
                                            audio.console.preset = .custom
                                            audio.applyConsole()
                                        }
                                    ), in: -12...12)
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 90, height: 24)
                                    .frame(width: 28, height: 96)
                                    Text(EqualizerPreset.frequencies[i] >= 1000 ? "\(Int(EqualizerPreset.frequencies[i] / 1000))k" : "\(Int(EqualizerPreset.frequencies[i]))")
                                        .font(.caption2)
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    labeledSlider("Headroom", value: $audio.console.headroomDb, range: -6...6, format: "%+.1f dB")
                }

                Section("Space & Character") {
                    Picker("Reverb", selection: $audio.console.reverbSpace) {
                        ForEach(ReverbSpace.allCases) { space in
                            Text(space.rawValue).tag(space)
                        }
                    }
                    if audio.console.reverbSpace != .off {
                        labeledSlider("Reverb Mix", value: $audio.console.reverbMix, range: 0...100, format: "%.0f%%")
                    }
                    labeledSlider("Warmth Shelf", value: $audio.console.warmth, range: 0...1, format: "%.0f%%", scale: 100)
                    labeledSlider("Speed", value: $audio.console.speed, range: 0.5...2.0, format: "%.2fx")
                    labeledSlider("Pitch", value: $audio.console.pitchSemitones, range: -6...6, format: "%+.1f st")
                }

                Section("Ambient Soundscapes (Local + Remote)") {
                    labeledSlider("Rain", value: $audio.console.rainVolume, range: 0...1, format: "%.0f%%", scale: 100)
                    labeledSlider("Vinyl", value: $audio.console.vinylVolume, range: 0...1, format: "%.0f%%", scale: 100)
                    labeledSlider("Wind", value: $audio.console.windVolume, range: 0...1, format: "%.0f%%", scale: 100)
                }

                Section("Note") {
                    Text("Remote HTTP/HLS streams play via AVPlayer. Full 10-band EQ, Warmth, Reverb, and Pitch DSP run automatically on downloaded and imported local files. Ambient Soundscapes work on both.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: audio.console) { _, _ in
                audio.applyConsole()
            }
            .navigationTitle("Audio Console")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func labeledSlider(
        _ title: String,
        value: Binding<Float>,
        range: ClosedRange<Float>,
        format: String,
        scale: Float = 1
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue * scale))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.subheadline)
            Slider(value: value, in: range)
        }
    }
}
