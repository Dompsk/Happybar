import SwiftUI

enum HappybarTheme: String, CaseIterable, Identifiable {
    case pureBlack = "Pure Black"
    case workspaceMono = "WorkSpace Mono"
    case cyberPhosphor = "Cyber Phosphor"
    case amberCRT = "Amber CRT"
    case cyberpunkNeon = "Cyberpunk Neon"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .pureBlack: return "Seamless hardware black"
        case .workspaceMono: return "Matte terminal + 4-color syntax"
        case .cyberPhosphor: return "Matrix green CRT phosphor"
        case .amberCRT: return "Retro-future warm amber"
        case .cyberpunkNeon: return "Deep violet + cyan / magenta"
        }
    }

    var isTerminal: Bool {
        self != .pureBlack
    }

    var usesMonospace: Bool {
        self != .pureBlack
    }

    // MARK: - Surfaces

    var canvas: Color {
        switch self {
        case .pureBlack: return .black
        case .workspaceMono: return Color(red: 0.039, green: 0.039, blue: 0.043) // #0A0A0B
        case .cyberPhosphor: return Color(red: 0.016, green: 0.043, blue: 0.027) // #040B07
        case .amberCRT: return Color(red: 0.043, green: 0.027, blue: 0.012)      // #0B0703
        case .cyberpunkNeon: return Color(red: 0.027, green: 0.016, blue: 0.059) // #07040F
        }
    }

    /// Seamless vertical background that stays pure `#000000` at the top bezel and notch ears,
    /// then blends smoothly into the theme's subtle dark surface tint below.
    var notchBackground: LinearGradient {
        if !isTerminal {
            return LinearGradient(colors: [.black, .black], startPoint: .top, endPoint: .bottom)
        }
        return LinearGradient(
            stops: [
                .init(color: .black, location: 0.0),
                .init(color: .black, location: 0.28),
                .init(color: canvas, location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Masked bottom-only border stroke so the top bezel and concave notch ears remain invisible
    /// against the physical MacBook notch.
    var notchBorderGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: 0.48),
                .init(color: borderStrong, location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var surface: Color {
        switch self {
        case .pureBlack: return Color.white.opacity(0.05)
        case .workspaceMono: return Color(red: 0.067, green: 0.067, blue: 0.071) // #111112
        case .cyberPhosphor: return Color(red: 0.035, green: 0.082, blue: 0.055) // #09150E
        case .amberCRT: return Color(red: 0.090, green: 0.063, blue: 0.027)      // #171007
        case .cyberpunkNeon: return Color(red: 0.075, green: 0.051, blue: 0.133) // #130D22
        }
    }

    var surfaceElevated: Color {
        switch self {
        case .pureBlack: return Color.white.opacity(0.09)
        case .workspaceMono: return Color(red: 0.094, green: 0.094, blue: 0.102) // #18181A
        case .cyberPhosphor: return Color(red: 0.055, green: 0.125, blue: 0.082)
        case .amberCRT: return Color(red: 0.133, green: 0.094, blue: 0.043)
        case .cyberpunkNeon: return Color(red: 0.114, green: 0.078, blue: 0.196)
        }
    }

    // MARK: - Accents

    var accentPrimary: Color {
        switch self {
        case .pureBlack: return .blue
        case .workspaceMono: return Color(red: 0.376, green: 0.647, blue: 0.980) // #60A5FA
        case .cyberPhosphor: return Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
        case .amberCRT: return Color(red: 0.961, green: 0.620, blue: 0.043)      // #F59E0B
        case .cyberpunkNeon: return Color(red: 0.133, green: 0.827, blue: 0.933) // #22D3EE
        }
    }

    var accentSecondary: Color {
        switch self {
        case .pureBlack: return Color(red: 0.204, green: 0.827, blue: 0.600)
        case .workspaceMono: return Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
        case .cyberPhosphor: return Color(red: 0.133, green: 0.773, blue: 0.369) // #22C55E
        case .amberCRT: return Color(red: 0.984, green: 0.749, blue: 0.141)      // #FBBF24
        case .cyberpunkNeon: return Color(red: 0.957, green: 0.447, blue: 0.714) // #F472B6
        }
    }

    var accentTertiary: Color {
        switch self {
        case .pureBlack: return .orange
        case .workspaceMono: return Color(red: 0.961, green: 0.620, blue: 0.043) // #F59E0B
        case .cyberPhosphor: return Color(red: 0.525, green: 0.937, blue: 0.675) // #86EFAC
        case .amberCRT: return Color(red: 0.988, green: 0.827, blue: 0.302)      // #FCD34D
        case .cyberpunkNeon: return Color(red: 0.659, green: 0.333, blue: 0.969) // #A855F7
        }
    }

    var accentQuaternary: Color {
        switch self {
        case .pureBlack: return .pink
        case .workspaceMono: return Color(red: 0.957, green: 0.447, blue: 0.714) // #F472B6
        case .cyberPhosphor: return Color(red: 0.086, green: 0.639, blue: 0.290)
        case .amberCRT: return Color(red: 0.851, green: 0.467, blue: 0.024)
        case .cyberpunkNeon: return Color(red: 0.957, green: 0.447, blue: 0.714)
        }
    }

    var accentBarColors: [Color] {
        [accentPrimary, accentTertiary, accentSecondary, accentQuaternary]
    }

    // MARK: - Borders & Glow

    var border: Color {
        switch self {
        case .pureBlack: return Color.white.opacity(0.08)
        case .workspaceMono: return Color.white.opacity(0.10)
        case .cyberPhosphor: return accentPrimary.opacity(0.18)
        case .amberCRT: return accentPrimary.opacity(0.18)
        case .cyberpunkNeon: return accentPrimary.opacity(0.20)
        }
    }

    var borderStrong: Color {
        switch self {
        case .pureBlack: return .clear
        case .workspaceMono: return Color.white.opacity(0.14)
        case .cyberPhosphor: return accentPrimary.opacity(0.26)
        case .amberCRT: return accentPrimary.opacity(0.26)
        case .cyberpunkNeon: return accentPrimary.opacity(0.28)
        }
    }

    var glowColor: Color {
        switch self {
        case .pureBlack: return .black
        default: return accentPrimary
        }
    }

    // MARK: - Typography

    var textPrimary: Color {
        switch self {
        case .pureBlack: return .white
        case .workspaceMono: return Color(red: 0.961, green: 0.961, blue: 0.961)
        case .cyberPhosphor: return Color(red: 0.890, green: 0.988, blue: 0.933)
        case .amberCRT: return Color(red: 0.996, green: 0.953, blue: 0.859)
        case .cyberpunkNeon: return Color(red: 0.945, green: 0.945, blue: 0.992)
        }
    }

    var textSecondary: Color {
        switch self {
        case .pureBlack: return .white.opacity(0.62)
        case .workspaceMono: return Color(red: 0.639, green: 0.639, blue: 0.639)
        case .cyberPhosphor: return Color(red: 0.525, green: 0.800, blue: 0.655)
        case .amberCRT: return Color(red: 0.820, green: 0.660, blue: 0.420)
        case .cyberpunkNeon: return Color(red: 0.690, green: 0.650, blue: 0.840)
        }
    }

    var textMuted: Color {
        switch self {
        case .pureBlack: return .white.opacity(0.42)
        case .workspaceMono: return Color(red: 0.451, green: 0.451, blue: 0.451)
        case .cyberPhosphor: return Color(red: 0.320, green: 0.560, blue: 0.430)
        case .amberCRT: return Color(red: 0.580, green: 0.440, blue: 0.250)
        case .cyberpunkNeon: return Color(red: 0.480, green: 0.440, blue: 0.640)
        }
    }

    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        usesMonospace
            ? .system(size: size, weight: weight, design: .monospaced)
            : .system(size: size, weight: weight)
    }
}

struct ThemeAccentBar: View {
    let theme: HappybarTheme
    var height: CGFloat = 2

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<theme.accentBarColors.count, id: \.self) { idx in
                theme.accentBarColors[idx]
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
    }
}
