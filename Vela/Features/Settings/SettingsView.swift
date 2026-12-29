import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var cache: CacheManager
    @EnvironmentObject private var auth: GoogleAuthService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    @State private var newKeyword = ""
    @State private var geminiKeyDraft = ""
    @State private var cookieDraft = ""
    @State private var showGeminiSheet = false
    @State private var showCookieSheet = false

    public var body: some View {
        Form {
            // MARK: Storage & Clean Cache (Top Priority!)
            Section {
                NavigationLink {
                    CacheManagerView()
                } label: {
                    HStack {
                        Label("Storage & Clean Cache", systemImage: "sparkles")
                            .foregroundColor(theme.accentColor)
                            .font(.body.weight(.semibold))
                        Spacer()
                        Text(Formatters.byteCount(cache.totalCacheBytes))
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                    }
                }
                Toggle("Auto-Clean Cache on Launch", isOn: $settings.autoCleanCacheOnLaunch)
            } header: {
                Text("Storage")
            }

            // MARK: Appearance & Themes
            Section("Appearance & Interface") {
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
            }

            // MARK: Playback & Quality
            Section("Playback") {
                Picker("Default Quality (Wi-Fi)", selection: $settings.wifiQuality) {
                    ForEach(QualityPreset.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Default Quality (Cellular)", selection: $settings.cellularQuality) {
                    ForEach(QualityPreset.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Default Speed", selection: $settings.defaultPlaybackSpeed) {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0], id: \.self) { sp in
                        Text(String(format: "%.2gx", sp)).tag(sp)
                    }
                }
                Picker("Double-Tap Seek", selection: $settings.doubleTapSeekSeconds) {
                    Text("5 sec").tag(5.0)
                    Text("10 sec").tag(10.0)
                    Text("15 sec").tag(15.0)
                    Text("30 sec").tag(30.0)
                }
                Toggle("Background Audio Playback", isOn: $settings.backgroundPlaybackEnabled)
                Toggle("Auto Picture-in-Picture", isOn: $settings.autoPiPOnBackground)
                Toggle("Autoplay Next Video", isOn: $settings.autoplayNext)
                Toggle("Loop by Default", isOn: $settings.autoRepeat)
                Toggle("Audio-Only by Default", isOn: $settings.defaultAudioOnly)
                Toggle("Swipe Volume & Brightness", isOn: $settings.gestureControlsEnabled)
                Toggle("Remember Watch Position", isOn: $settings.rememberPlaybackPosition)
                Toggle("Zoom to Fill by Default", isOn: $settings.zoomToFillDefault)
            }

            // MARK: Captions
            Section("Captions & Downloads") {
                Toggle("Auto-Enable Captions", isOn: $settings.autoEnableCaptions)
                TextField("Preferred Language Code (e.g. en)", text: $settings.preferredCaptionLanguage)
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
            Section {
                Toggle("Enable SponsorBlock", isOn: $settings.sponsorBlockEnabled)
                if settings.sponsorBlockEnabled {
                    Toggle("Show Skip Toast & Undo", isOn: $settings.sponsorBlockShowToast)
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
            } header: {
                Text("SponsorBlock")
            }

            // MARK: Enhancements & AI
            Section("Enhancements & AI") {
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
                        Text(settings.geminiAPIKey.isEmpty ? "Not Set" : "Configured")
                            .foregroundColor(.secondary)
                    }
                }
            }

            // MARK: Feed & UI Filters
            Section("Filters & UI Hiding") {
                Toggle("Hide Shorts Completely", isOn: $settings.hideShorts)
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
                ForEach(settings.blockedKeywords, id: \.self) { kw in
                    Text(kw)
                }
                .onDelete { offsets in
                    settings.blockedKeywords.remove(atOffsets: offsets)
                }
            }

            // MARK: Region, Fallback & Optional Account
            Section("Region, Fallback & Account") {
                TextField("Content Language (en, es, hi, ja…)", text: $settings.contentLanguage)
                    .textInputAutocapitalization(.never)
                TextField("Region Code (US, IN, GB…)", text: $settings.contentRegion)
                    .textInputAutocapitalization(.characters)
                TextField("Optional Invidious Fallback URL", text: $settings.fallbackInstanceURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)

                Button {
                    cookieDraft = settings.youtubeCookieHeader
                    showCookieSheet = true
                } label: {
                    HStack {
                        Label("Optional Google Session Cookie", systemImage: "person.crop.circle.badge.checkmark")
                        Spacer()
                        Text(auth.isSignedIn ? "Connected" : "Anonymous")
                            .foregroundColor(.secondary)
                    }
                }

                if auth.isSignedIn {
                    Button("Sign Out (Remove Cookie)", role: .destructive) {
                        auth.signOut()
                        playback.showToast("Switched to anonymous mode")
                    }
                }
            }

            // MARK: About
            Section("About Vela") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0 (Build 1)").foregroundColor(.secondary)
                }
                HStack {
                    Text("Engine")
                    Spacer()
                    Text("Native SwiftUI + InnerTube + AVPlayer").font(.caption).foregroundColor(.secondary)
                }
                Text("Vela is an independent, local-first, privacy-focused iOS video player. No tracking, zero ads, no account required.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Settings")
        .onAppear { cache.refreshStats() }
        .sheet(isPresented: $showGeminiSheet) {
            NavigationStack {
                Form {
                    Section(footer: Text("Stored securely in iOS Keychain. Used only when you tap AI Summary inside a video.")) {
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
                    Section(footer: Text("100% optional. Stored locally in iOS Keychain only to personalize requests. Vela works completely anonymously without it.")) {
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
