import SwiftUI
import UIKit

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

@MainActor
final class APIKeyManager: ObservableObject {
    @Published var isUnlocked = true
    @Published var isChecking = false
    @Published var statusMessage = "ACCESO CONCEDIDO"
    @Published var savedKey: String = ""

    var deviceHWID: String {
        UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
    }

    func validateSavedKeyOnLaunch() {
        isUnlocked = true
    }

    func verify(key rawKey: String, silent: Bool = false) {
        isUnlocked = true
        statusMessage = "ACCESO CONCEDIDO"
    }

    func logout() {
        isUnlocked = true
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
            ContentView()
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
