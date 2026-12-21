import SwiftUI

enum NotchTabLayout {
    static let horizontalPadding: CGFloat = 32
    static let rowRadius: CGFloat = 9
}

struct NotchSearchField: View {
    let placeholder: String
    @Binding var text: String
    let theme: HappybarTheme
    var focus: FocusState<Bool>.Binding?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(theme.textMuted)
                .accessibilityHidden(true)
            if let focus {
                field.focused(focus)
            } else {
                field
            }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: NotchTabLayout.rowRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NotchTabLayout.rowRadius)
                .strokeBorder(theme.border, lineWidth: 0.8)
                .allowsHitTesting(false)
        }
    }

    private var field: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(theme.font(size: 11))
            .foregroundStyle(theme.textPrimary)
    }
}

struct NotchEmptyState: View {
    let title: String
    let icon: String
    let theme: HappybarTheme
    var subtitle: String?
    var highlighted = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(highlighted ? theme.accentPrimary : theme.textMuted)
                .accessibilityHidden(true)
            Text(title)
                .font(theme.font(size: 11.5, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            if let subtitle {
                Text(subtitle)
                    .font(theme.font(size: 10))
                    .foregroundStyle(theme.textMuted)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}

struct NotchFilterChip: View {
    let title: String
    let selected: Bool
    let theme: HappybarTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(theme.font(size: 10.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? theme.textPrimary : theme.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(selected ? theme.accentPrimary.opacity(0.24) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
