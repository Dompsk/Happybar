import SwiftUI

struct TabSelectionView: View {
    @StateObject private var coordinator = TabCoordinator.shared

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    SettingsManager.shared.performHaptic(.alignment)
                    coordinator.currentTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 12))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: coordinator.currentTab == tab ? .semibold : .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .foregroundStyle(coordinator.currentTab == tab ? .white : .gray)
                    .contentShape(Capsule())
                }
                .buttonStyle(NotchPressButtonStyle())
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: coordinator.currentTab)
        .padding(4)
    }
}
