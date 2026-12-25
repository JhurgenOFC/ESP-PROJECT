import SwiftUI
import AVFoundation

struct IntroSplashView: View {
    let onFinish: () -> Void

    @State private var scale: CGFloat = 0.25
    @State private var rotation: Double = -360
    @State private var opacity: Double = 0
    @State private var glow: Double = 0.3

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Fondo sutil rojo
            RadialGradient(
                colors: [Color.red.opacity(0.18), Color.black],
                center: .center,
                startRadius: 5,
                endRadius: 420
            )
            .ignoresSafeArea()

            Text("JhurgenX")
                .font(.system(size: 52, weight: .heavy, design: .monospaced))
                .foregroundStyle(.red)
                .shadow(color: Color.red.opacity(glow), radius: 18)
                .scaleEffect(scale)
                .rotationEffect(.degrees(rotation))
                .opacity(opacity)
        }
        .onAppear {
            playIntroSound()
            withAnimation(.easeOut(duration: 0.9)) {
                opacity = 1
            }
            withAnimation(.interpolatingSpring(stiffness: 90, damping: 12)) {
                scale = 1.0
                rotation = 0
            }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                glow = 0.9
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                onFinish()
            }
        }
    }

    private func playIntroSound() {
        guard let url = resolveIntroURL() else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            // Retener el player hasta que termine (usando un objeto estático)
            IntroAudioHolder.shared.player = player
        } catch {
            // silencioso
        }
    }

    private func resolveIntroURL() -> URL? {
        let fm = FileManager.default
        let root = Bundle.main.bundleURL
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "i", withExtension: "mp3"),
            Bundle.main.url(forResource: "i", withExtension: "mp3", subdirectory: "voice"),
            Bundle.main.url(forResource: "i", withExtension: "mp3", subdirectory: "voices"),
            root.appendingPathComponent("i.mp3"),
            root.appendingPathComponent("voice/i.mp3"),
            root.appendingPathComponent("voices/i.mp3")
        ]
        for c in candidates {
            if let url = c, fm.fileExists(atPath: url.path) { return url }
        }
        return nil
    }
}

final class IntroAudioHolder {
    static let shared = IntroAudioHolder()
    var player: AVAudioPlayer?
    private init() {}
}