import SwiftUI

struct TabSelectionView: View {
    @StateObject private var coordinator = TabCoordinator.shared
    @Namespace private var animation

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
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .foregroundStyle(coordinator.currentTab == tab ? .white : .gray)
                    .contentShape(Capsule())
                }
                .buttonStyle(NotchPressButtonStyle())
                .background {
                    if coordinator.currentTab == tab {
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                            .matchedGeometryEffect(id: "tabCapsule", in: animation)
                    }
                }
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: coordinator.currentTab)
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}
