import Combine
import Foundation
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case youtube = "YouTube"
    case shelf = "Shelf"
    case clipboard = "Clipboard"
    case files = "Files"
    case airdrop = "AirDrop"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .youtube: return "play.circle.fill"
        case .shelf: return "tray.and.arrow.down.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .files: return "folder.fill"
        case .airdrop: return "airplayaudio"
        }
    }
}

@MainActor
final class TabCoordinator: ObservableObject {
    static let shared = TabCoordinator()
    @Published var currentTab: AppTab = .youtube
    private init() {}
}
