import SwiftUI
import HappybarCore

private final class CopiedFeedbackState: ObservableObject {
    @Published var copiedId: UUID?
}

struct ClipboardView: View {
    @StateObject private var clipboard = ClipboardManager.shared
    @StateObject private var feedback = CopiedFeedbackState()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Clipboard History")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Text("\(clipboard.entries.count) items")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button {
                    if clipboard.isPaused {
                        clipboard.resumeTracking()
                    } else {
                        clipboard.pauseTracking()
                    }
                } label: {
                    Text(clipboard.isPaused ? "Resume" : "Pause")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(clipboard.isPaused ? .green : .white.opacity(0.65))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .contentShape(Capsule())
                }
                .buttonStyle(NotchPressButtonStyle())

                if !clipboard.entries.isEmpty {
                    Button {
                        clipboard.clear()
                    } label: {
                        Text("Clear")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                }
            }

            if clipboard.entries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: clipboard.isPaused ? "pause.circle" : "doc.on.clipboard")
                        .font(.system(size: 24))
                        .foregroundStyle(.white.opacity(0.35))
                    Text(clipboard.isPaused ? "Tracking paused" : "No copied text yet")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(clipboard.entries) { entry in
                            HStack(spacing: 10) {
                                Image(systemName: feedback.copiedId == entry.id ? "checkmark.circle.fill" : "doc.on.doc")
                                    .font(.system(size: 12))
                                    .foregroundStyle(feedback.copiedId == entry.id ? .green : .white.opacity(0.5))
                                    .frame(width: 18)

                                Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer()

                                Text(timeAgo(entry.date))
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.white.opacity(0.4))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.white.opacity(feedback.copiedId == entry.id ? 0.14 : 0.05))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .onTapGesture {
                                clipboard.copy(entry)
                                feedback.copiedId = entry.id
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                    if feedback.copiedId == entry.id {
                                        feedback.copiedId = nil
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func timeAgo(_ date: Date) -> String {
        let secs = Int(Date().timeIntervalSince(date))
        if secs < 60 { return "now" }
        let mins = secs / 60
        if mins < 60 { return "\(mins)m" }
        return "\(mins / 60)h"
    }
}
