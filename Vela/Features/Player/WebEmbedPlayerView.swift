import SwiftUI
import WebKit

/// Clean, ad-free YouTube IFrame Player wrapper inside WKWebView with full Swift JS bridge.
/// Guarantees playback even when direct InnerTube streams require PO-tokens or SABR.
public final class WebEmbedController: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    public weak var webView: WKWebView?
    private var currentLoadedID: String?
    private var isReady = false
    private var pendingSeek: Double?
    private var pendingRate: Double?

    public func loadVideo(videoId: String, startAt: Double = 0, autoplay: Bool = true, showControls: Bool = false) {
        guard let webView = webView else { return }
        if currentLoadedID == videoId && isReady {
            if startAt > 0 { seek(to: startAt) }
            if autoplay { play() }
            return
        }
        currentLoadedID = videoId
        isReady = false
        pendingSeek = startAt > 1 ? startAt : nil
        pendingRate = PlaybackManager.shared.playbackRate

        let startSec = max(0, Int(startAt))
        let html = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
        <style>
          * { margin: 0; padding: 0; box-sizing: border-box; }
          html, body { width: 100%; height: 100%; background: #000; overflow: hidden; }
          #player, iframe { width: 100% !important; height: 100% !important; border: 0; }
          .ytp-pause-overlay, .ytp-watermark, .ytp-youtube-button, .ytp-chrome-top,
          .ytp-endscreen-content, .ytp-ce-element, .ytp-ad-overlay-container,
          .ytp-suggested-action { display: none !important; opacity: 0 !important; pointer-events: none !important; }
        </style>
        </head>
        <body>
        <div id="player"></div>
        <script>
          var tag = document.createElement('script');
          tag.src = "https://www.youtube.com/iframe_api";
          var firstScriptTag = document.getElementsByTagName('script')[0];
          firstScriptTag.parentNode.insertBefore(tag, firstScriptTag);

          var player = null;
          var timer = null;

          function post(obj) {
            try { window.webkit.messageHandlers.velaPlayer.postMessage(obj); } catch(e) {}
          }

          function onYouTubeIframeAPIReady() {
            player = new YT.Player('player', {
              height: '100%',
              width: '100%',
              videoId: '\(videoId)',
              host: 'https://www.youtube-nocookie.com',
              playerVars: {
                playsinline: 1,
                autoplay: \(autoplay ? 1 : 0),
                controls: \(showControls ? 1 : 0),
                rel: 0,
                modestbranding: 1,
                iv_load_policy: 3,
                cc_load_policy: 0,
                fs: 0,
                disablekb: 1,
                start: \(startSec),
                enablejsapi: 1,
                origin: 'https://www.youtube-nocookie.com'
              },
              events: {
                onReady: function(e) {
                  post({ type: 'ready', duration: player.getDuration() || 0 });
                  if (\(autoplay ? "true" : "false")) {
                    try { e.target.playVideo(); } catch(err) {}
                  }
                  if (timer) clearInterval(timer);
                  timer = setInterval(function() {
                    if (!player || typeof player.getCurrentTime !== 'function') return;
                    post({
                      type: 'tick',
                      time: player.getCurrentTime() || 0,
                      duration: player.getDuration() || 0,
                      buffered: (player.getVideoLoadedFraction ? player.getVideoLoadedFraction() : 0),
                      state: player.getPlayerState ? player.getPlayerState() : -1
                    });
                  }, 250);
                },
                onStateChange: function(e) {
                  post({ type: 'state', state: e.data, duration: player.getDuration ? (player.getDuration() || 0) : 0 });
                },
                onError: function(e) {
                  post({ type: 'error', code: e.data });
                }
              }
            });
          }

          window.velaCmd = function(cmd, arg) {
            if (!player) return;
            try {
              if (cmd === 'play') player.playVideo();
              else if (cmd === 'pause') player.pauseVideo();
              else if (cmd === 'seek') player.seekTo(arg, true);
              else if (cmd === 'rate') player.setPlaybackRate(arg);
              else if (cmd === 'mute') { arg ? player.mute() : player.unMute(); }
              else if (cmd === 'volume') player.setVolume(Math.round(arg * 100));
            } catch(e) {}
          };
        </script>
        </body>
        </html>
        """
        // Load with matching YouTube nocookie baseURL to avoid Error 152/153
        webView.loadHTMLString(html, baseURL: URL(string: "https://www.youtube-nocookie.com"))
    }

    public func play() { eval("window.velaCmd('play');") }
    public func pause() { eval("window.velaCmd('pause');") }
    public func seek(to seconds: Double) { eval("window.velaCmd('seek', \(seconds));") }
    public func setRate(_ rate: Double) { eval("window.velaCmd('rate', \(rate));") }
    public func setMuted(_ muted: Bool) { eval("window.velaCmd('mute', \(muted ? "true" : "false"));") }
    public func setVolume(_ volume: Float) { eval("window.velaCmd('volume', \(volume));") }

    public func stop() {
        currentLoadedID = nil
        isReady = false
        eval("if(player && player.stopVideo) player.stopVideo();")
    }

    private func eval(_ js: String) {
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "velaPlayer",
              let dict = message.body as? [String: Any],
              let type = dict["type"] as? String else { return }

        let pm = PlaybackManager.shared
        DispatchQueue.main.async {
            switch type {
            case "ready":
                self.isReady = true
                pm.isLoadingStream = false
                if let d = dict["duration"] as? Double, d > 0 { pm.duration = d }
                if let r = self.pendingRate { self.setRate(r); self.pendingRate = nil }
                if let s = self.pendingSeek { self.seek(to: s); self.pendingSeek = nil }
                DebugLogger.shared.log("WebEmbed", "Player ready for \(self.currentLoadedID ?? "")")
            case "tick":
                guard pm.activeEngine == .webEmbed else { return }
                let time = dict["time"] as? Double ?? 0
                let dur = dict["duration"] as? Double ?? 0
                let frac = dict["buffered"] as? Double ?? 0
                let st = dict["state"] as? Int ?? -1
                pm.handleWebEmbedTick(time: time, duration: dur, bufferedFraction: frac, state: st)
            case "state":
                guard pm.activeEngine == .webEmbed else { return }
                let st = dict["state"] as? Int ?? -1
                let dur = dict["duration"] as? Double ?? 0
                if dur > 0 { pm.duration = dur }
                if st == 1 { pm.isPlaying = true; pm.isLoadingStream = false }
                else if st == 2 { pm.isPlaying = false }
                else if st == 0 { pm.handlePlaybackEnded() }
            case "error":
                let code = dict["code"] as? Int ?? -1
                DebugLogger.shared.log("WebEmbed", "Embed player error code=\(code)", isError: true)
                pm.handleWebEmbedError(code: code)
            default:
                break
            }
        }
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url {
            let host = (url.host ?? "").lowercased()
            // Keep navigation inside YouTube embed hosts only (block ad redirects!)
            if host.isEmpty || host.contains("youtube") || host.contains("ytimg") || host.contains("googlevideo") || host.contains("gstatic") || url.absoluteString.hasPrefix("about:") {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}

public struct WebEmbedPlayerSurface: UIViewRepresentable {
    public let controller: WebEmbedController
    public let videoId: String
    public var startAt: Double = 0
    public var showNativeControls: Bool = false

    public func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let userContent = WKUserContentController()
        userContent.add(controller, name: "velaPlayer")
        config.userContentController = userContent

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.backgroundColor = .black
        webView.isOpaque = false
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.navigationDelegate = controller
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1"
        controller.webView = webView
        controller.loadVideo(videoId: videoId, startAt: startAt, autoplay: true, showControls: showNativeControls)
        return webView
    }

    public func updateUIView(_ uiView: WKWebView, context: Context) {
        controller.webView = uiView
        controller.loadVideo(videoId: videoId, startAt: startAt, autoplay: true, showControls: showNativeControls)
    }

    public static func dismantleUIView(_ uiView: WKWebView, coordinator: ()) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "velaPlayer")
    }
}
