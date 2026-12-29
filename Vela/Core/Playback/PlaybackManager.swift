import Foundation
import Combine
import SwiftUI
import AVFoundation
import AVKit
import MediaPlayer
import UIKit

public final class PlaybackManager: NSObject, ObservableObject {
    public static let shared = PlaybackManager()

    // Core player
    public let player = AVPlayer()

    // Presentation state
    @Published public var currentVideo: VideoItem?
    @Published public var currentDetail: VideoDetail?
    @Published public var isWatchPresented: Bool = false
    @Published public var isLoadingStream: Bool = false
    @Published public var streamError: String?

    // Playback state
    @Published public var isPlaying: Bool = false
    @Published public var currentTime: Double = 0
    @Published public var duration: Double = 0
    @Published public var bufferedTime: Double = 0
    @Published public var playbackRate: Double = 1.0
    @Published public var isAudioOnly: Bool = false
    @Published public var isLooping: Bool = false
    @Published public var isFullscreen: Bool = false
    @Published public var zoomToFill: Bool = false
    @Published public var isPiPActive: Bool = false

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

    // Queue & Sleep Timer
    @Published public var queue: [PlaybackQueueItem] = []
    @Published public var sleepTimerRemaining: Double?

    // Toast feedback
    @Published public var toastMessage: String?

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var sleepTimer: Timer?
    private var skippedSegmentIDs = Set<String>()
    private var lastHistorySaveTime: Date = .distantPast
    private weak var pipController: AVPictureInPictureController?
    private var loadTask: Task<Void, Never>?

    private override init() {
        super.init()
        self.playbackRate = AppSettings.shared.defaultPlaybackSpeed
        self.isLooping = AppSettings.shared.autoRepeat
        self.zoomToFill = AppSettings.shared.zoomToFillDefault
        configureAudioSession()
        configureRemoteCommands()
        observePlayer()
    }

    // MARK: - Audio Session & Background Playback

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo, options: [])
            try session.setActive(true)
        } catch {
            // Audio session fallback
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
        guard let pip = pipController, AVPictureInPictureController.isPictureInPictureSupported() else {
            showToast("PiP unavailable in audio-only mode")
            return
        }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else {
            pip.startPictureInPicture()
        }
    }

    // MARK: - Play Video / Queue

    public func play(video: VideoItem, expand: Bool = true) {
        loadTask?.cancel()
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
        skippedSegmentIDs.removeAll()
        if expand { isWatchPresented = true }

        // Check offline download first!
        if let offline = DownloadManager.shared.completedDownload(for: video.id),
           let offlineDetail = DownloadManager.shared.asVideoDetail(for: offline) {
            isLoadingStream = false
            applyDetail(offlineDetail, resumeFrom: LibraryStore.shared.resumePosition(for: video.id))
            showToast("Playing offline copy")
            return
        }

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let detail = try await InnerTubeClient.shared.fetchVideoDetail(videoId: video.id)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.isLoadingStream = false
                    self.applyDetail(detail, resumeFrom: LibraryStore.shared.resumePosition(for: video.id))
                }

                // Parallel fetch enhancements
                async let sb = SponsorBlockService.shared.fetchSegments(for: video.id)
                async let ryd = DislikeService.shared.fetchVotes(for: video.id)
                async let deArrow = DeArrowService.shared.fetchBranding(for: video.id)

                let (segments, votes, branding) = await (sb, ryd, deArrow)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.sponsorSegments = segments
                    self.dislikeInfo = votes
                    if let betterTitle = branding?.title, AppSettings.shared.deArrowEnabled {
                        self.currentDetail?.title = betterTitle
                        self.currentVideo?.title = betterTitle
                    }
                    self.updateNowPlaying()
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.isLoadingStream = false
                    self.streamError = error.localizedDescription
                }
            }
        }
    }

    public func playVideoID(_ id: String) {
        play(video: VideoItem(id: id, title: "Loading video..."), expand: true)
    }

    public func playAll(_ videos: [VideoItem], startIndex: Int = 0) {
        guard !videos.isEmpty, videos.indices.contains(startIndex) else { return }
        let remaining = videos.dropFirst(startIndex + 1).map { PlaybackQueueItem(video: $0) }
        queue = Array(remaining)
        play(video: videos[startIndex], expand: true)
    }

    public func addToQueue(_ video: VideoItem, playNext: Bool = false) {
        let item = PlaybackQueueItem(video: video)
        if playNext {
            queue.insert(item, at: 0)
            showToast("Added to play next")
        } else {
            queue.append(item)
            showToast("Added to queue")
        }
    }

    public func removeFromQueue(id: String) {
        queue.removeAll { $0.id == id }
    }

    public func moveQueue(fromOffsets: IndexSet, toOffset: Int) {
        queue.move(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    public func clearQueue() {
        queue.removeAll()
    }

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
        currentVideo = nil
        currentDetail = nil
        isWatchPresented = false
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Stream Selection & Quality Switching

    private func applyDetail(_ detail: VideoDetail, resumeFrom: Double) {
        currentDetail = detail
        currentVideo = detail.asVideoItem
        duration = detail.durationSeconds
        availableFormats = detail.formats.filter { $0.isMP4Compatible }
        captionTracks = detail.captionTracks

        LibraryStore.shared.recordWatch(video: detail.asVideoItem, progressSeconds: resumeFrom, durationSeconds: detail.durationSeconds)

        if AppSettings.shared.defaultAudioOnly {
            isAudioOnly = true
        }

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
                startPlayback(url: audio.url, format: audio, label: "Audio Only", startAt: startAt)
                return
            }
        }

        // 1. Prefer HLS variant matching user's Wi-Fi/Cellular preset
        let hlsVariants = detail.formats.filter { $0.isHLSVariant }.sorted { $0.height > $1.height }
        if !hlsVariants.isEmpty {
            let chosen = hlsVariants.first(where: { $0.height <= preset.maxHeight }) ?? hlsVariants.last!
            startPlayback(url: chosen.url, format: chosen, label: preset == .auto ? "Auto (\(chosen.qualityLabel))" : chosen.qualityLabel, startAt: startAt)
            return
        }

        // 2. Native HLS master manifest
        if let hls = detail.hlsManifestURL {
            startPlayback(url: hls, format: nil, label: "Auto HLS", startAt: startAt)
            return
        }

        // 3. Progressive MP4 muxed stream
        let muxed = detail.formats.filter { $0.isMuxed && $0.isMP4Compatible }.sorted { $0.height > $1.height }
        if let chosen = muxed.first(where: { $0.height <= preset.maxHeight }) ?? muxed.first {
            startPlayback(url: chosen.url, format: chosen, label: chosen.qualityLabel.isEmpty ? "MP4" : chosen.qualityLabel, startAt: startAt)
            return
        }

        // 4. Fallback audio stream if no muxed video
        if let audio = bestAudioFormat(from: detail.formats) {
            startPlayback(url: audio.url, format: audio, label: "Audio", startAt: startAt)
            return
        }

        streamError = "No compatible AVPlayer stream was found for this video."
    }

    public func switchQuality(to format: StreamFormat) {
        let resume = currentTime
        isAudioOnly = format.isAudioOnly
        startPlayback(url: format.url, format: format, label: format.displayName, startAt: resume)
        showToast("Quality: \(format.displayName)")
    }

    public func toggleAudioOnly() {
        guard let detail = currentDetail else { return }
        let resume = currentTime
        isAudioOnly.toggle()
        if isAudioOnly {
            if let audio = bestAudioFormat(from: detail.formats) {
                startPlayback(url: audio.url, format: audio, label: "Audio Only", startAt: resume)
            }
            showToast("Audio-Only Mode On")
        } else {
            selectInitialStream(from: detail, preset: NetworkMonitor.shared.preferredQualityPreset, startAt: resume)
            showToast("Video Mode On")
        }
    }

    private func bestAudioFormat(from formats: [StreamFormat]) -> StreamFormat? {
        formats
            .filter { $0.isAudioOnly && $0.isMP4Compatible }
            .sorted { $0.bitrate > $1.bitrate }
            .first
    }

    private func startPlayback(url: URL, format: StreamFormat?, label: String, startAt: Double) {
        configureAudioSession()
        selectedFormat = format
        activeQualityLabel = label
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": [
                "User-Agent": InnerTubeClientProfile.ios.userAgent
            ]
        ])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 20
        item.audioTimePitchAlgorithm = .spectral
        player.replaceCurrentItem(with: item)
        if startAt > 2 {
            let cm = CMTime(seconds: startAt, preferredTimescale: 600)
            player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
        player.rate = Float(playbackRate)
        isPlaying = true
        updateNowPlaying()
    }

    // MARK: - Transport Controls

    public func togglePlayPause() {
        if player.rate > 0 {
            player.pause()
            isPlaying = false
        } else {
            configureAudioSession()
            player.play()
            player.rate = Float(playbackRate)
            isPlaying = true
        }
        updateNowPlaying()
    }

    public func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, duration > 0 ? duration : seconds))
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            self?.updateNowPlaying()
        }
        currentTime = clamped
    }

    public func skip(by delta: Double) {
        seek(to: currentTime + delta)
    }

    public func setSpeed(_ rate: Double) {
        playbackRate = max(0.25, min(rate, 4.0))
        if isPlaying {
            player.rate = Float(playbackRate)
        }
        updateNowPlaying()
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
                await MainActor.run {
                    self.showToast("Failed to load captions")
                }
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

    // MARK: - SponsorBlock Enforcement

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

    // MARK: - Sleep Timer

    public func setSleepTimer(minutes: Int?) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        guard let mins = minutes, mins > 0 else {
            sleepTimerRemaining = nil
            showToast("Sleep timer off")
            return
        }
        sleepTimerRemaining = Double(mins * 60)
        showToast("Sleep timer set: \(mins) min")
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, let remaining = self.sleepTimerRemaining else { return }
            if remaining <= 1 {
                self.player.pause()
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

    // MARK: - Toast

    public func showToast(_ text: String) {
        DispatchQueue.main.async {
            self.toastMessage = text
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
                if self?.toastMessage == text {
                    self?.toastMessage = nil
                }
            }
        }
    }

    // MARK: - Observers & Lock Screen Controls

    private func observePlayer() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
            guard let self = self else { return }
            let sec = cmTime.seconds
            if sec.isFinite && sec >= 0 {
                self.currentTime = sec
            }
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
            if self.isLooping {
                self.seek(to: 0)
                self.player.play()
                self.player.rate = Float(self.playbackRate)
            } else if AppSettings.shared.autoplayNext {
                self.playNext()
            } else {
                self.isPlaying = false
            }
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
            self.player.play()
            self.player.rate = Float(self.playbackRate)
            self.isPlaying = true
            self.updateNowPlaying()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self = self else { return .commandFailed }
            self.player.pause()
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
