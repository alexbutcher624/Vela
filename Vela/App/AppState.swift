import SwiftUI
import UIKit

public enum VelaTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case shorts = "Shorts"
    case subscriptions = "Subs"
    case search = "Search"
    case library = "Library"
    case settings = "Settings"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .home: return "flame.fill"
        case .shorts: return "bolt.fill"
        case .subscriptions: return "rectangle.stack.fill"
        case .search: return "magnifyingglass"
        case .library: return "books.vertical.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

public final class AppState: ObservableObject {
    public static let shared = AppState()

    @Published public var selectedTab: VelaTab = .home
    @Published public var activeChannelID: String?
    @Published public var activePlaylistID: String?
    @Published public var clipboardVideoPromptID: String?

    private var lastCheckedClipboard: String?

    private init() {}

    public func handleIncomingURL(_ url: URL) {
        let raw = url.absoluteString
        if url.scheme == "vela" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                if let vid = comps.queryItems?.first(where: { $0.name == "v" || $0.name == "id" })?.value {
                    PlaybackManager.shared.playVideoID(vid)
                    return
                }
                if let urlStr = comps.queryItems?.first(where: { $0.name == "url" })?.value,
                   let id = Formatters.extractVideoID(from: urlStr) {
                    PlaybackManager.shared.playVideoID(id)
                    return
                }
            }
            let hostOrPath = url.lastPathComponent
            if hostOrPath.count == 11 {
                PlaybackManager.shared.playVideoID(hostOrPath)
                return
            }
        }
        if let id = Formatters.extractVideoID(from: raw) {
            PlaybackManager.shared.playVideoID(id)
        }
    }

    public func checkClipboardForYouTubeLink() {
        guard AppSettings.shared.detectClipboardLinks,
              UIPasteboard.general.hasStrings,
              let content = UIPasteboard.general.string,
              content != lastCheckedClipboard,
              let id = Formatters.extractVideoID(from: content),
              PlaybackManager.shared.currentVideo?.id != id else { return }
        lastCheckedClipboard = content
        clipboardVideoPromptID = id
    }
}
