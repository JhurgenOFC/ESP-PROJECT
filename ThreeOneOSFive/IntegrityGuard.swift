import SwiftUI
import UIKit
import CryptoKit

enum AppIntegrityGuard {
    static let expectedSHA256 = "PEGA_AQUI_EL_SHA256_ORIGINAL_EN_MINUSCULAS"

    static func currentExecutableSHA256() -> String? {
        guard let execPath = Bundle.main.executablePath,
              let data = try? Data(contentsOf: URL(fileURLWithPath: execPath)) else {
            return nil
        }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func verifyOrBlock() {
        let actual = currentExecutableSHA256()
        let normalizedExpected = expectedSHA256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        guard !normalizedExpected.isEmpty,
              normalizedExpected != "pega_aqui_el_sha256_original_en_minusculas",
              let actual,
              actual == normalizedExpected else {
            presentTamperedAlertAndExit()
            return
        }
    }

    private static func presentTamperedAlertAndExit() {
        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "Aviso",
                message: "App modificada",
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
