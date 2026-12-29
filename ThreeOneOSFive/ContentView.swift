import SwiftUI
import UIKit
import AVFoundation
import CryptoKit
import CFNetwork

enum VexxError: LocalizedError, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self { case .message(let m): return m }
    }
    var errorDescription: String? { description }
}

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

private enum AimbotGuardStrings {
    private static func decode(_ bytes: [UInt8], key: UInt8) -> String {
        String(bytes: bytes.map { $0 ^ key }, encoding: .utf8) ?? ""
    }

    static var brand: String { decode([0x7D, 0x5F, 0x42, 0x45, 0x50, 0x52, 0x59, 0x6F], key: 0x37) }
    static var optionTitle: String { "AIMBOT" }
    static var packageName: String { "JhurgenX" }
    static var openFreeFire: String { decode([0x14, 0x17, 0x07, 0x1C, 0x07, 0x75, 0x13, 0x07, 0x10, 0x10, 0x75, 0x13, 0x1C, 0x07, 0x10], key: 0x55) }
    static var password: String { decode([0x01, 0x06, 0x00, 0x01, 0x02, 0x0A, 0x11], key: 0x32) }
    static var telegramLabel: String { decode([0x6E, 0x7F, 0x76, 0x7F, 0x7D, 0x68, 0x7B, 0x77], key: 0x3A) }
    static var telegramURL: String {
        let a: [UInt8] = [0x32, 0x33, 0x33, 0x34, 0x2C, 0x70, 0x70]
        let b: [UInt8] = [0x2E, 0x74, 0x34, 0x74, 0x6D, 0x74, 0x2E, 0x3A, 0x30, 0x3E, 0x33, 0x1B, 0x30, 0x2F, 0x3C]
        let d: ([UInt8]) -> String = { String(bytes: $0.map { $0 ^ 0x5F }, encoding: .utf8) ?? "" }
        return d(a) + d(b)
    }

    static var allValid: Bool {
        let items = [brand, optionTitle, packageName, openFreeFire, password, telegramLabel, telegramURL]
        return !items.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }
}

enum AimbotSupport {
    static var isSupported: Bool {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major >= 16 && major <= 27
    }
}

// MARK: - API KEY MANAGER (LOGIN)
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

private struct TelegramPlaneIcon: View {
    var color: Color = .white
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width; let h = geo.size.height
            Path { p in
                p.move(to: CGPoint(x: w * 0.92, y: h * 0.14)); p.addLine(to: CGPoint(x: w * 0.10, y: h * 0.46))
                p.addLine(to: CGPoint(x: w * 0.36, y: h * 0.56)); p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.28))
                p.addLine(to: CGPoint(x: w * 0.45, y: h * 0.63)); p.addLine(to: CGPoint(x: w * 0.44, y: h * 0.86))
                p.addLine(to: CGPoint(x: w * 0.57, y: h * 0.72)); p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.88))
                p.closeSubpath()
            }.fill(color)
        }
    }
}

// MARK: - MARCO CON LUZ CIRCULAR INFINITA
struct AnimatedGlowBorder: View {
    var cornerRadius: CGFloat = 16
    var lineWidth: CGFloat = 1.6
    var active: Bool

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = (t * 0.9).truncatingRemainder(dividingBy: 360)
            let start = UnitPoint(x: 0.5 + cos(angle) * 0.7, y: 0.5 + sin(angle) * 0.7)
            let end = UnitPoint(x: 0.5 - cos(angle) * 0.7, y: 0.5 - sin(angle) * 0.7)

            let grad = LinearGradient(
                colors: active
                    ? [.clear, .white.opacity(0.95), .white.opacity(0.25), .clear]
                    : [.clear, .white.opacity(0.35), .clear],
                startPoint: start,
                endPoint: end
            )
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(grad, lineWidth: active ? lineWidth : lineWidth * 0.7)
                .shadow(color: .white.opacity(active ? 0.55 : 0.2), radius: active ? 8 : 4)
        }
    }
}

// MARK: - FONDO CON PARTÍCULAS SOLO AFUERA
struct RedParticleBackground: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat, bright: Bool)] = (0..<42).map { i in
        (x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0...1), vx: CGFloat.random(in: -0.0012...0.0012), vy: CGFloat.random(in: -0.0012...0.0012), size: CGFloat.random(in: 1.6...3.0), bright: i % 3 == 0)
    }
    private let timer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Canvas { context, size in
                let maxDist: CGFloat = 115
                let inner = CGRect(x: size.width * 0.055, y: size.height * 0.16, width: size.width * 0.89, height: size.height * 0.56)
                func outside(_ p: CGPoint) -> Bool { !inner.contains(p) }

                for i in 0..<particles.count {
                    let p1 = CGPoint(x: particles[i].x * size.width, y: particles[i].y * size.height)
                    for j in (i + 1)..<particles.count {
                        let p2 = CGPoint(x: particles[j].x * size.width, y: particles[j].y * size.height)
                        let dist = hypot(p1.x - p2.x, p1.y - p2.y)
                        if dist < maxDist && outside(p1) && outside(p2) {
                            var path = Path(); path.move(to: p1); path.addLine(to: p2)
                            context.stroke(path, with: .color(Color.white.opacity((1.0 - dist / maxDist) * 0.22)), lineWidth: 0.6)
                        }
                    }
                    if outside(p1) {
                        let rect = CGRect(x: p1.x - particles[i].size / 2, y: p1.y - particles[i].size / 2, width: particles[i].size, height: particles[i].size)
                        let dotColor = particles[i].bright ? Color.white.opacity(0.90) : Color.white.opacity(0.55)
                        context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                    }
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
            Text(text).font(.system(size: size, weight: .ultraLight)).tracking(2.2).foregroundStyle(Color.black).offset(x: 1.5, y: 1.5)
            Text(text).font(.system(size: size, weight: .ultraLight)).tracking(2.2)
                .foregroundStyle(LinearGradient(colors: [Color.white, Color.white.opacity(0.65)], startPoint: .top, endPoint: .bottom))
            Text(text).font(.system(size: size, weight: .ultraLight)).tracking(2.2)
                .foregroundStyle(LinearGradient(gradient: Gradient(colors: [.clear, .white.opacity(0.85), .clear]), startPoint: UnitPoint(x: phase, y: 0.5), endPoint: UnitPoint(x: phase + 0.3, y: 0.5)))
                .mask(Text(text).font(.system(size: size, weight: .ultraLight)).tracking(2.2))
        }
        .shadow(color: Color.white.opacity(0.30), radius: 8).minimumScaleFactor(0.5).lineLimit(1)
        .onAppear { withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) { phase = 1.3 } }
    }
}

struct VexxHeader: View {
    var body: some View {
        VStack(spacing: 6) {
            GlassText(text: AimbotGuardStrings.brand, size: 46)
            HStack(spacing: 6) {
                Circle().fill(Color.white).frame(width: 5, height: 5).shadow(color: .white.opacity(0.7), radius: 3)
                Text("SOPORTADO · iOS \(UIDevice.current.systemVersion)")
                    .font(.system(size: 10, weight: .light))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}

// MARK: - LOGIN VIEW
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
                    .font(.system(size: 46, weight: .ultraLight))
                    .tracking(2)
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.45), radius: 10)
                    .minimumScaleFactor(0.5).lineLimit(1)
                Text("SISTEMA DE LICENCIAS")
                    .font(.system(size: 11, weight: .light))
                    .foregroundStyle(.white.opacity(0.65))
                    .tracking(2)

                VStack(spacing: 12) {
                    TextField("Pega tu key aquí", text: $inputKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .background(Color.black.opacity(0.85))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.85), lineWidth: 1.0).shadow(color: .white.opacity(0.35), radius: 4))

                    Button {
                        manager.submit(inputKey)
                    } label: {
                        HStack(spacing: 8) {
                            if manager.isChecking { ProgressView().tint(.white) }
                            Text(manager.isChecking ? "VERIFICANDO…" : "VERIFICAR KEY")
                                .font(.system(size: 16, weight: .medium))
                                .tracking(1.2)
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Color.black.opacity(0.9))
                        .overlay(Rectangle().stroke(Color.white.opacity(0.85), lineWidth: 1.0).shadow(color: .white.opacity(0.35), radius: 6))
                    }
                    .buttonStyle(.plain)
                    .disabled(inputKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.isChecking)
                }
                .padding(.horizontal, 32)

                HStack(spacing: 8) {
                    Rectangle().fill(manager.isUnlocked ? Color.white : Color.gray).frame(width: 6, height: 6).shadow(color: manager.isUnlocked ? .white : .gray, radius: 3)
                    Text(manager.statusMessage)
                        .font(.system(size: 11, weight: .light))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                        .lineLimit(3)
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.black.opacity(0.85))
                .overlay(Rectangle().stroke(Color.white.opacity(0.65), lineWidth: 1.0).shadow(color: .white.opacity(0.3), radius: 4))
                .padding(.horizontal, 32)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct RedLoginBackdrop: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat)] = (0..<38).map { _ in
        (x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0...1), vx: CGFloat.random(in: -0.0012...0.0012), vy: CGFloat.random(in: -0.0012...0.0012), size: CGFloat.random(in: 1.4...2.8))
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
                        context.stroke(path, with: .color(Color.white.opacity((1.0 - dist / maxDist) * 0.22)), lineWidth: 0.6)
                    }
                }
                let rect = CGRect(x: p1.x - particles[i].size / 2, y: p1.y - particles[i].size / 2, width: particles[i].size, height: particles[i].size)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.55)))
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

// MARK: - BOTONES CON DISEÑO TECH (ESQUINAS CORTADAS)
struct TechButtonShape: Shape {
    var cut: CGFloat = 10
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
        p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
        p.closeSubpath()
        return p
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
            Color.black

            if let uiImg = loadedImage {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(x: 1.42, y: 1.16, anchor: .center)
            } else {
                Image("HeadTargetOverlay")
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(x: 1.42, y: 1.16, anchor: .center)
            }

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                let centerX = w * 0.58
                let centerY = h * 0.25
                let halfW = w * 0.10
                let halfH = h * 0.075
                let arm: CGFloat = 0.032
                let lw: CGFloat = 2.6
                let bracketWhite = Color.white

                ZStack {
                    // Línea corta desde el cuadro AIMBOT hacia el corchete inferior izquierdo
                    let boxCenter = CGPoint(x: w * 0.22, y: h * 0.45)
                    let boxSize = CGSize(width: max(74, w * 0.24), height: 34)
                    let lineStart = CGPoint(x: boxCenter.x + boxSize.width * 0.5, y: boxCenter.y)
                    let lineEnd = CGPoint(x: centerX - halfW - 4, y: centerY + halfH + 4)

                    Path { path in path.move(to: lineStart); path.addLine(to: lineEnd) }
                        .stroke(isOn ? Color.white.opacity(0.85) : Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

                    // AIMLOCK arriba a la derecha (sin chocar con AIMBOT ACTIVE)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("AIMLOCK")
                            .font(.system(size: 10, weight: .medium))
                            .tracking(3)
                            .foregroundStyle(.white.opacity(0.95))
                        Rectangle().fill(Color.white.opacity(0.85)).frame(width: 52, height: 1.2)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 18)
                    .padding(.top, 14)
                    .frame(maxHeight: .infinity, alignment: .top)

                    if isOn {
                        Text("AIMBOT ACTIVE")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(1.8)
                            .foregroundStyle(bracketWhite)
                            .position(x: centerX, y: centerY - halfH - 14)

                        let leftX = centerX - halfW
                        let rightX = centerX + halfW
                        let topY = centerY - halfH
                        let bottomY = centerY + halfH

                        // Superior Izquierdo
                        Path { p in
                            p.move(to: CGPoint(x: leftX, y: topY + h * arm))
                            p.addLine(to: CGPoint(x: leftX, y: topY))
                            p.addLine(to: CGPoint(x: leftX + w * arm, y: topY))
                        }.stroke(bracketWhite, lineWidth: lw)

                        // Superior Derecho
                        Path { p in
                            p.move(to: CGPoint(x: rightX, y: topY + h * arm))
                            p.addLine(to: CGPoint(x: rightX, y: topY))
                            p.addLine(to: CGPoint(x: rightX - w * arm, y: topY))
                        }.stroke(bracketWhite, lineWidth: lw)

                        // Inferior Izquierdo
                        Path { p in
                            p.move(to: CGPoint(x: leftX, y: bottomY - h * arm))
                            p.addLine(to: CGPoint(x: leftX, y: bottomY))
                            p.addLine(to: CGPoint(x: leftX + w * arm, y: bottomY))
                        }.stroke(bracketWhite, lineWidth: lw)

                        // Inferior Derecho
                        Path { p in
                            p.move(to: CGPoint(x: rightX, y: bottomY - h * arm))
                            p.addLine(to: CGPoint(x: rightX, y: bottomY))
                            p.addLine(to: CGPoint(x: rightX - w * arm, y: bottomY))
                        }.stroke(bracketWhite, lineWidth: lw)
                    }

                    Button { onToggle() } label: {
                        HStack(spacing: 5) {
                            if isBusy { ProgressView().scaleEffect(0.75).tint(.white) }
                            else { Text(isOn ? "\(AimbotGuardStrings.optionTitle) [ON]" : AimbotGuardStrings.optionTitle).font(.system(size: 11, weight: .medium)).tracking(1.4).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75) }
                        }
                        .frame(width: boxSize.width, height: boxSize.height)
                        .background(isOn ? Color.white.opacity(0.22) : Color.black.opacity(0.82))
                        .overlay(Rectangle().stroke(isOn ? Color.white.opacity(0.95) : Color.white.opacity(0.55), lineWidth: 1.1))
                    }.buttonStyle(.plain).disabled(isBusy).position(boxCenter)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isOn)
        }
        .frame(maxHeight: 440)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            AnimatedGlowBorder(cornerRadius: 16, lineWidth: 1.6, active: isOn)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.15), lineWidth: 0.8)
        )
    }
}

struct ContentView: View {
    @StateObject private var apiKeyManager = VexxAPIKeyManager()
    @State private var blocked = false
    @State private var showIntro = !UserDefaults.standard.bool(forKey: "introShown")

    var body: some View {
        ZStack {
            if blocked {
                Color.black.ignoresSafeArea().overlay(Text("APP MODIFICADA").font(.system(size: 15, weight: .medium)).foregroundStyle(.white))
            } else if showIntro {
                IntroSplashView {
                    UserDefaults.standard.set(true, forKey: "introShown")
                    withAnimation(.easeInOut(duration: 0.35)) { showIntro = false }
                }
                .transition(.opacity)
                .zIndex(3)
            } else if !apiKeyManager.isUnlocked {
                VexxLoginView(manager: apiKeyManager)
                    .transition(.opacity)
            } else {
                SingleAimbotMain().preferredColorScheme(.dark)
                    .transition(.opacity)
            }
        }
        .onAppear { if !AimbotGuardStrings.allValid { blocked = true } }
    }
}

struct SingleAimbotMain: View {
    @EnvironmentObject private var store: PatchProjectStore
    @State private var isOn = false
    @State private var isBusy = false
    @State private var statusText = "LISTO"
    private let dimBorder = Color.white.opacity(0.35)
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
                    HStack(spacing: 10) {
                        Circle().fill(Color.white).frame(width: 5, height: 5)
                        Text(AimbotGuardStrings.openFreeFire)
                            .font(.system(size: 14, weight: .light))
                            .tracking(1.5)
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(cardFill)
                    .overlay(TechButtonShape(cut: 10).stroke(dimBorder, lineWidth: 1.0))
                    .clipShape(TechButtonShape(cut: 10))
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .padding(.horizontal, 22)

                HStack(spacing: 10) {
                    Rectangle().fill(isOn ? Color.white : Color.black).frame(width: 7, height: 7).overlay(Rectangle().stroke(Color.white.opacity(0.8), lineWidth: 0.8))
                    Text(statusText).font(.system(size: 11, weight: .light)).tracking(1.2).foregroundStyle(.white).lineLimit(2)
                    Spacer()
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 13)
                .background(cardFill)
                .overlay(TechButtonShape(cut: 8).stroke(dimBorder, lineWidth: 1.0))
                .clipShape(TechButtonShape(cut: 8))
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
            let falta = String(bytes: [0x17, 0x1A, 0x13, 0x0E, 0x1A].map { $0 ^ 0x7A }, encoding: .utf8) ?? ""
            let ext = String(bytes: [0x49, 0x4A, 0x4B, 0x4A].map { $0 ^ 0x7A }, encoding: .utf8) ?? ""
            let ipa = String(bytes: [0x12, 0x0F, 0x1A, 0x73].map { $0 ^ 0x7A }, encoding: .utf8) ?? ""
            let vacio = String(bytes: [0x0D, 0x1A, 0x18, 0x12, 0x1A].map { $0 ^ 0x7A }, encoding: .utf8) ?? ""
            let sep = String(bytes: [0x7B].map { $0 ^ 0x7A }, encoding: .utf8) ?? " | "
            throw VexxError.message("\(falta) \(pkgName)\(ext) · \(ipa): \(names.isEmpty ? vacio : names.joined(separator: sep))")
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
        let target = "\(name.lowercased()).3105"
        let candidates: [URL?] = [
            Bundle.main.url(forResource: name, withExtension: "3105", subdirectory: "Patches"),
            Bundle.main.url(forResource: name, withExtension: "3105", subdirectory: "patches"),
            Bundle.main.url(forResource: name, withExtension: "3105"),
            root.appendingPathComponent("Patches/\(name).3105"),
            root.appendingPathComponent("patches/\(name).3105"),
            root.appendingPathComponent("\(name).3105")
        ]
        for c in candidates {
            if let url = c, fm.fileExists(atPath: url.path) { return url }
        }
        if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let fileURL as URL in enumerator {
                if fileURL.lastPathComponent.lowercased() == target { return fileURL }
            }
        }
        return nil
    }

    private func available3105Files() -> [URL] {
        let fm = FileManager.default
        let root = Bundle.main.bundleURL
        var raw: [URL] = []
        if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let fileURL as URL in enumerator {
                if fileURL.pathExtension.lowercased() == "3105" { raw.append(fileURL) }
            }
        }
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

// MARK: - INTRO SPLASH
struct IntroSplashView: View {
    let onFinish: () -> Void

    @State private var scaleX: CGFloat = 0.2
    @State private var scaleY: CGFloat = 0.2
    @State private var rotation: Double = -360
    @State private var opacity: Double = 0
    @State private var glow: Double = 0.3

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            RadialGradient(colors: [Color.white.opacity(0.08), Color.black], center: .center, startRadius: 5, endRadius: 420)
                .ignoresSafeArea()

            Text("JhurgenX")
                .font(.system(size: 52, weight: .ultraLight))
                .tracking(2)
                .foregroundStyle(.white)
                .shadow(color: Color.white.opacity(glow), radius: 18)
                .scaleEffect(x: scaleX, y: scaleY)
                .rotationEffect(.degrees(rotation))
                .opacity(opacity)
        }
        .onAppear {
            playIntroSound()
            withAnimation(.easeOut(duration: 0.5)) { opacity = 1 }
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
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = 0.9 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { onFinish() }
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

final class IntroAudioHolder {
    static let shared = IntroAudioHolder()
    var player: AVAudioPlayer?
    private init() {}
}