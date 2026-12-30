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

    private var iPadSidebarTabs: [VelaTab] {
        var tabs: [VelaTab] = [.home]
        if !settings.hideShorts { tabs.append(.shorts) }
        tabs.append(contentsOf: [.subscriptions, .search, .you, .settings])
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

            // Authentic YouTube Docked Mini Player flush above bottom tab bar
            if playback.currentVideo != nil && !playback.isWatchPresented {
                MiniPlayerView()
                    .padding(.bottom, sizeClass == .regular ? 0 : 49)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
            }

            // Full Watch View overlay
            if playback.isWatchPresented {
                WatchView()
                    .transition(.move(edge: .bottom))
                    .zIndex(30)
            }

            // Global Toast & Clipboard Link Prompt
            VStack(spacing: 8) {
                if let clipID = appState.clipboardVideoPromptID {
                    ToastOverlay(
                        message: "YouTube link copied",
                        actionTitle: "Watch",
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
            .padding(.top, 8)
            .zIndex(40)
        }
        .background(theme.background.ignoresSafeArea())
        .tint(theme.textPrimary)
        .environment(\.velaTheme, theme)
        .sheet(isPresented: $appState.isSearchPresented) {
            NavigationStack {
                SearchView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { appState.isSearchPresented = false }
                        }
                    }
            }
            .environment(\.velaTheme, theme)
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.88), value: playback.isWatchPresented)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: playback.toastMessage != nil)
    }

    private var iPhoneLayout: some View {
        TabView(selection: $appState.selectedTab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(VelaTab.home)

            if !settings.hideShorts {
                ShortsView()
                    .tabItem { Label("Shorts", systemImage: "play.square.stack.fill") }
                    .tag(VelaTab.shorts)
            }

            NavigationStack { SubscriptionsView() }
                .tabItem { Label("Subs", systemImage: "rectangle.stack.badge.play.fill") }
                .tag(VelaTab.subscriptions)

            NavigationStack { LibraryView() }
                .tabItem { Label("You", systemImage: "person.crop.circle.fill") }
                .tag(VelaTab.you)
        }
        .toolbarBackground(theme.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    private var iPadLayout: some View {
        NavigationSplitView {
            List(iPadSidebarTabs, selection: Binding(
                get: { appState.selectedTab },
                set: { if let v = $0 { appState.selectedTab = v } }
            )) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
                    .font(.body.weight(.medium))
            }
            .listStyle(.sidebar)
            .navigationTitle("")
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
                case .you: LibraryView()
                case .settings: SettingsView()
                }
            }
        }
    }
}
