import SwiftUI

public enum LevelSliderMath {
    public static func seekSteps(known current: Double, target: Double) -> Int {
        let steps = Int(((target - current) * 16.0).rounded())
        return max(-16, min(16, steps))
    }

    public static func relativeSteps(translationFraction: Double) -> Int {
        let steps = Int((translationFraction * 16.0).rounded())
        return max(-16, min(16, steps))
    }

    /// Vertical track: y=0 is the top (full), y=height is the bottom (empty).
    public static func fraction(invertedY: Double, height: Double) -> Double {
        guard height > 0 else { return 0 }
        return min(1, max(0, 1 - invertedY / height))
    }

    public static func fraction(x: Double, width: Double) -> Double {
        guard width > 0 else { return 0 }
        return min(1, max(0, x / width))
    }
}

/// Stage layout: vertical brightness (left) and volume (right) sliders in
/// monochrome white/grey glass tones, with a keyboard-light pill on top.
struct StageView: View {
    var levelStoreObject: ObservedObject<LevelStore>

    init(levelStore: LevelStore) {
        levelStoreObject = ObservedObject(wrappedValue: levelStore)
    }

    private var levelStore: LevelStore { levelStoreObject.wrappedValue }

    var body: some View {
        ZStack {
            HStack {
                VerticalLevelSlider(
                    control: .brightness,
                    icon: "sun.max.fill",
                    colors: [Color.white.opacity(0.98), Color.white.opacity(0.70)],
                    iconColor: Color(red: 0.16, green: 0.16, blue: 0.18),
                    levelStore: levelStore
                )
                .frame(width: 38, height: 140)
                Spacer()
                VerticalLevelSlider(
                    control: .volume,
                    icon: "speaker.wave.2.fill",
                    colors: [Color(red: 0.84, green: 0.88, blue: 0.94), Color(red: 0.56, green: 0.62, blue: 0.71)],
                    iconColor: Color(red: 0.16, green: 0.18, blue: 0.22),
                    levelStore: levelStore
                )
                .frame(width: 38, height: 140)
            }
            .padding(.horizontal, 6)

            VStack {
                KeyLightPill(levelStore: levelStore)
                    .frame(width: 208, height: 38)
                Spacer()
                Text("เลื่อนขอบ trackpad")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.vertical, 14)
        }
        .frame(height: 168)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }
}

struct VerticalLevelSlider: View {
    let control: LevelControl
    let icon: String
    let colors: [Color]
    let iconColor: Color
    var levelStoreObject: ObservedObject<LevelStore>
    private var dragValue = State<Double?>(initialValue: nil)
    private var lastFraction = State<Double?>(initialValue: nil)

    init(control: LevelControl, icon: String, colors: [Color], iconColor: Color, levelStore: LevelStore) {
        self.control = control
        self.icon = icon
        self.colors = colors
        self.iconColor = iconColor
        levelStoreObject = ObservedObject(wrappedValue: levelStore)
    }

    private var levelStore: LevelStore { levelStoreObject.wrappedValue }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.07))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .frame(height: max(0, height * shownValue))
                VStack {
                    Text(valueText)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.top, 10)
                    Spacer()
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(iconColor)
                        .padding(.bottom, 12)
                }
            }
            .frame(width: 38, height: height)
            .gesture(dragGesture(height: height))
        }
    }

    private func dragGesture(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                handleDrag(locationY: Double(value.location.y), height: Double(height))
            }
            .onEnded { _ in
                dragValue.wrappedValue = nil
                lastFraction.wrappedValue = nil
            }
    }

    private func handleDrag(locationY: Double, height: Double) {
        let fraction = LevelSliderMath.fraction(invertedY: locationY, height: height)
        switch levelStore.state(for: control) {
        case .known(let current):
            dragValue.wrappedValue = fraction
            let steps = LevelSliderMath.seekSteps(known: current, target: fraction)
            if steps != 0 {
                levelStore.sendSteps(control: control, signedSteps: steps, fine: false)
            }
        case .unknown:
            if let last = lastFraction.wrappedValue {
                let steps = LevelSliderMath.relativeSteps(translationFraction: fraction - last)
                if steps != 0 {
                    levelStore.sendSteps(control: control, signedSteps: steps, fine: false)
                }
            }
            lastFraction.wrappedValue = fraction
        }
    }

    private var shownValue: Double {
        switch levelStore.state(for: control) {
        case .known(let value): return dragValue.wrappedValue ?? value
        case .unknown: return 0
        }
    }

    private var valueText: String {
        switch levelStore.state(for: control) {
        case .known(let value):
            return "\(Int(((dragValue.wrappedValue ?? value) * 100).rounded()))"
        case .unknown:
            return "—"
        }
    }
}

struct KeyLightPill: View {
    var levelStoreObject: ObservedObject<LevelStore>
    private var dragValue = State<Double?>(initialValue: nil)
    private var lastFraction = State<Double?>(initialValue: nil)

    init(levelStore: LevelStore) {
        levelStoreObject = ObservedObject(wrappedValue: levelStore)
    }

    private var levelStore: LevelStore { levelStoreObject.wrappedValue }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack {
                Capsule().fill(Color.white.opacity(0.08))
                HStack {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: max(46, width * shownValue))
                    Spacer()
                }
                .clipShape(Capsule())
                HStack(spacing: 8) {
                    Image(systemName: "keyboard")
                        .foregroundStyle(.white)
                    Text("ไฟคีย์บอร์ด")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    ring
                }
                .padding(.horizontal, 16)
            }
            .frame(width: width, height: 38)
            .gesture(dragGesture(width: width))
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.15), lineWidth: 3)
            Circle()
                .trim(from: 0, to: shownValue)
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(valueText)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
        .frame(width: 26, height: 26)
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                handleDrag(x: Double(value.location.x), width: Double(width))
            }
            .onEnded { _ in
                dragValue.wrappedValue = nil
                lastFraction.wrappedValue = nil
            }
    }

    private func handleDrag(x: Double, width: Double) {
        let fraction = LevelSliderMath.fraction(x: x, width: width)
        switch levelStore.state(for: .keyboardLight) {
        case .known(let current):
            dragValue.wrappedValue = fraction
            let steps = LevelSliderMath.seekSteps(known: current, target: fraction)
            if steps != 0 {
                levelStore.sendSteps(control: .keyboardLight, signedSteps: steps, fine: false)
            }
        case .unknown:
            if let last = lastFraction.wrappedValue {
                let steps = LevelSliderMath.relativeSteps(translationFraction: fraction - last)
                if steps != 0 {
                    levelStore.sendSteps(control: .keyboardLight, signedSteps: steps, fine: false)
                }
            }
            lastFraction.wrappedValue = fraction
        }
    }

    private var shownValue: Double {
        switch levelStore.state(for: .keyboardLight) {
        case .known(let value): return dragValue.wrappedValue ?? value
        case .unknown: return 0
        }
    }

    private var valueText: String {
        switch levelStore.state(for: .keyboardLight) {
        case .known(let value):
            return "\(Int(((dragValue.wrappedValue ?? value) * 100).rounded()))"
        case .unknown:
            return "—"
        }
    }
}
