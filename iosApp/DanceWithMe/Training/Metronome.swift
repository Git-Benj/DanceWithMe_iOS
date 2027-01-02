import AVFoundation
import Shared
import SwiftUI
import UIKit

/// Plays the metronome clicks: "2 / 4" (high and low click on every beat) or the son clave
/// (3-2, on eighth notes over two bars), with optional vibration.
@MainActor
final class MetronomeEngine: ObservableObject {

    enum Mode: String, CaseIterable, Identifiable {
        case twoFour = "2 / 4"
        case clave = "Clave"
        var id: String { rawValue }
    }

    /// eighth notes of the clave pattern that click (two bars of 8)
    private static let claveHits: Set<Int> = [2, 4, 8, 11, 14]

    @Published var bpm: Double = 120 { didSet { if running { restart() } } }
    @Published var mode: Mode = .twoFour { didSet { tick = 0; if running { restart() } } }
    @Published var vibrate = false
    @Published private(set) var running = false
    /// counts every click slot since the start
    @Published private(set) var tick = 0
    /// the slot (0..15) that just clicked, for the clave ring
    @Published private(set) var pulse = -1

    private var timer: DispatchSourceTimer?
    private let up = MetronomeEngine.player("metronome_up")
    private let down = MetronomeEngine.player("metronome_down")
    private let haptics = UIImpactFeedbackGenerator(style: .rigid)

    var interval: Double {
        let beat = 60.0 / max(bpm, 20)
        return mode == .twoFour ? beat : beat / 2
    }

    func start() {
        guard !running else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        running = true
        restart()
    }

    func stop() {
        timer?.cancel()
        timer = nil
        running = false
        pulse = -1
    }

    func toggle() { running ? stop() : start() }

    private func restart() {
        timer?.cancel()
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(1))
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.click() }
        }
        timer = source
        source.resume()
    }

    private func click() {
        var played = false
        switch mode {
        case .twoFour:
            let player = tick % 2 == 0 ? up : down
            player?.currentTime = 0
            player?.play()
            played = true
        case .clave:
            if Self.claveHits.contains(tick % 16) {
                up?.currentTime = 0
                up?.play()
                played = true
            }
        }
        if played {
            pulse = tick % 16
            if vibrate { haptics.impactOccurred() }
        } else {
            pulse = -1
        }
        tick += 1
    }

    private static func player(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }
}

/// The metronome: 2 / 4 with a pendulum, or the clave on a ring of 16 eighth notes.
struct MetronomeView: View {
    @StateObject private var engine = MetronomeEngine()

    /// the song's BPM (times the speed) when opened from the music player
    var bpm: Double
    var showsTempoControl = true
    /// below the video: smaller picture and button, the player shows the BPM
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 12 : 24) {
            HStack {
                Picker("Rhythm", selection: $engine.mode) {
                    ForEach(MetronomeEngine.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 200)
                Spacer()
                Toggle(isOn: $engine.vibrate) { Image(systemName: "iphone.radiowaves.left.and.right") }
                    .fixedSize()
                    .accessibilityLabel("Vibrate")
            }

            ZStack {
                if engine.mode == .twoFour {
                    Pendulum(tick: engine.tick, interval: engine.interval)
                } else {
                    ClaveRing(pulse: engine.pulse)
                }
            }
            .scaleEffect(compact ? 0.65 : 1)
            .frame(height: compact ? 145 : 220)

            if !compact {
                Text("\(Int(engine.bpm.rounded())) BPM")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
            }
            if showsTempoControl {
                Slider(value: $engine.bpm, in: 40...250, step: 1)
            }

            Button {
                engine.toggle()
            } label: {
                Image(systemName: engine.running ? "stop.fill" : "play.fill")
                    .font(.title)
                    .frame(width: compact ? 56 : 72, height: compact ? 56 : 72)
                    .background(Circle().fill(Palette.accent))
                    .foregroundStyle(.white)
            }
            .accessibilityLabel(engine.running ? "Stop" : "Start")
        }
        .padding()
        .onAppear {
            engine.bpm = bpm
            engine.start()
        }
        .onChange(of: bpm) { _, new in engine.bpm = new }
        .onDisappear { engine.stop() }
    }
}

private struct Pendulum: View {
    let tick: Int
    let interval: Double

    var body: some View {
        let angle: Double = tick % 2 == 0 ? 30 : -30
        VStack(spacing: 0) {
            Capsule()
                .fill(Palette.accent)
                .frame(width: 6, height: 170)
                .overlay(alignment: .top) {
                    Circle().fill(Palette.accent).frame(width: 30, height: 30).offset(y: 30)
                }
                .rotationEffect(.degrees(angle), anchor: .bottom)
                .animation(.linear(duration: interval), value: tick)
            Circle().fill(Color.secondary).frame(width: 14, height: 14)
        }
    }
}

private struct ClaveRing: View {
    let pulse: Int
    private static let hits: Set<Int> = [2, 4, 8, 11, 14]

    var body: some View {
        ZStack {
            ForEach(0..<16, id: \.self) { index in
                let isHit = Self.hits.contains(index)
                Circle()
                    .fill(index == pulse ? Palette.accent : (isHit ? Palette.accent.opacity(0.35) : Color(.tertiarySystemFill)))
                    .frame(width: isHit ? 22 : 12, height: isHit ? 22 : 12)
                    .offset(y: -90)
                    .rotationEffect(.degrees(Double(index) * 22.5))
            }
        }
    }
}
