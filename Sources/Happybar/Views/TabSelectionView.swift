import SwiftUI

struct TabSelectionView: View {
    @StateObject private var coordinator = TabCoordinator.shared
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 2 : 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = coordinator.currentTab == tab
                Button {
                    SettingsManager.shared.performHaptic(.alignment)
                    coordinator.currentTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 12))
                        if !compact || isSelected {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.horizontal, compact && !isSelected ? 7 : 9)
                    .padding(.vertical, 6)
                    .foregroundStyle(isSelected ? .white : .gray)
                    .contentShape(Capsule())
                }
                .buttonStyle(NotchPressButtonStyle())
                .help(tab.rawValue)
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: coordinator.currentTab)
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: compact)
        .padding(4)
    }
}
