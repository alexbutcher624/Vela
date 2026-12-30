import Foundation
import SwiftUI
import UIKit

public enum ThemeMode: String, CaseIterable, Identifiable, Codable {
    case system = "System"
    case dark = "Dark (YouTube)"
    case amoled = "AMOLED Black"
    case light = "Light"

    public var id: String { rawValue }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark, .amoled: return .dark
        case .light: return .light
        }
    }
}

public enum AccentTheme: String, CaseIterable, Identifiable, Codable {
    case youtubeRed = "YouTube Red"
    case coral = "Vela Coral"
    case amethyst = "Prism Violet"
    case sapphire = "Electric Blue"
    case emerald = "Mint Emerald"
    case amber = "Solar Amber"
    case rose = "Neon Rose"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .youtubeRed: return Color(red: 1.00, green: 0.00, blue: 0.20)
        case .coral: return Color(red: 1.00, green: 0.37, blue: 0.36)
        case .amethyst: return Color(red: 0.69, green: 0.36, blue: 1.00)
        case .sapphire: return Color(red: 0.25, green: 0.56, blue: 1.00)
        case .emerald: return Color(red: 0.10, green: 0.80, blue: 0.55)
        case .amber: return Color(red: 1.00, green: 0.68, blue: 0.15)
        case .rose: return Color(red: 1.00, green: 0.25, blue: 0.52)
        }
    }

    public var secondaryColor: Color {
        switch self {
        case .youtubeRed: return Color(red: 0.90, green: 0.05, blue: 0.30)
        case .coral: return Color(red: 0.88, green: 0.25, blue: 0.98)
        case .amethyst: return Color(red: 0.31, green: 0.55, blue: 1.00)
        case .sapphire: return Color(red: 0.24, green: 0.85, blue: 0.96)
        case .emerald: return Color(red: 0.15, green: 0.65, blue: 0.95)
        case .amber: return Color(red: 1.00, green: 0.36, blue: 0.32)
        case .rose: return Color(red: 0.68, green: 0.28, blue: 1.00)
        }
    }

    public var gradient: LinearGradient {
        LinearGradient(colors: [color, secondaryColor], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

public enum PlaybackEngineMode: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto (AVPlayer → Web)"
    case ios = "Prefer iOS Client"
    case androidVR = "Prefer Android VR"
    case visionOS = "Prefer visionOS"
    case webEmbedOnly = "Ad-Free Web Player"

    public var id: String { rawValue }
}

public enum QualityPreset: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto"
    case p2160 = "2160p (4K)"
    case p1440 = "1440p (2K)"
    case p1080 = "1080p"
    case p720 = "720p"
    case p480 = "480p"
    case p360 = "360p"
    case audioOnly = "Audio Only"

    public var id: String { rawValue }

    public var maxHeight: Int {
        switch self {
        case .auto: return 2160
        case .p2160: return 2160
        case .p1440: return 1440
        case .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        case .p360: return 360
        case .audioOnly: return 0
        }
    }
}

public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    // MARK: Appearance
    @Published public var themeMode: ThemeMode { didSet { defaults.set(themeMode.rawValue, forKey: Keys.themeMode) } }
    @Published public var accentTheme: AccentTheme { didSet { defaults.set(accentTheme.rawValue, forKey: Keys.accentTheme) } }
    @Published public var useLightAppIcon: Bool {
        didSet {
            defaults.set(useLightAppIcon, forKey: Keys.useLightAppIcon)
            applyAppIcon()
        }
    }
    @Published public var compactFeedCards: Bool { didSet { defaults.set(compactFeedCards, forKey: Keys.compactFeedCards) } }
    @Published public var showThumbnailDuration: Bool { didSet { defaults.set(showThumbnailDuration, forKey: Keys.showThumbnailDuration) } }
    @Published public var hideShorts: Bool { didSet { defaults.set(hideShorts, forKey: Keys.hideShorts) } }
    @Published public var hideShortsShelf: Bool { didSet { defaults.set(hideShortsShelf, forKey: Keys.hideShortsShelf) } }
    @Published public var hideComments: Bool { didSet { defaults.set(hideComments, forKey: Keys.hideComments) } }
    @Published public var hideRelatedVideos: Bool { didSet { defaults.set(hideRelatedVideos, forKey: Keys.hideRelatedVideos) } }
    @Published public var showChannelAvatars: Bool { didSet { defaults.set(showChannelAvatars, forKey: Keys.showChannelAvatars) } }
    @Published public var showCastButton: Bool { didSet { defaults.set(showCastButton, forKey: Keys.showCastButton) } }

    // MARK: Playback & Engine
    @Published public var playbackEngineMode: PlaybackEngineMode { didSet { defaults.set(playbackEngineMode.rawValue, forKey: Keys.engineMode) } }
    @Published public var wifiQuality: QualityPreset { didSet { defaults.set(wifiQuality.rawValue, forKey: Keys.wifiQuality) } }
    @Published public var cellularQuality: QualityPreset { didSet { defaults.set(cellularQuality.rawValue, forKey: Keys.cellularQuality) } }
    @Published public var defaultPlaybackSpeed: Double { didSet { defaults.set(defaultPlaybackSpeed, forKey: Keys.defaultPlaybackSpeed) } }
    @Published public var backgroundPlaybackEnabled: Bool { didSet { defaults.set(backgroundPlaybackEnabled, forKey: Keys.backgroundPlayback) } }
    @Published public var autoPiPOnBackground: Bool { didSet { defaults.set(autoPiPOnBackground, forKey: Keys.autoPiP) } }
    @Published public var autoplayNext: Bool { didSet { defaults.set(autoplayNext, forKey: Keys.autoplayNext) } }
    @Published public var autoRepeat: Bool { didSet { defaults.set(autoRepeat, forKey: Keys.autoRepeat) } }
    @Published public var doubleTapSeekSeconds: Double { didSet { defaults.set(doubleTapSeekSeconds, forKey: Keys.doubleTapSeek) } }
    @Published public var gestureControlsEnabled: Bool { didSet { defaults.set(gestureControlsEnabled, forKey: Keys.gestureControls) } }
    @Published public var holdFor2xSpeed: Bool { didSet { defaults.set(holdFor2xSpeed, forKey: Keys.holdFor2x) } }
    @Published public var showStatsForNerds: Bool { didSet { defaults.set(showStatsForNerds, forKey: Keys.statsForNerds) } }
    @Published public var showShortsProgressBar: Bool { didSet { defaults.set(showShortsProgressBar, forKey: Keys.shortsProgress) } }
    @Published public var rememberPlaybackPosition: Bool { didSet { defaults.set(rememberPlaybackPosition, forKey: Keys.rememberPosition) } }
    @Published public var defaultAudioOnly: Bool { didSet { defaults.set(defaultAudioOnly, forKey: Keys.defaultAudioOnly) } }
    @Published public var preferredCaptionLanguage: String { didSet { defaults.set(preferredCaptionLanguage, forKey: Keys.captionLang) } }
    @Published public var autoEnableCaptions: Bool { didSet { defaults.set(autoEnableCaptions, forKey: Keys.autoCaptions) } }
    @Published public var captionFontSize: Double { didSet { defaults.set(captionFontSize, forKey: Keys.captionSize) } }
    @Published public var zoomToFillDefault: Bool { didSet { defaults.set(zoomToFillDefault, forKey: Keys.zoomToFill) } }

    // MARK: SponsorBlock & Enhancements
    @Published public var sponsorBlockEnabled: Bool { didSet { defaults.set(sponsorBlockEnabled, forKey: Keys.sbEnabled) } }
    @Published public var sponsorBlockServerURL: String { didSet { defaults.set(sponsorBlockServerURL, forKey: Keys.sbServer) } }
    @Published public var sponsorActions: [String: String] { didSet { defaults.set(sponsorActions, forKey: Keys.sbActions) } }
    @Published public var sponsorBlockShowToast: Bool { didSet { defaults.set(sponsorBlockShowToast, forKey: Keys.sbToast) } }
    @Published public var sponsorTimeSavedSeconds: Double { didSet { defaults.set(sponsorTimeSavedSeconds, forKey: Keys.sbSaved) } }
    @Published public var sponsorSkippedCount: Int { didSet { defaults.set(sponsorSkippedCount, forKey: Keys.sbCount) } }
    @Published public var returnDislikeEnabled: Bool { didSet { defaults.set(returnDislikeEnabled, forKey: Keys.rydEnabled) } }
    @Published public var deArrowEnabled: Bool { didSet { defaults.set(deArrowEnabled, forKey: Keys.deArrowEnabled) } }
    @Published public var deArrowReplaceThumbnails: Bool { didSet { defaults.set(deArrowReplaceThumbnails, forKey: Keys.deArrowThumbs) } }
    @Published public var sanitizeShareLinks: Bool { didSet { defaults.set(sanitizeShareLinks, forKey: Keys.sanitizeShare) } }
    @Published public var detectClipboardLinks: Bool { didSet { defaults.set(detectClipboardLinks, forKey: Keys.detectClipboard) } }

    // MARK: Region / Fallback / AI
    @Published public var contentLanguage: String { didSet { defaults.set(contentLanguage, forKey: Keys.contentLang) } }
    @Published public var contentRegion: String { didSet { defaults.set(contentRegion, forKey: Keys.contentRegion) } }
    @Published public var fallbackInstanceURL: String { didSet { defaults.set(fallbackInstanceURL, forKey: Keys.fallbackURL) } }
    @Published public var geminiModel: String { didSet { defaults.set(geminiModel, forKey: Keys.geminiModel) } }

    // MARK: Storage & Downloads
    @Published public var maxCacheSizeMB: Int { didSet { defaults.set(maxCacheSizeMB, forKey: Keys.maxCacheMB) } }
    @Published public var autoCleanCacheOnLaunch: Bool { didSet { defaults.set(autoCleanCacheOnLaunch, forKey: Keys.autoCleanLaunch) } }
    @Published public var defaultDownloadQuality: QualityPreset { didSet { defaults.set(defaultDownloadQuality.rawValue, forKey: Keys.downloadQuality) } }
    @Published public var downloadCaptionsByDefault: Bool { didSet { defaults.set(downloadCaptionsByDefault, forKey: Keys.downloadCaptions) } }

    // MARK: Filters
    @Published public var blockedKeywords: [String] { didSet { defaults.set(blockedKeywords, forKey: Keys.blockedKeywords) } }
    @Published public var blockedChannelIds: [String] { didSet { defaults.set(blockedChannelIds, forKey: Keys.blockedChannels) } }

    public var geminiAPIKey: String {
        get { KeychainHelper.read(key: "vela.gemini.apikey") ?? "" }
        set {
            objectWillChange.send()
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty { KeychainHelper.delete(key: "vela.gemini.apikey") }
            else { KeychainHelper.save(key: "vela.gemini.apikey", value: clean) }
        }
    }

    public var youtubeCookieHeader: String {
        get { KeychainHelper.read(key: "vela.youtube.cookie") ?? "" }
        set {
            objectWillChange.send()
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty { KeychainHelper.delete(key: "vela.youtube.cookie") }
            else { KeychainHelper.save(key: "vela.youtube.cookie", value: clean) }
        }
    }

    private init() {
        self.themeMode = ThemeMode(rawValue: defaults.string(forKey: Keys.themeMode) ?? "") ?? .dark
        self.accentTheme = AccentTheme(rawValue: defaults.string(forKey: Keys.accentTheme) ?? "") ?? .youtubeRed
        self.useLightAppIcon = defaults.bool(forKey: Keys.useLightAppIcon)
        self.compactFeedCards = defaults.bool(forKey: Keys.compactFeedCards)
        self.showThumbnailDuration = defaults.object(forKey: Keys.showThumbnailDuration) as? Bool ?? true
        self.hideShorts = defaults.bool(forKey: Keys.hideShorts)
        self.hideShortsShelf = defaults.bool(forKey: Keys.hideShortsShelf)
        self.hideComments = defaults.bool(forKey: Keys.hideComments)
        self.hideRelatedVideos = defaults.bool(forKey: Keys.hideRelatedVideos)
        self.showChannelAvatars = defaults.object(forKey: Keys.showChannelAvatars) as? Bool ?? true
        self.showCastButton = defaults.object(forKey: Keys.showCastButton) as? Bool ?? true

        self.playbackEngineMode = PlaybackEngineMode(rawValue: defaults.string(forKey: Keys.engineMode) ?? "") ?? .auto
        self.wifiQuality = QualityPreset(rawValue: defaults.string(forKey: Keys.wifiQuality) ?? "") ?? .p1080
        self.cellularQuality = QualityPreset(rawValue: defaults.string(forKey: Keys.cellularQuality) ?? "") ?? .p720
        let savedSpeed = defaults.double(forKey: Keys.defaultPlaybackSpeed)
        self.defaultPlaybackSpeed = savedSpeed > 0 ? savedSpeed : 1.0
        self.backgroundPlaybackEnabled = defaults.object(forKey: Keys.backgroundPlayback) as? Bool ?? true
        self.autoPiPOnBackground = defaults.object(forKey: Keys.autoPiP) as? Bool ?? true
        self.autoplayNext = defaults.object(forKey: Keys.autoplayNext) as? Bool ?? true
        self.autoRepeat = defaults.bool(forKey: Keys.autoRepeat)
        let savedSeek = defaults.double(forKey: Keys.doubleTapSeek)
        self.doubleTapSeekSeconds = savedSeek > 0 ? savedSeek : 10
        self.gestureControlsEnabled = defaults.object(forKey: Keys.gestureControls) as? Bool ?? true
        self.holdFor2xSpeed = defaults.object(forKey: Keys.holdFor2x) as? Bool ?? true
        self.showStatsForNerds = defaults.bool(forKey: Keys.statsForNerds)
        self.showShortsProgressBar = defaults.object(forKey: Keys.shortsProgress) as? Bool ?? true
        self.rememberPlaybackPosition = defaults.object(forKey: Keys.rememberPosition) as? Bool ?? true
        self.defaultAudioOnly = defaults.bool(forKey: Keys.defaultAudioOnly)
        self.preferredCaptionLanguage = defaults.string(forKey: Keys.captionLang) ?? "en"
        self.autoEnableCaptions = defaults.bool(forKey: Keys.autoCaptions)
        let savedCapSize = defaults.double(forKey: Keys.captionSize)
        self.captionFontSize = savedCapSize > 0 ? savedCapSize : 16
        self.zoomToFillDefault = defaults.bool(forKey: Keys.zoomToFill)

        self.sponsorBlockEnabled = defaults.object(forKey: Keys.sbEnabled) as? Bool ?? true
        self.sponsorBlockServerURL = defaults.string(forKey: Keys.sbServer) ?? "https://sponsor.ajay.app"
        let defaultSB: [String: String] = [
            SponsorCategory.sponsor.rawValue: SponsorAction.autoSkip.rawValue,
            SponsorCategory.selfpromo.rawValue: SponsorAction.showButton.rawValue,
            SponsorCategory.interaction.rawValue: SponsorAction.showButton.rawValue,
            SponsorCategory.intro.rawValue: SponsorAction.showOnly.rawValue,
            SponsorCategory.outro.rawValue: SponsorAction.showOnly.rawValue,
            SponsorCategory.preview.rawValue: SponsorAction.showOnly.rawValue,
            SponsorCategory.music_offtopic.rawValue: SponsorAction.showButton.rawValue,
            SponsorCategory.filler.rawValue: SponsorAction.showOnly.rawValue
        ]
        self.sponsorActions = defaults.dictionary(forKey: Keys.sbActions) as? [String: String] ?? defaultSB
        self.sponsorBlockShowToast = defaults.object(forKey: Keys.sbToast) as? Bool ?? true
        self.sponsorTimeSavedSeconds = defaults.double(forKey: Keys.sbSaved)
        self.sponsorSkippedCount = defaults.integer(forKey: Keys.sbCount)
        self.returnDislikeEnabled = defaults.object(forKey: Keys.rydEnabled) as? Bool ?? true
        self.deArrowEnabled = defaults.bool(forKey: Keys.deArrowEnabled)
        self.deArrowReplaceThumbnails = defaults.object(forKey: Keys.deArrowThumbs) as? Bool ?? true
        self.sanitizeShareLinks = defaults.object(forKey: Keys.sanitizeShare) as? Bool ?? true
        self.detectClipboardLinks = defaults.object(forKey: Keys.detectClipboard) as? Bool ?? true

        self.contentLanguage = defaults.string(forKey: Keys.contentLang) ?? "en"
        self.contentRegion = defaults.string(forKey: Keys.contentRegion) ?? (Locale.current.region?.identifier ?? "US")
        self.fallbackInstanceURL = defaults.string(forKey: Keys.fallbackURL) ?? ""
        self.geminiModel = defaults.string(forKey: Keys.geminiModel) ?? "gemini-2.0-flash"

        let savedMaxCache = defaults.integer(forKey: Keys.maxCacheMB)
        self.maxCacheSizeMB = savedMaxCache > 0 ? savedMaxCache : 500
        self.autoCleanCacheOnLaunch = defaults.bool(forKey: Keys.autoCleanLaunch)
        self.defaultDownloadQuality = QualityPreset(rawValue: defaults.string(forKey: Keys.downloadQuality) ?? "") ?? .p720
        self.downloadCaptionsByDefault = defaults.object(forKey: Keys.downloadCaptions) as? Bool ?? true

        self.blockedKeywords = defaults.stringArray(forKey: Keys.blockedKeywords) ?? []
        self.blockedChannelIds = defaults.stringArray(forKey: Keys.blockedChannels) ?? []
    }

    public func action(for category: SponsorCategory) -> SponsorAction {
        let raw = sponsorActions[category.rawValue] ?? SponsorAction.showOnly.rawValue
        return SponsorAction(rawValue: raw) ?? .showOnly
    }

    public func setAction(_ action: SponsorAction, for category: SponsorCategory) {
        var updated = sponsorActions
        updated[category.rawValue] = action.rawValue
        sponsorActions = updated
    }

    public func shouldFilter(video: VideoItem) -> Bool {
        if hideShorts && video.isShort { return true }
        if blockedChannelIds.contains(video.channelId) && !video.channelId.isEmpty { return true }
        if !blockedKeywords.isEmpty {
            let lowerTitle = video.title.lowercased()
            let lowerChannel = video.channelName.lowercased()
            for kw in blockedKeywords {
                let clean = kw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !clean.isEmpty && (lowerTitle.contains(clean) || lowerChannel.contains(clean)) {
                    return true
                }
            }
        }
        return false
    }

    public func recordSponsorSkip(seconds: Double) {
        sponsorTimeSavedSeconds += max(0, seconds)
        sponsorSkippedCount += 1
    }

    private func applyAppIcon() {
        #if canImport(UIKit)
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let target: String? = useLightAppIcon ? "AppIconLight" : nil
        if UIApplication.shared.alternateIconName != target {
            UIApplication.shared.setAlternateIconName(target) { _ in }
        }
        #endif
    }

    private enum Keys {
        static let themeMode = "vela.themeMode"
        static let accentTheme = "vela.accentTheme"
        static let useLightAppIcon = "vela.useLightAppIcon"
        static let compactFeedCards = "vela.compactFeedCards"
        static let showThumbnailDuration = "vela.showThumbnailDuration"
        static let hideShorts = "vela.hideShorts"
        static let hideShortsShelf = "vela.hideShortsShelf"
        static let hideComments = "vela.hideComments"
        static let hideRelatedVideos = "vela.hideRelatedVideos"
        static let showChannelAvatars = "vela.showChannelAvatars"
        static let showCastButton = "vela.showCastButton"
        static let engineMode = "vela.engineMode"
        static let wifiQuality = "vela.wifiQuality"
        static let cellularQuality = "vela.cellularQuality"
        static let defaultPlaybackSpeed = "vela.defaultPlaybackSpeed"
        static let backgroundPlayback = "vela.backgroundPlayback"
        static let autoPiP = "vela.autoPiP"
        static let autoplayNext = "vela.autoplayNext"
        static let autoRepeat = "vela.autoRepeat"
        static let doubleTapSeek = "vela.doubleTapSeek"
        static let gestureControls = "vela.gestureControls"
        static let holdFor2x = "vela.holdFor2x"
        static let statsForNerds = "vela.statsForNerds"
        static let shortsProgress = "vela.shortsProgress"
        static let rememberPosition = "vela.rememberPosition"
        static let defaultAudioOnly = "vela.defaultAudioOnly"
        static let captionLang = "vela.captionLang"
        static let autoCaptions = "vela.autoCaptions"
        static let captionSize = "vela.captionSize"
        static let zoomToFill = "vela.zoomToFill"
        static let sbEnabled = "vela.sbEnabled"
        static let sbServer = "vela.sbServer"
        static let sbActions = "vela.sbActions"
        static let sbToast = "vela.sbToast"
        static let sbSaved = "vela.sbSaved"
        static let sbCount = "vela.sbCount"
        static let rydEnabled = "vela.rydEnabled"
        static let deArrowEnabled = "vela.deArrowEnabled"
        static let deArrowThumbs = "vela.deArrowThumbs"
        static let sanitizeShare = "vela.sanitizeShare"
        static let detectClipboard = "vela.detectClipboard"
        static let contentLang = "vela.contentLang"
        static let contentRegion = "vela.contentRegion"
        static let fallbackURL = "vela.fallbackURL"
        static let geminiModel = "vela.geminiModel"
        static let maxCacheMB = "vela.maxCacheMB"
        static let autoCleanLaunch = "vela.autoCleanLaunch"
        static let downloadQuality = "vela.downloadQuality"
        static let downloadCaptions = "vela.downloadCaptions"
        static let blockedKeywords = "vela.blockedKeywords"
        static let blockedChannels = "vela.blockedChannels"
    }
}
