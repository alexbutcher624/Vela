import SwiftUI
import AVFoundation
import AVKit
import MediaPlayer
import UIKit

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
        if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
        uiView.playerLayer.videoGravity = videoGravity
    }
}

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

    @State private var seekRippleText: String?
    @State private var hudIcon: String?
    @State private var hudLevel: Double?
    @State private var gestureStartVolume: Float = 0.5
    @State private var gestureStartBrightness: CGFloat = 0.5
    @State private var isAdjustingGesture = false

    @State private var showQualityMenu = false
    @State private var showSpeedMenu = false
    @State private var showCaptionsMenu = false
    @State private var showSleepMenu = false

    private let speeds: [Double] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5, 3.0, 3.5, 4.0, 5.0]

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                // ACTIVE ENGINE SURFACE
                if playback.isAudioOnly {
                    audioOnlyBackdrop
                } else if playback.activeEngine == .webEmbed, let videoId = playback.currentVideo?.id {
                    WebEmbedPlayerSurface(
                        controller: playback.webEmbedController,
                        videoId: videoId,
                        startAt: LibraryStore.shared.resumePosition(for: videoId),
                        showNativeControls: false
                    )
                    .allowsHitTesting(false) // Let our native YouTube overlay & gestures control everything smoothly!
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
                            .background(Color.black.opacity(0.72))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(.horizontal, 16)
                            .padding(.bottom, showControls ? 58 : 14)
                    }
                    .allowsHitTesting(false)
                }

                // Gesture Capture Layer (Double-Tap Seek, Hold 2x, Swipe Brightness/Volume, Pinch Fill)
                gestureLayer(in: geo.size)

                // Hold-for-2x Pill (Official YouTube feature!)
                if playback.isTemp2xSpeed {
                    VStack {
                        HStack(spacing: 4) {
                            Text("2×")
                                .font(.caption.weight(.bold))
                            Image(systemName: "forward.fill")
                                .font(.caption2)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.75))
                        .clipShape(Capsule())
                        .padding(.top, 12)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // Stats for Nerds Overlay
                if settings.showStatsForNerds {
                    statsForNerdsOverlay
                }

                // Loading Spinner
                if playback.isLoadingStream {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                        .scaleEffect(1.25)
                        .allowsHitTesting(false)
                }

                // Error Banner with instant Engine Switch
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
                        HStack(spacing: 10) {
                            Button("Retry") {
                                if let v = playback.currentVideo { playback.play(video: v, expand: true) }
                            }
                            .font(.caption.weight(.bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(.white)
                            .clipShape(Capsule())

                            if playback.activeEngine != .webEmbed {
                                Button("Use Web Player") {
                                    playback.switchToWebEmbedFallback(reason: "User switched")
                                }
                                .font(.caption.weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(theme.accentColor)
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                // Seek Double-Tap Ripple
                if let ripple = seekRippleText {
                    Text(ripple)
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        .allowsHitTesting(false)
                }

                // Brightness / Volume HUD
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
                    .background(Color.black.opacity(0.70))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                                    Circle().fill(seg.category.color).frame(width: 8, height: 8)
                                    Text("Skip \(seg.category.displayName)")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(.white)
                                    Image(systemName: "forward.end.fill")
                                        .font(.caption2)
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.black.opacity(0.84))
                                .overlay(Capsule().stroke(seg.category.color, lineWidth: 1.5))
                                .clipShape(Capsule())
                            }
                            .padding(.trailing, 14)
                            .padding(.bottom, showControls ? 62 : 18)
                        }
                    }
                }

                // Main Controls Overlay
                if showControls {
                    controlsOverlay
                        .transition(.opacity)
                }
            }
            .clipped()
            .onAppear { scheduleAutoHide() }
            .sheet(isPresented: $showQualityMenu) { qualitySheet }
            .sheet(isPresented: $showSpeedMenu) { speedSheet }
            .sheet(isPresented: $showCaptionsMenu) { captionsSheet }
            .sheet(isPresented: $showSleepMenu) { sleepSheet }
        }
    }

    private var statsForNerdsOverlay: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Video ID: \(playback.currentVideo?.id ?? "-")")
            Text("Engine: \(playback.activeEngine.rawValue) (\(playback.currentDetail?.sourceClient ?? "-"))")
            Text("Quality: \(playback.activeQualityLabel)  Speed: \(String(format: "%.2gx", playback.playbackRate))")
            Text("Time: \(Formatters.duration(playback.currentTime)) / \(Formatters.duration(playback.duration))")
            Text("Buffered: \(Formatters.duration(playback.bufferedTime))  SB: \(playback.sponsorSegments.count) segs")
        }
        .font(.system(size: 10, design: .monospaced))
        .foregroundColor(.white)
        .padding(8)
        .background(Color.black.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 46)
        .padding(.leading, 10)
        .allowsHitTesting(false)
    }

    private var audioOnlyBackdrop: some View {
        ZStack {
            CachedAsyncImage(url: playback.currentDetail?.thumbnailURL ?? playback.currentVideo?.thumbnailURL)
                .blur(radius: 26)
                .opacity(0.45)
            VStack(spacing: 10) {
                CachedAsyncImage(url: playback.currentDetail?.thumbnailURL ?? playback.currentVideo?.thumbnailURL)
                    .frame(width: 112, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Label("Audio-Only Mode", systemImage: "headphones")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.5))
                    .clipShape(Capsule())
            }
        }
    }

    private var controlsOverlay: some View {
        VStack {
            // Top bar (matching YouTube iOS player header)
            HStack(spacing: 14) {
                Button(action: onDismiss) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                }

                if playback.isFullscreen {
                    Text(playback.currentDetail?.title ?? playback.currentVideo?.title ?? "")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                Spacer()

                // Engine badge (tap to toggle!)
                Text(playback.activeEngine == .webEmbed ? "WEB" : (playback.activeEngine == .offline ? "OFFLINE" : "HD"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(playback.activeEngine == .webEmbed ? Color.blue.opacity(0.7) : theme.accentColor.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                // YouMute button
                Button { playback.toggleMute() } label: {
                    Image(systemName: playback.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(playback.isMuted ? theme.accentColor : .white)
                }

                // AirPlay Cast
                AirPlayPickerView(tintColor: .white)
                    .frame(width: 26, height: 26)

                // CC button
                Button { showCaptionsMenu = true } label: {
                    Image(systemName: playback.selectedCaptionTrack != nil ? "captions.bubble.fill" : "captions.bubble")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(playback.selectedCaptionTrack != nil ? theme.accentColor : .white)
                }

                // Settings Gear (YouTube Player Menu)
                Menu {
                    Button { showQualityMenu = true } label: {
                        Label("Quality (\(playback.activeQualityLabel))", systemImage: "slider.horizontal.3")
                    }
                    Button { showSpeedMenu = true } label: {
                        Label("Playback speed (\(String(format: "%.2gx", playback.playbackRate)))", systemImage: "gauge.with.dots.needle.67percent")
                    }
                    Button { showSleepMenu = true } label: {
                        if let rem = playback.sleepTimerRemaining {
                            Label("Sleep timer (\(Formatters.duration(rem)))", systemImage: "moon.zzz.fill")
                        } else {
                            Label("Sleep timer", systemImage: "moon.zzz")
                        }
                    }
                    Button { playback.togglePiP() } label: {
                        Label("Picture in Picture", systemImage: "pip.enter")
                    }
                    Button { playback.toggleAudioOnly() } label: {
                        Label(playback.isAudioOnly ? "Switch to Video" : "Audio-Only Mode", systemImage: "headphones")
                    }
                    Button {
                        playback.isLooping.toggle()
                        playback.showToast(playback.isLooping ? "Loop on" : "Loop off")
                    } label: {
                        Label(playback.isLooping ? "Loop video: On" : "Loop video: Off", systemImage: "repeat")
                    }
                    Button { playback.zoomToFill.toggle() } label: {
                        Label(playback.zoomToFill ? "Zoom: Fill" : "Zoom: Fit", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    Divider()
                    Button {
                        settings.showStatsForNerds.toggle()
                    } label: {
                        Label("Stats for nerds", systemImage: "chart.bar.doc.horizontal")
                    }
                    if playback.activeEngine != .webEmbed {
                        Button {
                            playback.switchToWebEmbedFallback(reason: "Manual switch")
                        } label: {
                            Label("Switch to Ad-Free Web Player", systemImage: "globe")
                        }
                    } else if let v = playback.currentVideo {
                        Button {
                            let prev = settings.playbackEngineMode
                            settings.playbackEngineMode = .auto
                            playback.play(video: v, expand: true)
                            settings.playbackEngineMode = prev
                        } label: {
                            Label("Retry Native AVPlayer", systemImage: "play.tv")
                        }
                    }
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            Spacer()

            // Center Transport Controls (Official YouTube style)
            HStack(spacing: 42) {
                Button {
                    playback.skip(by: -settings.doubleTapSeekSeconds)
                    flashRipple("-\(Int(settings.doubleTapSeekSeconds))s")
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(.white)
                }

                Button {
                    playback.togglePlayPause()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 38, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 66, height: 66)
                        .background(Color.black.opacity(0.42))
                        .clipShape(Circle())
                }

                Button {
                    playback.skip(by: settings.doubleTapSeekSeconds)
                    flashRipple("+\(Int(settings.doubleTapSeekSeconds))s")
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(.white)
                }
            }

            Spacer()

            // Bottom time + Fullscreen + Seek bar
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Text(Formatters.duration(isScrubbing ? scrubValue : playback.currentTime))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white)
                    Text("/")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.6))
                    Text(Formatters.duration(playback.duration))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(.white.opacity(0.8))

                    if let ch = currentChapter {
                        Text("• \(ch.title)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(action: onToggleFullscreen) {
                        Image(systemName: playback.isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .padding(6)
                    }
                }
                .padding(.horizontal, 12)

                sponsorSeekBar
                    .padding(.horizontal, 8)
            }
            .padding(.bottom, 6)
        }
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.62), .clear, .clear, Color.black.opacity(0.68)],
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
                Rectangle().fill(Color.white.opacity(0.3)).frame(height: isScrubbing ? 5 : 3)
                Rectangle()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: max(0, min(w, w * CGFloat(playback.bufferedTime / total))), height: isScrubbing ? 5 : 3)
                Rectangle()
                    .fill(theme.accentColor)
                    .frame(width: max(0, min(w, w * CGFloat(activeVal / total))), height: isScrubbing ? 5 : 3)

                if settings.sponsorBlockEnabled {
                    ForEach(playback.sponsorSegments) { seg in
                        if settings.action(for: seg.category) != .off {
                            let sx = w * CGFloat(max(0, min(1, seg.startTime / total)))
                            let sw = max(3, w * CGFloat(max(0, min(1, (seg.endTime - seg.startTime) / total))))
                            Rectangle()
                                .fill(seg.category.color)
                                .frame(width: sw, height: isScrubbing ? 5 : 3)
                                .offset(x: sx)
                        }
                    }
                }

                if let chapters = playback.currentDetail?.chapters {
                    ForEach(chapters) { ch in
                        let cx = w * CGFloat(max(0, min(1, ch.startSeconds / total)))
                        Rectangle().fill(Color.black.opacity(0.8)).frame(width: 2, height: isScrubbing ? 6 : 4).offset(x: cx)
                    }
                }

                Circle()
                    .fill(theme.accentColor)
                    .frame(width: isScrubbing ? 15 : 12, height: isScrubbing ? 15 : 12)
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
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    playback.skip(by: -settings.doubleTapSeekSeconds)
                    flashRipple("« \(Int(settings.doubleTapSeekSeconds))s")
                }
                .onTapGesture(count: 1) { toggleControls() }
                .onLongPressGesture(minimumDuration: 0.45, pressing: { pressing in
                    if pressing { playback.beginHold2xSpeed() }
                    else { playback.endHold2xSpeed() }
                }, perform: {})
                .gesture(settings.gestureControlsEnabled ? brightnessGesture : nil)

            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    playback.skip(by: settings.doubleTapSeekSeconds)
                    flashRipple("\(Int(settings.doubleTapSeekSeconds))s »")
                }
                .onTapGesture(count: 1) { toggleControls() }
                .onLongPressGesture(minimumDuration: 0.45, pressing: { pressing in
                    if pressing { playback.beginHold2xSpeed() }
                    else { playback.endHold2xSpeed() }
                }, perform: {})
                .gesture(settings.gestureControlsEnabled ? volumeGesture : nil)
        }
        .simultaneousGesture(
            MagnificationGesture().onEnded { scale in
                if scale > 1.15 { playback.zoomToFill = true }
                else if scale < 0.85 { playback.zoomToFill = false }
            }
        )
    }

    private var brightnessGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if !isAdjustingGesture {
                    isAdjustingGesture = true
                    gestureStartBrightness = UIScreen.main.brightness
                }
                let next = max(0.05, min(1.0, gestureStartBrightness + (-value.translation.height / 180.0)))
                UIScreen.main.brightness = next
                hudIcon = "sun.max.fill"
                hudLevel = Double(next)
            }
            .onEnded { _ in isAdjustingGesture = false; hudIcon = nil; hudLevel = nil }
    }

    private var volumeGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if !isAdjustingGesture {
                    isAdjustingGesture = true
                    gestureStartVolume = playback.player.volume
                }
                let next = max(0.0, min(1.0, gestureStartVolume + Float(-value.translation.height / 180.0)))
                playback.player.volume = next
                playback.webEmbedController.setVolume(next)
                hudIcon = next < 0.05 ? "speaker.slash.fill" : "speaker.wave.3.fill"
                hudLevel = Double(next)
            }
            .onEnded { _ in isAdjustingGesture = false; hudIcon = nil; hudLevel = nil }
    }

    private var currentChapter: VideoChapter? {
        guard let chapters = playback.currentDetail?.chapters, !chapters.isEmpty else { return nil }
        return chapters.last { playback.currentTime >= $0.startSeconds }
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.18)) { showControls.toggle() }
        if showControls { scheduleAutoHide() }
    }

    private func scheduleAutoHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if playback.isPlaying && !isScrubbing {
                    withAnimation(.easeOut(duration: 0.22)) { showControls = false }
                }
            }
        }
    }

    private func flashRipple(_ text: String) {
        withAnimation { seekRippleText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            if seekRippleText == text { withAnimation { seekRippleText = nil } }
        }
    }

    private var qualitySheet: some View {
        NavigationStack {
            List {
                let videoFormats = playback.availableFormats.filter { $0.hasVideo && ($0.isHLSVariant || $0.isMuxed) }
                Section("Video Quality") {
                    if videoFormats.isEmpty {
                        Button("Auto (Adaptive Web/HLS)") {
                            showQualityMenu = false
                        }
                    } else {
                        ForEach(videoFormats) { fmt in
                            Button {
                                playback.switchQuality(to: fmt)
                                showQualityMenu = false
                            } label: {
                                HStack {
                                    Text(fmt.displayName).foregroundColor(.primary)
                                    Spacer()
                                    if let sz = fmt.estimatedSizeText { Text(sz).font(.caption).foregroundColor(.secondary) }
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
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showQualityMenu = false } } }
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
                        Text(rate == 1.0 ? "Normal (1.0x)" : String(format: "%.2gx", rate)).foregroundColor(.primary)
                        Spacer()
                        if abs(playback.playbackRate - rate) < 0.01 {
                            Image(systemName: "checkmark").foregroundColor(theme.accentColor)
                        }
                    }
                }
            }
            .navigationTitle("Playback speed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSpeedMenu = false } } }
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
                        Text("Turn off captions").foregroundColor(.primary)
                        Spacer()
                        if playback.selectedCaptionTrack == nil { Image(systemName: "checkmark").foregroundColor(theme.accentColor) }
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
                                if track.isAutoGenerated { Text("Auto-generated").font(.caption2).foregroundColor(.secondary) }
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
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showCaptionsMenu = false } } }
        }
        .presentationDetents([.medium])
    }

    private var sleepSheet: some View {
        NavigationStack {
            List {
                let options: [(String, Int?)] = [("Off", nil), ("5 min", 5), ("15 min", 15), ("30 min", 30), ("45 min", 45), ("60 min", 60), ("90 min", 90)]
                ForEach(options, id: \.0) { label, mins in
                    Button {
                        playback.setSleepTimer(minutes: mins)
                        showSleepMenu = false
                    } label: { Text(label).foregroundColor(.primary) }
                }
            }
            .navigationTitle("Sleep timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSleepMenu = false } } }
        }
        .presentationDetents([.medium])
    }
}
