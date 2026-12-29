import SwiftUI

@main
struct VelaApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var library = LibraryStore.shared
    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var cache = CacheManager.shared
    @StateObject private var playback = PlaybackManager.shared
    @StateObject private var network = NetworkMonitor.shared
    @StateObject private var appState = AppState.shared
    @StateObject private var auth = GoogleAuthService.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        CacheManager.shared.enforceAutoCleanIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(library)
                .environmentObject(downloads)
                .environmentObject(cache)
                .environmentObject(playback)
                .environmentObject(network)
                .environmentObject(appState)
                .environmentObject(auth)
                .preferredColorScheme(settings.themeMode.colorScheme)
                .onOpenURL { url in
                    appState.handleIncomingURL(url)
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        appState.checkClipboardForYouTubeLink()
                        cache.refreshStats()
                    }
                }
        }
    }
}
