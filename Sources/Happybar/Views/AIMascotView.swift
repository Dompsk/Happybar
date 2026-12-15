import SwiftUI

enum AIMascotPhase: String, CaseIterable {
    case start
    case tool
    case done
    case interrupted

    init(rawPhase: String) {
        switch rawPhase {
        case "tool": self = .tool
        case "done": self = .done
        case "interrupted": self = .interrupted
        default: self = .start
        }
    }
}

private final class MascotTimingState: ObservableObject {
    @Published var phaseStart: Date = .now
    @Published var lastPhase: AIMascotPhase = .start
    @Published var variant: Int = Int.random(in: 0..<4)
}

/// Pure SwiftUI vector/pixel-grid mascot view rendered at 32×30 pt on a transparent background.
/// Supports Claude (terracotta pixel crab + hammer), Codex (retro CRT desktop),
/// OpenCode (winged blue pixel cat), and Gemini (smooth blue→purple gradient sparkle + twinkling/orbiting mini-sparkles, burst on done).
struct AIMascotView: View {
    let provider: AIProvider
    let phase: AIMascotPhase
    let animate: Bool
    var silhouetteOnly: Bool = false

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @StateObject private var timing = MascotTimingState()

    private var reduceMotion: Bool {
        systemReduceMotion || !animate
    }

    private var needsContinuousTimeline: Bool {
        guard !reduceMotion else { return false }
        switch phase {
        case .start, .tool, .done:
            return true
        case .interrupted:
            return false
        }
    }

    private static let openCodeImage: NSImage? = {
        if let url = Bundle.main.url(forResource: "opencode", withExtension: "png", subdirectory: "ai-activity") {
            return NSImage(contentsOf: url)
        }
        return nil
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !needsContinuousTimeline)) { tick in
            let elapsed = reduceMotion ? staticElapsed(for: phase) : max(0, tick.date.timeIntervalSince(timing.phaseStart))
            if provider == .opencode, !silhouetteOnly, let img = Self.openCodeImage {
                openCodeSpriteView(image: img, phase: phase, t: elapsed, reduced: reduceMotion)
            } else {
                Canvas(opaque: false, colorMode: .linear, rendersAsynchronously: false) { ctx, size in
                    switch provider {
                    case .claude:
                        drawClaude(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly, variant: timing.variant)
                    case .codex:
                        drawCodex(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly)
                    case .opencode:
                        drawOpenCode(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly)
                    case .gemini:
                        drawGemini(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly)
                    }
                }
            }
        }
        .frame(width: 32, height: 30)
        .onAppear {
            timing.lastPhase = phase
            timing.phaseStart = .now
            timing.variant = Int.random(in: 0..<4)
        }
        .onChange(of: phase) { _, newPhase in
            if timing.lastPhase != newPhase {
                timing.lastPhase = newPhase
                timing.phaseStart = .now
                timing.variant = Int.random(in: 0..<4)
            }
        }
    }

    @ViewBuilder
    private func openCodeSpriteView(image: NSImage, phase: AIMascotPhase, t: Double, reduced: Bool) -> some View {
        let wave = reduced ? 0.0 : sin(t * (phase == .tool ? 7.5 : 3.2))
        let yOffset: CGFloat = {
            switch phase {
            case .start: return CGFloat(-wave * 1.8)
            case .tool: return CGFloat(-abs(wave) * 2.6)
            case .done:
                let p = reduced ? 1.0 : min(1.0, t / 0.6)
                return CGFloat(-sin(p * .pi) * 3.0)
            case .interrupted: return 1.5
            }
        }()
        let rotDeg: Double = {
            switch phase {
            case .start: return wave * 4.0
            case .tool: return wave * 8.0
            case .done: return 0
            case .interrupted: return -7.0
            }
        }()
        let scale: CGFloat = (phase == .tool && !reduced) ? (1.0 + CGFloat(abs(wave) * 0.06)) : 1.0

        Image(nsImage: image)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: 32, height: 30)
            .scaleEffect(scale)
            .rotationEffect(.degrees(rotDeg))
            .offset(y: yOffset)
            .opacity(phase == .interrupted ? 0.68 : 1.0)
    }

    private func staticElapsed(for phase: AIMascotPhase) -> Double {
        switch phase {
        case .start: return 0.35
        case .tool: return 0.45
        case .done: return 0.6
        case .interrupted: return 0.0
        }
    }
}

private func pxRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, unit: CGFloat = 1.0) -> Path {
    Path(CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit))
}

// MARK: - 1. Claude (Pixel-Art Terracotta Creature with 4 Random Playful Animations)

private func drawClaude(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: AIMascotPhase,
    t: Double,
    reduced: Bool,
    silhouette: Bool,
    variant: Int = 0
) {
    let terra = silhouette ? Color.white : Color(red: 0.85, green: 0.47, blue: 0.34)
    let terraLight = silhouette ? Color.white : Color(red: 0.92, green: 0.56, blue: 0.43)
    let terraDark = silhouette ? Color.white : Color(red: 0.68, green: 0.33, blue: 0.22)

    var bodyX: CGFloat = 0
    var bodyY: CGFloat = 0
    var bodyTiltDeg: Double = 0
    var leftLegShift: CGFloat = 0
    var rightLegShift: CGFloat = 0
    var leftArmY: CGFloat = 0
    var rightArmY: CGFloat = 0
    var hammerAngleDeg: Double = -28
    var showHammer = false
    var showSpark = false
    var showIdeaDot = false
    var alpha: Double = 1.0

    switch phase {
    case .start:
        switch variant % 4 {
        case 0: // Gentle breathing & alternating arm wiggle
            let wave = reduced ? 0.5 : sin(t * 3.4)
            bodyY = CGFloat(-abs(wave) * 1.2)
            leftArmY = CGFloat(wave * 1.4)
            rightArmY = CGFloat(-wave * 1.4)
        case 1: // Curious head tilt + idea dot blinking
            let wave = reduced ? 0.5 : sin(t * 2.8)
            bodyTiltDeg = wave * 7.5
            showIdeaDot = !reduced && sin(t * 5.0) > 0
        case 2: // Mini playful bounce
            let hop = reduced ? 0.5 : abs(sin(t * 4.5))
            bodyY = CGFloat(-hop * 2.6)
            leftArmY = CGFloat(-hop * 2.0)
            rightArmY = CGFloat(-hop * 2.0)
        default: // Side-to-side patrol scuttle
            let sway = reduced ? 0.4 : sin(t * 3.8)
            bodyX = CGFloat(sway * 2.4)
            leftLegShift = CGFloat(sin(t * 8.0) > 0 ? -1.2 : 0)
            rightLegShift = CGFloat(sin(t * 8.0) <= 0 ? -1.2 : 0)
        }

    case .tool:
        switch variant % 4 {
        case 0, 1: // Blacksmith Hammer & Anvil (higher probability because it's iconic!)
            showHammer = true
            let cycle = reduced ? 0.85 : (t * 2.8).truncatingRemainder(dividingBy: 1.0)
            if cycle < 0.45 {
                let u = cycle / 0.45
                hammerAngleDeg = -10 - u * 45
            } else if cycle < 0.65 {
                let u = (cycle - 0.45) / 0.20
                hammerAngleDeg = -55 + u * 85
                showSpark = u > 0.7
            } else {
                let u = (cycle - 0.65) / 0.35
                hammerAngleDeg = 30 - u * 40
                showSpark = u < 0.25
            }
            leftLegShift = CGFloat(sin(t * 8.0) > 0 ? -1.0 : 0.0)
            rightLegShift = CGFloat(sin(t * 8.0) <= 0 ? -1.0 : 0.0)
        case 2: // Fast crab scuttle
            let sway = reduced ? 0.5 : sin(t * 6.0)
            bodyX = CGFloat(sway * 3.0)
            bodyY = CGFloat(-abs(sin(t * 12.0)) * 1.4)
            leftLegShift = CGFloat(sin(t * 12.0) > 0 ? -1.6 : 0)
            rightLegShift = CGFloat(sin(t * 12.0) <= 0 ? -1.6 : 0)
            leftArmY = CGFloat(sway * 1.8)
            rightArmY = CGFloat(-sway * 1.8)
        default: // Energetic wiggle dance + sparks
            let wave = reduced ? 0.5 : sin(t * 8.0)
            bodyTiltDeg = wave * 9.0
            bodyY = CGFloat(-abs(wave) * 1.8)
            leftArmY = CGFloat(wave * 2.4)
            rightArmY = CGFloat(-wave * 2.4)
            showIdeaDot = !reduced
        }

    case .done:
        let p = reduced ? 1.0 : min(1.0, t / 0.65)
        let hop = sin(p * .pi)
        bodyY = CGFloat(-hop * 3.2)
        leftArmY = -2.6
        rightArmY = -2.6
        if variant % 2 == 1 {
            bodyTiltDeg = sin(p * .pi * 2) * 6.0
        }

    case .interrupted:
        bodyY = 1.6
        bodyTiltDeg = -6.0
        leftArmY = 1.5
        rightArmY = 1.5
        alpha = 0.72
    }

    let baseX: CGFloat = (showHammer ? 5.0 : 8.0) + bodyX
    let baseY: CGFloat = 11.0 + bodyY

    ctx.drawLayer { layer in
        layer.opacity = alpha
        let pivot = CGPoint(x: baseX + 8.1, y: baseY + 11.4)
        layer.translateBy(x: pivot.x, y: pivot.y)
        layer.rotate(by: .degrees(bodyTiltDeg))
        layer.translateBy(x: -pivot.x, y: -pivot.y)

        // 4 pixel legs
        let legXs: [(CGFloat, CGFloat)] = [
            (baseX + 0, leftLegShift),
            (baseX + 3.5, rightLegShift),
            (baseX + 10.5, leftLegShift),
            (baseX + 14.0, rightLegShift)
        ]
        for (lx, lift) in legXs {
            layer.fill(pxRect(lx, baseY + 11.0 + lift, 2.2, 4.5), with: .color(terraDark))
        }

        // Left stubby pixel arm
        layer.fill(pxRect(baseX - 3.2, baseY + 4.0 + leftArmY, 3.4, 3.2), with: .color(terra))

        // Right arm (hammer or normal arm)
        if showHammer {
            let handX = baseX + 16.0
            let handY = baseY + 5.5
            layer.fill(pxRect(handX - 0.5, handY - 1.0, 3.2, 3.0), with: .color(terra))

            layer.drawLayer { hLayer in
                hLayer.translateBy(x: handX + 1.8, y: handY + 0.5)
                hLayer.rotate(by: .degrees(hammerAngleDeg))
                hLayer.fill(pxRect(-0.8, -8.5, 1.8, 9.0), with: .color(silhouette ? .white : Color(red: 0.45, green: 0.28, blue: 0.20)))
                hLayer.fill(pxRect(-3.0, -10.5, 6.0, 3.2), with: .color(silhouette ? .white : Color(red: 0.62, green: 0.64, blue: 0.68)))
            }

            let anvilX: CGFloat = 24.5
            let anvilY: CGFloat = 22.0
            layer.fill(pxRect(anvilX, anvilY + 2.5, 6.2, 2.0), with: .color(silhouette ? .white : Color(red: 0.34, green: 0.40, blue: 0.46)))
            layer.fill(pxRect(anvilX + 1.0, anvilY, 4.2, 2.8), with: .color(silhouette ? .white : Color(red: 0.48, green: 0.55, blue: 0.62)))
            layer.fill(pxRect(anvilX + 1.6, anvilY - 1.2, 3.0, 1.3), with: .color(silhouette ? .white : Color(red: 1.0, green: 0.86, blue: 0.45)))

            if showSpark && !silhouette {
                layer.fill(pxRect(anvilX + 0.2, anvilY - 3.6, 1.6, 1.6), with: .color(.yellow))
                layer.fill(pxRect(anvilX + 4.4, anvilY - 4.2, 1.4, 1.4), with: .color(.orange))
            }
        } else {
            layer.fill(pxRect(baseX + 16.0, baseY + 4.0 + rightArmY, 3.4, 3.2), with: .color(terra))
        }

        // Main boxy pixel body
        layer.fill(pxRect(baseX, baseY, 16.2, 11.4), with: .color(terra))
        if !silhouette {
            layer.fill(pxRect(baseX, baseY, 16.2, 1.5), with: .color(terraLight))
            let eyeH: CGFloat = (phase == .interrupted) ? 1.4 : 2.6
            let eyeY = baseY + 3.0 + (phase == .interrupted ? 0.8 : 0)
            layer.fill(pxRect(baseX + 2.8, eyeY, 2.2, eyeH), with: .color(.black))
            layer.fill(pxRect(baseX + 11.2, eyeY, 2.2, eyeH), with: .color(.black))

            if showIdeaDot {
                layer.fill(pxRect(baseX + 7.2, baseY - 4.0, 1.8, 1.8), with: .color(.yellow))
                layer.fill(pxRect(baseX + 10.2, baseY - 5.2, 1.4, 1.4), with: .color(.orange))
            }
        }
    }
}

// MARK: - 2. Codex / GPT (Retro Pixel-Art CRT Desktop Computer)

private func drawCodex(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: AIMascotPhase,
    t: Double,
    reduced: Bool,
    silhouette: Bool
) {
    let alpha: Double = (phase == .interrupted) ? 0.72 : 1.0

    ctx.drawLayer { layer in
        layer.opacity = alpha

        // CRT Monitor casing (top)
        let monX: CGFloat = 6.0
        let monY: CGFloat = 2.0
        let monW: CGFloat = 20.0
        let monH: CGFloat = 17.0

        // Desktop CPU base (bottom)
        let baseX: CGFloat = 3.0
        let baseY: CGFloat = 19.5
        let baseW: CGFloat = 26.0
        let baseH: CGFloat = 8.5

        if silhouette {
            layer.fill(pxRect(monX, monY, monW, monH), with: .color(.white))
            layer.fill(pxRect(baseX, baseY, baseW, baseH), with: .color(.white))
            return
        }

        // Subtle pixel drop shadow
        layer.fill(pxRect(monX + 1.5, monY + 1.0, monW, monH), with: .color(.black.opacity(0.6)))
        layer.fill(pxRect(baseX + 1.5, baseY + 1.0, baseW, baseH), with: .color(.black.opacity(0.6)))

        // Monitor outer body (retro gray/beige)
        layer.fill(pxRect(monX, monY, monW, monH), with: .color(Color(red: 0.72, green: 0.73, blue: 0.76)))
        // Top-left bright bevel
        layer.fill(pxRect(monX, monY, monW, 1.6), with: .color(Color(red: 0.90, green: 0.91, blue: 0.93)))
        layer.fill(pxRect(monX, monY, 1.6, monH), with: .color(Color(red: 0.85, green: 0.86, blue: 0.88)))
        // Right/bottom darker bezel
        layer.fill(pxRect(monX + monW - 1.8, monY, 1.8, monH), with: .color(Color(red: 0.48, green: 0.49, blue: 0.52)))
        layer.fill(pxRect(monX, monY + monH - 1.6, monW, 1.6), with: .color(Color(red: 0.42, green: 0.43, blue: 0.46)))

        // CRT Screen recess
        let scrX = monX + 2.6
        let scrY = monY + 2.6
        let scrW = monW - 5.4
        let scrH = monH - 5.4
        let screenColor: Color = (phase == .interrupted)
            ? Color(red: 0.06, green: 0.08, blue: 0.22)
            : Color(red: 0.04, green: 0.14, blue: 0.88)
        layer.fill(pxRect(scrX, scrY, scrW, scrH), with: .color(screenColor))

        // Screen content by phase
        switch phase {
        case .start:
            // Blinking cyan cursor + two mini pixel windows (like reference image 4)
            let blink = reduced || sin(t * 6.5) > -0.1
            if blink {
                layer.fill(pxRect(scrX + 1.5, scrY + 1.5, 1.4, 2.8), with: .color(.cyan))
            }
            layer.fill(pxRect(scrX + 4.0, scrY + 3.0, 5.5, 4.0), with: .color(.white))
            layer.fill(pxRect(scrX + 4.0, scrY + 3.0, 5.5, 1.0), with: .color(Color(red: 0.10, green: 0.20, blue: 0.65)))
            layer.fill(pxRect(scrX + 6.5, scrY + 5.2, 5.5, 4.0), with: .color(.white))
            layer.fill(pxRect(scrX + 6.5, scrY + 5.2, 5.5, 1.0), with: .color(Color(red: 0.10, green: 0.20, blue: 0.65)))
        case .tool:
            // Animated shifting mini windows & active cyan progress scan
            let shift = CGFloat(reduced ? 1.0 : sin(t * 7.0) * 1.4)
            layer.fill(pxRect(scrX + 3.2 + shift, scrY + 2.4, 6.0, 4.2), with: .color(.white))
            layer.fill(pxRect(scrX + 6.0 - shift, scrY + 5.0, 6.0, 4.2), with: .color(Color(red: 0.82, green: 0.96, blue: 1.0)))
            // Active cyan bar at top of screen
            let barW = max(2.0, CGFloat((sin(t * 5.0) * 0.5 + 0.5)) * (scrW - 3.0))
            layer.fill(pxRect(scrX + 1.5, scrY + 1.0, barW, 1.2), with: .color(.cyan))
        case .done:
            // Crisp green completion glow / pixel checkmark on blue CRT
            layer.fill(pxRect(scrX + 3.5, scrY + 2.5, 8.0, 6.5), with: .color(.white))
            layer.fill(pxRect(scrX + 3.5, scrY + 2.5, 8.0, 1.2), with: .color(.green))
            var check = Path()
            check.move(to: CGPoint(x: scrX + 5.4, y: scrY + 6.0))
            check.addLine(to: CGPoint(x: scrX + 7.0, y: scrY + 7.4))
            check.addLine(to: CGPoint(x: scrX + 9.8, y: scrY + 4.8))
            layer.stroke(check, with: .color(.green), lineWidth: 1.4)
        case .interrupted:
            // Standby horizontal dim bar
            layer.fill(pxRect(scrX + 4.0, scrY + scrH * 0.48, scrW - 8.0, 1.2), with: .color(.orange.opacity(0.6)))
        }

        // Desktop CPU Base
        layer.fill(pxRect(baseX, baseY, baseW, baseH), with: .color(Color(red: 0.72, green: 0.73, blue: 0.76)))
        layer.fill(pxRect(baseX, baseY, baseW, 1.5), with: .color(Color(red: 0.90, green: 0.91, blue: 0.93)))
        layer.fill(pxRect(baseX + baseW - 2.0, baseY, 2.0, baseH), with: .color(Color(red: 0.45, green: 0.46, blue: 0.50)))
        layer.fill(pxRect(baseX, baseY + baseH - 1.5, baseW, 1.5), with: .color(Color(red: 0.35, green: 0.36, blue: 0.40)))

        // Power LED (left of base)
        let ledColor: Color = {
            switch phase {
            case .interrupted: return .orange.opacity(0.7)
            case .tool: return sin(t * 10.0) > 0 ? .green : Color(red: 0.2, green: 0.95, blue: 0.6)
            default: return .green
            }
        }()
        layer.fill(pxRect(baseX + 3.2, baseY + 3.4, 2.6, 2.2), with: .color(ledColor))

        // Floppy drive slot (right of base)
        layer.fill(pxRect(baseX + 13.5, baseY + 3.2, 9.2, 1.8), with: .color(.black))
        layer.fill(pxRect(baseX + 18.8, baseY + 5.2, 2.0, 1.2), with: .color(Color(red: 0.45, green: 0.46, blue: 0.50)))
    }
}

// MARK: - 3. OpenCode (Cute Blue Winged Pixel Cat)

private func drawOpenCode(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: AIMascotPhase,
    t: Double,
    reduced: Bool,
    silhouette: Bool
) {
    let cx = size.width * 0.5
    let cy = size.height * 0.54

    var floatY: CGFloat = 0
    var wingFlapDeg: Double = 0
    var pawWaveY: CGFloat = 0
    var alpha: Double = 1.0

    switch phase {
    case .start:
        // Gentle hovering & soft wing flap
        let wave = reduced ? 0.4 : sin(t * 3.5)
        floatY = CGFloat(-wave * 1.4)
        wingFlapDeg = wave * 14.0
    case .tool:
        // Energetic fast wing-flap + waving paw
        let flap = reduced ? 0.7 : sin(t * 11.0)
        floatY = CGFloat(-abs(flap) * 2.0)
        wingFlapDeg = flap * 24.0
        pawWaveY = CGFloat(-max(0, flap) * 2.2)
    case .done:
        // Happy upward float & spread wings
        let p = reduced ? 1.0 : min(1.0, t / 0.6)
        floatY = CGFloat(-sin(p * .pi) * 2.5 - 0.8)
        wingFlapDeg = -12.0
    case .interrupted:
        // Sleepy resting cat with drooped wings
        floatY = 1.6
        wingFlapDeg = 16.0
        alpha = 0.74
    }

    let catBlue = silhouette ? Color.white : Color(red: 0.22, green: 0.64, blue: 0.78)
    let catLight = silhouette ? Color.white : Color(red: 0.36, green: 0.76, blue: 0.88)
    let catDark = silhouette ? Color.white : Color(red: 0.12, green: 0.42, blue: 0.55)
    let wingWhite = silhouette ? Color.white : Color(red: 0.94, green: 0.95, blue: 0.97)
    let earPink = silhouette ? Color.white : Color(red: 0.86, green: 0.45, blue: 0.52)

    ctx.drawLayer { layer in
        layer.opacity = alpha
        layer.translateBy(x: 0, y: floatY)

        // Left & Right White Feathered Wings (behind body)
        for isRight in [false, true] {
            let sign: CGFloat = isRight ? 1 : -1
            layer.drawLayer { wLayer in
                let pivot = CGPoint(x: cx + sign * 5.0, y: cy + 0.5)
                wLayer.translateBy(x: pivot.x, y: pivot.y)
                wLayer.rotate(by: .degrees(Double(sign) * wingFlapDeg))
                wLayer.translateBy(x: -pivot.x, y: -pivot.y)

                var wing = Path()
                wing.move(to: pivot)
                wing.addLine(to: CGPoint(x: pivot.x + sign * 9.5, y: pivot.y - 3.2))
                wing.addLine(to: CGPoint(x: pivot.x + sign * 7.5, y: pivot.y + 1.8))
                wing.addLine(to: CGPoint(x: pivot.x + sign * 2.5, y: pivot.y + 3.0))
                wing.closeSubpath()
                wLayer.fill(wing, with: .color(wingWhite))
                if !silhouette {
                    wLayer.stroke(wing, with: .color(Color.black.opacity(0.35)), lineWidth: 0.6)
                }
            }
        }

        // Small body & paws
        let bodyRect = CGRect(x: cx - 5.5, y: cy + 2.5, width: 11.0, height: 6.5)
        layer.fill(Path(roundedRect: bodyRect, cornerRadius: 3.0), with: .color(catDark))
        // Front paws
        layer.fill(Path(roundedRect: CGRect(x: cx - 5.2, y: cy + 7.2, width: 2.8, height: 3.2), cornerRadius: 1.2), with: .color(catBlue))
        layer.fill(Path(roundedRect: CGRect(x: cx + 2.4, y: cy + 7.2 + pawWaveY, width: 2.8, height: 3.2), cornerRadius: 1.2), with: .color(catBlue))

        // Cat ears (pointed triangles)
        var leftEar = Path()
        leftEar.move(to: CGPoint(x: cx - 6.8, y: cy - 3.5))
        leftEar.addLine(to: CGPoint(x: cx - 7.8, y: cy - 10.2))
        leftEar.addLine(to: CGPoint(x: cx - 1.8, y: cy - 6.8))
        leftEar.closeSubpath()

        var rightEar = Path()
        rightEar.move(to: CGPoint(x: cx + 6.8, y: cy - 3.5))
        rightEar.addLine(to: CGPoint(x: cx + 7.8, y: cy - 10.2))
        rightEar.addLine(to: CGPoint(x: cx + 1.8, y: cy - 6.8))
        rightEar.closeSubpath()

        layer.fill(leftEar, with: .color(catBlue))
        layer.fill(rightEar, with: .color(catBlue))

        if !silhouette {
            // Pink inner ears
            var leftInner = Path()
            leftInner.move(to: CGPoint(x: cx - 6.2, y: cy - 4.8))
            leftInner.addLine(to: CGPoint(x: cx - 6.8, y: cy - 8.4))
            leftInner.addLine(to: CGPoint(x: cx - 3.2, y: cy - 6.4))
            leftInner.closeSubpath()
            layer.fill(leftInner, with: .color(earPink))

            var rightInner = Path()
            rightInner.move(to: CGPoint(x: cx + 6.2, y: cy - 4.8))
            rightInner.addLine(to: CGPoint(x: cx + 6.8, y: cy - 8.4))
            rightInner.addLine(to: CGPoint(x: cx + 3.2, y: cy - 6.4))
            rightInner.closeSubpath()
            layer.fill(rightInner, with: .color(earPink))
        }

        // Round cat head
        let headRect = CGRect(x: cx - 7.6, y: cy - 7.2, width: 15.2, height: 11.8)
        let headPath = Path(ellipseIn: headRect)
        if silhouette {
            layer.fill(headPath, with: .color(.white))
            return
        }

        layer.fill(
            headPath,
            with: .linearGradient(
                Gradient(colors: [catLight, catBlue, catDark]),
                startPoint: CGPoint(x: headRect.minX, y: headRect.minY),
                endPoint: CGPoint(x: headRect.maxX, y: headRect.maxY)
            )
        )
        layer.stroke(headPath, with: .color(.black.opacity(0.45)), lineWidth: 0.7)

        // Cat face expressions by phase
        let eyeY = cy - 0.8
        switch phase {
        case .done:
            // Happy ^ ^ eyes
            var lEye = Path()
            lEye.move(to: CGPoint(x: cx - 4.5, y: eyeY + 0.6))
            lEye.addLine(to: CGPoint(x: cx - 3.2, y: eyeY - 0.9))
            lEye.addLine(to: CGPoint(x: cx - 1.9, y: eyeY + 0.6))
            layer.stroke(lEye, with: .color(.black), lineWidth: 1.2)

            var rEye = Path()
            rEye.move(to: CGPoint(x: cx + 1.9, y: eyeY + 0.6))
            rEye.addLine(to: CGPoint(x: cx + 3.2, y: eyeY - 0.9))
            rEye.addLine(to: CGPoint(x: cx + 4.5, y: eyeY + 0.6))
            layer.stroke(rEye, with: .color(.black), lineWidth: 1.2)
        case .interrupted:
            // Sleepy closed eyes — —
            layer.fill(pxRect(cx - 4.6, eyeY, 2.8, 1.1), with: .color(.black))
            layer.fill(pxRect(cx + 1.8, eyeY, 2.8, 1.1), with: .color(.black))
        case .start, .tool:
            // Cute alert eyes (occasional blink)
            let blinking = !reduced && sin(t * 2.2) > 0.94
            let eh: CGFloat = blinking ? 1.0 : 2.1
            layer.fill(Path(ellipseIn: CGRect(x: cx - 4.4, y: eyeY - eh / 2, width: 2.2, height: eh)), with: .color(.black))
            layer.fill(Path(ellipseIn: CGRect(x: cx + 2.2, y: eyeY - eh / 2, width: 2.2, height: eh)), with: .color(.black))
        }

        // Tiny white cheek dots + cute nose
        layer.fill(Path(ellipseIn: CGRect(x: cx - 5.6, y: eyeY + 1.4, width: 1.5, height: 1.5)), with: .color(.white.opacity(0.85)))
        layer.fill(Path(ellipseIn: CGRect(x: cx + 4.1, y: eyeY + 1.4, width: 1.5, height: 1.5)), with: .color(.white.opacity(0.85)))
        layer.fill(Path(ellipseIn: CGRect(x: cx - 0.9, y: eyeY + 1.2, width: 1.8, height: 1.3)), with: .color(.black))
    }
}

// MARK: - 4. Gemini (Smooth blue→purple gradient sparkle + twinkling/orbiting mini-sparkles, burst on done)

private func drawGemini(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: AIMascotPhase,
    t: Double,
    reduced: Bool,
    silhouette: Bool
) {
    let cx = size.width * 0.5
    let cy = size.height * 0.5
    let centre = CGPoint(x: cx, y: cy)
    let stretch: CGFloat = 1.12

    let sky = Color(red: 0.35, green: 0.62, blue: 1.00)
    let violet = Color(red: 0.62, green: 0.45, blue: 0.98)
    let highlight = Color(red: 0.85, green: 0.80, blue: 1.00)
    let greyLight = Color(red: 0.62, green: 0.64, blue: 0.70)
    let greyDark = Color(red: 0.45, green: 0.47, blue: 0.55)
    let twinkleTint = Color(red: 0.82, green: 0.96, blue: 1.00)

    // Concave 4-point sparkle: quad curves bow toward the centre between tips.
    func sparklePath(center: CGPoint, outerR: CGFloat, innerR: CGFloat, rotDeg: Double, yStretch: CGFloat) -> Path {
        let rot = rotDeg * .pi / 180
        let cosR = CGFloat(cos(rot))
        let sinR = CGFloat(sin(rot))
        func point(_ r: CGFloat, _ angle: Double) -> CGPoint {
            let lx = r * CGFloat(cos(angle))
            let ly = r * CGFloat(sin(angle)) * yStretch
            return CGPoint(x: center.x + lx * cosR - ly * sinR, y: center.y + lx * sinR + ly * cosR)
        }
        func bow(_ p: CGPoint) -> CGPoint {
            CGPoint(x: center.x + (p.x - center.x) * 0.35, y: center.y + (p.y - center.y) * 0.35)
        }
        let outer = (0..<4).map { point(outerR, -Double.pi / 2 + Double($0) * Double.pi / 2) }
        let inner = (0..<4).map { point(innerR, -Double.pi / 4 + Double($0) * Double.pi / 2) }
        var path = Path()
        path.move(to: outer[0])
        for i in 0..<4 {
            path.addQuadCurve(to: inner[i], control: bow(inner[i]))
            path.addQuadCurve(to: outer[(i + 1) % 4], control: bow(inner[i]))
        }
        path.closeSubpath()
        return path
    }

    var scale: CGFloat = 1.0
    var elong: CGFloat = 1.0
    var rotDeg: Double = 0
    var driftDeg: Double = -45
    var twinkleSpeed: Double = 3.2
    var sparkleBoost: Double = 0.8
    var orbitSpeed: Double = 0
    var burstP: Double = 1
    var alpha: Double = 1.0

    switch phase {
    case .start:
        let breathe = sin(t * 2.4)
        scale = 1.0 + 0.05 * CGFloat(breathe)
        rotDeg = 4.0 * sin(t * 1.8)
        driftDeg = t * 20
        twinkleSpeed = 3.2
        sparkleBoost = 0.825 + 0.175 * breathe
        orbitSpeed = 0.9
    case .tool:
        rotDeg = t * 55
        elong = 1.0 + 0.10 * CGFloat(sin(t * 9))
        driftDeg = t * 20
        twinkleSpeed = 7.5
        sparkleBoost = 1.0
        orbitSpeed = 2.2
    case .done:
        burstP = reduced ? 1.0 : min(1.0, t / 1.1)
        let settle = 1.0 - pow(1.0 - burstP, 3.0)
        scale = 1.0 + 0.18 * CGFloat(sin(burstP * .pi))
        rotDeg = 15.0 * (1.0 - settle)
        twinkleSpeed = 3.2 + 2.0 * (1.0 - burstP)
        sparkleBoost = 0.8 + 0.2 * (1.0 - burstP)
    case .interrupted:
        scale = 0.85
        rotDeg = -12
        alpha = 0.65
    }

    let isInterrupted = phase == .interrupted
    let detail = !silhouette && !isInterrupted
    let mainOuter = 11.5 * scale * elong
    let mainInner = 11.5 * 0.16 * scale

    let gradAngle = driftDeg * .pi / 180
    let gradRadius: CGFloat = 12
    let gradStart = CGPoint(x: cx + CGFloat(cos(gradAngle)) * gradRadius, y: cy + CGFloat(sin(gradAngle)) * gradRadius)
    let gradEnd = CGPoint(x: cx - CGFloat(cos(gradAngle)) * gradRadius, y: cy - CGFloat(sin(gradAngle)) * gradRadius)
    let starShading: GraphicsContext.Shading
    if silhouette {
        starShading = .color(.white)
    } else {
        starShading = .linearGradient(
            Gradient(colors: isInterrupted ? [greyLight, greyDark] : [sky, violet, highlight]),
            startPoint: gradStart,
            endPoint: gradEnd
        )
    }

    ctx.drawLayer { layer in
        layer.opacity = alpha

        // 1. Soft outer glow
        if detail {
            let glowPath = sparklePath(center: centre, outerR: mainOuter * 1.35, innerR: mainInner * 1.35, rotDeg: rotDeg, yStretch: stretch)
            layer.fill(glowPath, with: .color(violet.opacity(0.35 * sparkleBoost)))
        }

        // 2. Done glow ring and 3. radiating burst sparkles
        if phase == .done && !silhouette && burstP < 1 {
            let ringR = CGFloat(4 + 10 * burstP)
            let ring = Path(ellipseIn: CGRect(x: cx - ringR, y: cy - ringR, width: ringR * 2, height: ringR * 2))
            layer.stroke(ring, with: .color(sky.opacity((1 - burstP) * 0.8)), lineWidth: 1.2)

            let dist = CGFloat(3 + 9 * burstP)
            let burstR = CGFloat(1.6 * (1 - burstP) + 0.4)
            for i in 0..<6 {
                let a = (Double(i) * 60 + 15) * .pi / 180
                let pos = CGPoint(x: cx + CGFloat(cos(a)) * dist, y: cy + CGFloat(sin(a)) * dist)
                layer.fill(
                    sparklePath(center: pos, outerR: burstR, innerR: burstR * 0.25, rotDeg: 0, yStretch: 1),
                    with: .color(highlight.opacity(1 - burstP))
                )
            }
        }

        if detail {
            // 4. Corner twinkles, phase-offset so they shimmer independently
            let corners: [(x: CGFloat, y: CGFloat, offset: Double, maxR: CGFloat)] = [
                (cx - 12.2, cy - 10.5, 0.0, 2.2),
                (cx + 12.4, cy - 9.8, 1.7, 2.0),
                (cx + 11.8, cy + 10.4, 3.1, 2.3),
                (cx - 11.8, cy + 10.0, 4.6, 2.4)
            ]
            for corner in corners {
                let tw = sin(t * twinkleSpeed + corner.offset) * 0.5 + 0.5
                let op = tw * sparkleBoost
                guard op > 0.12 else { continue }
                let r = corner.maxR * CGFloat(0.55 + 0.45 * tw)
                layer.fill(
                    sparklePath(center: CGPoint(x: corner.x, y: corner.y), outerR: r, innerR: r * 0.25, rotDeg: 0, yStretch: 1),
                    with: .color(twinkleTint.opacity(op))
                )
            }

            // 5. Orbiting mini-sparkles (start/tool only)
            if orbitSpeed > 0 {
                for k in 0..<2 {
                    let a = t * orbitSpeed + Double(k) * .pi
                    let pos = CGPoint(x: cx + CGFloat(cos(a)) * 12, y: cy + CGFloat(sin(a)) * 10)
                    layer.fill(
                        sparklePath(center: pos, outerR: 1.5, innerR: 0.375, rotDeg: t * 90, yStretch: 1),
                        with: .color(twinkleTint.opacity(0.9))
                    )
                }
            }
        }

        // 6. Main gradient sparkle
        let mainPath = sparklePath(center: centre, outerR: mainOuter, innerR: mainInner, rotDeg: rotDeg, yStretch: stretch)
        layer.fill(mainPath, with: starShading)

        // 7. Bright core
        layer.fill(
            Path(ellipseIn: CGRect(x: cx - 1.6, y: cy - 1.6, width: 3.2, height: 3.2)),
            with: .color(.white.opacity(silhouette ? 1.0 : 0.95))
        )
    }
}
