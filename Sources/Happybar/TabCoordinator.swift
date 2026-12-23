import Combine
import Foundation
import os
import SwiftUI

private let diagLog = Logger(subsystem: "com.dompsk.happybar", category: "diag")

enum AppTab: String, CaseIterable, Identifiable {
    case youtube = "YouTube"
    case files = "Files"
    case shelf = "Shelf"
    case clipboard = "Clipboard"
    case quota = "Quota"
    case airdrop = "AirDrop"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .youtube: return "play.circle.fill"
        case .shelf: return "tray.and.arrow.down.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .files: return "folder.fill"
        case .quota: return "chart.bar.fill"
        case .airdrop: return "airplayaudio"
        }
    }
}

@MainActor
final class TabCoordinator: ObservableObject {
    static let shared = TabCoordinator()
    @Published var currentTab: AppTab = .youtube {
        didSet {
            diagLog.debug("TabCoordinator currentTab \(oldValue.rawValue, privacy: .public) -> \(self.currentTab.rawValue, privacy: .public)")
        }
    }
    private init() {}
}
