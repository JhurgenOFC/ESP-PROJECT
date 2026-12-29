import SwiftUI
import UIKit

@main
struct ThreeOneOSFiveApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var fileOperationCoordinator = FileOperationCoordinator()
    @StateObject private var patchStore = PatchProjectStore()
    @StateObject private var repositoryStore = PackageRepositoryStore()
    @State private var showIntro = true
    @Environment(\.scenePhase) private var scenePhase

    init() {
        setupLogCapture()
        log(AppObfStrings.launchLog)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showIntro {
                    IntroSplashView {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            showIntro = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(2)
                } else {
                    ContentView()
                        .environmentObject(appState)
                        .environmentObject(patchDraftCoordinator)
                        .environmentObject(fileOperationCoordinator)
                        .environmentObject(patchStore)
                        .environmentObject(repositoryStore)
                        .onAppear {
                            appState.detectSupport()
                        }
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: showIntro)
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                appState.detectSupport()
            }
            .onOpenURL { url in
                patchDraftCoordinator.presentImport(url)
            }
            .preferredColorScheme(.dark)
        }
    }
}

private enum AppObfStrings {
    private static func d(_ b: [UInt8], _ k: UInt8) -> String {
        String(bytes: b.map { $0 ^ k }, encoding: .utf8) ?? ""
    }

    static var ios: String { d([0x7F, 0x6E, 0x7D], 0x2E) }
    static var appTag: String { d([0x7F, 0x0A, 0x4A, 0x4C, 0x5E], 0x2B) }
    static var launchingSuffix: String { d([0x5E, 0x40, 0x5F, 0x59, 0x45, 0x5F, 0x44, 0x54], 0x2E) }
    static var launchLog: String { "\(d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B], 0x5E)) \(appTag) \(launchingSuffix) — \(ios) \(AppInfo.osVersion) (\(AppInfo.osBuild)) \(AppInfo.machineName)" }
    static var simulatorPreview: String { d([0x03, 0x13, 0x17, 0x1D, 0x1F, 0x13, 0x1E, 0x1F, 0x01, 0x7A, 0x00, 0x0A, 0x1F, 0x0C, 0x1F, 0x1F, 0x0C], 0x6E) }
    static var kexploit: String { d([0x14, 0x5E, 0x4C, 0x48, 0x46, 0x5A, 0x4C, 0x5E], 0x3B) }
    static var startingKernel: String { d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B, 0x0F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0D, 0x1F, 0x09, 0x1E, 0x1F, 0x0D, 0x09, 0x1F, 0x0D, 0x0E, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1E, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0E, 0x09, 0x1E, 0x1F, 0x0C, 0x1F, 0x1A, 0x1E, 0x1F, 0x0C, 0x0E, 0x1F, 0x1C, 0x1F, 0x0C, 0x0F, 0x1F, 0x1C, 0x1F, 0x0E], 0x7A) }
    static var existingSandbox: String { d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x1C, 0x1F, 0x0D, 0x1F, 0x1C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x1C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x1C, 0x1F, 0x0E], 0x7A) }
    static var inactiveSandbox: String { d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B, 0x0E, 0x1F, 0x0C, 0x0E, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x1C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x1C, 0x1F, 0x0E], 0x7A) }
    static var runningKernel: String { d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B, 0x0C, 0x09, 0x1E, 0x1E, 0x1F, 0x1C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0E], 0x7A) }
    static var kernelActive: String { d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B, 0x1C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E], 0x7A) }
    static var kernelFailed: String { d([0x1C, 0x1D, 0x1D, 0x7B, 0x79, 0x7B, 0x1C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x1A, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x1E, 0x1F, 0x0C, 0x1F, 0x0C, 0x1F, 0x0E, 0x1F, 0x0C, 0x1F, 0x0E], 0x7A) }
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
            exploitStatus = .success(method: AppObfStrings.simulatorPreview)
        }
#endif

        unsupportedMessage = supported ? nil : "\(AppObfStrings.ios) \(AppInfo.osVersion) (\(AppInfo.osBuild))"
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
        log(AppObfStrings.startingKernel)
        runKernelExploitIfNeeded()
    }

    private func refreshKernelExploitStatus() {
        guard !kernelExploitRunning else { return }
        if KernelExploit.requiresSandboxEscape {
            if KernelExploit.hasSandboxAccess() {
                if !exploitStatus.isSuccess {
                    exploitStatus = .success(method: AppObfStrings.kexploit)
                    log(AppObfStrings.existingSandbox)
                }
            } else if exploitStatus.isSuccess {
                exploitStatus = .notStarted
                log(AppObfStrings.inactiveSandbox)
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
        log(AppObfStrings.runningKernel)
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = KernelExploit.run()
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                if ok {
                    self.exploitStatus = .success(method: AppObfStrings.kexploit)
                    log(AppObfStrings.kernelActive)
                } else {
                    self.exploitStatus = .failed(method: AppObfStrings.kexploit, code: -1)
                    log(AppObfStrings.kernelFailed)
                }
            }
        }
    }
}