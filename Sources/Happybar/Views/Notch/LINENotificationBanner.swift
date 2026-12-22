import SwiftUI

struct LINENotificationBanner: View {
    let notification: LINEMessageNotification
    let showPreview: Bool
    let onOpen: () -> Void
    let onDismiss: () -> Void
    let onHoverChanged: (Bool) -> Void

    @ObservedObject private var settings = SettingsManager.shared

    private static let lineGreen = Color(red: 0.024, green: 0.780, blue: 0.333) // #06C755

    var body: some View {
        let theme = settings.appTheme
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Self.lineGreen)
                    .frame(width: 28, height: 28)
                Image(systemName: "message.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(notification.sender)
                        .font(theme.font(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("LINE")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(Self.lineGreen)
                }
                Text(showPreview ? notification.preview : "มีข้อความใหม่")
                    .font(theme.font(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .contentShape(Circle())
            }
            .buttonStyle(NotchPressButtonStyle())
            .help("Dismiss")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen()
        }
        .onHover { hovering in
            onHoverChanged(hovering)
        }
        .onDisappear {
            onHoverChanged(false)
        }
    }
}
