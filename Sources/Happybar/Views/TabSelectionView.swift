import AppKit
import SwiftUI

struct TabSelectionView: View {
    @StateObject private var coordinator = TabCoordinator.shared
    @ObservedObject private var settings = SettingsManager.shared
    var compact: Bool = false

    var body: some View {
        let theme = settings.appTheme
        let tabHorizontalPadding: CGFloat = compact ? 7 : (theme.usesMonospace ? 6.5 : 8.5)
        let labelFontSize: CGFloat = theme.usesMonospace ? 10.5 : 11
        HStack(spacing: compact ? 2 : (theme.usesMonospace ? 2 : 4)) {
            ForEach(AppTab.allCases.filter { settings.isTabVisible($0) }) { tab in
                let isSelected = coordinator.currentTab == tab
                Button {
                    SettingsManager.shared.performHaptic(.alignment)
                    coordinator.currentTab = tab
                    if tab == .clipboard, let panel = NSApp.currentEvent?.window as? NotchPanel {
                        panel.makeKey()
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11.5))
                        if !compact || isSelected {
                            Text(tab.rawValue)
                                .font(theme.font(size: labelFontSize, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.horizontal, compact && !isSelected ? 6.5 : tabHorizontalPadding)
                    .padding(.vertical, 6)
                    .foregroundStyle(isSelected ? (theme.isTerminal ? theme.accentPrimary : .white) : theme.textSecondary)
                    .contentShape(Capsule())
                }
                .buttonStyle(NotchPressButtonStyle())
                .help(tab.rawValue)
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: coordinator.currentTab)
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: compact)
        .padding(.vertical, 4)
    }
}
