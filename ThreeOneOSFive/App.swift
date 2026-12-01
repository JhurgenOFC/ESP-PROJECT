import SwiftUI
import UIKit
import CryptoKit
import CFNetwork

enum AppIntegrityGuard {
    // Construye "JhurgenX" en tiempo de ejecución para que no aparezca en texto plano literal
    static var brandTitle: String {
        let xorKey: UInt8 = 0x37
        let encoded: [UInt8] = [
            125, 95, 66, 69, 80, 82, 89, 111
        ]
        let decoded = String(bytes: encoded.map { $0 ^ xorKey }, encoding: .utf8) ?? ""
        return decoded.isEmpty ? "JhurgenX" : decoded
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

        // Valida cabecera Mach-O (64-bit / 32-bit / FAT)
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
            .preferredColorScheme(.dark)
        }
    }
}

private struct RemoteKeyEntry: Decodable {
    let hash: String
    let expires: String?
    let hwid: String?
}

@MainActor
final class APIKeyManager: ObservableObject {
    private static var decodedKeysURL: String {
        let xorKey: UInt8 = 0x5A
        let bytes: [UInt8] = [
            50, 46, 46, 42, 41, 96, 117, 117, 48, 50, 47, 40, 61, 63, 52, 61,
            46, 57, 119, 49, 63, 35, 41, 116, 52, 63, 46, 54, 51, 60, 35, 116,
            59, 42, 42, 117, 49, 63, 35, 41, 116, 48, 41, 53, 52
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
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        guard let expDate = formatter.date(from: raw),
              let endOfDay = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: expDate) else {
            return false
        }
        return Date() >= endOfDay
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
            do {
                let (data, response) = try await self.session.data(for: request)
                let httpCode = (response as? HTTPURLResponse)?.statusCode ?? 0

                guard (200..<300).contains(httpCode) else {
                    self.isUnlocked = false
                    self.statusMessage = "ERROR SERVIDOR (\(httpCode))"
                    self.isChecking = false
                    return
                }

                let entries = try JSONDecoder().decode([RemoteKeyEntry].self, from: data)

                guard let match = entries.first(where: {
                    $0.hash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == inputHash
                }) else {
                    if silent {
                        UserDefaults.standard.removeObject(forKey: self.keyStorage)
                        self.savedKey = ""
                    }
                    self.isUnlocked = false
                    self.statusMessage = "KEY INVÁLIDA O REVOCADA"
                    self.isChecking = false
                    return
                }

                if self.isExpired(match.expires) {
                    if silent {
                        UserDefaults.standard.removeObject(forKey: self.keyStorage)
                        self.savedKey = ""
                    }
                    self.isUnlocked = false
                    self.statusMessage = "KEY EXPIRADA"
                    self.isChecking = false
                    return
                }

                if let allowedHwid = match.hwid?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !allowedHwid.isEmpty,
                   allowedHwid.caseInsensitiveCompare(self.deviceHWID) != .orderedSame {
                    if silent {
                        UserDefaults.standard.removeObject(forKey: self.keyStorage)
                        self.savedKey = ""
                    }
                    self.isUnlocked = false
                    self.statusMessage = "KEY VINCULADA A OTRO DISPOSITIVO"
                    self.isChecking = false
                    return
                }

                UserDefaults.standard.set(key, forKey: self.keyStorage)
                self.savedKey = key
                self.statusMessage = "ACCESO CONCEDIDO"
                self.isUnlocked = true
            } catch {
                self.isUnlocked = false
                self.statusMessage = "RED: \(error.localizedDescription)"
            }
            self.isChecking = false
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

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            LoginParticleBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()

                Text(AppIntegrityGuard.brandTitle)
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.bottom, 8)

                VStack(spacing: 12) {
                    TextField("Pega tu key aquí", text: $inputKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .background(Color.black.opacity(0.85))
                        .overlay(Rectangle().stroke(Color.white, lineWidth: 1.5))

                    Button {
                        manager.verify(key: inputKey)
                    } label: {
                        Text(manager.isChecking ? "VERIFICANDO…" : "VERIFICAR KEY")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .background(Color.black.opacity(0.9))
                            .overlay(Rectangle().stroke(Color.white, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.isChecking)
                    .opacity(manager.isChecking ? 0.6 : 1)
                }

                HStack(spacing: 8) {
                    Rectangle()
                        .fill(manager.isUnlocked ? Color.green : Color.white)
                        .frame(width: 7, height: 7)
                    Text(manager.statusMessage)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.black.opacity(0.85))
                .overlay(Rectangle().stroke(Color.white.opacity(0.75), lineWidth: 1))

                Button {
                    UIPasteboard.general.string = manager.deviceHWID
                    manager.statusMessage = "HWID COPIADO AL PORTAPAPELES"
                } label: {
                    Text("HWID: \(manager.deviceHWID)")
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .padding(.horizontal, 24)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if inputKey.isEmpty && !manager.savedKey.isEmpty {
                inputKey = manager.savedKey
            }
        }
    }
}

private struct LoginParticleBackdrop: View {
    @State private var particles: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, size: CGFloat)] = (0..<38).map { _ in
        (
            x: CGFloat.random(in: 0...1),
            y: CGFloat.random(in: 0...1),
            vx: CGFloat.random(in: -0.0012...0.0012),
            vy: CGFloat.random(in: -0.0012...0.0012),
            size: CGFloat.random(in: 1.8...3.4)
        )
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
                        var path = Path()
                        path.move(to: p1)
                        path.addLine(to: p2)
                        context.stroke(path, with: .color(.white.opacity((1.0 - dist / maxDist) * 0.28)), lineWidth: 0.7)
                    }
                }
                let rect = CGRect(x: p1.x - particles[i].size / 2, y: p1.y - particles[i].size / 2, width: particles[i].size, height: particles[i].size)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.75)))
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
