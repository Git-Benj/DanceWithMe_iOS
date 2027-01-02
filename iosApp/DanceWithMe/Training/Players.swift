import Shared
import SwiftUI
import WebKit

/// Plays a training song with speed control and the dancer's count (1–8) from the song's tempo.
/// The metronome button shows the metronome below the video. The video always stays visible:
/// YouTube does not allow a song to play from a hidden player.
struct MusicPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let track: YouTubeTrack
    let tempo: SongTempo

    @StateObject private var player = YouTubePlayerModel()
    @State private var speed: Double = 1
    @State private var showMetronome = false

    private let speeds: [Double] = [0.25, 0.5, 1, 1.25, 1.5, 2]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(Tempo.shared.tempoText(tempo: tempo))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if !showMetronome { Spacer(minLength: 0) }
                // one player for both layouts, so the song keeps playing when the metronome opens
                YouTubePlayerView(videoId: track.videoId, model: player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .layoutPriority(1)
                if showMetronome {
                    // scrolls on small iPhones instead of squeezing the video
                    ScrollView {
                        MetronomeView(bpm: Double(tempo.bpm) * speed, showsTempoControl: false, compact: true)
                    }
                } else {
                    Spacer(minLength: 0)
                }

                if tempo.setByTeacher && !showMetronome {
                    HStack {
                        Spacer()
                        BeatCountBubble(count: player.count(tempo: tempo))
                        Spacer()
                    }
                }

                Text("Speed: \(String(format: "%.2f", speed))x · \(Int(Double(tempo.bpm) * speed)) BPM")
                Slider(
                    value: Binding(
                        get: { Double(speeds.firstIndex(of: speed) ?? 2) },
                        set: { index in
                            speed = speeds[Int(index.rounded())]
                            player.setRate(speed)
                        }
                    ),
                    in: 0...Double(speeds.count - 1),
                    step: 1
                )
                HStack {
                    Button("Close") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                    Button {
                        showMetronome.toggle()
                    } label: {
                        Image(systemName: showMetronome ? "metronome.fill" : "metronome")
                            .font(.title2)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(showMetronome ? "Hide metronome" : "Metronome")
                }
            }
            .padding()
            .navigationTitle(track.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Big "5" in a circle: the dancer's count of the current beat.
struct BeatCountBubble: View {
    let count: Int

    var body: some View {
        let strong = count == 1 || count == 5
        Text(count == 0 ? "–" : "\(count)")
            .font(.title.bold())
            .frame(width: 56, height: 56)
            .background(Circle().fill(strong ? Palette.accent : Palette.accent.opacity(0.15)))
            .foregroundStyle(strong ? .white : Palette.accent)
            .accessibilityLabel("Count \(count)")
    }
}

/// State of the YouTube player in the web view; the count follows the video's time.
@MainActor
final class YouTubePlayerModel: ObservableObject {
    let clock = PlayerClock()
    weak var webView: WKWebView?
    /// redraws the count a few times per beat
    @Published private(set) var frame = 0
    private var ticker: Timer?

    func count(tempo: SongTempo) -> Int {
        _ = frame
        return Int(Tempo.shared.countAt(videoMs: clock.videoMs(), offsetMs: tempo.offsetMs, bpm: tempo.bpm))
    }

    func report(seconds: Double, playing: Bool) {
        if playing != clock.playing { clock.onPlaying(isPlaying: playing) }
        clock.onReport(videoSeconds: seconds)
        if playing && ticker == nil {
            ticker = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.frame += 1 }
            }
        } else if !playing {
            ticker?.invalidate()
            ticker = nil
            frame += 1
        }
    }

    func setRate(_ rate: Double) {
        clock.onRate(newRate: Float(rate))
        webView?.evaluateJavaScript("player && player.setPlaybackRate(\(rate))")
    }

    deinit {
        ticker?.invalidate()
    }
}

/// YouTube's IFrame player in a web view; reports the time to [YouTubePlayerModel].
struct YouTubePlayerView: UIViewRepresentable {
    let videoId: String
    let model: YouTubePlayerModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(context.coordinator, name: "player")
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.scrollView.isScrollEnabled = false
        webView.isOpaque = false
        webView.backgroundColor = .black
        model.webView = webView
        webView.loadHTMLString(Self.html(videoId: videoId), baseURL: URL(string: "https://www.youtube.com"))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "player")
        webView.loadHTMLString("", baseURL: nil)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let model: YouTubePlayerModel
        init(model: YouTubePlayerModel) { self.model = model }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let time = body["time"] as? Double,
                  let playing = body["playing"] as? Bool else { return }
            MainActor.assumeIsolated { model.report(seconds: time, playing: playing) }
        }
    }

    private static func html(videoId: String) -> String {
        let id = videoId.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <style>html,body{margin:0;padding:0;background:#000;height:100%;overflow:hidden}#player{width:100%;height:100%}</style>
        </head><body><div id="player"></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
        var player;
        function send() {
          if (!player || !player.getCurrentTime) return;
          var state = player.getPlayerState();
          window.webkit.messageHandlers.player.postMessage({ time: player.getCurrentTime(), playing: state === 1 });
        }
        function onYouTubeIframeAPIReady() {
          player = new YT.Player('player', {
            videoId: '\(id)',
            playerVars: { playsinline: 1, autoplay: 1, rel: 0, modestbranding: 1 },
            events: {
              onReady: function (e) { e.target.playVideo(); send(); },
              onStateChange: function () { send(); }
            }
          });
          setInterval(send, 250);
        }
        </script></body></html>
        """
    }
}

/// A TikTok video in TikTok's embed player.
struct TikTokPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let video: TrainingVideo

    @State private var reload = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                WebEmbedView(html: Self.html(embedUrl: video.embedUrl, reload: reload), baseURL: "https://www.tiktok.com")
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                if !video.caption.isEmpty {
                    Text(video.caption).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                }
                Button("Watch again") { reload += 1 }
                    .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle(video.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }

    private static func html(embedUrl: String, reload: Int) -> String {
        """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}
        iframe{width:100%;height:100%;border:0}</style></head><body>
        <iframe src="\(embedUrl)?reload=\(reload)" allow="fullscreen; autoplay; encrypted-media; picture-in-picture" allowfullscreen></iframe>
        </body></html>
        """
    }
}

/// A web view showing a small HTML page.
struct WebEmbedView: UIViewRepresentable {
    let html: String
    let baseURL: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .black
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.loaded != html {
            context.coordinator.loaded = html
            webView.loadHTMLString(html, baseURL: URL(string: baseURL))
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var loaded: String?
    }
}
