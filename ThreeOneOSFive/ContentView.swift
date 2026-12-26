import SwiftUI
import UIKit
import AVFoundation
import CryptoKit
import CFNetwork

// MARK: - ERRORES
enum VexxError: LocalizedError, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self { case .message(let m): return m }
    }
    var errorDescription: String? { description }
}

// MARK: - AUDIO
@MainActor
final class VexxAudio {
    static let shared = VexxAudio()
    private var player: AVAudioPlayer?

    private func resolveAudioURL(_ name: String) -> URL? {
        let fm = FileManager.default
        let root = Bundle.main.bundleURL
        let directCandidates = [
            Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: "voice"),
            Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: "voices"),
            Bundle.main.url(forResource: name, withExtension: "mp3"),
            root.appendingPathComponent("voice/\(name).mp3"),
            root.appendingPathComponent("voices/\(name).mp3"),
            root.appendingPathComponent("\(name).mp3")
        ]
        for candidate in directCandidates { if let url = candidate, fm.fileExists(atPath: url.path) { return url } }
        if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) {
            let target = "\(name.lowercased()).mp3"
            for case let fileURL as URL in enumerator { if fileURL.lastPathComponent.lowercased() == target { return fileURL } }
        }
        return nil
    }

    func play(_ name: String) {
        guard let audioURL = resolveAudioURL(name) else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
            let audioPlayer = try AVAudioPlayer(contentsOf: audioURL)
            audioPlayer.volume = 1.0
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            self.player = audioPlayer
        } catch { return }
    }
}

// MARK: - STRINGS
private enum AimbotGuardStrings {
    private static func decode(_ bytes: [UInt8], key: UInt8) -> String {
        String(bytes: bytes.map { $0 ^ key }, encoding: .utf8) ?? ""
    }

    static var brand: String { decode([0x7D, 0x5F, 0x42, 0x45, 0x50, 0x52, 0x59, 0x6F], key: 0x37) }
    static var optionTitle: String { "AIMBOT" }
    static var packageName: String { "JhurgenX" }
    static var openFreeFire: String { decode([0x14, 0x17, 0x07, 0x1C, 0x07, 0x75, 0x13, 0x07, 0x10, 0x10, 0x75, 0x13, 0x1C, 0x07, 0x10], key: 0x55) }
    static var password: String { decode([0x01, 0x06, 0x00, 0x01, 0x02, 0x0A, 0x11], key: 0x32) }

    static var allValid: Bool {
        let items = [brand, optionTitle, packageName, openFreeFire, password]
        return !items.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }
}

// MARK: - API KEY MANAGER (Railway)
@MainActor
final class VexxAPIKeyManager: ObservableObject {
    private static let keysURL = URL(string: "https://jhurgen-key-production.up.railway.app/keys")!
    private static let keyStorage = "jhurgenx_saved_license_key"
    private static let hwidStorage = "jhurgenx_device_hwid"

    @Published var isUnlocked = false
    @Published var isChecking = false
    @Published var statusMessage = "INGRESA TU LICENCIA"

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 15
        config.allowsCellularAccess = true
        return URLSession(configuration: config)
    }()

    var deviceHWID: String {
        if let existing = UserDefaults.standard.string(forKey: Self.hwidStorage), !existing.isEmpty { return existing }
        let fresh = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: Self.hwidStorage)
        return fresh
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.keyStorage), !saved.isEmpty {
            Task { await validate(saved, silent: true) }
        }
    }

    private func sha256Hex(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func isExpired(_ expiresString: String?) -> Bool {
        guard let raw = expiresString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return false }
        let isoFormatter = ISO8601DateFormatter()
        if let expDate = isoFormatter.date(from: raw) { return Date() >= expDate }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        if let expDate = formatter.date(from: raw), let endOfDay = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: expDate) { return Date() >= endOfDay }
        return false
    }

    func submit(_ rawKey: String) {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            statusMessage = "ESCRIBE UNA KEY VÁLIDA"
            return
        }
        Task { await validate(key, silent: false) }
    }

    private func validate(_ key: String, silent: Bool) async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        if !silent { statusMessage = "VERIFICANDO LICENCIA…" }

        var request = URLRequest(url: Self.keysURL)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        let inputHash = sha256Hex(key).lowercased()

        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                isUnlocked = false; statusMessage = "ERROR SERVIDOR (\(code))"; return
            }
            struct Entry: Decodable { let hash: String; let expires: String?; let hwid: String? }
            let entries = try JSONDecoder().decode([Entry].self, from: data)
            guard let match = entries.first(where: { $0.hash.lowercased() == inputHash }) else {
                isUnlocked = false; statusMessage = "KEY INVÁLIDA O REVOCADA"; return
            }
            if isExpired(match.expires) {
                isUnlocked = false; statusMessage = "KEY EXPIRADA"; return
            }
            if let allowed = match.hwid?.trimmingCharacters(in: .whitespacesAndNewlines), !allowed.isEmpty, allowed.caseInsensitiveCompare(deviceHWID) != .orderedSame {
                isUnlocked = false; statusMessage = "KEY VINCULADA A OTRO DISPOSITIVO"; return
            }
            UserDefaults.standard.set(key, forKey: Self.keyStorage)
            isUnlocked = true; statusMessage = "ACCESO CONCEDIDO"
        } catch {
            isUnlocked = false; statusMessage = "RED: \(error.localizedDescription)"
        }
    }
}

// MARK: - INTRO SPLASH (EFECTOS FINOS)
struct IntroSplashView: View {
    let onFinish: () -> Void

    @State private var scaleX: CGFloat = 0.2
    @State private var scaleY: CGFloat = 0.2
    @State private var rotation: Double = -360
    @State private var opacity: Double = 0
    @State private var glow: Double = 0.3
    @State private var ringScale: CGFloat = 0.6
    @State private var orbitAngle: Double = 0
    @State private var scanY: CGFloat = -120

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            RadialGradient(colors: [Color.red.opacity(0.22), Color.black], center: .center, startRadius: 5, endRadius: 450)
                .ignoresSafeArea()

            // Partículas finas
            IntroParticles()

            // Anillo neón
            Circle()
                .stroke(Color.red.opacity(0.55), lineWidth: 1.5)
                .frame(width: 220, height: 220)
                .scaleEffect(ringScale)
                .blur(radius: 0.6)
                .shadow(color: .red.opacity(0.6), radius: 10)

            // Línea de escaneo
            Rectangle()
                .fill(LinearGradient(colors: [.clear, .red.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(width: 280, height: 1.2)
                .offset(y: scanY)
                .opacity(0.7)

            // Logo
            Text("JhurgenX")
                .font(.system(size: 52, weight: .heavy, design: .monospaced))
                .foregroundStyle(.red)
                .shadow(color: Color.red.opacity(glow), radius: 20)
                .scaleEffect(x: scaleX, y: scaleY)
                .rotationEffect(.degrees(rotation))
                .opacity(opacity)

            // Punto de luz orbitando
            Circle()
                .fill(Color.red)
                .frame(width: 6, height: 6)
                .shadow(color: .red, radius: 10)
                .offset(x: 110 * cos(orbitAngle), y: 110 * sin(orbitAngle))
        }
        .onAppear {
            playIntroSound()
            withAnimation(.easeOut(duration: 0.9)) { opacity = 1 }

            withAnimation(.interpolatingSpring(stiffness: 120, damping: 8)) {
                scaleX = 1.25
                scaleY = 0.75
                rotation = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                withAnimation(.interpolatingSpring(stiffness: 120, damping: 8)) {
                    scaleX = 0.85
                    scaleY = 1.2
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                withAnimation(.interpolatingSpring(stiffness: 120, damping: 10)) {
                    scaleX = 1.08
                    scaleY = 0.92
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
                withAnimation(.interpolatingSpring(stiffness: 120, damping: 12)) {
                    scaleX = 1.0
                    scaleY = 1.0
                }
            }

            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                glow = 0.95
            }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                ringScale = 1.05
            }
            withAnimation(.linear(duration: 3.2).repeatForever(autoreverses: false)) {
                orbitAngle = .pi * 2
            }
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                scanY = 120
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { onFinish() }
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
            IntroAudioHolder.shared.player = player
        } catch { }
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
        for c in candidates { if let url = c, fm.fileExists(atPath: url.path) { return url } }
        return nil
    }
}

// Partículas finas de fondo para la intro
private struct IntroParticles: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat)] = (0..<28).map { _ in
        (x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0...1), vx: CGFloat.random(in: -0.002...0.002), vy: CGFloat.random(in: -0.002...0.002), size: CGFloat.random(in: 1.2...2.6))
    }
    private let timer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()
    var body: some View {
        Canvas { ctx, size in
            for p in particles {
                let r = CGRect(x: p.x * size.width - p.size / 2, y: p.y * size.height - p.size / 2, width: p.size, height: p.size)
                ctx.fill(Path(ellipseIn: r), with: .color(.red.opacity(0.75)))
            }
        }
        .onReceive(timer) { _ in
            for i in 0..<particles.count {
                particles[i].x += particles[i].vx
                particles[i].y += particles[i].vy
                if particles[i].x < 0 || particles[i].x > 1 { particles[i].vx *= -1 }
                if particles[i].y < 0 || particles[i].y > 1 { particles[i].vy *= -1 }
            }
        }
        .ignoresSafeArea()
    }
}

final class IntroAudioHolder {
    static let shared = IntroAudioHolder()
    var player: AVAudioPlayer?
    private init() {}
}

// MARK: - LOGIN
struct VexxLoginView: View {
    @ObservedObject var manager: VexxAPIKeyManager
    @State private var inputKey = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            RedLoginBackdrop().ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()
                Text("JhurgenX")
                    .font(.system(size: 46, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.red)
                    .shadow(color: .red.opacity(0.85), radius: 10)
                    .minimumScaleFactor(0.5).lineLimit(1)
                Text("SISTEMA DE LICENCIAS")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                    .tracking(2)

                VStack(spacing: 12) {
                    TextField("Pega tu key aquí", text: $inputKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(size: 15, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .background(Color.black.opacity(0.85))
                        .overlay(Rectangle().stroke(Color.red, lineWidth: 1.5).shadow(color: .red.opacity(0.8), radius: 5))

                    Button {
                        manager.submit(inputKey)
                    } label: {
                        HStack(spacing: 8) {
                            if manager.isChecking { ProgressView().tint(.red) }
                            Text(manager.isChecking ? "VERIFICANDO…" : "VERIFICAR KEY")
                                .font(.system(size: 17, weight: .bold, design: .monospaced))
                                .foregroundStyle(.red)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Color.black.opacity(0.9))
                        .overlay(Rectangle().stroke(Color.red, lineWidth: 1.5).shadow(color: .red.opacity(0.8), radius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(inputKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.isChecking)
                }
                .padding(.horizontal, 32)

                HStack(spacing: 8) {
                    Rectangle().fill(manager.isUnlocked ? Color.green : Color.red).frame(width: 8, height: 8).shadow(color: manager.isUnlocked ? .green : .red, radius: 4)
                    Text(manager.statusMessage)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.black.opacity(0.85))
                .overlay(Rectangle().stroke(Color.red.opacity(0.8), lineWidth: 1.5).shadow(color: .red.opacity(0.6), radius: 5))
                .padding(.horizontal, 32)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct RedLoginBackdrop: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat)] = (0..<38).map { _ in
        (x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0...1), vx: CGFloat.random(in: -0.0012...0.0012), vy: CGFloat.random(in: -0.0012...0.0012), size: CGFloat.random(in: 1.8...3.4))
    }
    private let timer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()
    var body: some View {
        Canvas { context, size in
            let maxDist: CGFloat = 115
            for i in 0..<particles.count {
                let p1 = CGPoint(x: particles[i].x * size.width, y: particles[i].y * size.height)
                for j in (i + 1)..<particles.count {
                    let p2 = CGPoint(x: particles[j].x * size.width, y: particles[j].y * size.height)
                    let dist = hypot(p1.x - p2.x, p1.y - p2.y)
                    if dist < maxDist {
                        var path = Path(); path.move(to: p1); path.addLine(to: p2)
                        context.stroke(path, with: .color(Color.red.opacity((1.0 - dist / maxDist) * 0.38)), lineWidth: 0.8)
                    }
                }
                let rect = CGRect(x: p1.x - particles[i].size / 2, y: p1.y - particles[i].size / 2, width: particles[i].size, height: particles[i].size)
                context.fill(Path(ellipseIn: rect), with: .color(.red.opacity(0.85)))
            }
        }
        .onReceive(timer) { _ in
            for i in 0..<particles.count {
                particles[i].x += particles[i].vx; particles[i].y += particles[i].vy
                if particles[i].x < 0 || particles[i].x > 1 { particles[i].vx *= -1 }
                if particles[i].y < 0 || particles[i].y > 1 { particles[i].vy *= -1 }
            }
        }
    }
}

// MARK: - FONDO GENERAL
struct RedParticleBackground: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat, bright: Bool)] = (0..<42).map { i in
        (x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0...1), vx: CGFloat.random(in: -0.0012...0.0012), vy: CGFloat.random(in: -0.0012...0.0012), size: CGFloat.random(in: 2.0...3.8), bright: i % 3 == 0)
    }
    private let timer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.black, Color(red: 0.12, green: 0.0, blue: 0.0), Color.black], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                let maxDist: CGFloat = 115
                for i in 0..<particles.count {
                    let p1 = CGPoint(x: particles[i].x * size.width, y: particles[i].y * size.height)
                    for j in (i + 1)..<particles.count {
                        let p2 = CGPoint(x: particles[j].x * size.width, y: particles[j].y * size.height)
                        let dist = hypot(p1.x - p2.x, p1.y - p2.y)
                        if dist < maxDist {
                            var path = Path(); path.move(to: p1); path.addLine(to: p2)
                            context.stroke(path, with: .color(Color.red.opacity((1.0 - dist / maxDist) * 0.38)), lineWidth: 0.8)
                        }
                    }
                    let rect = CGRect(x: p1.x - particles[i].size / 2, y: p1.y - particles[i].size / 2, width: particles[i].size, height: particles[i].size)
                    let dotColor = particles[i].bright ? Color(red: 1.0, green: 0.2, blue: 0.2).opacity(0.95) : Color.red.opacity(0.85)
                    context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                }
            }
        }
        .onReceive(timer) { _ in
            for i in 0..<particles.count {
                particles[i].x += particles[i].vx; particles[i].y += particles[i].vy
                if particles[i].x < 0 || particles[i].x > 1 { particles[i].vx *= -1 }
                if particles[i].y < 0 || particles[i].y > 1 { particles[i].vy *= -1 }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}

struct GlassText: View {
    let text: String
    var size: CGFloat = 42
    @State private var phase: CGFloat = -1.0
    var body: some View {
        ZStack {
            Text(text).font(.system(size: size, weight: .black, design: .monospaced)).tracking(1.5).foregroundStyle(Color.black).offset(x: 2, y: 2)
            Text(text).font(.system(size: size, weight: .black, design: .monospaced)).tracking(1.5)
                .foregroundStyle(LinearGradient(colors: [Color(red: 1.0, green: 0.3, blue: 0.3), Color(red: 0.8, green: 0.0, blue: 0.0)], startPoint: .top, endPoint: .bottom))
            Text(text).font(.system(size: size, weight: .black, design: .monospaced)).tracking(1.5)
                .foregroundStyle(LinearGradient(gradient: Gradient(colors: [.clear, .white.opacity(0.9), .clear]), startPoint: UnitPoint(x: phase, y: 0.5), endPoint: UnitPoint(x: phase + 0.3, y: 0.5)))
                .mask(Text(text).font(.system(size: size, weight: .black, design: .monospaced)).tracking(1.5))
        }
        .shadow(color: Color.red.opacity(0.6), radius: 8).minimumScaleFactor(0.5).lineLimit(1)
        .onAppear { withAnimation(.linear(duration: 2.0).repeatForever(autoreverses: false)) { phase = 1.3 } }
    }
}

struct VexxHeader: View {
    var body: some View {
        VStack(spacing: 6) {
            GlassText(text: AimbotGuardStrings.brand, size: 46)
            HStack(spacing: 6) {
                Circle().fill(Color.green).frame(width: 6, height: 6).shadow(color: .green.opacity(0.8), radius: 4)
                Text("SOPORTADO · iOS \(UIDevice.current.systemVersion)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}

private struct HeadTargetStage: View {
    let isOn: Bool
    let isBusy: Bool
    let onToggle: () -> Void

    private var loadedImage: UIImage? {
        UIImage(named: "HeadTargetOverlay") ?? UIImage(named: "HeadTargetOverlay.png")
    }

    var body: some View {
        ZStack {
            if let uiImg = loadedImage {
                Image(uiImage: uiImg).resizable().scaledToFit().scaleEffect(x: 1.25, y: 1.0, anchor: .center)
            } else {
                Image("HeadTargetOverlay").resizable().scaledToFit().scaleEffect(x: 1.25, y: 1.0, anchor: .center)
            }

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let boxCenter = CGPoint(x: w * 0.22, y: h * 0.45)
                let boxSize = CGSize(width: max(68, w * 0.21), height: 34)
                let lineStart = CGPoint(x: boxCenter.x + boxSize.width * 0.5, y: boxCenter.y)
                let targetCenter = CGPoint(x: w * 0.54, y: h * 0.135)
                let lineEnd = CGPoint(x: w * 0.48, y: h * 0.26)

                ZStack {
                    Path { path in path.move(to: lineStart); path.addLine(to: lineEnd) }
                    .stroke(isOn ? Color.red.opacity(0.95) : Color.red.opacity(0.55), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("AIMLOCK").font(.system(size: 10, weight: .regular, design: .monospaced)).foregroundStyle(.white).tracking(3)
                        Rectangle().fill(Color.red).frame(width: 50, height: 1.5)
                    }.position(x: w * 0.84, y: h * 0.14)

                    if isOn {
                        ZStack {
                            Circle().fill(Color.red.opacity(0.15)).frame(width: w * 0.18, height: w * 0.18)
                                .overlay(Circle().stroke(Color.red.opacity(0.8), lineWidth: 1.5))
                            Rectangle().fill(Color.red.opacity(0.9)).frame(width: w * 0.22, height: 1.5)
                            Rectangle().fill(Color.red.opacity(0.9)).frame(width: 1.5, height: w * 0.22)
                            Circle().fill(Color.red).frame(width: 4, height: 4)
                            Text("AIMBOT ACTIVE").font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundStyle(.red)
                                .offset(x: -(w * 0.18 / 2) - 35, y: 0)
                        }.position(targetCenter).transition(.opacity.combined(with: .scale(scale: 0.95)))
                    }

                    Button { onToggle() } label: {
                        HStack(spacing: 5) {
                            if isBusy { ProgressView().scaleEffect(0.75).tint(.red) }
                            else { Text(isOn ? "\(AimbotGuardStrings.optionTitle) [ON]" : AimbotGuardStrings.optionTitle).font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75) }
                        }
                        .frame(width: boxSize.width, height: boxSize.height)
                        .background(isOn ? Color.red.opacity(0.32) : Color.black.opacity(0.82))
                        .overlay(Rectangle().stroke(isOn ? Color.red.opacity(0.95) : Color.red.opacity(0.6), lineWidth: 1.5))
                    }.buttonStyle(.plain).disabled(isBusy).position(boxCenter)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isOn)
        }
        .frame(maxHeight: 410)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isOn ? Color.red.opacity(0.85) : Color.red.opacity(0.35), lineWidth: 1.2))
    }
}

// MARK: - MAIN
struct ContentView: View {
    @StateObject private var apiKeyManager = VexxAPIKeyManager()
    @State private var showIntro = true
    @State private var introPlayed = false
    @State private var blocked = false

    var body: some View {
        ZStack {
            if blocked {
                Color.black.ignoresSafeArea().overlay(
                    Text("APP MODIFICADA")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(.red)
                )
            } else if showIntro && !introPlayed {
                IntroSplashView {
                    introPlayed = true
                    withAnimation(.easeInOut(duration: 0.35)) { showIntro = false }
                }
                .transition(.opacity)
                .zIndex(3)
            } else if !apiKeyManager.isUnlocked {
                VexxLoginView(manager: apiKeyManager)
                    .transition(.opacity)
            } else {
                SingleAimbotMain()
                    .preferredColorScheme(.dark)
                    .transition(.opacity)
            }
        }
        .onAppear {
            if !AimbotGuardStrings.allValid { blocked = true }
        }
    }
}

struct SingleAimbotMain: View {
    @EnvironmentObject private var store: PatchProjectStore
    @State private var isOn = false
    @State private var isBusy = false
    @State private var statusText = "LISTO"
    private let dimBorder = Color.red.opacity(0.45)
    private let cardFill = Color.black.opacity(0.68)
    private let cacheKey = "single.aimbot.project.id"

    var body: some View {
        ZStack {
            RedParticleBackground()
            VStack(spacing: 12) {
                VexxHeader().padding(.top, 10)

                HeadTargetStage(isOn: isOn, isBusy: isBusy, onToggle: { toggleAimbot() })
                    .padding(.horizontal, 22)

                Spacer(minLength: 0)

                Button { openFF() } label: {
                    Text(AimbotGuardStrings.openFreeFire).font(.system(size: 15, weight: .bold)).foregroundStyle(.red)
                        .frame(maxWidth: .infinity).padding(.vertical, 16).background(cardFill)
                        .overlay(Rectangle().stroke(dimBorder, lineWidth: 1.5))
                }.buttonStyle(.plain).disabled(isBusy).padding(.horizontal, 22)

                HStack(spacing: 10) {
                    Rectangle().fill(isOn ? Color.red : Color.black).frame(width: 9, height: 9).overlay(Rectangle().stroke(Color.red, lineWidth: 1))
                    Text(statusText).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(.white).lineLimit(2)
                    Spacer()
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 13)
                .background(cardFill).overlay(Rectangle().stroke(dimBorder, lineWidth: 1.5))
                .padding(.horizontal, 22).padding(.bottom, 8)
            }
        }.task { syncState() }
    }

    private func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    private func findItem() -> PatchLibraryItem? {
        if let raw = UserDefaults.standard.string(forKey: cacheKey), let id = UUID(uuidString: raw), let hit = store.items.first(where: { $0.id == id }) { return hit }
        let target = norm(AimbotGuardStrings.packageName)
        if let hit = store.items.first(where: { norm($0.project?.name ?? "") == target }) { UserDefaults.standard.set(hit.id.uuidString, forKey: cacheKey); return hit }
        return nil
    }

    private func syncState() { if let item = findItem(), DevicePatchService.latestReceipt(projectID: item.id) != nil { isOn = true } else { isOn = false } }
    private func waitIdle() async { for _ in 0..<80 { if !store.isBusy { break }; try? await Task.sleep(nanoseconds: 200_000_000) }; try? await Task.sleep(nanoseconds: 300_000_000) }

    private func toggleAimbot() {
        guard !isBusy else { return }
        isBusy = true; let turningOn = !isOn
        statusText = (turningOn ? "APLICANDO \(AimbotGuardStrings.optionTitle)" : "RESTAURANDO \(AimbotGuardStrings.optionTitle)").uppercased()
        Task {
            do {
                if turningOn {
                    let item = try await importOrGetPackage()
                    let project: PatchProject
                    if item.summary.schemaVersion >= 2, item.canInspectContents { project = try PatchProjectLibrary.synchronizeWorkspace(item: item) }
                    else if let base = item.project { project = base }
                    else { throw VexxError.message("parche bloqueado") }
                    await waitIdle()
                    try await Task.detached(priority: .userInitiated) { _ = try DevicePatchService.apply(project: project) }.value
                    store.reload()
                } else if let item = findItem(), let receipt = DevicePatchService.latestReceipt(projectID: item.id) {
                    await waitIdle()
                    try await Task.detached(priority: .userInitiated) { _ = try DevicePatchService.inspectRestore(receipt: receipt); try DevicePatchService.restore(receipt: receipt, allowChangedTargets: true) }.value
                    store.reload()
                }
                VexxAudio.shared.play(turningOn ? "on" : "off"); statusText = "LISTO"
            } catch { statusText = String(describing: error).uppercased() }
            syncState(); isBusy = false
        }
    }

    private func importOrGetPackage() async throws -> PatchLibraryItem {
        if let existing = findItem() { return existing }
        let pkgName = AimbotGuardStrings.packageName
        guard let url = resolve3105URL(named: pkgName) else {
            let names = available3105Files().map { $0.lastPathComponent }.sorted()
            throw VexxError.message("falta \(pkgName).3105 · ipa: \(names.isEmpty ? "vacio" : names.joined(separator: " | "))")
        }
        let data = try Data(contentsOf: url)
        for attempt in 1...4 {
            await waitIdle(); let before = Set(store.items.map(\.id))
            if store.importPackage(data: data, password: AimbotGuardStrings.password) {
                await waitIdle()
                if let fresh = store.items.first(where: { !before.contains($0.id) }) { UserDefaults.standard.set(fresh.id.uuidString, forKey: cacheKey); return fresh }
                if let existing = findItem() { return existing }
            }
            try? await Task.sleep(nanoseconds: UInt64(attempt) * 400_000_000)
        }
        throw VexxError.message("import fallo")
    }

    private func resolve3105URL(named name: String) -> URL? {
        let fm = FileManager.default
        let root = Bundle.main.bundleURL
        let candidates: [URL?] = [
            Bundle.main.url(forResource: name, withExtension: "3105", subdirectory: "patches"),
            Bundle.main.url(forResource: name, withExtension: "3105"),
            root.appendingPathComponent("patches/\(name).3105"),
            root.appendingPathComponent("\(name).3105")
        ]
        for c in candidates {
            if let url = c, fm.fileExists(atPath: url.path) { return url }
        }
        return available3105Files().first(where: { $0.lastPathComponent.lowercased() == "\(name.lowercased()).3105" })
    }

    private func available3105Files() -> [URL] {
        let fm = FileManager.default
        let root = Bundle.main.bundleURL
        var raw: [URL] = []
        let dirs = [root, root.appendingPathComponent("patches"), root.appendingPathComponent("Frameworks")]
        for dir in dirs {
            if let list = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                raw += list.filter { $0.pathExtension.lowercased() == "3105" }
            }
        }
        if let extra = Bundle.main.urls(forResourcesWithExtension: "3105", subdirectory: "patches") { raw += extra }
        if let extra = Bundle.main.urls(forResourcesWithExtension: "3105", subdirectory: nil) { raw += extra }
        var seen = Set<String>(); var out: [URL] = []
        for url in raw where seen.insert(url.lastPathComponent.lowercased()).inserted { out.append(url) }
        return out
    }

    private func openFF() {
        let schemes = ["com.dts.freefireth://", "freefire://", "freefiremax://"]
        func attempt(_ i: Int) { guard i < schemes.count, let url = URL(string: schemes[i]) else { return }; UIApplication.shared.open(url, options: [:]) { ok in if !ok { attempt(i + 1) } } }
        attempt(0)
    }
}