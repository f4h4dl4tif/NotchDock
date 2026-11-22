import Foundation
import CoreGraphics

// MARK: - Enums

enum DockEdge: String, Codable, CaseIterable, Identifiable {
    case top, bottom, left, right, floating
    var id: String { rawValue }
    var label: String {
        switch self {
        case .top: return "Top / Notch"
        case .bottom: return "Bottom"
        case .left: return "Left"
        case .right: return "Right"
        case .floating: return "Floating"
        }
    }
    var symbol: String {
        switch self {
        case .top: return "rectangle.tophalf.inset.filled"
        case .bottom: return "dock.rectangle"
        case .left: return "rectangle.lefthalf.inset.filled"
        case .right: return "rectangle.righthalf.inset.filled"
        case .floating: return "macwindow.on.rectangle"
        }
    }
}

enum DockOrientation: String, Codable, CaseIterable, Identifiable {
    case horizontal, vertical
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum DockAlignment: String, Codable, CaseIterable, Identifiable {
    case leading, center, trailing
    var id: String { rawValue }
    var label: String {
        switch self {
        case .leading: return "Start"
        case .center: return "Center"
        case .trailing: return "End"
        }
    }
}

enum RevealMode: String, Codable, CaseIterable, Identifiable {
    case alwaysVisible, autoHide, collapsed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .alwaysVisible: return "Always visible"
        case .autoHide: return "Auto-hide, reveal on hover"
        case .collapsed: return "Collapse into a single button"
        }
    }
}

enum CollapseTrigger: String, Codable, CaseIterable, Identifiable {
    case hover, click
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum BackgroundStyle: String, Codable, CaseIterable, Identifiable {
    case notch, solid, transparent, glass
    var id: String { rawValue }
    var label: String {
        switch self {
        case .notch: return "Notch"
        case .solid: return "Solid"
        case .transparent: return "Transparent"
        case .glass: return "Liquid Glass"
        }
    }
}

enum DockEffect: String, Codable, CaseIterable, Identifiable {
    case none, snow, fireworks, sparkles, bubbles
    var id: String { rawValue }
    var label: String { self == .none ? "None" : rawValue.capitalized }
}

enum WidgetCategory: String, CaseIterable, Identifiable {
    case time = "Time", system = "System", productivity = "Productivity", files = "Files & Apps", fun = "Fun"
    var id: String { rawValue }
}

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case clock, date, battery, cpu, ram, gpu, network
    case pomodoro, clickCounter, metronome, stripe
    case shelf, appsStack, trash, liveDock, spaceApps
    case pet

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "Clock"
        case .date: return "Calendar"
        case .battery: return "Battery"
        case .cpu: return "CPU"
        case .ram: return "Memory"
        case .gpu: return "GPU"
        case .network: return "IP & Wi-Fi"
        case .pomodoro: return "Pomodoro"
        case .clickCounter: return "Click Counter"
        case .metronome: return "BPM Metronome"
        case .stripe: return "Stripe Revenue"
        case .shelf: return "Shelf"
        case .appsStack: return "Apps Stack"
        case .trash: return "Trash"
        case .liveDock: return "Live Dock"
        case .spaceApps: return "Space Awareness"
        case .pet: return "Dock Pet"
        }
    }

    var symbol: String {
        switch self {
        case .clock: return "clock"
        case .date: return "calendar"
        case .battery: return "battery.75percent"
        case .cpu: return "cpu"
        case .ram: return "memorychip"
        case .gpu: return "square.3.layers.3d"
        case .network: return "network"
        case .pomodoro: return "timer"
        case .clickCounter: return "hand.tap"
        case .metronome: return "metronome"
        case .stripe: return "dollarsign.circle"
        case .shelf: return "tray.and.arrow.down"
        case .appsStack: return "square.stack.3d.up"
        case .trash: return "trash"
        case .liveDock: return "dock.rectangle"
        case .spaceApps: return "rectangle.3.group"
        case .pet: return "pawprint"
        }
    }

    var summary: String {
        switch self {
        case .clock: return "Current time, 12/24-hour, optional seconds."
        case .date: return "Today's date as a calendar tile."
        case .battery: return "Battery level and charging state."
        case .cpu: return "Live CPU usage."
        case .ram: return "Live memory pressure."
        case .gpu: return "Live GPU utilisation."
        case .network: return "Local or public IP and Wi-Fi name. Click to copy."
        case .pomodoro: return "Focus / break timer. Click to start or pause."
        case .clickCounter: return "Counts every click. Right-click to reset."
        case .metronome: return "Click to start a metronome at your BPM."
        case .stripe: return "Your Stripe balance or today's revenue."
        case .shelf: return "Drop files to park them, drag them out later."
        case .appsStack: return "A stack of apps that opens as a grid."
        case .trash: return "Drop files to trash them. Click to open Trash."
        case .liveDock: return "Mirrors the native Dock, or just running apps."
        case .spaceApps: return "Apps with windows in the current Space."
        case .pet: return "A tiny pet that lives in your dock. Feed it!"
        }
    }

    var category: WidgetCategory {
        switch self {
        case .clock, .date, .pomodoro: return .time
        case .battery, .cpu, .ram, .gpu, .network: return .system
        case .clickCounter, .metronome, .stripe: return .productivity
        case .shelf, .appsStack, .trash, .liveDock, .spaceApps: return .files
        case .pet: return .fun
        }
    }

    /// Width in multiples of the dock's icon size.
    var widthUnits: CGFloat {
        switch self {
        case .clock: return 2.0
        case .network: return 2.6
        case .pomodoro: return 1.9
        case .clickCounter: return 1.5
        case .metronome: return 1.9
        case .stripe: return 2.1
        default: return 1
        }
    }

    var isInlineCollection: Bool { self == .liveDock || self == .spaceApps }
}

// MARK: - Dock item

struct DockItem: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case app, folder, link, widget, separator }

    var id = UUID()
    var kind: Kind
    var path: String?
    var url: String?
    var title: String?
    var customIconPath: String?
    var widget: WidgetKind?
    var paths: [String] = []
    var options: [String: String] = [:]

    init(kind: Kind) { self.kind = kind }

    enum CodingKeys: String, CodingKey { case id, kind, path, url, title, customIconPath, widget, paths, options }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        kind = c.value(.kind, .app)
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        url = try? c.decodeIfPresent(String.self, forKey: .url)
        title = try? c.decodeIfPresent(String.self, forKey: .title)
        customIconPath = try? c.decodeIfPresent(String.self, forKey: .customIconPath)
        widget = try? c.decodeIfPresent(WidgetKind.self, forKey: .widget)
        paths = c.value(.paths, [])
        options = c.value(.options, [:])
    }

    static func app(_ path: String) -> DockItem { var i = DockItem(kind: .app); i.path = path; return i }
    static func folder(_ path: String) -> DockItem { var i = DockItem(kind: .folder); i.path = path; return i }
    static func link(_ url: String, title: String?) -> DockItem {
        var i = DockItem(kind: .link); i.url = url; i.title = (title?.isEmpty ?? true) ? nil : title; return i
    }
    static func widget(_ kind: WidgetKind) -> DockItem { var i = DockItem(kind: .widget); i.widget = kind; return i }
    static func separator() -> DockItem { DockItem(kind: .separator) }

    var displayName: String {
        if let title, !title.isEmpty { return title }
        switch kind {
        case .app, .folder:
            guard let path else { return "Item" }
            return FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
        case .link:
            guard let url, let host = URL(string: url.contains("://") ? url : "https://\(url)")?.host else { return url ?? "Link" }
            return host.replacingOccurrences(of: "www.", with: "")
        case .widget: return widget?.title ?? "Widget"
        case .separator: return "Separator"
        }
    }

    var kindLabel: String {
        switch kind {
        case .app: return (path?.hasSuffix(".app") ?? false) ? "Application" : "File"
        case .folder: return "Folder Stack"
        case .link: return "Link · \(url ?? "")"
        case .widget: return "Widget"
        case .separator: return "Separator"
        }
    }

    /// Items that render as an icon (magnify, accept custom icons).
    var isIconLike: Bool {
        switch kind {
        case .app, .folder, .link: return true
        case .widget: return widget == .appsStack || widget == .shelf || widget == .trash
        case .separator: return false
        }
    }

    var supportsCustomIcon: Bool { isIconLike }

    var hasOptions: Bool {
        switch kind {
        case .separator: return false
        default: return true
        }
    }
}

// MARK: - Dock configuration

struct DockConfig: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = "Dock"
    var enabled = true

    // Position
    var screenID = "auto"            // "auto", "all", or a display UUID
    var edge: DockEdge = .top
    var alignment: DockAlignment = .center
    var offset: Double = 0
    var floatingOrientation: DockOrientation = .horizontal
    var floatX: Double = 0.5
    var floatY: Double = 0.35

    // Behavior
    var revealMode: RevealMode = .autoHide
    var collapseTrigger: CollapseTrigger = .hover
    var hideOnFullscreen = true
    var revealDelay: Double = 0.08
    var hideDelay: Double = 0.45
    var showCollapsedIndicator = true

    // Appearance
    var themeID = "notch"
    var backgroundStyle: BackgroundStyle = .notch
    var customBackground: RGBA?
    var customForeground: RGBA?
    var customAccent: RGBA?
    var iconSize: Double = 44
    var gap: Double = 8
    var scale: Double = 1
    var magnification: Double = 1.35
    var cornerRadius: Double = 22
    var showRunningIndicators = true
    var showLabels = true
    var effect: DockEffect = .none

    var items: [DockItem] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, name, enabled, screenID, edge, alignment, offset, floatingOrientation, floatX, floatY
        case revealMode, collapseTrigger, hideOnFullscreen, revealDelay, hideDelay, showCollapsedIndicator
        case themeID, backgroundStyle, customBackground, customForeground, customAccent
        case iconSize, gap, scale, magnification, cornerRadius, showRunningIndicators, showLabels, effect, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = DockConfig()
        id = c.value(.id, d.id)
        name = c.value(.name, d.name)
        enabled = c.value(.enabled, d.enabled)
        screenID = c.value(.screenID, d.screenID)
        edge = c.value(.edge, d.edge)
        alignment = c.value(.alignment, d.alignment)
        offset = c.value(.offset, d.offset)
        floatingOrientation = c.value(.floatingOrientation, d.floatingOrientation)
        floatX = c.value(.floatX, d.floatX)
        floatY = c.value(.floatY, d.floatY)
        revealMode = c.value(.revealMode, d.revealMode)
        collapseTrigger = c.value(.collapseTrigger, d.collapseTrigger)
        hideOnFullscreen = c.value(.hideOnFullscreen, d.hideOnFullscreen)
        revealDelay = c.value(.revealDelay, d.revealDelay)
        hideDelay = c.value(.hideDelay, d.hideDelay)
        showCollapsedIndicator = c.value(.showCollapsedIndicator, d.showCollapsedIndicator)
        themeID = c.value(.themeID, d.themeID)
        backgroundStyle = c.value(.backgroundStyle, d.backgroundStyle)
        customBackground = try? c.decodeIfPresent(RGBA.self, forKey: .customBackground)
        customForeground = try? c.decodeIfPresent(RGBA.self, forKey: .customForeground)
        customAccent = try? c.decodeIfPresent(RGBA.self, forKey: .customAccent)
        iconSize = c.value(.iconSize, d.iconSize)
        gap = c.value(.gap, d.gap)
        scale = c.value(.scale, d.scale)
        magnification = c.value(.magnification, d.magnification)
        cornerRadius = c.value(.cornerRadius, d.cornerRadius)
        showRunningIndicators = c.value(.showRunningIndicators, d.showRunningIndicators)
        showLabels = c.value(.showLabels, d.showLabels)
        effect = c.value(.effect, d.effect)
        items = c.value(.items, d.items)
    }

    var orientation: DockOrientation {
        switch edge {
        case .top, .bottom: return .horizontal
        case .left, .right: return .vertical
        case .floating: return floatingOrientation
        }
    }

    var scaledIcon: CGFloat { CGFloat(iconSize * scale) }
    var scaledGap: CGFloat { CGFloat(gap * scale) }

    var theme: DockTheme {
        var t = DockTheme.named(themeID)
        if backgroundStyle == .notch {
            t.background = RGBA(0, 0, 0, 1)
            if t.foreground.luminance < 0.5 { t.foreground = RGBA(1, 1, 1, 1) }
        }
        if let customBackground { t.background = customBackground }
        if let customForeground { t.foreground = customForeground }
        if let customAccent { t.accent = customAccent }
        return t
    }
}

// MARK: - Presets

extension DockConfig {
    private static func existing(_ paths: [String]) -> [DockItem] {
        paths.filter { FileManager.default.fileExists(atPath: $0) }.map { DockItem.app($0) }
    }

    static var downloadsPath: String {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? NSHomeDirectory() + "/Downloads"
    }

    static func notchAppDock() -> DockConfig {
        var d = DockConfig()
        d.name = "Notch Apps"
        d.items = existing([
            "/System/Library/CoreServices/Finder.app",
            "/Applications/Safari.app",
            "/System/Applications/Mail.app",
            "/System/Applications/Notes.app",
            "/System/Applications/Calendar.app",
            "/System/Applications/Music.app",
            "/System/Applications/Utilities/Terminal.app",
            "/System/Applications/System Settings.app",
        ])
        d.items.append(.separator())
        d.items.append(.folder(downloadsPath))
        d.items.append(.widget(.trash))
        return d
    }

    static func notchWidgetDock() -> DockConfig {
        var d = DockConfig()
        d.name = "Notch Widgets"
        d.iconSize = 46
        d.magnification = 1
        d.items = [.widget(.clock), .widget(.date), .widget(.battery), .widget(.cpu), .widget(.ram),
                   .widget(.pomodoro), .widget(.shelf), .widget(.pet)]
        return d
    }

    static func bottomGlassDock() -> DockConfig {
        var d = DockConfig()
        d.name = "Glass Dock"
        d.edge = .bottom
        d.backgroundStyle = .glass
        d.themeID = "classic"
        d.iconSize = 52
        d.magnification = 1.6
        d.items = [.widget(.liveDock)]
        return d
    }

    static func sideDock() -> DockConfig {
        var d = DockConfig()
        d.name = "Side Dock"
        d.edge = .left
        d.backgroundStyle = .solid
        d.themeID = "dark"
        d.items = [.widget(.spaceApps)]
        return d
    }

    static func floatingDock() -> DockConfig {
        var d = DockConfig()
        d.name = "Floating Dock"
        d.edge = .floating
        d.revealMode = .alwaysVisible
        d.backgroundStyle = .transparent
        d.themeID = "neon"
        d.effect = .sparkles
        d.items = [.widget(.clock), .widget(.metronome), .widget(.clickCounter)]
        return d
    }

    static func blank() -> DockConfig {
        var d = DockConfig()
        d.name = "New Dock"
        return d
    }
}

extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}
