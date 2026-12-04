import SwiftUI
import UIKit
import CryptoKit
import CFNetwork

enum AppIntegrityGuard {
    private static func decode(_ bytes: [UInt8], key: UInt8) -> String {
        String(bytes: bytes.map { $0 ^ key }, encoding: .utf8) ?? ""
    }

    // "JhurgenX"
    static var brandTitle: String {
        let decoded = decode([0x7D, 0x5F, 0x42, 0x45, 0x50, 0x52, 0x59, 0x6F], key: 0x37)
        return decoded.isEmpty ? "JhurgenX" : decoded
    }

    // "TELEGRAM"
    static var telegramLabel: String {
        let decoded = decode([0x6E, 0x7F, 0x76, 0x7F, 0x7D, 0x68, 0x7B, 0x77], key: 0x3A)
        return decoded.isEmpty ? "TELEGRAM" : decoded
    }

    // "https://t.me/Jhurgen_gtc" (key: 0x46)
    static var telegramURL: String {
        let decoded = decode([
            0x2E, 0x32, 0x32, 0x36, 0x35, 0x7C, 0x69, 0x69, 0x32, 0x68, 0x2B, 0x23, 0x69, 0x0C, 0x2E, 0x33,
            0x34, 0x21, 0x23, 0x28, 0x19, 0x21, 0x32, 0x25
        ], key: 0x46)
        return decoded.isEmpty ? "https://t.me/Jhurgen_gtc" : decoded
    }

    static var isSupportedVersion: Bool {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major >= 16 && major <= 27
    }

    static var supportBadgeText: String {
        isSupportedVersion
            ? "SOPORTADO · iOS \(UIDevice.current.systemVersion)"
            : "NO SOPORTADO · iOS \(UIDevice.current.systemVersion)"
    }

    static func verifyOrBlock() {
        guard let execPath = Bundle.main.executablePath,
              FileManager.default.fileExists(atPath: execPath),
              let attrs = try? FileManager.default.attributesOfItem(atPath: execPath),
              let fileSize = attrs[.size] as? NSNumber,
              fileSize.intValue > 100_000,
              let data = try? Data(contentsOf: URL(fileURLWithPath: execPath)),
              data.count >= 4 else {
            presentTamperedAlertAndExit()
            return
        }

        let b0 = data[0], b1 = data[1], b2 = data[2], b3 = data[3]
        let isMachO64 = (b0 == 0xCF && b1 == 0xFA && b2 == 0xED && b3 == 0xFE) ||
                        (b0 == 0xFE && b1 == 0xED && b2 == 0xFA && b3 == 0xCF)
        let isFatMachO = (b0 == 0xCA && b1 == 0xFE && b2 == 0xBA && b3 == 0xBE) ||
                         (b0 == 0xBE && b1 == 0xBA && b2 == 0xFE && b3 == 0xCA)
        let isMachO32 = (b0 == 0xCE && b1 == 0xFA && b2 == 0xED && b3 == 0xFE) ||
                        (b0 == 0xFE && b1 == 0xED && b2 == 0xFA && b3 == 0xCE)

        guard (isMachO64 || isFatMachO || isMachO32), !brandTitle.isEmpty else {
            presentTamperedAlertAndExit()
            return
        }
    }

    private static func presentTamperedAlertAndExit() {
        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "Error de integridad",
                message: "Binario alterado o corrupto. Ejecución bloqueada.",
                preferredStyle: .alert
            )

            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
                  let rootVC = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? scene.windows.first?.rootViewController else {
                exit(0)
            }

            var presenter = rootVC
            while let presented = presenter.presentedViewController {
                presenter = presented
            }

            presenter.present(alert, animated: true) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    exit(0)
                }
            }
        }
    }
}

private struct LoginTelegramPlaneIcon: View {
    var color: Color = .black

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { p in
                p.move(to: CGPoint(x: w * 0.92, y: h * 0.14))
                p.addLine(to: CGPoint(x: w * 0.10, y: h * 0.46))
                p.addLine(to: CGPoint(x: w * 0.36, y: h * 0.56))
                p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.28))
                p.addLine(to: CGPoint(x: w * 0.45, y: h * 0.63))
                p.addLine(to: CGPoint(x: w * 0.44, y: h * 0.86))
                p.addLine(to: CGPoint(x: w * 0.57, y: h * 0.72))
                p.addLine(to: CGPoint(x: w * 0.78, y: h * 0.88))
                p.closeSubpath()
            }
            .fill(color)
        }
    }
}

@main
struct ThreeOneOSFiveApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var apiKeyManager = APIKeyManager()
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var fileOperationCoordinator = FileOperationCoordinator()
    @StateObject private var patchStore = PatchProjectStore()
    @StateObject private var repositoryStore = PackageRepositoryStore()
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @Environment(\.scenePhase) private var scenePhase

    init() {
        setupLogCapture()
        log("app: \(AppIntegrityGuard.brandTitle) launching — iOS \(AppInfo.osVersion) (\(AppInfo.osBuild)) \(AppInfo.machineName)")
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: languageCode) ?? .english
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if apiKeyManager.isUnlocked {
                    ContentView()
                } else {
                    APIKeyLoginView(manager: apiKeyManager)
                }
            }
            .environmentObject(apiKeyManager)
            .environmentObject(appState)
            .environmentObject(patchDraftCoordinator)
            .environmentObject(fileOperationCoordinator)
            .environmentObject(patchStore)
            .environmentObject(repositoryStore)
            .environment(\.appLanguage, language)
            .environment(\.locale, language.locale)
            .onAppear {
                AppIntegrityGuard.verifyOrBlock()
                apiKeyManager.validateSavedKeyOnLaunch()
                appState.detectSupport()
            }
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                AppIntegrityGuard.verifyOrBlock()
                appState.detectSupport()
            }
            .onOpenURL { url in
                patchDraftCoordinator.presentImport(url)
            }
            .preferredColorScheme(.light)
        }
    }
}

private struct RemoteKeyEntry: Decodable {
    let hash: String?
    let key: String?
    let expires: String?
    let hwid: String?
    let revoked: Bool?
    let active: Bool?
}

private struct RemoteKeysEnvelope: Decodable {
    let keys: [RemoteKeyEntry]?
    let data: [RemoteKeyEntry]?
}

@MainActor
final class APIKeyManager: ObservableObject {
    // "https://jhurgen-xkeyss.netlify.app/keys.json" (xorKey: 0x5A)
    private static var decodedKeysURL: String {
        let xorKey: UInt8 = 0x5A
        let bytes: [UInt8] = [
            0x32, 0x2E, 0x2E, 0x2A, 0x29, 0x60, 0x75, 0x75,
            0x30, 0x32, 0x2F, 0x28, 0x3D, 0x3F, 0x34, 0x77,
            0x22, 0x31, 0x3F, 0x23, 0x29, 0x29, 0x74, 0x34,
            0x3F, 0x2E, 0x36, 0x33, 0x3C, 0x23, 0x74, 0x3B,
            0x2A, 0x2A, 0x75, 0x31, 0x3F, 0x23, 0x29, 0x74,
            0x30, 0x29, 0x35, 0x34
        ]
        return String(bytes: bytes.map { $0 ^ xorKey }, encoding: .utf8) ?? ""
    }

    @Published var isUnlocked = false
    @Published var isChecking = false
    @Published var statusMessage = "INGRESA TU LICENCIA"
    @Published var savedKey: String = ""

    private let keyStorage = "jhurgenx_saved_license_key"
    private let hwidStorage = "jhurgenx_device_hwid"

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        config.allowsCellularAccess = true
        config.allowsExpensiveNetworkAccess = true
        config.allowsConstrainedNetworkAccess = true
        return URLSession(configuration: config)
    }()

    var deviceHWID: String {
        if let existing = UserDefaults.standard.string(forKey: hwidStorage), !existing.isEmpty {
            return existing
        }
        let fresh = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: hwidStorage)
        return fresh
    }

    init() {
        self.savedKey = UserDefaults.standard.string(forKey: keyStorage) ?? ""
    }

    private func isProxyOrSnifferActive() -> Bool {
        guard let proxySettings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else {
            return false
        }
        if let httpEnable = proxySettings[kCFNetworkProxiesHTTPEnable as String] as? Int, httpEnable == 1 {
            return true
        }
        if let httpProxy = proxySettings[kCFNetworkProxiesHTTPProxy as String] as? String, !httpProxy.isEmpty {
            return true
        }
        if let scoped = proxySettings["__SCOPED__"] as? [String: Any] {
            for key in scoped.keys {
                let lower = key.lowercased()
                if lower.contains("tap") || lower.contains("tun") || lower.contains("ppp") || lower.contains("ipsec") || lower.contains("utun") {
                    return true
                }
            }
        }
        return false
    }

    func validateSavedKeyOnLaunch() {
        let trimmed = savedKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isUnlocked = false
            return
        }
        verify(key: trimmed, silent: true)
    }

    private func sha256Hex(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func isExpired(_ expiresString: String?) -> Bool {
        guard let raw = expiresString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return false
        }

        let now = Date()

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFormatter.date(from: raw) {
            return now >= d
        }

        let isoNoFrac = ISO8601DateFormatter()
        isoNoFrac.formatOptions = [.withInternetDateTime]
        if let d = isoNoFrac.date(from: raw) {
            return now >= d
        }

        let localDateTime = DateFormatter()
        localDateTime.locale = Locale(identifier: "en_US_POSIX")
        localDateTime.timeZone = TimeZone.current
        localDateTime.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        if let d = localDateTime.date(from: raw) {
            return now >= d
        }

        let localShortDateTime = DateFormatter()
        localShortDateTime.locale = Locale(identifier: "en_US_POSIX")
        localShortDateTime.timeZone = TimeZone.current
        localShortDateTime.dateFormat = "yyyy-MM-dd'T'HH:mm"
        if let d = localShortDateTime.date(from: raw) {
            return now >= d
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        guard let expDate = formatter.date(from: raw),
              let endOfDay = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: expDate) else {
            return false
        }
        return now >= endOfDay
    }

    private func matchesEntry(_ entry: RemoteKeyEntry, rawKey: String, inputHash: String) -> Bool {
        if entry.revoked == true || entry.active == false {
            return false
        }
        if let h = entry.hash?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !h.isEmpty, h == inputHash {
            return true
        }
        if let k = entry.key?.trimmingCharacters(in: .whitespacesAndNewlines),
           !k.isEmpty, k == rawKey {
            return true
        }
        return false
    }

    private func evaluateEntry(expires: String?, hwid: String?, key: String, silent: Bool) -> Bool {
        if isExpired(expires) {
            if silent {
                UserDefaults.standard.removeObject(forKey: keyStorage)
                savedKey = ""
            }
            isUnlocked = false
            statusMessage = "KEY EXPIRADA"
            return false
        }

        if let allowedHwid = hwid?.trimmingCharacters(in: .whitespacesAndNewlines),
           !allowedHwid.isEmpty,
           allowedHwid.caseInsensitiveCompare(deviceHWID) != .orderedSame {
            if silent {
                UserDefaults.standard.removeObject(forKey: keyStorage)
                savedKey = ""
            }
            isUnlocked = false
            statusMessage = "KEY VINCULADA A OTRO DISPOSITIVO"
            return false
        }

        UserDefaults.standard.set(key, forKey: keyStorage)
        savedKey = key
        statusMessage = "ACCESO CONCEDIDO"
        isUnlocked = true
        return true
    }

    func verify(key rawKey: String, silent: Bool = false) {
        if isProxyOrSnifferActive() {
            isUnlocked = false
            statusMessage = "DESACTIVA PROXY / VPN PARA CONTINUAR"
            return
        }

        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            statusMessage = "ESCRIBE UNA KEY VÁLIDA"
            return
        }

        let cacheBuster = Int(Date().timeIntervalSince1970)
        guard let url = URL(string: "\(Self.decodedKeysURL)?t=\(cacheBuster)") else {
            statusMessage = "URL INVÁLIDA"
            return
        }

        isChecking = true
        if !silent {
            statusMessage = "VERIFICANDO LICENCIA…"
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15

        let inputHash = sha256Hex(key).lowercased()

        Task {
            defer { self.isChecking = false }
            do {
                let (data, response) = try await self.session.data(for: request)
                let httpCode = (response as? HTTPURLResponse)?.statusCode ?? 0

                guard (200..<300).contains(httpCode) else {
                    self.isUnlocked = false
                    self.statusMessage = "ERROR SERVIDOR (\(httpCode))"
                    return
                }

                let decoder = JSONDecoder()

                if let entries = try? decoder.decode([RemoteKeyEntry].self, from: data) {
                    guard let match = entries.first(where: {
                        self.matchesEntry($0, rawKey: key, inputHash: inputHash)
                    }) else {
                        if silent {
                            UserDefaults.standard.removeObject(forKey: self.keyStorage)
                            self.savedKey = ""
                        }
                        self.isUnlocked = false
                        self.statusMessage = "KEY INVÁLIDA O REVOCADA"
                        return
                    }
                    _ = self.evaluateEntry(expires: match.expires, hwid: match.hwid, key: key, silent: silent)
                    return
                }

                if let envelope = try? decoder.decode(RemoteKeysEnvelope.self, from: data) {
                    let list = envelope.keys ?? envelope.data ?? []
                    if !list.isEmpty {
                        guard let match = list.first(where: {
                            self.matchesEntry($0, rawKey: key, inputHash: inputHash)
                        }) else {
                            if silent {
                                UserDefaults.standard.removeObject(forKey: self.keyStorage)
                                self.savedKey = ""
                            }
                            self.isUnlocked = false
                            self.statusMessage = "KEY INVÁLIDA O REVOCADA"
                            return
                        }
                        _ = self.evaluateEntry(expires: match.expires, hwid: match.hwid, key: key, silent: silent)
                        return
                    }
                }

                if silent {
                    UserDefaults.standard.removeObject(forKey: self.keyStorage)
                    self.savedKey = ""
                }
                self.isUnlocked = false
                self.statusMessage = "KEY INVÁLIDA O REVOCADA"
            } catch {
                self.isUnlocked = false
                self.statusMessage = "RED: \(error.localizedDescription)"
            }
        }
    }

    func logout() {
        UserDefaults.standard.removeObject(forKey: keyStorage)
        savedKey = ""
        isUnlocked = false
        statusMessage = "SESIÓN CERRADA"
    }
}

struct APIKeyLoginView: View {
    @ObservedObject var manager: APIKeyManager
    @State private var inputKey = ""

    private let dimBorder = Color.black.opacity(0.45)
    private let activeBorder = Color.black.opacity(0.85)
    private let cardFill = Color.white.opacity(0.55)

    var body: some View {
        ZStack {
            LoginInvertedParticleBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()

                VStack(spacing: 6) {
                    Text(AppIntegrityGuard.brandTitle)
                        .font(.system(size: 46, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(.black)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)

                    Text(AppIntegrityGuard.supportBadgeText)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(AppIntegrityGuard.isSupportedVersion ? Color.black.opacity(0.72) : Color.red.opacity(0.85))
                }
                .padding(.bottom, 10)

                VStack(spacing: 12) {
                    TextField(
                        "",
                        text: $inputKey,
                        prompt: Text("Pega tu key aquí").foregroundColor(.black.opacity(0.45))
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.black)
                    .tint(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 56)
                    .background(cardFill)
                    .overlay(Rectangle().stroke(activeBorder, lineWidth: 1.5))

                    Button {
                        manager.verify(key: inputKey)
                    } label: {
                        HStack {
                            Spacer()
                            if manager.isChecking {
                                ProgressView().tint(.black)
                            } else {
                                Text("VERIFICAR KEY")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.black)
                            }
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Color.black.opacity(0.10))
                        .overlay(Rectangle().stroke(activeBorder, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.isChecking)
                    .opacity(manager.isChecking ? 0.65 : 1)
                }

                HStack(spacing: 10) {
                    Rectangle()
                        .fill(manager.isUnlocked ? Color.black : Color.white)
                        .frame(width: 9, height: 9)
                        .overlay(Rectangle().stroke(Color.black, lineWidth: 1))
                    Text(manager.statusMessage)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .lineLimit(3)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(cardFill)
                .overlay(Rectangle().stroke(dimBorder, lineWidth: 1.5))

                Button {
                    UIPasteboard.general.string = manager.deviceHWID
                    manager.statusMessage = "HWID COPIADO AL PORTAPAPELES"
                } label: {
                    Text("HWID: \(manager.deviceHWID)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.black.opacity(0.65))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    openTelegram()
                } label: {
                    HStack(spacing: 10) {
                        LoginTelegramPlaneIcon(color: .black)
                            .frame(width: 18, height: 18)
                        Text(AppIntegrityGuard.telegramLabel)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.black)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(cardFill)
                    .overlay(Rectangle().stroke(dimBorder, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .padding(.bottom, 18)
            }
            .padding(.horizontal, 24)
        }
        .preferredColorScheme(.light)
        .onAppear {
            if inputKey.isEmpty && !manager.savedKey.isEmpty {
                inputKey = manager.savedKey
            }
        }
    }

    private func openTelegram() {
        guard let url = URL(string: AppIntegrityGuard.telegramURL) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}

private struct LoginInvertedParticleBackdrop: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat, isWhite: Bool)] = (0..<40).map { i in
        (
            x: CGFloat.random(in: 0...1),
            y: CGFloat.random(in: 0...1),
            vx: CGFloat.random(in: -0.0012...0.0012),
            vy: CGFloat.random(in: -0.0012...0.0012),
            size: CGFloat.random(in: 2.0...3.8),
            isWhite: i % 4 == 0
        )
    }

    private let timer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(white: 0.94),
                    Color(white: 0.84),
                    Color(white: 0.74)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas { context, size in
                let maxDist: CGFloat = 115
                for i in 0..<particles.count {
                    let p1 = CGPoint(x: particles[i].x * size.width, y: particles[i].y * size.height)
                    for j in (i + 1)..<particles.count {
                        let p2 = CGPoint(x: particles[j].x * size.width, y: particles[j].y * size.height)
                        let dist = hypot(p1.x - p2.x, p1.y - p2.y)
                        if dist < maxDist {
                            var path = Path()
                            path.move(to: p1)
                            path.addLine(to: p2)
                            context.stroke(
                                path,
                                with: .color(Color.black.opacity((1.0 - dist / maxDist) * 0.30)),
                                lineWidth: 0.75
                            )
                        }
                    }
                    let rect = CGRect(
                        x: p1.x - particles[i].size / 2,
                        y: p1.y - particles[i].size / 2,
                        width: particles[i].size,
                        height: particles[i].size
                    )
                    let dotColor = particles[i].isWhite
                        ? Color.white.opacity(0.92)
                        : Color.black.opacity(0.85)
                    context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                }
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
        .allowsHitTesting(false)
    }
}

class AppState: ObservableObject {
    @Published var exploitStatus: ExploitStatus = .notStarted
    @Published var unsupportedMessage: String?
    @Published var kernelExploitRunning = false

    private var autoRunAttempted = false

    var kernelExploitApplicable: Bool {
        KernelExploit.isApplicable(
            major: AppInfo.versionTuple.major,
            minor: AppInfo.versionTuple.minor,
            patch: AppInfo.versionTuple.patch,
            build: AppInfo.osBuild
        )
    }

    var isSupported: Bool { unsupportedMessage == nil }

    func detectSupport() {
        let v = AppInfo.versionTuple
        let supported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--simulate-access") {
            exploitStatus = .success(method: "Simulator preview")
        }
#endif

        unsupportedMessage = supported ? nil : "iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))"
        if let unsupportedMessage {
            exploitStatus = .unsupported(unsupportedMessage)
            return
        }

        let applicable = KernelExploit.isApplicable(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
        guard applicable else { return }

        refreshKernelExploitStatus()
        maybeAutoRunKernelExploit()
    }

    private func maybeAutoRunKernelExploit() {
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed,
              !autoRunAttempted else { return }
        autoRunAttempted = true
        log("app: starting kernel exploit automatically")
        runKernelExploitIfNeeded()
    }

    private func refreshKernelExploitStatus() {
        guard !kernelExploitRunning else { return }

        if KernelExploit.requiresSandboxEscape {
            if KernelExploit.hasSandboxAccess() {
                if !exploitStatus.isSuccess {
                    exploitStatus = .success(method: "kexploit")
                    log("app: existing sandbox access is still active; skipping kernel exploit")
                }
            } else if exploitStatus.isSuccess {
                exploitStatus = .notStarted
                log("app: sandbox access is no longer active")
            }
        }
    }

    func runKernelExploitIfNeeded() {
        refreshKernelExploitStatus()
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed else { return }
        kernelExploitRunning = true
        exploitStatus = .notStarted
        log("app: running kernel exploit on background...")
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = KernelExploit.run()
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                if ok {
                    self.exploitStatus = .success(method: "kexploit")
                } else {
                    self.exploitStatus = .failed(method: "kexploit", code: -1)
                    log("app: kernel exploit failed — relaunch the app before retrying")
                }
            }
        }
    }
}
