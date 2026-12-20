import SwiftUI

struct MiniPlayerAccessory: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let track: Track
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            HStack(spacing: 10) {
                AsyncImage(url: track.artworkURL) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.14))
                        .overlay(Image(systemName: "music.note").font(.caption).foregroundStyle(.secondary))
                }
                .frame(width: placement == .inline ? 28 : 38, height: placement == .inline ? 28 : 38)
                .clipShape(.rect(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title)
                        .font(VoxtronaFont.body(14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if placement != .inline {
                        HStack(spacing: 5) {
                            Text(track.artist)
                                .font(VoxtronaFont.body(12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if audio.isCurrentLossless {
                                Image(systemName: "waveform")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color(hex: "#FFE082"))
                            } else if audio.console.spatialProfile != .off && audio.isUsingRealDSP {
                                Image(systemName: "airpodspro")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(audio.palette.primary)
                            }
                        }
                    }
                }
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            if audio.isBuffering {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 32, height: 32)
            } else {
                Button {
                    audio.togglePlayPause()
                } label: {
                    Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }

            if placement != .inline {
                Button {
                    audio.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}
