import AppKit
import SwiftUI

/// Hardware-accelerated behind-window frosted glass masked to the exact `NotchShape` (or pill
/// `UnevenRoundedRectangle`) so WindowServer never blurs outside the concave top ears or
/// rounded bottom corners.
///
/// macOS 26+: uses the real `NSGlassEffectView` (Liquid Glass engine, same family as Control
/// Center) for creamy blur + refraction. macOS 14–15: falls back to `NSVisualEffectView`
/// with `.popover` material at full alpha so 100% of background pixels receive full creamy
/// Gaussian blur without sharp text leaking through.
struct NotchGlassBackground: NSViewRepresentable {
    var usePillMode: Bool
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var clarity: Double = 0.70

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let container = LiquidGlassContainerView()
            container.updateMaskParameters(
                usePillMode: usePillMode,
                topCornerRadius: topCornerRadius,
                bottomCornerRadius: bottomCornerRadius
            )
            container.updateTint(clarity: clarity)
            return container
        }
        let view = ShapedVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        view.isEmphasized = false
        view.appearance = NSAppearance(named: .darkAqua)
        view.alphaValue = 1.0
        view.updateMaskParameters(
            usePillMode: usePillMode,
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius
        )
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let container = nsView as? LiquidGlassContainerView {
            container.updateMaskParameters(
                usePillMode: usePillMode,
                topCornerRadius: topCornerRadius,
                bottomCornerRadius: bottomCornerRadius
            )
            container.updateTint(clarity: clarity)
            return
        }
        guard let view = nsView as? ShapedVisualEffectView else { return }
        view.alphaValue = 1.0
        view.updateMaskParameters(
            usePillMode: usePillMode,
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius
        )
    }
}

/// macOS 26+ container that hosts an `NSGlassEffectView` and masks it to the notch shape.
@available(macOS 26.0, *)
final class LiquidGlassContainerView: NSView {
    private let glass = NSGlassEffectView()
    private struct MaskKey: Equatable {
        let bounds: CGRect
        let usePillMode: Bool
        let topRadius: CGFloat
        let bottomRadius: CGFloat
    }

    private let maskLayer = CALayer()
    private var cachedKey: MaskKey?
    private var usePillMode = false
    private var topCornerRadius: CGFloat = 19
    private var bottomCornerRadius: CGFloat = 24

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.style = .regular
        glass.cornerRadius = bottomCornerRadius
        addSubview(glass)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateMaskParameters(usePillMode: Bool, topCornerRadius: CGFloat, bottomCornerRadius: CGFloat) {
        guard self.usePillMode != usePillMode
            || self.topCornerRadius != topCornerRadius
            || self.bottomCornerRadius != bottomCornerRadius else { return }
        self.usePillMode = usePillMode
        self.topCornerRadius = topCornerRadius
        self.bottomCornerRadius = bottomCornerRadius
        glass.cornerRadius = bottomCornerRadius
        needsLayout = true
    }

    func updateTint(clarity: Double) {
        // Clarity 0.20...0.95 maps to a subtle smoked tint (higher clarity = lighter tint).
        // The actual smoked scrim is drawn by SwiftUI; this tint nudges the glass engine.
        let alpha = max(0.06, min(0.28, 0.34 - clarity * 0.28))
        glass.tintColor = NSColor.black.withAlphaComponent(alpha)
    }

    override func layout() {
        super.layout()
        updateMaskIfNeeded()
    }

    private func updateMaskIfNeeded() {
        guard let layer else { return }
        let size = bounds.size
        guard size.width > 2, size.height > 2 else {
            layer.mask = nil
            cachedKey = nil
            return
        }
        let key = MaskKey(
            bounds: bounds,
            usePillMode: usePillMode,
            topRadius: topCornerRadius,
            bottomRadius: bottomCornerRadius
        )
        guard cachedKey != key || layer.mask !== maskLayer else { return }

        let pill = usePillMode
        let topR = topCornerRadius
        let botR = bottomCornerRadius
        let img = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let swiftPath: Path
            if pill {
                swiftPath = UnevenRoundedRectangle(
                    topLeadingRadius: topR,
                    bottomLeadingRadius: botR,
                    bottomTrailingRadius: botR,
                    topTrailingRadius: topR,
                    style: .continuous
                ).path(in: rect)
            } else {
                swiftPath = NotchShape(topCornerRadius: topR, bottomCornerRadius: botR).path(in: rect)
            }
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(swiftPath.cgPath)
            ctx.fillPath()
            return true
        }
        img.capInsets = NSEdgeInsets()
        var proposed = NSRect(origin: .zero, size: size)
        guard let image = img.cgImage(forProposedRect: &proposed, context: nil, hints: nil) else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maskLayer.frame = layer.bounds
        maskLayer.contents = image
        if layer.mask !== maskLayer {
            layer.mask = maskLayer
        }
        CATransaction.commit()
        cachedKey = key
    }
}

final class ShapedVisualEffectView: NSVisualEffectView {
    private struct MaskKey: Equatable {
        var width: Int
        var height: Int
        var usePillMode: Bool
        var topRadiusTenths: Int
        var bottomRadiusTenths: Int
    }

    private var usePillMode: Bool = false
    private var topCornerRadius: CGFloat = 19
    private var bottomCornerRadius: CGFloat = 24
    private var cachedKey: MaskKey?

    func updateMaskParameters(usePillMode: Bool, topCornerRadius: CGFloat, bottomCornerRadius: CGFloat) {
        let changed = self.usePillMode != usePillMode
            || abs(self.topCornerRadius - topCornerRadius) > 0.05
            || abs(self.bottomCornerRadius - bottomCornerRadius) > 0.05
        self.usePillMode = usePillMode
        self.topCornerRadius = topCornerRadius
        self.bottomCornerRadius = bottomCornerRadius
        if changed {
            rebuildMaskIfNeeded(force: true)
        }
    }

    override func layout() {
        super.layout()
        rebuildMaskIfNeeded(force: false)
    }

    private func rebuildMaskIfNeeded(force: Bool) {
        let size = bounds.size
        guard size.width > 2, size.height > 2 else { return }

        let key = MaskKey(
            width: Int((size.width * 2).rounded()),
            height: Int((size.height * 2).rounded()),
            usePillMode: usePillMode,
            topRadiusTenths: Int((topCornerRadius * 10).rounded()),
            bottomRadiusTenths: Int((bottomCornerRadius * 10).rounded())
        )
        if !force, cachedKey == key { return }
        cachedKey = key

        let pill = usePillMode
        let topR = topCornerRadius
        let botR = bottomCornerRadius

        let img = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let swiftPath: Path
            if pill {
                swiftPath = UnevenRoundedRectangle(
                    topLeadingRadius: topR,
                    bottomLeadingRadius: botR,
                    bottomTrailingRadius: botR,
                    topTrailingRadius: topR,
                    style: .continuous
                ).path(in: rect)
            } else {
                swiftPath = NotchShape(
                    topCornerRadius: topR,
                    bottomCornerRadius: botR
                ).path(in: rect)
            }
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(swiftPath.cgPath)
            ctx.fillPath()
            return true
        }
        img.capInsets = NSEdgeInsets()
        self.maskImage = img
    }
}
