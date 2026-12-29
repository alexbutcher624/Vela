import SwiftUI
import AVFoundation
import AVKit
import MediaPlayer
import UIKit

// MARK: - Native AVPlayerLayer + PiP Surface

final class PlayerLayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    var pipController: AVPictureInPictureController?
}

struct AVPlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity

    func makeUIView(context: Context) -> PlayerLayerContainerView {
        let view = PlayerLayerContainerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        if AVPictureInPictureController.isPictureInPictureSupported() {
            let pip = AVPictureInPictureController(playerLayer: view.playerLayer)
            view.pipController = pip
            PlaybackManager.shared.registerPiPController(pip)
        }
        return view
    }

    func updateUIView(_ uiView: PlayerLayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = videoGravity
    }
}

// MARK: - Full Interactive Player View

public struct VideoPlayerView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.velaTheme) private var theme

    public var onDismiss: () -> Void
    public var onToggleFullscreen: () -> Void

    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?
    @State private var isScrubbing = false
    @State private var scrubValue: Double = 0

    // Gesture feedback
    @State private var seekRippleText: String?
    @State private var hudIcon: String?
    @State private var hudLevel: Double?
    @State private var gestureStartVolume: Float = 0.5
    @State private var gestureStartBrightness: CGFloat = 0.5
    @State private var isAdjustingGesture = false

    // Inline pickers
    @State private var showQualityMenu = false
    @State private var showSpeedMenu = false
    @State private var showCaptionsMenu = false
    @State private var showSleepMenu = false

    private let speeds: [Double] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 4.0]

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                if playback.isAudioOnly {
                    audioOnlyBackdrop
                } else {
                    AVPlayerSurface(
                        player: playback.player,
                        videoGravity: playback.zoomToFill ? .resizeAspectFill : .resizeAspect
                    )
                }

                // Live Captions Overlay
                if !playback.currentCaptionText.isEmpty && !playback.isAudioOnly {
                    VStack {
                        Spacer()
                        Text(playback.currentCaptionText)
                            .font(.system(size: settings.captionFontSize, weight: .semibold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.68))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(.horizontal, 18)
                            .padding(.bottom, showControls ? 58 : 16)
                    }
                    .allowsHitTesting(false)
                }

                // Gesture Capture Layer
                gestureLayer(in: geo.size)

                // Buffering Spinner
                if playback.isLoadingStream {
                    VStack(spacing: 10) {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                            .scaleEffect(1.2)
                        Text("Resolving clean stream…")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                }

                // Stream Error Banner
                if let err = playback.streamError {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.title2)
                            .foregroundColor(.orange)
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                        Button("Retry") {
                            if let v = playback.currentVideo {
                                playback.play(video: v, expand: true)
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(theme.accentColor)
                        .clipShape(Capsule())
                    }
                }

                // Seek Double-Tap Ripple Feedback
                if let ripple = seekRippleText {
                    Text(ripple)
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }

                // Volume / Brightness HUD
                if let icon = hudIcon, let lvl = hudLevel {
                    VStack(spacing: 8) {
                        Image(systemName: icon)
                            .font(.title3.weight(.semibold))
                            .foregroundColor(.white)
                        ProgressView(value: lvl, total: 1.0)
                            .tint(theme.accentColor)
                            .frame(width: 90)
                    }
                    .padding(14)
                    .background(.ultraThinMaterial)
                    .background(Color.black.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .allowsHitTesting(false)
                }

                // SponsorBlock Manual Skip Button Prompt
                if let seg = playback.activeSkipPrompt {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button {
                                playback.manualSkipSegment(seg)
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(seg.category.color)
                                        .frame(width: 8, height: 8)
                                    Text("Skip \(seg.category.displayName)")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(.white)
                                    Image(systemName: "forward.end.fill")
                                        .font(.caption2)
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.black.opacity(0.82))
                                .overlay(Capsule().stroke(seg.category.color, lineWidth: 1.5))
                                .clipShape(Capsule())
                            }
                            .padding(.trailing, 14)
                            .padding(.bottom, showControls ? 62 : 20)
                        }
                    }
                }

                // Player Controls Overlay
                if showControls {
                    controlsOverlay
                        .transition(.opacity)
                }
            }
            .clipped()
            .onAppear {
                scheduleAutoHide()
            }
            .sheet(isPresented: $showQualityMenu) { qualitySheet }
            .sheet(isPresented: $showSpeedMenu) { speedSheet }
            .sheet(isPresented: $showCaptionsMenu) { captionsSheet }
            .sheet(isPresented: $showSleepMenu) { sleepSheet }
        }
    }

    private var audioOnlyBackdrop: some View {
        ZStack {
            CachedAsyncImage(url: playback.currentDetail?.thumbnailURL ?? playback.currentVideo?.thumbnailURL)
                .blur(radius: 26)
                .opacity(0.45)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                CachedAsyncImage(url: playback.currentDetail?.thumbnailURL ?? playback.currentVideo?.thumbnailURL)
                    .frame(width: 112, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(radius: 12)
                Label("Audio-Only Mode", systemImage: "headphones")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Capsule())
            }
        }
    }

    private var controlsOverlay: some View {
        VStack {
            // Top bar
            HStack(spacing: 12) {
                Button(action: onDismiss) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.4))
                        .clipShape(Circle())
                }

                if playback.isFullscreen {
                    Text(playback.currentDetail?.title ?? playback.currentVideo?.title ?? "")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                Spacer()

                // Quality chip
                Button {
                    showQualityMenu = true
                } label: {
                    Text(playback.activeQualityLabel)
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.5))
                        .clipShape(Capsule())
                }

                // Audio-Only toggle
                Button {
                    playback.toggleAudioOnly()
                } label: {
                    Image(systemName: playback.isAudioOnly ? "headphones.circle.fill" : "headphones")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(playback.isAudioOnly ? theme.accentColor : .white)
                }

                // Captions
                Button {
                    showCaptionsMenu = true
                } label: {
                    Image(systemName: playback.selectedCaptionTrack != nil ? "captions.bubble.fill" : "captions.bubble")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(playback.selectedCaptionTrack != nil ? theme.accentColor : .white)
                }

                // Native AirPlay / Cast
                AirPlayPickerView(tintColor: .white)
                    .frame(width: 28, height: 28)

                // PiP
                Button {
                    playback.togglePiP()
                } label: {
                    Image(systemName: "pip.enter")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                }

                // Overflow quick settings (speed, sleep, loop)
                Menu {
                    Button { showSpeedMenu = true } label: {
                        Label("Speed (\(String(format: "%.2gx", playback.playbackRate)))", systemImage: "gauge.with.dots.needle.67percent")
                    }
                    Button { showSleepMenu = true } label: {
                        if let rem = playback.sleepTimerRemaining {
                            Label("Sleep: \(Formatters.duration(rem))", systemImage: "moon.zzz.fill")
                        } else {
                            Label("Sleep Timer", systemImage: "moon.zzz")
                        }
                    }
                    Button {
                        playback.isLooping.toggle()
                        playback.showToast(playback.isLooping ? "Loop Enabled" : "Loop Disabled")
                    } label: {
                        Label(playback.isLooping ? "Loop: On" : "Loop: Off", systemImage: "repeat")
                    }
                    Button {
                        playback.zoomToFill.toggle()
                    } label: {
                        Label(playback.zoomToFill ? "Aspect: Fill" : "Aspect: Fit", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            Spacer()

            // Center Transport Controls
            HStack(spacing: 38) {
                Button {
                    playback.skip(by: -settings.doubleTapSeekSeconds)
                    flashRipple("-\(Int(settings.doubleTapSeekSeconds))s")
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(.white)
                }

                Button {
                    playback.togglePlayPause()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(Color.black.opacity(0.45))
                        .clipShape(Circle())
                }

                Button {
                    playback.skip(by: settings.doubleTapSeekSeconds)
                    flashRipple("+\(Int(settings.doubleTapSeekSeconds))s")
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(.white)
                }
            }

            Spacer()

            // Bottom Seek Bar with SponsorBlock segments + Chapter ticks
            VStack(spacing: 6) {
                sponsorSeekBar

                HStack {
                    Text(Formatters.duration(isScrubbing ? scrubValue : playback.currentTime))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundColor(.white)
                    Text("/")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.5))
                    Text(Formatters.duration(playback.duration))
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.white.opacity(0.75))

                    if let chapter = currentChapter {
                        Text("· \(chapter.title)")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(.white.opacity(0.82))
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(action: { showSpeedMenu = true }) {
                        Text(String(format: "%.2gx", playback.playbackRate))
                            .font(.caption2.weight(.bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.18))
                            .clipShape(Capsule())
                    }

                    Button(action: onToggleFullscreen) {
                        Image(systemName: playback.isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.65), .clear, .clear, Color.black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var sponsorSeekBar: some View {
        let total = max(playback.duration, 1)
        let activeVal = isScrubbing ? scrubValue : playback.currentTime
        return GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(height: isScrubbing ? 6 : 4)

                // Buffer
                Capsule()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: max(0, min(w, w * CGFloat(playback.bufferedTime / total))), height: isScrubbing ? 6 : 4)

                // Progress
                Capsule()
                    .fill(theme.accentColor)
                    .frame(width: max(0, min(w, w * CGFloat(activeVal / total))), height: isScrubbing ? 6 : 4)

                // SponsorBlock colored segments on the seek bar
                if settings.sponsorBlockEnabled {
                    ForEach(playback.sponsorSegments) { seg in
                        if settings.action(for: seg.category) != .off {
                            let startX = w * CGFloat(max(0, min(1, seg.startTime / total)))
                            let segW = max(3, w * CGFloat(max(0, min(1, (seg.endTime - seg.startTime) / total))))
                            Rectangle()
                                .fill(seg.category.color)
                                .frame(width: segW, height: isScrubbing ? 6 : 4)
                                .offset(x: startX)
                        }
                    }
                }

                // Chapter markers
                if let chapters = playback.currentDetail?.chapters {
                    ForEach(chapters) { ch in
                        let cx = w * CGFloat(max(0, min(1, ch.startSeconds / total)))
                        Rectangle()
                            .fill(Color.black.opacity(0.75))
                            .frame(width: 2, height: isScrubbing ? 8 : 6)
                            .offset(x: cx)
                    }
                }

                // Thumb
                Circle()
                    .fill(.white)
                    .frame(width: isScrubbing ? 15 : 12, height: isScrubbing ? 15 : 12)
                    .shadow(radius: 3)
                    .offset(x: max(0, min(w - 12, w * CGFloat(activeVal / total) - 6)))
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isScrubbing = true
                        let ratio = max(0, min(1, value.location.x / max(w, 1)))
                        scrubValue = Double(ratio) * total
                        hideTask?.cancel()
                    }
                    .onEnded { value in
                        let ratio = max(0, min(1, value.location.x / max(w, 1)))
                        playback.seek(to: Double(ratio) * total)
                        isScrubbing = false
                        scheduleAutoHide()
                    }
            )
        }
        .frame(height: 22)
    }

    private func gestureLayer(in size: CGSize) -> some View {
        HStack(spacing: 0) {
            // Left half: double-tap rewind, vertical swipe brightness
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    playback.skip(by: -settings.doubleTapSeekSeconds)
                    flashRipple("-\(Int(settings.doubleTapSeekSeconds))s")
                }
                .onTapGesture(count: 1) { toggleControls() }
                .gesture(settings.gestureControlsEnabled ? brightnessGesture : nil)

            // Right half: double-tap forward, vertical swipe volume
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    playback.skip(by: settings.doubleTapSeekSeconds)
                    flashRipple("+\(Int(settings.doubleTapSeekSeconds))s")
                }
                .onTapGesture(count: 1) { toggleControls() }
                .gesture(settings.gestureControlsEnabled ? volumeGesture : nil)
        }
        .simultaneousGesture(
            MagnificationGesture()
                .onEnded { scale in
                    if scale > 1.15 { playback.zoomToFill = true }
                    else if scale < 0.85 { playback.zoomToFill = false }
                }
        )
    }

    private var brightnessGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if !isAdjustingGesture {
                    isAdjustingGesture = true
                    gestureStartBrightness = UIScreen.main.brightness
                }
                let delta = -value.translation.height / 180.0
                let next = max(0.05, min(1.0, gestureStartBrightness + delta))
                UIScreen.main.brightness = next
                hudIcon = "sun.max.fill"
                hudLevel = Double(next)
            }
            .onEnded { _ in
                isAdjustingGesture = false
                hudIcon = nil
                hudLevel = nil
            }
    }

    private var volumeGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if !isAdjustingGesture {
                    isAdjustingGesture = true
                    gestureStartVolume = playback.player.volume
                }
                let delta = Float(-value.translation.height / 180.0)
                let next = max(0.0, min(1.0, gestureStartVolume + delta))
                playback.player.volume = next
                hudIcon = next < 0.05 ? "speaker.slash.fill" : "speaker.wave.3.fill"
                hudLevel = Double(next)
            }
            .onEnded { _ in
                isAdjustingGesture = false
                hudIcon = nil
                hudLevel = nil
            }
    }

    private var currentChapter: VideoChapter? {
        guard let chapters = playback.currentDetail?.chapters, !chapters.isEmpty else { return nil }
        return chapters.last { playback.currentTime >= $0.startSeconds }
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) { showControls.toggle() }
        if showControls { scheduleAutoHide() }
    }

    private func scheduleAutoHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if playback.isPlaying && !isScrubbing {
                    withAnimation(.easeOut(duration: 0.25)) { showControls = false }
                }
            }
        }
    }

    private func flashRipple(_ text: String) {
        withAnimation { seekRippleText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            if seekRippleText == text {
                withAnimation { seekRippleText = nil }
            }
        }
    }

    // MARK: - Picker Sheets

    private var qualitySheet: some View {
        NavigationStack {
            List {
                let videoFormats = playback.availableFormats.filter { $0.hasVideo && ($0.isHLSVariant || $0.isMuxed) }
                Section("Video Streams") {
                    if videoFormats.isEmpty {
                        Text("Using adaptive HLS stream").foregroundColor(.secondary)
                    } else {
                        ForEach(videoFormats) { fmt in
                            Button {
                                playback.switchQuality(to: fmt)
                                showQualityMenu = false
                            } label: {
                                HStack {
                                    Text(fmt.displayName).foregroundColor(.primary)
                                    Spacer()
                                    if let sz = fmt.estimatedSizeText {
                                        Text(sz).font(.caption).foregroundColor(.secondary)
                                    }
                                    if playback.selectedFormat?.id == fmt.id {
                                        Image(systemName: "checkmark").foregroundColor(theme.accentColor)
                                    }
                                }
                            }
                        }
                    }
                }
                let audioFormats = playback.availableFormats.filter { $0.isAudioOnly }
                if !audioFormats.isEmpty {
                    Section("Audio Only") {
                        ForEach(audioFormats) { fmt in
                            Button {
                                playback.switchQuality(to: fmt)
                                showQualityMenu = false
                            } label: {
                                HStack {
                                    Text(fmt.displayName).foregroundColor(.primary)
                                    Spacer()
                                    if playback.selectedFormat?.id == fmt.id {
                                        Image(systemName: "checkmark").foregroundColor(theme.accentColor)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Quality")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showQualityMenu = false } }
            }
        }
        .presentationDetents([.medium])
    }

    private var speedSheet: some View {
        NavigationStack {
            List(speeds, id: \.self) { rate in
                Button {
                    playback.setSpeed(rate)
                    showSpeedMenu = false
                } label: {
                    HStack {
                        Text(rate == 1.0 ? "1.0x (Normal)" : String(format: "%.2gx", rate))
                            .foregroundColor(.primary)
                        Spacer()
                        if abs(playback.playbackRate - rate) < 0.01 {
                            Image(systemName: "checkmark").foregroundColor(theme.accentColor)
                        }
                    }
                }
            }
            .navigationTitle("Playback Speed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showSpeedMenu = false } }
            }
        }
        .presentationDetents([.medium])
    }

    private var captionsSheet: some View {
        NavigationStack {
            List {
                Button {
                    playback.selectCaptionTrack(nil)
                    showCaptionsMenu = false
                } label: {
                    HStack {
                        Text("Off").foregroundColor(.primary)
                        Spacer()
                        if playback.selectedCaptionTrack == nil {
                            Image(systemName: "checkmark").foregroundColor(theme.accentColor)
                        }
                    }
                }
                ForEach(playback.captionTracks) { track in
                    Button {
                        playback.selectCaptionTrack(track)
                        showCaptionsMenu = false
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(track.name).foregroundColor(.primary)
                                if track.isAutoGenerated {
                                    Text("Auto-generated").font(.caption2).foregroundColor(.secondary)
                                }
                            }
                            Spacer()
                            if playback.selectedCaptionTrack?.id == track.id {
                                Image(systemName: "checkmark").foregroundColor(theme.accentColor)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Captions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showCaptionsMenu = false } }
            }
        }
        .presentationDetents([.medium])
    }

    private var sleepSheet: some View {
        NavigationStack {
            List {
                let options: [(String, Int?)] = [
                    ("Off", nil),
                    ("5 minutes", 5),
                    ("15 minutes", 15),
                    ("30 minutes", 30),
                    ("45 minutes", 45),
                    ("60 minutes", 60),
                    ("90 minutes", 90)
                ]
                ForEach(options, id: \.0) { label, mins in
                    Button {
                        playback.setSleepTimer(minutes: mins)
                        showSleepMenu = false
                    } label: {
                        Text(label).foregroundColor(.primary)
                    }
                }
            }
            .navigationTitle("Sleep Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showSleepMenu = false } }
            }
        }
        .presentationDetents([.medium])
    }
}
