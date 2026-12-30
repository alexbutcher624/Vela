import SwiftUI
import UIKit

public enum VelaTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case shorts = "Shorts"
    case subscriptions = "Subscriptions"
    case search = "Search"
    case you = "You"
    case settings = "Settings"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .subscriptions: return "Subs"
        default: return rawValue
        }
    }

    public var icon: String {
        switch self {
        case .home: return "house.fill"
        case .shorts: return "play.square.stack.fill"
        case .subscriptions: return "rectangle.stack.badge.play.fill"
        case .search: return "magnifyingglass"
        case .you: return "person.crop.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

public final class AppState: ObservableObject {
    public static let shared = AppState()

    @Published public var selectedTab: VelaTab = .home
    @Published public var isSearchPresented: Bool = false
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
            let last = url.lastPathComponent
            if last.count == 11 {
                PlaybackManager.shared.playVideoID(last)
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
