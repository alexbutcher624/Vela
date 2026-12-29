import Foundation
import Combine

/// Optional Google account integration via Cookie import (Keychain-backed).
/// Account is 100% optional in Vela; local subscriptions/history/playlists work completely offline.
public final class GoogleAuthService: ObservableObject {
    public static let shared = GoogleAuthService()

    @Published public private(set) var isSignedIn: Bool = false

    private init() {
        self.isSignedIn = !AppSettings.shared.youtubeCookieHeader.isEmpty
    }

    public func saveCookieSession(_ rawCookie: String) {
        let cleaned = rawCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        AppSettings.shared.youtubeCookieHeader = cleaned
        isSignedIn = !cleaned.isEmpty
    }

    public func signOut() {
        AppSettings.shared.youtubeCookieHeader = ""
        isSignedIn = false
    }
}
