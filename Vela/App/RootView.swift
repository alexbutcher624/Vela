import SwiftUI

public struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var appState: AppState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var systemScheme

    private var theme: VelaTheme {
        VelaTheme(mode: settings.themeMode, accent: settings.accentTheme, systemScheme: systemScheme)
    }

    private var visibleTabs: [VelaTab] {
        var tabs: [VelaTab] = [.home]
        if !settings.hideShorts { tabs.append(.shorts) }
        tabs.append(contentsOf: [.subscriptions, .search, .library])
        if sizeClass == .regular { tabs.append(.settings) }
        return tabs
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if sizeClass == .regular {
                    iPadLayout
                } else {
                    iPhoneLayout
                }
            }

            // Floating Mini Player above tab bar
            if playback.currentVideo != nil && !playback.isWatchPresented {
                MiniPlayerView()
                    .padding(.horizontal, 10)
                    .padding(.bottom, sizeClass == .regular ? 18 : 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
            }

            // Global Watch View overlay
            if playback.isWatchPresented {
                WatchView()
                    .transition(.move(edge: .bottom))
                    .zIndex(30)
            }

            // Global Toast & Clipboard Link Prompt
            VStack(spacing: 8) {
                if let clipID = appState.clipboardVideoPromptID {
                    ToastOverlay(
                        message: "YouTube link detected in clipboard",
                        actionTitle: "Play",
                        action: {
                            appState.clipboardVideoPromptID = nil
                            playback.playVideoID(clipID)
                        }
                    )
                    .onTapGesture { appState.clipboardVideoPromptID = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let toast = playback.toastMessage {
                    ToastOverlay(
                        message: toast,
                        actionTitle: playback.lastSkippedInfo != nil && toast.hasPrefix("Skipped") ? "Undo" : nil,
                        action: { playback.undoLastSkip() }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.top, 10)
            .zIndex(40)
        }
        .background(theme.background.ignoresSafeArea())
        .tint(theme.accentColor)
        .environment(\.velaTheme, theme)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: playback.isWatchPresented)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: playback.toastMessage != nil)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: appState.clipboardVideoPromptID != nil)
    }

    private var iPhoneLayout: some View {
        TabView(selection: $appState.selectedTab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Home", systemImage: "flame.fill") }
                .tag(VelaTab.home)

            if !settings.hideShorts {
                ShortsView()
                    .tabItem { Label("Shorts", systemImage: "bolt.fill") }
                    .tag(VelaTab.shorts)
            }

            NavigationStack { SubscriptionsView() }
                .tabItem { Label("Subs", systemImage: "rectangle.stack.fill") }
                .tag(VelaTab.subscriptions)

            NavigationStack { SearchView() }
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(VelaTab.search)

            NavigationStack { LibraryView() }
                .tabItem { Label("Library", systemImage: "books.vertical.fill") }
                .tag(VelaTab.library)
        }
    }

    private var iPadLayout: some View {
        NavigationSplitView {
            List(visibleTabs, selection: Binding(
                get: { appState.selectedTab },
                set: { if let v = $0 { appState.selectedTab = v } }
            )) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
                    .font(.body.weight(.medium))
            }
            .listStyle(.sidebar)
            .navigationTitle("Vela")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    BrandWordmark()
                }
            }
        } detail: {
            NavigationStack {
                switch appState.selectedTab {
                case .home: HomeView()
                case .shorts: ShortsView()
                case .subscriptions: SubscriptionsView()
                case .search: SearchView()
                case .library: LibraryView()
                case .settings: SettingsView()
                }
            }
        }
    }
}
