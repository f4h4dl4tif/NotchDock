import Foundation
import SwiftUI

struct GeneralSettings: Codable, Hashable {
    var launchAtLogin = false
    var hideNativeDock = false
    var hasLaunchedBefore = false

    init() {}
    enum CodingKeys: String, CodingKey { case launchAtLogin, hideNativeDock, hasLaunchedBefore }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        launchAtLogin = c.value(.launchAtLogin, false)
        hideNativeDock = c.value(.hideNativeDock, false)
        hasLaunchedBefore = c.value(.hasLaunchedBefore, false)
    }
}

private struct PersistedState: Codable {
    var docks: [DockConfig]
    var general: GeneralSettings
}

final class DockStore: ObservableObject {
    static let shared = DockStore()

    @Published var docks: [DockConfig] = [] { didSet { scheduleSave() } }
    @Published var general = GeneralSettings() { didSet { scheduleSave() } }

    private var saveWork: DispatchWorkItem?
    private var loading = false

    static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("NotchDock", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var iconsDir: URL {
        let dir = supportDir.appendingPathComponent("Icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    private var fileURL: URL { Self.supportDir.appendingPathComponent("docks.json") }

    init() { load() }

    func load() {
        loading = true
        defer { loading = false }
        if ProcessInfo.processInfo.environment["NOTCHDOCK_DEMO"] != nil {
            docks = [.notchAppDock(), .notchWidgetDock(), .bottomGlassDock(), .sideDock(), .floatingDock()]
            return
        }
        if let data = try? Data(contentsOf: fileURL),
           let state = try? JSONDecoder().decode(PersistedState.self, from: data) {
            docks = state.docks
            general = state.general
        } else {
            docks = [DockConfig.notchAppDock(), DockConfig.notchWidgetDock()]
        }
    }

    func resetToDefaults() {
        docks = [DockConfig.notchAppDock(), DockConfig.notchWidgetDock()]
    }

    private func scheduleSave() {
        guard !loading, ProcessInfo.processInfo.environment["NOTCHDOCK_DEMO"] == nil else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        let state = PersistedState(docks: docks, general: general)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(state) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Mutations

    func binding(for id: UUID) -> Binding<DockConfig>? {
        guard docks.contains(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.docks.first(where: { $0.id == id }) ?? DockConfig() },
            set: { newValue in
                if let i = self.docks.firstIndex(where: { $0.id == id }) { self.docks[i] = newValue }
            }
        )
    }

    func updateDock(_ id: UUID, _ mutate: (inout DockConfig) -> Void) {
        guard let i = docks.firstIndex(where: { $0.id == id }) else { return }
        mutate(&docks[i])
    }

    func updateItem(dockID: UUID, itemID: UUID, _ mutate: (inout DockItem) -> Void) {
        updateDock(dockID) { dock in
            if let j = dock.items.firstIndex(where: { $0.id == itemID }) { mutate(&dock.items[j]) }
        }
    }

    func removeItem(dockID: UUID, itemID: UUID) {
        updateDock(dockID) { $0.items.removeAll { $0.id == itemID } }
    }

    func addItems(dockID: UUID, _ items: [DockItem]) {
        updateDock(dockID) { $0.items.append(contentsOf: items) }
    }

    func importIcon(from url: URL) -> String? {
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
        let dest = Self.iconsDir.appendingPathComponent("\(UUID().uuidString).\(ext)")
        do {
            try FileManager.default.copyItem(at: url, to: dest)
            return dest.path
        } catch {
            NSLog("NotchDock: failed to import icon: \(error)")
            return nil
        }
    }

    /// Converts dropped file URLs into dock items.
    static func items(for urls: [URL]) -> [DockItem] {
        urls.map { url in
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue && url.pathExtension != "app" { return DockItem.folder(url.path) }
            return DockItem.app(url.path)
        }
    }
}
