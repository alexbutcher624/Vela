import Foundation
import Combine
import SwiftUI
import AVFoundation
import AVKit
import MediaPlayer
import UIKit

public enum ActivePlaybackEngine: String {
    case nativeAVPlayer = "AVPlayer"
    case webEmbed = "Ad-Free Web"
    case offline = "Offline"
}

public final class PlaybackManager: NSObject, ObservableObject {
    public static let shared = PlaybackManager()

    // Dual engines
    public let player = AVPlayer()
    public let webEmbedController = WebEmbedController()
    @Published public var activeEngine: ActivePlaybackEngine = .nativeAVPlayer
    @Published public var activeUserAgent: String = InnerTubeClientProfile.ios.userAgent

    // Presentation state
    @Published public var currentVideo: VideoItem?
    @Published public var currentDetail: VideoDetail?
    @Published public var isWatchPresented: Bool = false
    @Published public var isLoadingStream: Bool = false
    @Published public var streamError: String?

    // Playback state
    @Published public var isPlaying: Bool = false
    @Published public var isMuted: Bool = false
    @Published public var currentTime: Double = 0
    @Published public var duration: Double = 0
    @Published public var bufferedTime: Double = 0
    @Published public var playbackRate: Double = 1.0
    @Published public var isAudioOnly: Bool = false
    @Published public var isLooping: Bool = false
    @Published public var isFullscreen: Bool = false
    @Published public var zoomToFill: Bool = false
    @Published public var isPiPActive: Bool = false
    @Published public var isTemp2xSpeed: Bool = false

    // Formats & quality
    @Published public var availableFormats: [StreamFormat] = []
    @Published public var selectedFormat: StreamFormat?
    @Published public var activeQualityLabel: String = "Auto"

    // Enhancements
    @Published public var sponsorSegments: [SponsorSegment] = []
    @Published public var activeSkipPrompt: SponsorSegment?
    @Published public var lastSkippedInfo: (segment: SponsorSegment, previousTime: Double)?
    @Published public var dislikeInfo: DislikeInfo?
    @Published public var captionTracks: [CaptionTrack] = []
    @Published public var selectedCaptionTrack: CaptionTrack?
    @Published public var captionCues: [CaptionCue] = []
    @Published public var currentCaptionText: String = ""

    // Top comment preview (like official YouTube watch page)
    @Published public var topCommentPreview: CommentItem?
    @Published public var cachedComments: [CommentItem] = []

    // Queue & Sleep Timer
    @Published public var queue: [PlaybackQueueItem] = []
    @Published public var sleepTimerRemaining: Double?

    // Toast feedback
    @Published public var toastMessage: String?

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var sleepTimer: Timer?
    private var skippedSegmentIDs = Set<String>()
    private var lastHistorySaveTime: Date = .distantPast
    private weak var pipController: AVPictureInPictureController?
    private var loadTask: Task<Void, Never>?
    private var savedRateBefore2x: Double = 1.0

    private override init() {
        super.init()
        self.playbackRate = AppSettings.shared.defaultPlaybackSpeed
        self.isLooping = AppSettings.shared.autoRepeat
        self.zoomToFill = AppSettings.shared.zoomToFillDefault
        configureAudioSession()
        configureRemoteCommands()
        observePlayer()
    }

    // MARK: - Audio Session & PiP

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo, options: [])
            try session.setActive(true)
        } catch {
            try? session.setCategory(.playback, mode: .default)
        }
    }

    public func registerPiPController(_ controller: AVPictureInPictureController?) {
        self.pipController = controller
        controller?.delegate = self
        if #available(iOS 14.2, *) {
            controller?.canStartPictureInPictureAutomaticallyFromInline = AppSettings.shared.autoPiPOnBackground
        }
    }

    public func togglePiP() {
        guard activeEngine != .webEmbed else {
            showToast("PiP requires native AVPlayer stream")
            return
        }
        guard let pip = pipController, AVPictureInPictureController.isPictureInPictureSupported() else {
            showToast("PiP unavailable right now")
            return
        }
        if pip.isPictureInPictureActive { pip.stopPictureInPicture() }
        else { pip.startPictureInPicture() }
    }

    // MARK: - Play Video / Queue

    public func play(video: VideoItem, expand: Bool = true) {
        loadTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        webEmbedController.stop()

        currentVideo = video
        currentDetail = nil
        streamError = nil
        isLoadingStream = true
        sponsorSegments = []
        activeSkipPrompt = nil
        lastSkippedInfo = nil
        dislikeInfo = nil
        captionTracks = []
        selectedCaptionTrack = nil
        captionCues = []
        currentCaptionText = ""
        topCommentPreview = nil
        cachedComments = []
        currentTime = 0
        duration = video.durationSeconds
        bufferedTime = 0
        skippedSegmentIDs.removeAll()
        if expand { isWatchPresented = true }

        // 1. Check Offline Download first!
        if let offline = DownloadManager.shared.completedDownload(for: video.id),
           let offlineDetail = DownloadManager.shared.asVideoDetail(for: offline) {
            isLoadingStream = false
            activeEngine = .offline
            applyDetail(offlineDetail, resumeFrom: LibraryStore.shared.resumePosition(for: video.id))
            showToast("Playing offline copy")
            return
        }

        // 2. If user forced Web Embed mode, start playing IMMEDIATELY while metadata loads!
        if AppSettings.shared.playbackEngineMode == .webEmbedOnly {
            activeEngine = .webEmbed
            activeQualityLabel = "HD Web"
            isLoadingStream = false
        }

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let detail = try await InnerTubeClient.shared.fetchVideoDetail(videoId: video.id)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.applyDetail(detail, resumeFrom: LibraryStore.shared.resumePosition(for: video.id))
                }

                // Parallel fetch SponsorBlock, RYD, DeArrow, and top comment preview!
                async let sb = SponsorBlockService.shared.fetchSegments(for: video.id)
                async let ryd = DislikeService.shared.fetchVotes(for: video.id)
                async let deArrow = DeArrowService.shared.fetchBranding(for: video.id)
                async let commentsTask: (comments: [CommentItem], nextContinuation: String?)? = {
                    guard let tok = detail.commentsContinuation else { return nil }
                    return try? await InnerTubeClient.shared.fetchComments(continuation: tok)
                }()

                let (segments, votes, branding, commentsRes) = await (sb, ryd, deArrow, commentsTask)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.sponsorSegments = segments
                    self.dislikeInfo = votes
                    if let betterTitle = branding?.title, AppSettings.shared.deArrowEnabled {
                        self.currentDetail?.title = betterTitle
                        self.currentVideo?.title = betterTitle
                    }
                    if let list = commentsRes?.comments, !list.isEmpty {
                        self.cachedComments = list
                        self.topCommentPreview = list.first
                    }
                    self.updateNowPlaying()
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    // NEVER leave the user with a broken dead screen — fall back to Ad-Free Web Embed!
                    DebugLogger.shared.log("Playback", "Direct resolve threw \(error.localizedDescription) -> WebEmbed fallback", isError: true)
                    self.activeEngine = .webEmbed
                    self.activeQualityLabel = "Auto Web"
                    self.isLoadingStream = false
                    self.streamError = nil
                }
            }
        }
    }

    public func playVideoID(_ id: String) {
        play(video: VideoItem(id: id, title: "Loading video..."), expand: true)
    }

    public func playAll(_ videos: [VideoItem], startIndex: Int = 0) {
        guard !videos.isEmpty, videos.indices.contains(startIndex) else { return }
        queue = Array(videos.dropFirst(startIndex + 1).map { PlaybackQueueItem(video: $0) })
        play(video: videos[startIndex], expand: true)
    }

    public func addToQueue(_ video: VideoItem, playNext: Bool = false) {
        let item = PlaybackQueueItem(video: video)
        if playNext {
            queue.insert(item, at: 0)
            showToast("Playing next")
        } else {
            queue.append(item)
            showToast("Added to queue")
        }
    }

    public func removeFromQueue(id: String) { queue.removeAll { $0.id == id } }
    public func moveQueue(fromOffsets: IndexSet, toOffset: Int) { queue.move(fromOffsets: fromOffsets, toOffset: toOffset) }
    public func clearQueue() { queue.removeAll() }

    public func playNext() {
        if let next = queue.first {
            queue.removeFirst()
            play(video: next.video, expand: isWatchPresented)
        } else if let related = currentDetail?.relatedVideos.first(where: { !AppSettings.shared.shouldFilter(video: $0) }) {
            play(video: related, expand: isWatchPresented)
        }
    }

    public func stopAndDismiss() {
        saveProgressNow()
        player.pause()
        player.replaceCurrentItem(with: nil)
        webEmbedController.stop()
        currentVideo = nil
        currentDetail = nil
        isWatchPresented = false
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Stream Selection & Dual Engine Switching

    private func applyDetail(_ detail: VideoDetail, resumeFrom: Double) {
        currentDetail = detail
        currentVideo = detail.asVideoItem
        if detail.durationSeconds > 0 { duration = detail.durationSeconds }
        availableFormats = detail.formats.filter { $0.isMP4Compatible }
        captionTracks = detail.captionTracks

        LibraryStore.shared.recordWatch(video: detail.asVideoItem, progressSeconds: resumeFrom, durationSeconds: detail.durationSeconds)

        // Match exact User-Agent for the InnerTube client profile that resolved these stream URLs!
        let profile = InnerTubeClientProfile.profile(named: detail.sourceClient)
        activeUserAgent = profile.userAgent

        if AppSettings.shared.defaultAudioOnly && detail.sourceClient != "WEB_EMBED" {
            isAudioOnly = true
        }

        // If no direct playable stream exists (or user forced web embed), engage seamless Ad-Free Web Embed!
        let hasDirectPlayable = detail.hlsManifestURL != nil || detail.formats.contains { $0.isMP4Compatible && ($0.isMuxed || $0.isHLSVariant || $0.isAudioOnly) }
        if detail.sourceClient == "WEB_EMBED" || AppSettings.shared.playbackEngineMode == .webEmbedOnly || !hasDirectPlayable {
            activeEngine = .webEmbed
            activeQualityLabel = "Auto Web"
            isLoadingStream = false
            isPlaying = true
            updateNowPlaying()
            return
        }

        activeEngine = detail.sourceClient == "OFFLINE" ? .offline : .nativeAVPlayer
        let targetPreset = isAudioOnly ? .audioOnly : NetworkMonitor.shared.preferredQualityPreset
        selectInitialStream(from: detail, preset: targetPreset, startAt: resumeFrom)

        if AppSettings.shared.autoEnableCaptions {
            let pref = AppSettings.shared.preferredCaptionLanguage
            if let match = captionTracks.first(where: { $0.languageCode.hasPrefix(pref) }) ?? captionTracks.first {
                selectCaptionTrack(match)
            }
        }
        updateNowPlaying()
    }

    private func selectInitialStream(from detail: VideoDetail, preset: QualityPreset, startAt: Double) {
        if preset == .audioOnly || isAudioOnly {
            if let audio = bestAudioFormat(from: detail.formats) {
                startNativePlayback(url: audio.url, format: audio, label: "Audio Only", startAt: startAt)
                return
            }
        }

        let hlsVariants = detail.formats.filter { $0.isHLSVariant }.sorted { $0.height > $1.height }
        if !hlsVariants.isEmpty {
            let chosen = hlsVariants.first(where: { $0.height <= preset.maxHeight }) ?? hlsVariants.last!
            startNativePlayback(url: chosen.url, format: chosen, label: preset == .auto ? "Auto (\(chosen.qualityLabel))" : chosen.qualityLabel, startAt: startAt)
            return
        }

        if let hls = detail.hlsManifestURL {
            startNativePlayback(url: hls, format: nil, label: "Auto HLS", startAt: startAt)
            return
        }

        let muxed = detail.formats.filter { $0.isMuxed && $0.isMP4Compatible }.sorted { $0.height > $1.height }
        if let chosen = muxed.first(where: { $0.height <= preset.maxHeight }) ?? muxed.first {
            startNativePlayback(url: chosen.url, format: chosen, label: chosen.qualityLabel.isEmpty ? "MP4" : chosen.qualityLabel, startAt: startAt)
            return
        }

        if let audio = bestAudioFormat(from: detail.formats) {
            startNativePlayback(url: audio.url, format: audio, label: "Audio", startAt: startAt)
            return
        }

        // Seamless fallback to Ad-Free Web Embed
        activeEngine = .webEmbed
        activeQualityLabel = "Auto Web"
        isLoadingStream = false
    }

    public func switchToWebEmbedFallback(reason: String) {
        guard activeEngine != .webEmbed else { return }
        DebugLogger.shared.log("Playback", "Switching to WebEmbed fallback: \(reason)")
        player.pause()
        player.replaceCurrentItem(with: nil)
        activeEngine = .webEmbed
        activeQualityLabel = "Auto Web"
        isLoadingStream = false
        streamError = nil
    }

    public func switchQuality(to format: StreamFormat) {
        let resume = currentTime
        isAudioOnly = format.isAudioOnly
        activeEngine = .nativeAVPlayer
        startNativePlayback(url: format.url, format: format, label: format.displayName, startAt: resume)
        showToast("Quality: \(format.displayName)")
    }

    public func toggleAudioOnly() {
        guard let detail = currentDetail else { return }
        if activeEngine == .webEmbed {
            isAudioOnly.toggle()
            showToast(isAudioOnly ? "Audio view enabled" : "Video view enabled")
            return
        }
        let resume = currentTime
        isAudioOnly.toggle()
        if isAudioOnly {
            if let audio = bestAudioFormat(from: detail.formats) {
                startNativePlayback(url: audio.url, format: audio, label: "Audio Only", startAt: resume)
            }
            showToast("Audio-Only Mode")
        } else {
            selectInitialStream(from: detail, preset: NetworkMonitor.shared.preferredQualityPreset, startAt: resume)
            showToast("Video Mode")
        }
    }

    private func bestAudioFormat(from formats: [StreamFormat]) -> StreamFormat? {
        formats
            .filter { $0.isAudioOnly && $0.isMP4Compatible }
            .sorted { $0.bitrate > $1.bitrate }
            .first
    }

    private func startNativePlayback(url: URL, format: StreamFormat?, label: String, startAt: Double) {
        configureAudioSession()
        selectedFormat = format
        activeQualityLabel = label
        isLoadingStream = true
        let asset: AVURLAsset
        if url.isFileURL {
            asset = AVURLAsset(url: url)
        } else {
            asset = AVURLAsset(url: url, options: [
                "AVURLAssetHTTPHeaderFieldsKey": [
                    "User-Agent": activeUserAgent
                ]
            ])
        }
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 20
        item.audioTimePitchAlgorithm = .spectral

        // Auto-fallback if AVPlayerItem ever fails (e.g. expired URL or 403 mid-flight)!
        statusObservation?.invalidate()
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] avItem, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if avItem.status == .readyToPlay {
                    self.isLoadingStream = false
                } else if avItem.status == .failed {
                    let msg = avItem.error?.localizedDescription ?? "AVPlayer failed"
                    DebugLogger.shared.log("AVPlayer", msg, isError: true)
                    self.switchToWebEmbedFallback(reason: msg)
                }
            }
        }

        player.replaceCurrentItem(with: item)
        player.isMuted = isMuted
        if startAt > 2 {
            let cm = CMTime(seconds: startAt, preferredTimescale: 600)
            player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
        player.rate = Float(playbackRate)
        isPlaying = true
        updateNowPlaying()
    }

    // MARK: - Web Embed Callbacks

    public func handleWebEmbedTick(time: Double, duration: Double, bufferedFraction: Double, state: Int) {
        if time.isFinite && time >= 0 { currentTime = time }
        if duration.isFinite && duration > 0 {
            self.duration = duration
            self.bufferedTime = duration * max(0, min(1, bufferedFraction))
        }
        if state == 1 { isPlaying = true; isLoadingStream = false }
        else if state == 2 { isPlaying = false }
        else if state == 3 { isLoadingStream = true }
        evaluateSponsorBlock(at: currentTime)
        updateCaptionCue(at: currentTime)
        if Date().timeIntervalSince(lastHistorySaveTime) > 8, currentTime > 3 {
            saveProgressNow()
        }
    }

    public func handleWebEmbedError(code: Int) {
        streamError = "This video restricts embedded playback (code \(code))."
        isLoadingStream = false
    }

    public func handlePlaybackEnded() {
        if isLooping {
            seek(to: 0)
            if activeEngine == .webEmbed { webEmbedController.play() }
            else { player.play(); player.rate = Float(playbackRate) }
            isPlaying = true
        } else if AppSettings.shared.autoplayNext {
            playNext()
        } else {
            isPlaying = false
        }
    }

    // MARK: - Transport Controls

    public func togglePlayPause() {
        if activeEngine == .webEmbed {
            if isPlaying { webEmbedController.pause(); isPlaying = false }
            else { webEmbedController.play(); isPlaying = true }
        } else {
            if player.rate > 0 {
                player.pause()
                isPlaying = false
            } else {
                configureAudioSession()
                player.play()
                player.rate = Float(playbackRate)
                isPlaying = true
            }
        }
        updateNowPlaying()
    }

    public func toggleMute() {
        isMuted.toggle()
        player.isMuted = isMuted
        webEmbedController.setMuted(isMuted)
        showToast(isMuted ? "Muted" : "Unmuted")
    }

    public func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, duration > 0 ? duration : seconds))
        currentTime = clamped
        if activeEngine == .webEmbed {
            webEmbedController.seek(to: clamped)
        } else {
            let cm = CMTime(seconds: clamped, preferredTimescale: 600)
            player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                self?.updateNowPlaying()
            }
        }
    }

    public func skip(by delta: Double) {
        seek(to: currentTime + delta)
    }

    public func setSpeed(_ rate: Double) {
        playbackRate = max(0.25, min(rate, 5.0))
        if activeEngine == .webEmbed {
            webEmbedController.setRate(min(playbackRate, 2.0)) // YouTube IFrame API caps at 2.0x
        } else if isPlaying {
            player.rate = Float(playbackRate)
        }
        updateNowPlaying()
    }

    public func beginHold2xSpeed() {
        guard AppSettings.shared.holdFor2xSpeed, !isTemp2xSpeed else { return }
        savedRateBefore2x = playbackRate
        isTemp2xSpeed = true
        setSpeed(2.0)
    }

    public func endHold2xSpeed() {
        guard isTemp2xSpeed else { return }
        isTemp2xSpeed = false
        setSpeed(savedRateBefore2x)
    }

    // MARK: - Captions

    public func selectCaptionTrack(_ track: CaptionTrack?) {
        selectedCaptionTrack = track
        currentCaptionText = ""
        captionCues = []
        guard let track = track else { return }
        Task {
            do {
                let cues: [CaptionCue]
                if track.baseURL.isFileURL, let raw = try? String(contentsOf: track.baseURL, encoding: .utf8) {
                    cues = CaptionService.shared.parseVTTOrXML(raw)
                } else {
                    cues = try await CaptionService.shared.fetchCues(from: track)
                }
                await MainActor.run {
                    self.captionCues = cues
                    self.updateCaptionCue(at: self.currentTime)
                }
            } catch {
                await MainActor.run { self.showToast("Failed to load captions") }
            }
        }
    }

    private func updateCaptionCue(at time: Double) {
        guard !captionCues.isEmpty else {
            if !currentCaptionText.isEmpty { currentCaptionText = "" }
            return
        }
        if let active = captionCues.first(where: { time >= $0.start && time <= $0.end }) {
            if currentCaptionText != active.text { currentCaptionText = active.text }
        } else if !currentCaptionText.isEmpty {
            currentCaptionText = ""
        }
    }

    // MARK: - SponsorBlock

    public func manualSkipSegment(_ seg: SponsorSegment) {
        let prev = currentTime
        skippedSegmentIDs.insert(seg.id)
        activeSkipPrompt = nil
        seek(to: seg.endTime)
        lastSkippedInfo = (seg, prev)
        AppSettings.shared.recordSponsorSkip(seconds: seg.duration)
        if AppSettings.shared.sponsorBlockShowToast {
            showToast("Skipped \(seg.category.displayName)")
        }
    }

    public func undoLastSkip() {
        guard let info = lastSkippedInfo else { return }
        seek(to: info.previousTime)
        lastSkippedInfo = nil
        showToast("Returned to \(Formatters.duration(info.previousTime))")
    }

    private func evaluateSponsorBlock(at time: Double) {
        guard AppSettings.shared.sponsorBlockEnabled, !sponsorSegments.isEmpty else {
            if activeSkipPrompt != nil { activeSkipPrompt = nil }
            return
        }
        var foundPrompt: SponsorSegment?
        for seg in sponsorSegments {
            let action = AppSettings.shared.action(for: seg.category)
            guard action != .off else { continue }
            if time >= seg.startTime && time < seg.endTime - 0.5 {
                if action == .autoSkip && !skippedSegmentIDs.contains(seg.id) {
                    manualSkipSegment(seg)
                    return
                } else if action == .showButton {
                    foundPrompt = seg
                }
            }
        }
        if activeSkipPrompt?.id != foundPrompt?.id {
            activeSkipPrompt = foundPrompt
        }
    }

    // MARK: - Sleep Timer & Toast

    public func setSleepTimer(minutes: Int?) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        guard let mins = minutes, mins > 0 else {
            sleepTimerRemaining = nil
            showToast("Sleep timer off")
            return
        }
        sleepTimerRemaining = Double(mins * 60)
        showToast("Sleep timer: \(mins) min")
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, let remaining = self.sleepTimerRemaining else { return }
            if remaining <= 1 {
                if self.activeEngine == .webEmbed { self.webEmbedController.pause() }
                else { self.player.pause() }
                self.isPlaying = false
                self.sleepTimer?.invalidate()
                self.sleepTimer = nil
                self.sleepTimerRemaining = nil
                self.showToast("Sleep timer paused playback")
                self.updateNowPlaying()
            } else {
                self.sleepTimerRemaining = remaining - 1
            }
        }
    }

    public func showToast(_ text: String) {
        DispatchQueue.main.async {
            self.toastMessage = text
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
                if self?.toastMessage == text { self?.toastMessage = nil }
            }
        }
    }

    // MARK: - Observers & Lock Screen

    private func observePlayer() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
            guard let self = self, self.activeEngine != .webEmbed else { return }
            let sec = cmTime.seconds
            if sec.isFinite && sec >= 0 { self.currentTime = sec }
            if let item = self.player.currentItem {
                let d = item.duration.seconds
                if d.isFinite && d > 0 { self.duration = d }
                if let range = item.loadedTimeRanges.last?.timeRangeValue {
                    let end = (range.start + range.duration).seconds
                    if end.isFinite { self.bufferedTime = end }
                }
            }
            self.isPlaying = self.player.rate > 0
            self.evaluateSponsorBlock(at: self.currentTime)
            self.updateCaptionCue(at: self.currentTime)
            if Date().timeIntervalSince(self.lastHistorySaveTime) > 8, self.currentTime > 3 {
                self.saveProgressNow()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self,
                  let endedItem = notification.object as? AVPlayerItem,
                  endedItem == self.player.currentItem else { return }
            self.handlePlaybackEnded()
        }
    }

    private func saveProgressNow() {
        guard let id = currentVideo?.id else { return }
        lastHistorySaveTime = Date()
        LibraryStore.shared.updateProgress(videoId: id, progressSeconds: currentTime, durationSeconds: duration)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            guard let self = self else { return .commandFailed }
            if self.activeEngine == .webEmbed { self.webEmbedController.play() }
            else { self.player.play(); self.player.rate = Float(self.playbackRate) }
            self.isPlaying = true
            self.updateNowPlaying()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self = self else { return .commandFailed }
            if self.activeEngine == .webEmbed { self.webEmbedController.pause() }
            else { self.player.pause() }
            self.isPlaying = false
            self.updateNowPlaying()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.playNext()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let pos = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: pos.positionTime)
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: AppSettings.shared.doubleTapSeekSeconds)]
        center.skipForwardCommand.addTarget { [weak self] _ in
            self?.skip(by: AppSettings.shared.doubleTapSeekSeconds)
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: AppSettings.shared.doubleTapSeekSeconds)]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            self?.skip(by: -AppSettings.shared.doubleTapSeekSeconds)
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let video = currentVideo else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: currentDetail?.title ?? video.title,
            MPMediaItemPropertyArtist: currentDetail?.channelName ?? video.channelName,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : video.durationSeconds,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0.0
        ]
        if let thumbURL = currentDetail?.thumbnailURL ?? video.thumbnailURL,
           let img = ImageCache.shared.image(for: thumbURL) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

extension PlaybackManager: AVPictureInPictureControllerDelegate {
    public func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        isPiPActive = true
    }

    public func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        isPiPActive = false
    }
}
