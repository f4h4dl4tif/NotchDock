import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement
import Security

// MARK: - Screens

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// Stable identifier that survives reconnects (display UUID).
    var stableID: String {
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let s = CFUUIDCreateString(nil, uuid) as String? {
            return s
        }
        return "display-\(displayID)"
    }

    var hasNotch: Bool { safeAreaInsets.top > 0 }

    var notchSize: CGSize {
        guard hasNotch, let l = auxiliaryTopLeftArea, let r = auxiliaryTopRightArea else { return .zero }
        return CGSize(width: frame.width - l.width - r.width, height: safeAreaInsets.top)
    }

    var menuBarHeight: CGFloat {
        let h = frame.maxY - visibleFrame.maxY
        return max(h, safeAreaInsets.top, NSStatusBar.system.thickness)
    }
}

// MARK: - Icons

enum IconProvider {
    private static var cache: [String: NSImage] = [:]

    static func icon(for item: DockItem) -> NSImage? {
        if let custom = item.customIconPath, let img = image(atPath: custom) { return img }
        switch item.kind {
        case .app, .folder:
            guard let path = item.path else { return nil }
            return fileIcon(path)
        case .link:
            guard let s = item.url, let url = URL(string: s.contains("://") ? s : "https://\(s)"),
                  let app = NSWorkspace.shared.urlForApplication(toOpen: url) else { return nil }
            return fileIcon(app.path)
        default:
            return nil
        }
    }

    static func fileIcon(_ path: String) -> NSImage {
        if let c = cache["f:" + path] { return c }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 256, height: 256)
        cache["f:" + path] = img
        return img
    }

    static func image(atPath path: String) -> NSImage? {
        if let c = cache["c:" + path] { return c }
        guard let img = NSImage(contentsOfFile: path) else { return nil }
        cache["c:" + path] = img
        return img
    }
}

// MARK: - Launching & file actions

enum Launcher {
    static func open(_ item: DockItem) {
        switch item.kind {
        case .app:
            guard let p = item.path else { return }
            openPath(p)
        case .folder:
            if let p = item.path { NSWorkspace.shared.open(URL(fileURLWithPath: p)) }
        case .link:
            if let s = item.url, let u = URL(string: s.contains("://") ? s : "https://\(s)") { NSWorkspace.shared.open(u) }
        default: break
        }
    }

    static func openPath(_ p: String) {
        let url = URL(fileURLWithPath: p)
        if url.pathExtension == "app" {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, _ in }
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    static func open(_ urls: [URL], withApp path: String) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.open(urls, withApplicationAt: URL(fileURLWithPath: path),
                                configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }

    /// Moves (or copies when ⌥ is held) files into a folder.
    static func transfer(_ urls: [URL], into folder: String) {
        let copy = NSEvent.modifierFlags.contains(.option)
        let fm = FileManager.default
        for url in urls {
            var dest = URL(fileURLWithPath: folder).appendingPathComponent(url.lastPathComponent)
            if dest.standardizedFileURL == url.standardizedFileURL { continue }
            var n = 2
            while fm.fileExists(atPath: dest.path) {
                let base = url.deletingPathExtension().lastPathComponent
                let ext = url.pathExtension
                dest = URL(fileURLWithPath: folder).appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
                n += 1
            }
            do {
                if copy { try fm.copyItem(at: url, to: dest) } else { try fm.moveItem(at: url, to: dest) }
            } catch {
                NSLog("NotchDock: transfer failed \(error)")
            }
        }
    }

    static func trash(_ urls: [URL]) {
        for url in urls { try? FileManager.default.trashItem(at: url, resultingItemURL: nil) }
        NSSound(named: "Funk")?.play()
    }

    static func openTrash() {
        let trash = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")
        NSWorkspace.shared.open(trash)
    }

    static func emptyTrash() {
        DispatchQueue.global().async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&err)
        }
    }

    static func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }
}

/// Loads file URLs from drag-and-drop item providers.
func loadFileURLs(_ providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
    let group = DispatchGroup()
    let lock = NSLock()
    var urls: [URL] = []
    for p in providers where p.canLoadObject(ofClass: URL.self) {
        group.enter()
        _ = p.loadObject(ofClass: URL.self) { url, _ in
            if let url, url.isFileURL { lock.lock(); urls.append(url); lock.unlock() }
            group.leave()
        }
    }
    group.notify(queue: .main) { completion(urls) }
}

// MARK: - Pickers

enum Pickers {
    static func image() -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsMultipleSelection = false
        p.message = "Choose a custom icon (PNG, ICNS, JPEG, HEIC…)"
        guard p.runModal() == .OK, let url = p.url else { return nil }
        return DockStore.shared.importIcon(from: url)
    }

    static func apps() -> [String] {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true
        p.message = "Choose apps to add"
        guard p.runModal() == .OK else { return [] }
        return p.urls.map(\.path)
    }

    static func folder() -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.message = "Choose a folder to show as a stack"
        guard p.runModal() == .OK, let url = p.url else { return nil }
        return url.path
    }

    static func chooseIcon(dockID: UUID, itemID: UUID) {
        guard let path = image() else { return }
        DockStore.shared.updateItem(dockID: dockID, itemID: itemID) { $0.customIconPath = path }
    }
}

// MARK: - Keychain

enum Keychain {
    private static let service = "NotchDock"

    static func set(_ value: String, account: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var add = query
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(account: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - System integration

enum SystemIntegration {
    static func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("NotchDock: launch at login failed: \(error)")
        }
    }

    /// Hides the native Dock by making it auto-hide with a very long reveal delay.
    static func setNativeDockHidden(_ hidden: Bool) {
        DispatchQueue.global().async {
            if hidden {
                run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "true"])
                run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-delay", "-float", "1000"])
            } else {
                run("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"])
                run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "false"])
            }
            run("/usr/bin/killall", ["Dock"])
        }
    }

    @discardableResult
    private static func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}

/// Tracks whether any context menu is open, so docks don't collapse underneath it.
enum MenuTracker {
    static var isTracking = false
    static func start() {
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in isTracking = true }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { _ in isTracking = false }
    }
}

enum FullscreenDetector {
    static func isFullscreenAppActive(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() else { return false }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let sf = screen.frame
        let target = CGRect(x: sf.minX, y: primaryHeight - sf.maxY, width: sf.width, height: sf.height)
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == front.processIdentifier,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = w[kCGWindowBounds as String],
                  let rect = CGRect(dictionaryRepresentation: bounds as! CFDictionary) else { continue }
            if abs(rect.minX - target.minX) < 2, abs(rect.minY - target.minY) < 2,
               abs(rect.width - target.width) < 2, abs(rect.height - target.height) < 2 {
                return true
            }
        }
        return false
    }
}
