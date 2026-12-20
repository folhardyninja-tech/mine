import SwiftUI

struct MiniPlayerAccessory: View {
    @Environment(VoxtronaAudioEngine.self) private var audio
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let track: Track
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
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
                        Text(track.artist)
                            .font(VoxtronaFont.body(12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            Button {
                audio.togglePlayPause()
            } label: {
                Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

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
