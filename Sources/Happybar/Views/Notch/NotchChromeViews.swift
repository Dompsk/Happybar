import SwiftUI

private final class ButtonHoverState: ObservableObject {
    @Published var isHovered = false
}

private final class ChargingPulseState: ObservableObject {
    @Published var pulse = false
}

struct ChargingBannerView: View {
    let percentage: Int
    @StateObject private var anim = ChargingPulseState()

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(anim.pulse ? 0.28 : 0.12))
                    .frame(width: 28, height: 28)
                    .scaleEffect(anim.pulse ? 1.18 : 0.92)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.green)
                    .shadow(color: .green.opacity(0.8), radius: anim.pulse ? 6 : 2)
                    .scaleEffect(anim.pulse ? 1.1 : 0.95)
            }
            .animation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true), value: anim.pulse)

            VStack(alignment: .leading, spacing: 1) {
                Text("กำลังชาร์จแบตเตอรี่ \(percentage)%")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text("เชื่อมต่อสายชาร์จเรียบร้อยแล้ว")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.green.opacity(0.9))
            }

            Spacer()

            BatteryIconView(percentage: percentage, isCharging: true)
        }
        .onAppear {
            anim.pulse = true
        }
        .onDisappear {
            anim.pulse = false
        }
    }
}

struct BatteryIconView: View {
    let percentage: Int
    let isCharging: Bool

    private var clampedLevel: Int {
        max(0, min(100, percentage))
    }

    // 5-tier fill fraction (20%, 40%, 60%, 80%, 100%) so each level looks clearly distinct
    private var fillFraction: CGFloat {
        switch clampedLevel {
        case ...5: return 0.08
        case 6...25: return 0.20
        case 26...45: return 0.40
        case 46...65: return 0.60
        case 66...85: return 0.80
        default: return 1.0
        }
    }

    private var fillColor: Color {
        if isCharging { return .green }
        switch clampedLevel {
        case ...20: return .red
        case 21...40: return .orange
        case 41...60: return .yellow
        case 61...80: return Color(red: 0.45, green: 0.88, blue: 0.55)
        default: return .green
        }
    }

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .stroke(Color.white.opacity(0.5), lineWidth: 1)
                    .frame(width: 20, height: 10)

                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(fillColor)
                    .frame(width: max(2, 16 * fillFraction), height: 6)
                    .padding(.leading, 2)
                    .animation(.easeInOut(duration: 0.25), value: fillFraction)

                if isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .black))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.75), radius: 1, x: 0, y: 0)
                        .frame(width: 20, height: 10)
                }
            }

            // Battery positive terminal nub
            RoundedRectangle(cornerRadius: 0.8, style: .continuous)
                .fill(Color.white.opacity(0.5))
                .frame(width: 1.6, height: 4)
        }
        .accessibilityLabel("Battery \(clampedLevel) percent\(isCharging ? ", charging" : "")")
    }
}

struct HeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    var activeColor: Color = .blue
    let helpText: String
    let action: () -> Void

    @StateObject private var hoverState = ButtonHoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isActive ? activeColor : .white.opacity(hoverState.isHovered ? 0.95 : 0.6))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressButtonStyle())
        .help(helpText)
        .accessibilityLabel(helpText)
        .onHover { hoverState.isHovered = $0 }
    }
}

struct NotchPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.16, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Authentic boringNotch Animatable Shape

struct NotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let topR = min(topCornerRadius, rect.height / 2, rect.width / 4)
        let botR = min(bottomCornerRadius, rect.height / 2, rect.width / 2)

        // Start at top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Concave top-left ear curve
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR, y: rect.minY + topR),
            control: CGPoint(x: rect.minX + topR, y: rect.minY)
        )

        // Left edge down to bottom-left corner
        path.addLine(to: CGPoint(x: rect.minX + topR, y: rect.maxY - botR))

        // Bottom-left rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR + botR, y: rect.maxY),
            control: CGPoint(x: rect.minX + topR, y: rect.maxY)
        )

        // Bottom edge
        path.addLine(to: CGPoint(x: rect.maxX - topR - botR, y: rect.maxY))

        // Bottom-right rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - topR, y: rect.maxY - botR),
            control: CGPoint(x: rect.maxX - topR, y: rect.maxY)
        )

        // Right edge up to top-right ear
        path.addLine(to: CGPoint(x: rect.maxX - topR, y: rect.minY + topR))

        // Concave top-right ear curve
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - topR, y: rect.minY)
        )

        path.closeSubpath()
        return path
    }
}
