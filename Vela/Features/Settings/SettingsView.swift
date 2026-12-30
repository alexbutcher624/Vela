import SwiftUI
import UIKit

public struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var cache: CacheManager
    @EnvironmentObject private var auth: GoogleAuthService
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    @State private var newKeyword = ""
    @State private var geminiKeyDraft = ""
    @State private var cookieDraft = ""
    @State private var showGeminiSheet = false
    @State private var showCookieSheet = false

    public var body: some View {
        Form {
            // MARK: Playback Engine & Diagnostics (NEW!)
            Section {
                Picker("Playback Engine", selection: $settings.playbackEngineMode) {
                    ForEach(PlaybackEngineMode.allCases) { Text($0.rawValue).tag($0) }
                }
                NavigationLink {
                    DebugLogView()
                } label: {
                    Label("Debug & Playback Logs", systemImage: "terminal")
                }
            } header: {
                Text("Engine & Reliability")
            } footer: {
                Text("Auto tries native AVPlayer first (1080p/4K, PiP, Background Audio) and seamlessly falls back to the Ad-Free Web Player if YouTube restricts a direct stream.")
            }

            // MARK: Storage & Clean Cache
            Section("Storage & Clean Cache") {
                NavigationLink {
                    CacheManagerView()
                } label: {
                    HStack {
                        Label("Clean Cache & Storage", systemImage: "sparkles")
                            .foregroundColor(theme.accentColor)
                            .font(.body.weight(.semibold))
                        Spacer()
                        Text(Formatters.byteCount(cache.totalCacheBytes))
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                    }
                }
                Toggle("Auto-Clean Cache on Launch", isOn: $settings.autoCleanCacheOnLaunch)
            }

            // MARK: Appearance & Themes
            Section("Appearance & Theme") {
                Picker("Theme Mode", selection: $settings.themeMode) {
                    ForEach(ThemeMode.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Accent Color", selection: $settings.accentTheme) {
                    ForEach(AccentTheme.allCases) { accent in
                        HStack {
                            Circle().fill(accent.color).frame(width: 12, height: 12)
                            Text(accent.rawValue)
                        }.tag(accent)
                    }
                }
                Toggle("Light Glass App Icon", isOn: $settings.useLightAppIcon)
                Toggle("Compact Feed Cards", isOn: $settings.compactFeedCards)
                Toggle("Show Channel Avatars", isOn: $settings.showChannelAvatars)
                Toggle("Show Duration Badges", isOn: $settings.showThumbnailDuration)
                Toggle("Show AirPlay Cast Button", isOn: $settings.showCastButton)
            }

            // MARK: Player & RVX Gestures
            Section("Player & Gestures (RVX / YTLite)") {
                Picker("Default Quality (Wi-Fi)", selection: $settings.wifiQuality) {
                    ForEach(QualityPreset.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Default Quality (Cellular)", selection: $settings.cellularQuality) {
                    ForEach(QualityPreset.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Default Speed", selection: $settings.defaultPlaybackSpeed) {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 4.0], id: \.self) { sp in
                        Text(String(format: "%.2gx", sp)).tag(sp)
                    }
                }
                Picker("Double-Tap Seek", selection: $settings.doubleTapSeekSeconds) {
                    Text("5 sec").tag(5.0)
                    Text("10 sec").tag(10.0)
                    Text("15 sec").tag(15.0)
                    Text("30 sec").tag(30.0)
                }
                Toggle("Hold Video for 2× Speed", isOn: $settings.holdFor2xSpeed)
                Toggle("Swipe Volume & Brightness", isOn: $settings.gestureControlsEnabled)
                Toggle("Background Audio Playback", isOn: $settings.backgroundPlaybackEnabled)
                Toggle("Auto Picture-in-Picture", isOn: $settings.autoPiPOnBackground)
                Toggle("Autoplay Next Video", isOn: $settings.autoplayNext)
                Toggle("Loop by Default", isOn: $settings.autoRepeat)
                Toggle("Audio-Only by Default", isOn: $settings.defaultAudioOnly)
                Toggle("Remember Watch Position", isOn: $settings.rememberPlaybackPosition)
                Toggle("Zoom to Fill by Default", isOn: $settings.zoomToFillDefault)
                Toggle("Stats for Nerds Overlay", isOn: $settings.showStatsForNerds)
            }

            // MARK: Shorts & UI Hiding
            Section("Shorts & UI Filtering") {
                Toggle("Hide Shorts Tab Completely", isOn: $settings.hideShorts)
                Toggle("Hide Shorts Shelf on Home", isOn: $settings.hideShortsShelf)
                Toggle("Show Progress Bar in Shorts", isOn: $settings.showShortsProgressBar)
                Toggle("Hide Comments Section", isOn: $settings.hideComments)
                Toggle("Hide Related Videos", isOn: $settings.hideRelatedVideos)

                HStack {
                    TextField("Block keyword…", text: $newKeyword)
                    Button("Add") {
                        let k = newKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !k.isEmpty && !settings.blockedKeywords.contains(k) {
                            settings.blockedKeywords.append(k)
                        }
                        newKeyword = ""
                    }
                }
                ForEach(settings.blockedKeywords, id: \.self) { Text($0) }
                    .onDelete { settings.blockedKeywords.remove(atOffsets: $0) }
            }

            // MARK: Captions & Downloads
            Section("Captions & Downloads") {
                Toggle("Auto-Enable Captions", isOn: $settings.autoEnableCaptions)
                TextField("Preferred Language Code (en, hi, ja…)", text: $settings.preferredCaptionLanguage)
                    .textInputAutocapitalization(.never)
                Slider(value: $settings.captionFontSize, in: 12...26, step: 1) {
                    Text("Caption Size")
                } minimumValueLabel: {
                    Text("A").font(.caption2)
                } maximumValueLabel: {
                    Text("A").font(.title3)
                }
                Toggle("Download Captions by Default", isOn: $settings.downloadCaptionsByDefault)
            }

            // MARK: SponsorBlock
            Section("SponsorBlock") {
                Toggle("Enable SponsorBlock", isOn: $settings.sponsorBlockEnabled)
                if settings.sponsorBlockEnabled {
                    Toggle("Show Skip Toast & Undo", isOn: $settings.sponsorBlockShowToast)
                    TextField("Custom Server URL", text: $settings.sponsorBlockServerURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    ForEach(SponsorCategory.allCases) { cat in
                        Picker(selection: Binding(
                            get: { settings.action(for: cat) },
                            set: { settings.setAction($0, for: cat) }
                        )) {
                            ForEach(SponsorAction.allCases) { Text($0.rawValue).tag($0) }
                        } label: {
                            HStack(spacing: 8) {
                                Circle().fill(cat.color).frame(width: 10, height: 10)
                                Text(cat.displayName)
                            }
                        }
                    }
                    HStack {
                        Text("Lifetime Saved")
                        Spacer()
                        Text("\(Formatters.duration(settings.sponsorTimeSavedSeconds)) (\(settings.sponsorSkippedCount) skips)")
                            .foregroundColor(.secondary)
                    }
                }
            }

            // MARK: Enhancements & AI
            Section("Enhancements & Gemini AI") {
                Toggle("Return YouTube Dislike", isOn: $settings.returnDislikeEnabled)
                Toggle("DeArrow Anti-Clickbait Titles", isOn: $settings.deArrowEnabled)
                if settings.deArrowEnabled {
                    Toggle("DeArrow Community Thumbnails", isOn: $settings.deArrowReplaceThumbnails)
                }
                Toggle("Sanitize Share Links", isOn: $settings.sanitizeShareLinks)
                Toggle("Detect YouTube Links in Clipboard", isOn: $settings.detectClipboardLinks)
                Button {
                    geminiKeyDraft = settings.geminiAPIKey
                    showGeminiSheet = true
                } label: {
                    HStack {
                        Label("Gemini API Key (AI Summary)", systemImage: "sparkles")
                        Spacer()
                        Text(settings.geminiAPIKey.isEmpty ? "Not Set" : "Configured").foregroundColor(.secondary)
                    }
                }
            }

            // MARK: Region, Fallback & Account
            Section("Region, Fallback & Optional Account") {
                TextField("Content Language (en, es, hi, ja…)", text: $settings.contentLanguage)
                    .textInputAutocapitalization(.never)
                TextField("Region Code (US, IN, GB…)", text: $settings.contentRegion)
                    .textInputAutocapitalization(.characters)
                TextField("Optional Invidious Instance URL", text: $settings.fallbackInstanceURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                Button {
                    cookieDraft = settings.youtubeCookieHeader
                    showCookieSheet = true
                } label: {
                    HStack {
                        Label("Optional Google Session Cookie", systemImage: "person.crop.circle.badge.checkmark")
                        Spacer()
                        Text(auth.isSignedIn ? "Connected" : "Anonymous").foregroundColor(.secondary)
                    }
                }
                if auth.isSignedIn {
                    Button("Sign Out (Remove Cookie)", role: .destructive) {
                        auth.signOut()
                        playback.showToast("Switched to anonymous mode")
                    }
                }
            }

            Section("About Vela") {
                HStack { Text("Version"); Spacer(); Text("2.0.0").foregroundColor(.secondary) }
                Text("Independent, ad-free, local-first YouTube client built with native SwiftUI, InnerTube multi-client probing, and a seamless Ad-Free Web Embed fallback.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Settings")
        .onAppear { cache.refreshStats() }
        .sheet(isPresented: $showGeminiSheet) {
            NavigationStack {
                Form {
                    Section(footer: Text("Stored securely in iOS Keychain.")) {
                        SecureField("AIza…", text: $geminiKeyDraft)
                        TextField("Model (default: gemini-2.0-flash)", text: $settings.geminiModel)
                            .textInputAutocapitalization(.never)
                    }
                }
                .navigationTitle("Gemini AI Key")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showGeminiSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            settings.geminiAPIKey = geminiKeyDraft
                            showGeminiSheet = false
                            playback.showToast("Gemini API key saved")
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showCookieSheet) {
            NavigationStack {
                Form {
                    Section(footer: Text("100% optional. Stored locally in iOS Keychain for personalized Home feeds.")) {
                        TextField("Paste Cookie header…", text: $cookieDraft, axis: .vertical)
                            .lineLimit(3...6)
                            .textInputAutocapitalization(.never)
                    }
                }
                .navigationTitle("Google Session")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showCookieSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            auth.saveCookieSession(cookieDraft)
                            showCookieSheet = false
                            playback.showToast("Session saved to Keychain")
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}
