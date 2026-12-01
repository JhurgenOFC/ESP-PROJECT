//
//  ContentView.swift
//  JhurgenX
//

import SwiftUI
import UIKit
import AVFoundation

// MARK: - Error
enum VexxError: LocalizedError, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self { case .message(let m): return m }
    }
    var errorDescription: String? { description }
}

// MARK: - Audio
@MainActor
final class VexxAudio {
    static let shared = VexxAudio()
    private var player: AVAudioPlayer?
    func play(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}

// MARK: - Proteccion de Strings en Tiempo de Ejecucion
private enum VexxGuardStrings {
    private static func decode(_ bytes: [UInt8], key: UInt8) -> String {
        String(bytes: bytes.map { $0 ^ key }, encoding: .utf8) ?? ""
    }

    static var brand: String {
        decode([0x7D, 0x5F, 0x42, 0x45, 0x50, 0x52, 0x59, 0x6F], key: 0x37)
    }

    static var tabAimbot: String {
        decode([0x14, 0x1C, 0x18, 0x17, 0x1A, 0x01], key: 0x55)
    }

    static var tabHologram: String {
        decode([0x0D, 0x0A, 0x09, 0x0A, 0x02, 0x17, 0x04, 0x08, 0x04], key: 0x45)
    }

    static var openFreeFire: String {
        decode([0x14, 0x17, 0x07, 0x1C, 0x07, 0x75, 0x13, 0x07, 0x10, 0x10, 0x75, 0x13, 0x1C, 0x07, 0x10], key: 0x55)
    }

    static var password: String {
        decode([
            0x7E, 0x57, 0x44, 0x5B, 0x1F, 0x57, 0x4A, 0x46, 0x57, 0x40, 0x5C, 0x53, 0x41, 0x1F, 0x44, 0x57,
            0x57, 0x4A, 0x1F, 0x04, 0x01, 0x0B, 0x01, 0x18, 0x11, 0x17
        ], key: 0x32)
    }

    // Titulos exactos sin acentos
    static var titleAntena: String {
        decode([0x14, 0x1C, 0x18, 0x75, 0x11, 0x07, 0x14, 0x12, 0x75, 0x7E, 0x75, 0x14, 0x1B, 0x01, 0x10, 0x1B, 0x14], key: 0x55)
    }

    static var titleDrag: String {
        decode([0x14, 0x1C, 0x18, 0x75, 0x11, 0x07, 0x14, 0x12], key: 0x55)
    }

    static var titlePecho: String {
        decode([0x14, 0x1C, 0x18, 0x75, 0x05, 0x10, 0x16, 0x1D, 0x1A], key: 0x55)
    }

    static var titleBalas: String {
        decode([0x37, 0x34, 0x39, 0x34, 0x26, 0x55, 0x38, 0x34, 0x32, 0x3C, 0x36, 0x34], key: 0x75)
    }

    static var titleHoloArm: String {
        decode([0x0D, 0x0A, 0x09, 0x0A, 0x02, 0x17, 0x04, 0x08, 0x04, 0x65, 0x04, 0x17, 0x08, 0x04, 0x16], key: 0x45)
    }

    static var titleHoloPer: String {
        decode([0x0D, 0x0A, 0x09, 0x0A, 0x02, 0x17, 0x04, 0x08, 0x04, 0x65, 0x15, 0x00, 0x17, 0x16, 0x0A, 0x0B, 0x04, 0x0F, 0x00, 0x16], key: 0x45)
    }

    // Nombres de paquetes (pkg)
    static var pkgAntena: String {
        decode([0x54, 0x5C, 0x58, 0x6A, 0x51, 0x47, 0x54, 0x52, 0x6A, 0x54, 0x5B, 0x41, 0x50, 0x5B, 0x54], key: 0x35)
    }

    static var pkgDrag: String {
        decode([0x54, 0x5C, 0x58, 0x6A, 0x51, 0x47, 0x54, 0x52], key: 0x35)
    }

    static var pkgPecho: String {
        decode([0x54, 0x5C, 0x58, 0x6A, 0x45, 0x50, 0x56, 0x5D, 0x5A], key: 0x35)
    }

    static var pkgBalas: String {
        decode([0x57, 0x54, 0x59, 0x54, 0x46, 0x6A, 0x58, 0x54, 0x52, 0x5C, 0x56, 0x54, 0x46], key: 0x35)
    }

    static var pkgHoloArm: String {
        decode([0x5D, 0x5A, 0x59, 0x5A, 0x6A, 0x54, 0x47, 0x58, 0x54], key: 0x35)
    }

    static var pkgHoloPer: String {
        decode([0x5D, 0x5A, 0x59, 0x5A, 0x6A, 0x45, 0x50, 0x47, 0x46, 0x5A, 0x5B, 0x54, 0x5F, 0x50], key: 0x35)
    }

    static var allValid: Bool {
        let checks = [
            brand, tabAimbot, tabHologram, openFreeFire, password,
            titleAntena, titleDrag, titlePecho, titleBalas, titleHoloArm, titleHoloPer,
            pkgAntena, pkgDrag, pkgPecho, pkgBalas, pkgHoloArm, pkgHoloPer
        ]
        return !checks.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }
}

// MARK: - Catalogo
enum VexxTab: String, CaseIterable, Identifiable {
    case aimbot
    case hologram

    var id: String { title }

    var title: String {
        switch self {
        case .aimbot:
            let v = VexxGuardStrings.tabAimbot
            return v.isEmpty ? "ERR" : v
        case .hologram:
            let v = VexxGuardStrings.tabHologram
            return v.isEmpty ? "ERR" : v
        }
    }
}

struct VexxRow: Identifiable {
    let id: String
    let title: String
    let pkg: String
    let tab: VexxTab
}

enum VexxCatalog {
    static var password: String { VexxGuardStrings.password }

    static var rows: [VexxRow] {
        [
            .init(id: "antena",  title: VexxGuardStrings.titleAntena,  pkg: VexxGuardStrings.pkgAntena,  tab: .aimbot),
            .init(id: "drag",    title: VexxGuardStrings.titleDrag,    pkg: VexxGuardStrings.pkgDrag,    tab: .aimbot),
            .init(id: "pecho",   title: VexxGuardStrings.titlePecho,   pkg: VexxGuardStrings.pkgPecho,   tab: .aimbot),
            .init(id: "balas",   title: VexxGuardStrings.titleBalas,   pkg: VexxGuardStrings.pkgBalas,   tab: .aimbot),
            .init(id: "holoarm", title: VexxGuardStrings.titleHoloArm, pkg: VexxGuardStrings.pkgHoloArm, tab: .hologram),
            .init(id: "holoper", title: VexxGuardStrings.titleHoloPer, pkg: VexxGuardStrings.pkgHoloPer, tab: .hologram)
        ]
    }

    static func norm(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static var aimbots: [VexxRow] { rows.filter { $0.tab == .aimbot } }

    static var reserved: Set<String> {
        var s = Set<String>()
        for r in rows {
            s.insert(norm(r.pkg))
            s.insert(norm(r.title))
        }
        return s
    }
}

// MARK: - Fondo de Particulas
struct VexxParticleBackground: View {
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
                        context.stroke(
                            path,
                            with: .color(.white.opacity((1.0 - dist / maxDist) * 0.28)),
                            lineWidth: 0.7
                        )
                    }
                }
                let rect = CGRect(
                    x: p1.x - particles[i].size / 2,
                    y: p1.y - particles[i].size / 2,
                    width: particles[i].size,
                    height: particles[i].size
                )
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.75)))
            }
        }
        .background(Color.black)
        .onReceive(timer) { _ in
            for i in 0..<particles.count {
                particles[i].x += particles[i].vx
                particles[i].y += particles[i].vy
                if particles[i].x < 0 || particles[i].x > 1 { particles[i].vx *= -1 }
                if particles[i].y < 0 || particles[i].y > 1 { particles[i].vy *= -1 }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

enum VexxSupport {
    static var isSupported: Bool {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major >= 16 && major <= 27
    }
}

// MARK: - Raiz
struct ContentView: View {
    @State private var blockedByIntegrity = false

    var body: some View {
        ZStack {
            if blockedByIntegrity {
                Color.black
                    .ignoresSafeArea()
                    .overlay(
                        Text("APP MODIFICADA")
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    )
            } else {
                VexxMain()
                    .preferredColorScheme(.dark)
            }
        }
        .onAppear {
            if !VexxGuardStrings.allValid {
                blockedByIntegrity = true
            }
        }
    }
}

// MARK: - Principal
struct VexxMain: View {
    @EnvironmentObject private var store: PatchProjectStore

    @State private var tab: VexxTab = .aimbot
    @State private var on: Set<String> = []
    @State private var busy: String?
    @State private var statusText: String = "LISTO"

    private let dimBorder = Color.white.opacity(0.32)
    private let activeBorder = Color.white.opacity(0.55)
    private let darkFill = Color.black.opacity(0.28)
    private let activeFill = Color.white.opacity(0.08)

    private var rows: [VexxRow] {
        VexxCatalog.rows.filter { $0.tab == tab }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                VexxParticleBackground()

                VStack(spacing: 14) {
                    header

                    tabBar

                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(rows) { row in
                                sharpOptionButton(row)
                            }
                        }
                        .padding(.horizontal, 22)
                    }

                    sharpActionButton(title: VexxGuardStrings.openFreeFire) {
                        openFF()
                    }
                    .padding(.horizontal, 22)

                    statusBox
                        .padding(.horizontal, 22)
                        .padding(.bottom, 18)
                }
            }
            .task { sync() }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text(VexxGuardStrings.brand)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white.opacity(0.92))
            Text(VexxSupport.isSupported ? "SOPORTADO · iOS \(UIDevice.current.systemVersion)" : "NO SOPORTADO")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(VexxTab.allCases) { item in
                let selected = tab == item
                Button {
                    tab = item
                } label: {
                    Text(item.title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(selected ? 0.95 : 0.65))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selected ? activeFill : darkFill)
                        .overlay(Rectangle().stroke(selected ? activeBorder : dimBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 22)
    }

    private func sharpOptionButton(_ row: VexxRow) -> some View {
        let active = on.contains(row.id)
        let working = busy == row.id

        return Button {
            toggle(row)
        } label: {
            HStack {
                Spacer()
                if working {
                    ProgressView()
                        .tint(.white.opacity(0.8))
                } else {
                    Text(active ? "\(row.title) [ON]" : row.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white.opacity(active ? 0.95 : 0.78))
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(active ? activeFill : darkFill)
            .overlay(Rectangle().stroke(active ? activeBorder : dimBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(busy != nil)
    }

    private func sharpActionButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(darkFill)
                .overlay(Rectangle().stroke(dimBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var statusBox: some View {
        HStack(spacing: 10) {
            Rectangle()
                .fill(.white.opacity(0.75))
                .frame(width: 8, height: 8)
            Text(statusText)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(darkFill)
        .overlay(Rectangle().stroke(dimBorder, lineWidth: 1))
    }

    private func setStatus(_ text: String) {
        statusText = text.uppercased()
    }

    // MARK: Logica
    private func cacheKey(_ r: VexxRow) -> String { "veex.id." + r.id }

    private func cache(_ id: UUID, _ r: VexxRow) {
        UserDefaults.standard.set(id.uuidString, forKey: cacheKey(r))
    }

    private func exact(_ name: String, _ r: VexxRow) -> Bool {
        let n = VexxCatalog.norm(name)
        return !n.isEmpty && (n == VexxCatalog.norm(r.pkg) || n == VexxCatalog.norm(r.title))
    }

    private func loose(_ name: String, _ r: VexxRow) -> Bool {
        let n = VexxCatalog.norm(name)
        guard !n.isEmpty else { return false }
        let keys = [VexxCatalog.norm(r.pkg), VexxCatalog.norm(r.title)]
        for k in keys where !k.isEmpty {
            if n.hasPrefix(k) || k.hasPrefix(n) { return true }
            if n.contains(k) || k.contains(n) { return true }
        }
        return false
    }

    private func availablePackages() -> [URL] {
        let fm = FileManager.default
        let root = Bundle.main.bundleURL
        var raw: [URL] = []
        for dir in [root, root.appendingPathComponent("Frameworks")] {
            if let list = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                raw += list.filter { $0.pathExtension.lowercased() == "3105" }
            }
        }
        if let extra = Bundle.main.urls(forResourcesWithExtension: "3105", subdirectory: nil) {
            raw += extra
        }
        var seen = Set<String>()
        var out: [URL] = []
        for url in raw where seen.insert(url.lastPathComponent.lowercased()).inserted {
            out.append(url)
        }
        return out
    }

    private func packageURL(_ r: VexxRow) -> URL? {
        let all = availablePackages()
        let names = { (u: URL) in u.deletingPathExtension().lastPathComponent }

        if let hit = all.first(where: { exact(names($0), r) }) { return hit }

        let reserved = VexxCatalog.reserved
        let others = all.filter { !reserved.contains(VexxCatalog.norm(names($0))) }
        return others.first(where: { loose(names($0), r) })
    }

    private func findItem(_ r: VexxRow) -> PatchLibraryItem? {
        if let raw = UserDefaults.standard.string(forKey: cacheKey(r)),
           let id = UUID(uuidString: raw),
           let hit = store.items.first(where: { $0.id == id }) {
            return hit
        }
        if let hit = store.items.first(where: { exact($0.project?.name ?? "", r) }) {
            cache(hit.id, r)
            return hit
        }
        let reserved = VexxCatalog.reserved
        if let hit = store.items.first(where: {
            let n = VexxCatalog.norm($0.project?.name ?? "")
            return !n.isEmpty && !reserved.contains(n) && loose(n, r)
        }) {
            cache(hit.id, r)
            return hit
        }
        return nil
    }

    private func sync() {
        var s = Set<String>()
        for row in VexxCatalog.rows {
            if let item = findItem(row), DevicePatchService.latestReceipt(projectID: item.id) != nil {
                s.insert(row.id)
            }
        }
        on = s
    }

    private func waitIdle() async {
        for _ in 0..<80 {
            if !store.isBusy { break }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
    }

    private func toggle(_ row: VexxRow) {
        guard busy == nil else { return }
        busy = row.id
        let turningOn = !on.contains(row.id)
        setStatus(turningOn ? "APLICANDO \(row.title)" : "RESTAURANDO \(row.title)")
        Task {
            do {
                if turningOn {
                    try await turnOn(row)
                } else {
                    try await turnOff(row)
                }
                VexxAudio.shared.play(turningOn ? "on" : "off")
                setStatus("LISTO")
            } catch {
                setStatus("\(row.title): \(String(describing: error))")
            }
            sync()
            busy = nil
        }
    }

    private func turnOn(_ row: VexxRow) async throws {
        if row.tab == .aimbot {
            for other in VexxCatalog.aimbots where other.id != row.id {
                try? await turnOff(other)
            }
            sync()
        }
        do {
            let item = try await importPackage(row)
            try await applyItem(item)
        } catch {
            let msg = String(describing: error).lowercased()
            guard row.tab == .aimbot, msg.contains("occupied") || msg.contains("bloqueado") else {
                throw error
            }
            var freed: [VexxRow] = []
            for other in VexxCatalog.rows where other.id != row.id && on.contains(other.id) {
                try? await turnOff(other)
                freed.append(other)
            }
            sync()
            let item = try await importPackage(row)
            try await applyItem(item)
            for other in freed { try? await turnOn(other) }
        }
    }

    private func turnOff(_ row: VexxRow) async throws {
        guard let item = findItem(row) else {
            on.remove(row.id)
            return
        }
        if let receipt = DevicePatchService.latestReceipt(projectID: item.id) {
            await waitIdle()
            try await Task.detached(priority: .userInitiated) {
                _ = try DevicePatchService.inspectRestore(receipt: receipt)
                try DevicePatchService.restore(receipt: receipt, allowChangedTargets: true)
            }.value
            store.reload()
        }
        if row.tab == .aimbot {
            await waitIdle()
            try? PatchProjectLibrary.delete(item)
            store.reload()
            UserDefaults.standard.removeObject(forKey: cacheKey(row))
        }
    }

    private func importPackage(_ row: VexxRow) async throws -> PatchLibraryItem {
        if let existing = findItem(row) { return existing }
        guard let url = packageURL(row) else {
            let names = availablePackages().map { $0.lastPathComponent }.sorted()
            throw VexxError.message(
                "falta \(row.pkg).3105 · ipa: \(names.isEmpty ? "vacio" : names.joined(separator: " | "))"
            )
        }
        let data = try Data(contentsOf: url)

        for attempt in 1...4 {
            await waitIdle()
            let before = Set(store.items.map(\.id))
            guard store.importPackage(data: data, password: VexxCatalog.password) else {
                try? await Task.sleep(nanoseconds: 400_000_000)
                continue
            }
            await waitIdle()
            if let fresh = store.items.first(where: { !before.contains($0.id) }) {
                cache(fresh.id, row)
                return fresh
            }
            if let existing = findItem(row) { return existing }
            try? await Task.sleep(nanoseconds: UInt64(attempt) * 400_000_000)
        }
        throw VexxError.message("import fallo")
    }

    private func applyItem(_ item: PatchLibraryItem) async throws {
        let project: PatchProject
        if item.summary.schemaVersion >= 2, item.canInspectContents {
            project = try PatchProjectLibrary.synchronizeWorkspace(item: item)
        } else if let base = item.project {
            project = base
        } else {
            throw VexxError.message("parche bloqueado")
        }
        await waitIdle()
        try await Task.detached(priority: .userInitiated) {
            _ = try DevicePatchService.apply(project: project)
        }.value
        store.reload()
    }

    private func openFF() {
        let schemes = ["com.dts.freefireth://", "freefire://", "freefiremax://"]
        func attempt(_ i: Int) {
            guard i < schemes.count, let url = URL(string: schemes[i]) else { return }
            UIApplication.shared.open(url, options: [:]) { ok in
                if !ok { attempt(i + 1) }
            }
        }
        attempt(0)
    }
}
