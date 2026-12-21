import SwiftUI

struct QuickTimerButton: View {
    @ObservedObject var timer: QuickTimerManager
    let theme: HappybarTheme
    @Binding var isPresented: Bool

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: timer.state.isPaused ? "pause.circle" : "timer")
                if timer.isActive {
                    Text(Duration.seconds(timer.remainingSeconds).formatted(.time(pattern: .minuteSecond)))
                        .monospacedDigit()
                }
            }
            .font(theme.font(size: 11, weight: .semibold))
            .foregroundStyle(timer.isActive ? theme.accentPrimary : theme.textPrimary)
            .padding(.horizontal, 6)
            .frame(minHeight: 23)
            .contentShape(Capsule())
        }
        .buttonStyle(NotchPressButtonStyle())
        .accessibilityLabel("Quick Timer")
        .help("Quick Timer")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            QuickTimerView(timer: timer)
        }
    }
}

private final class QuickTimerInput: ObservableObject {
    @Published var customMinutes = "20"
}

private struct QuickTimerView: View {
    @ObservedObject var timer: QuickTimerManager
    @StateObject private var input = QuickTimerInput()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if timer.isActive {
                Text(timer.state.label)
                    .font(.headline)
                Text(Duration.seconds(timer.remainingSeconds).formatted(.time(pattern: .minuteSecond)))
                    .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                HStack {
                    if timer.state.isPaused {
                        Button("Resume") { timer.resume() }
                    } else {
                        Button("Pause") { timer.pause() }
                    }
                    Button("Reset") { timer.reset() }
                }
            } else {
                Text("Quick Timer").font(.headline)
                HStack {
                    ForEach([5, 10, 15, 25], id: \.self) { minutes in
                        Button("\(minutes)m") { timer.start(minutes: minutes) }
                    }
                }
                HStack {
                    let minutes = Int(input.customMinutes.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                    TextField("Minutes", text: $input.customMinutes)
                        .frame(width: 75)
                        .onSubmit { timer.start(minutes: minutes) }
                    Button("Start") { timer.start(minutes: minutes) }
                        .disabled(!(1...999).contains(minutes))
                }
            }
        }
        .padding(14)
    }
}
