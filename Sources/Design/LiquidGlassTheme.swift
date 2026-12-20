import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (r, g, b) = (((int >> 8) & 0xF) * 17, ((int >> 4) & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (63, 200, 254)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}

enum VoxtronaFont {
    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "FzPoppins-Bold"
        case .medium, .semibold: name = "FzPoppins-Medium"
        default: name = "FzPoppins-Regular"
        }
        return UIFont(name: name, size: size) != nil ? .custom(name, size: size) : .system(size: size, weight: weight, design: .rounded)
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "Inter-Bold"
        case .semibold: name = "Inter-SemiBold"
        case .medium: name = "Inter-Medium"
        default: name = "Inter-Regular"
        }
        return UIFont(name: name, size: size) != nil ? .custom(name, size: size) : .system(size: size, weight: weight)
    }
}

struct ArtworkPalette: Equatable, Sendable {
    var primary: Color
    var secondary: Color
    var background: Color

    static let defaultPalette = ArtworkPalette(
        primary: Color(hex: "#3FC8FE"),
        secondary: Color(hex: "#6D5EF5"),
        background: Color(hex: "#08090D")
    )

    static func from(collab: CollabPack) -> ArtworkPalette {
        ArtworkPalette(
            primary: Color(hex: collab.primaryHex),
            secondary: Color(hex: collab.secondaryHex),
            background: Color(hex: collab.backgroundHex)
        )
    }
}

enum ArtworkColorExtractor {
    static func extract(from image: UIImage) -> ArtworkPalette {
        guard let cg = image.cgImage else { return .defaultPalette }
        let width = 12
        let height = 12
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .defaultPalette
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var bestSat: CGFloat = -1
        var primaryRGB: (CGFloat, CGFloat, CGFloat) = (0.25, 0.78, 1.0)
        var secondRGB: (CGFloat, CGFloat, CGFloat) = (0.42, 0.37, 0.96)
        var sumR: CGFloat = 0, sumG: CGFloat = 0, sumB: CGFloat = 0

        for i in 0..<(width * height) {
            let r = CGFloat(pixels[i * 4]) / 255
            let g = CGFloat(pixels[i * 4 + 1]) / 255
            let b = CGFloat(pixels[i * 4 + 2]) / 255
            sumR += r; sumG += g; sumB += b
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            let score = s * max(v, 0.25)
            if score > bestSat && v > 0.18 && v < 0.95 {
                secondRGB = primaryRGB
                bestSat = score
                primaryRGB = (r, g, b)
            }
        }
        let n = CGFloat(width * height)
        return ArtworkPalette(
            primary: Color(red: Double(primaryRGB.0), green: Double(primaryRGB.1), blue: Double(primaryRGB.2)),
            secondary: Color(red: Double(secondRGB.0), green: Double(secondRGB.1), blue: Double(secondRGB.2)),
            background: Color(red: Double((sumR / n) * 0.22), green: Double((sumG / n) * 0.22), blue: Double((sumB / n) * 0.22))
        )
    }
}

struct AmbientBackdrop: View {
    let palette: ArtworkPalette
    var intensity: Double = 0.55

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            RadialGradient(
                colors: [palette.primary.opacity(intensity * 0.65), .clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 460
            )
            .ignoresSafeArea()
            RadialGradient(
                colors: [palette.secondary.opacity(intensity * 0.55), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 500
            )
            .ignoresSafeArea()
            LinearGradient(
                colors: [.black.opacity(0.12), .black.opacity(0.48)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var tint: Color? = nil
    var interactive: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if let tint {
            content.glassEffect(
                interactive ? .regular.tint(tint.opacity(0.28)).interactive() : .regular.tint(tint.opacity(0.2)),
                in: shape
            )
        } else {
            content.glassEffect(
                interactive ? .regular.interactive() : .regular,
                in: shape
            )
        }
    }
}

extension View {
    func voxtronaGlassCard(cornerRadius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, tint: tint, interactive: interactive))
    }
}

struct EqualizerBarsView: View {
    let isPlaying: Bool
    var tint: Color = .white
    @State private var animate = false
    private let heights: [(CGFloat, CGFloat)] = [(5, 15), (14, 6), (7, 16)]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<3, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(tint)
                    .frame(width: 3, height: isPlaying ? (animate ? heights[idx].1 : heights[idx].0) : 4)
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.42 + Double(idx) * 0.1).repeatForever(autoreverses: true)
                            : .easeOut(duration: 0.2),
                        value: animate
                    )
            }
        }
        .frame(height: 16)
        .onAppear { animate = isPlaying }
        .onChange(of: isPlaying) { _, newValue in animate = newValue }
    }
}

struct FormatBadge: View {
    let text: String
    var symbol: String? = "waveform"
    var tint: Color = .white

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(VoxtronaFont.body(10, weight: .bold))
                .tracking(0.5)
        }
        .foregroundStyle(tint.opacity(0.92))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .capsule)
    }
}
