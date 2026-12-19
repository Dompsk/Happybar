import AppKit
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
/// OpenCode (articulated blue pixel Happy with wings and paws), and Gemini (smooth blue→purple gradient sparkle + twinkling/orbiting mini-sparkles, burst on done).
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

    var body: some View {
        Group {
            if provider == .gemini || provider == .antigravity {
                let gifName = (provider == .antigravity) ? "antigravity-star" : "gemini-star-red"
                if Self.gifAvailable(named: gifName) {
                    AnimatedGIFStarView(
                        name: gifName,
                        animate: needsContinuousTimeline && !silhouetteOnly,
                        template: silhouetteOnly
                    )
                    .frame(width: 32, height: 30)
                    .scaleEffect(1.35)
                    .rotationEffect(phase == .interrupted ? .degrees(-7) : .degrees(0))
                    .opacity(phase == .interrupted ? 0.65 : 1.0)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !needsContinuousTimeline)) { tick in
                        let elapsed = reduceMotion ? staticElapsed(for: phase) : max(0, tick.date.timeIntervalSince(timing.phaseStart))
                        Canvas(opaque: false, colorMode: .linear, rendersAsynchronously: false) { ctx, size in
                            drawGemini(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly)
                        }
                    }
                    .frame(width: 32, height: 30)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !needsContinuousTimeline)) { tick in
                    let elapsed = reduceMotion ? staticElapsed(for: phase) : max(0, tick.date.timeIntervalSince(timing.phaseStart))
                    Canvas(opaque: false, colorMode: .linear, rendersAsynchronously: false) { ctx, size in
                        switch provider {
                        case .claude:
                            drawClaude(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly, variant: timing.variant)
                        case .codex:
                            drawCodex(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly)
                        case .opencode:
                            drawOpenCode(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly, variant: timing.variant)
                        case .gemini, .antigravity:
                            drawGemini(in: &ctx, size: size, phase: phase, t: elapsed, reduced: reduceMotion, silhouette: silhouetteOnly)
                        }
                    }
                }
                .frame(width: 32, height: 30)
            }
        }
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

    private static func gifAvailable(named name: String) -> Bool {
        Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "ai-activity") != nil
    }

    static func geminiGIFAvailable() -> Bool {
        gifAvailable(named: "gemini-star-red")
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

// MARK: - 3. OpenCode (Articulated Pixel Happy: blue winged cat, 4 random poses per phase)

private func drawOpenCode(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: AIMascotPhase,
    t: Double,
    reduced: Bool,
    silhouette: Bool,
    variant: Int = 0
) {
    let blue = silhouette ? Color.white : Color(red: 0.251, green: 0.639, blue: 0.761)
    let dark = silhouette ? Color.white : Color(red: 0.149, green: 0.431, blue: 0.510)
    let outline = Color(red: 0.067, green: 0.290, blue: 0.337)
    let wingWhite = Color.white
    let wingShade = silhouette ? Color.white : Color(red: 0.753, green: 0.690, blue: 0.706)
    let pink = Color(red: 0.753, green: 0.478, blue: 0.541)

    func osc(_ x: Double) -> Double { reduced ? 0.5 : sin(x) }
    func poly(_ pts: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        for p in pts.dropFirst() {
            path.addLine(to: CGPoint(x: p.0, y: p.1))
        }
        path.closeSubpath()
        return path
    }
    func mirror(_ pts: [(CGFloat, CGFloat)], _ dir: CGFloat) -> [(CGFloat, CGFloat)] {
        pts.map { (16 + dir * ($0.0 - 16), $0.1) }
    }

    var hoverX = 0.0
    var hoverY = 0.0
    var tilt = 0.0
    var spin = 0.0
    var flapL = 0.0
    var flapR = 0.0
    var leftPaw = 0.0
    var rightPaw = 0.0
    var earL = 0.0
    var earR = 0.0
    var alpha = 1.0
    var blink = false
    var ideaDots = false
    var speedLines = false
    var linesOnLeft = true

    switch phase {
    case .start:
        switch variant % 4 {
        case 0: // Gentle hover with flap-first bob
            let w = osc(t * 3.2)
            hoverY = -abs(w) * 1.4
            flapL = w * 18
            flapR = flapL
        case 1: // Curious tilt + idea sparkles
            tilt = osc(t * 2.6) * 7
            earR = osc(t * 5) * 6
            ideaDots = !reduced && !silhouette && sin(t * 5) > 0
        case 2: // Side drift with asymmetric flap
            hoverX = osc(t * 2.2) * 2.2
            hoverY = -1 + osc(t * 3.8) * 0.8
            flapL = osc(t * 5) * 16
            flapR = osc(t * 5 + 0.7) * 16
        default: // Slow flap hover with eye blink
            let w = osc(t * 2.8)
            hoverY = -abs(w) * 0.8
            flapL = w * 14
            flapR = flapL
            blink = !reduced && sin(t * 2.0) > 0.94
        }

    case .tool:
        switch variant % 4 {
        case 0: // Fast flight flap with alternating front paddle
            let w = osc(t * 11)
            flapL = w * 26
            flapR = flapL
            hoverY = -abs(w) * 1.8
            leftPaw = w * 1.6
            rightPaw = -w * 1.6
        case 1: // Paw-wave work
            let w = osc(t * 9)
            flapL = w * 20
            flapR = flapL
            tilt = w * 4
            rightPaw = -max(0, w) * 3
        case 2: // Dash lean with speed lines
            tilt = 10
            hoverX = osc(t * 6) * 2.6
            let w = osc(t * 12)
            flapL = -18 + w * 6
            flapR = flapL
            speedLines = true
            linesOnLeft = reduced || cos(t * 6) >= 0
        default: // Dance wiggle
            let w = osc(t * 8)
            tilt = w * 9
            hoverY = -abs(w) * 1.0
            earL = w * 7
            earR = -w * 7
            leftPaw = w * 1.4
            rightPaw = -w * 1.4
        }

    case .done:
        let p = reduced ? 1.0 : min(1.0, t / 0.6)
        switch variant % 3 {
        case 0: // Cheer hop with wings spread and both paws raised
            hoverY = -sin(p * .pi) * 1.0 - 0.8
            flapL = -24
            flapR = flapL
            leftPaw = -2.4
            rightPaw = -2.4
        case 1: // Double hop that settles
            hoverY = -abs(sin(p * .pi * 2)) * 1.8 * (1 - 0.4 * p)
            flapL = osc(t * 10) * 16 * (1 - p * 0.6)
            flapR = flapL
        default: // Happy spin that ends upright
            spin = p * 360
            hoverY = -sin(p * .pi) * 1.8
            flapL = -12
            flapR = flapL
        }

    case .interrupted:
        hoverY = 1.6
        tilt = -6
        flapL = 20
        flapR = flapL
        earL = -8
        earR = 8
        alpha = 0.72
    }

    let bodyY = max(hoverY, -1.8)

    if speedLines {
        let trailX: CGFloat = linesOnLeft ? 0.6 : 28.4
        for y in [11.0, 14.0, 17.0] {
            ctx.fill(pxRect(trailX, CGFloat(y), 3, 0.9), with: .color(wingShade.opacity(0.7)))
        }
    }

    ctx.drawLayer { layer in
        layer.opacity = alpha
        layer.translateBy(x: CGFloat(hoverX), y: CGFloat(bodyY))
        layer.translateBy(x: 16, y: 15)
        layer.rotate(by: .degrees(tilt + spin))
        layer.translateBy(x: -16, y: -15)

        // Wings pivot at the shoulders; positive flap droops the tips
        let wingRel: [(CGFloat, CGFloat)] = [(0, 0), (-5.72, -2.29), (-7.22, -0.53), (-4.75, 0.35), (-6.34, 1.94), (-2.46, 2.64)]
        let wingShadeRel: [(CGFloat, CGFloat)] = [(-4.75, 0.35), (-6.34, 1.94), (-2.46, 2.64)]
        for isRight in [false, true] {
            let dir: CGFloat = isRight ? -1 : 1
            let pivot = CGPoint(x: isRight ? 21.5 : 10.5, y: 15.5)
            let angle = isRight ? flapR : -flapL
            layer.drawLayer { wing in
                wing.translateBy(x: pivot.x, y: pivot.y)
                wing.rotate(by: .degrees(angle))
                wing.fill(poly(wingRel.map { (dir * $0.0, $0.1) }), with: .color(wingWhite))
                wing.fill(poly(wingShadeRel.map { (dir * $0.0, $0.1) }), with: .color(wingShade))
            }
        }

        // Body and dangling legs
        layer.fill(Path(roundedRect: CGRect(x: 12.5, y: 18, width: 7, height: 5.5), cornerRadius: 2), with: .color(dark))
        layer.fill(Path(roundedRect: CGRect(x: 13.6, y: 23, width: 2.2, height: 3.8), cornerRadius: 1.2), with: .color(blue))
        layer.fill(Path(roundedRect: CGRect(x: 16.2, y: 23, width: 2.2, height: 3.8), cornerRadius: 1.2), with: .color(blue))
        layer.fill(Path(roundedRect: CGRect(x: 10.8, y: 21.5 + CGFloat(leftPaw), width: 2.6, height: 5.5), cornerRadius: 1.2), with: .color(blue))
        layer.fill(Path(roundedRect: CGRect(x: 18.6, y: 21.5 + CGFloat(rightPaw), width: 2.6, height: 5.5), cornerRadius: 1.2), with: .color(blue))

        // Ears rotate around their bases for wiggle and droop
        let earOuter: [(CGFloat, CGFloat)] = [(8.5, 7), (9.5, 2.2), (13.5, 5.2)]
        let earInner: [(CGFloat, CGFloat)] = [(9.8, 6.2), (10.4, 3.6), (12.4, 5.4)]
        for isRight in [false, true] {
            let dir: CGFloat = isRight ? -1 : 1
            let pivot = CGPoint(x: isRight ? 21.0 : 11.0, y: 6.1)
            let angle = isRight ? earR : earL
            layer.drawLayer { ear in
                ear.translateBy(x: pivot.x, y: pivot.y)
                ear.rotate(by: .degrees(angle))
                ear.translateBy(x: -pivot.x, y: -pivot.y)
                ear.fill(poly(mirror(earOuter, dir)), with: .color(blue))
                if !silhouette {
                    ear.fill(poly(mirror(earInner, dir)), with: .color(pink))
                }
            }
        }

        // Head
        layer.fill(Path(roundedRect: CGRect(x: 7.5, y: 5.5, width: 17, height: 13), cornerRadius: 3.5), with: .color(blue))
        layer.fill(pxRect(10, 17.0, 12, 1.6), with: .color(dark))

        if ideaDots {
            layer.fill(pxRect(24.4, 1.4, 1.4, 1.4), with: .color(.yellow))
            layer.fill(pxRect(26.6, 2.9, 1.4, 1.4), with: .color(.yellow))
        }

        if !silhouette {
            // Fang cheek dots and nose
            layer.fill(pxRect(10.2, 14.6, 1.3, 1.3), with: .color(.white))
            layer.fill(pxRect(20.5, 14.6, 1.3, 1.3), with: .color(.white))
            layer.fill(pxRect(15.6, 14.2, 0.9, 0.8), with: .color(outline))

            let eyes: [(x: CGFloat, side: Double)] = [(12.3, -1), (19.7, 1)]
            for eye in eyes {
                let ex = eye.x
                let side = eye.side
                switch phase {
                case .start:
                    let eyeH: CGFloat = blink ? 0.5 : 1.1
                    layer.drawLayer { e in
                        e.translateBy(x: ex, y: 12.3)
                        e.rotate(by: .degrees(14 * side))
                        e.fill(pxRect(-1.6, -eyeH / 2, 3.2, eyeH), with: .color(.black))
                    }
                case .tool:
                    layer.drawLayer { brow in
                        brow.translateBy(x: ex, y: 10.4)
                        brow.rotate(by: .degrees(-22 * side))
                        brow.fill(pxRect(-1.5, -0.45, 3, 0.9), with: .color(dark))
                    }
                    layer.fill(Path(ellipseIn: CGRect(x: ex - 1.5, y: 11.45, width: 3, height: 1.7)), with: .color(.black))
                case .done:
                    var arc = Path()
                    arc.move(to: CGPoint(x: ex - 1.5, y: 13.0))
                    arc.addLine(to: CGPoint(x: ex, y: 11.3))
                    arc.addLine(to: CGPoint(x: ex + 1.5, y: 13.0))
                    layer.stroke(arc, with: .color(.black), lineWidth: 1.3)
                case .interrupted:
                    layer.fill(pxRect(ex - 1.5, 11.85, 3, 0.9), with: .color(.black))
                }
            }

            switch phase {
            case .start:
                var mouth = Path()
                mouth.move(to: CGPoint(x: 14.8, y: 14.8))
                mouth.addQuadCurve(to: CGPoint(x: 16, y: 15.6), control: CGPoint(x: 15.4, y: 16.1))
                mouth.addQuadCurve(to: CGPoint(x: 17.2, y: 14.8), control: CGPoint(x: 16.6, y: 16.1))
                layer.stroke(mouth, with: .color(.black), lineWidth: 1)
            case .tool:
                layer.fill(pxRect(14.7, 14.85, 2.6, 0.9), with: .color(.black))
            case .done:
                var smile = Path()
                smile.move(to: CGPoint(x: 14.5, y: 15.0))
                smile.addQuadCurve(to: CGPoint(x: 17.5, y: 15.0), control: CGPoint(x: 16, y: 18.4))
                smile.closeSubpath()
                layer.fill(smile, with: .color(.black))
            case .interrupted:
                layer.fill(pxRect(15.1, 14.9, 1.8, 0.8), with: .color(.black))
            }
        }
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

// MARK: - Gemini animated GIF star (NSImageView wrapper)

private struct AnimatedGIFStarView: NSViewRepresentable {
    let name: String
    let animate: Bool
    let template: Bool

    static private var imageCache: [String: NSImage] = [:]

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView(frame: NSRect(x: 0, y: 0, width: 32, height: 30))
        view.imageScaling = .scaleProportionallyUpOrDown
        // The GIF's natural size (200×185 / 200×200) must not drive layout:
        // fill whatever bounds the representable is given instead.
        view.translatesAutoresizingMaskIntoConstraints = true
        view.autoresizingMask = [.width, .height]
        context.coordinator.configure(view, name: name, animate: animate, template: template)
        return view
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {
        context.coordinator.configure(nsView, name: name, animate: animate, template: template)
    }

    static func dismantleNSView(_ nsView: NSImageView, coordinator: Coordinator) {
        nsView.animates = false
        nsView.image = nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSImageView, context: Context) -> CGSize? {
        CGSize(
            width: min(proposal.width ?? 32, 32),
            height: min(proposal.height ?? 30, 30)
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    @MainActor
    final class Coordinator {
        private var loadedName: String?
        private var loadedAnimate: Bool?
        private var loadedTemplate: Bool?

        func configure(_ view: NSImageView, name: String, animate: Bool, template: Bool) {
            let effectiveAnimate = animate && !template
            if loadedName == name && loadedAnimate == effectiveAnimate && loadedTemplate == template {
                return
            }
            let baseImage: NSImage?
            if let cached = AnimatedGIFStarView.imageCache[name] {
                baseImage = cached
            } else if let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "ai-activity"),
                      let img = NSImage(contentsOf: url) {
                AnimatedGIFStarView.imageCache[name] = img
                baseImage = img
            } else {
                baseImage = nil
            }
            guard let image = baseImage else { return }

            // Never mutate the cached base image: mark isTemplate only on a
            // fresh instance (a successful copy, or a fresh load from disk).
            var templateApplied = false
            let displayImage: NSImage
            if template {
                if let copy = image.copy() as? NSImage, copy !== image {
                    copy.isTemplate = true
                    displayImage = copy
                    templateApplied = true
                } else if let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "ai-activity"),
                          let fresh = NSImage(contentsOf: url) {
                    fresh.isTemplate = true
                    displayImage = fresh
                    templateApplied = true
                } else {
                    displayImage = image
                }
            } else {
                displayImage = image
            }

            view.image = displayImage
            view.animates = effectiveAnimate
            if templateApplied {
                view.contentTintColor = .white
            } else {
                view.contentTintColor = nil
            }

            loadedName = name
            loadedAnimate = effectiveAnimate
            loadedTemplate = templateApplied
        }
    }
}
