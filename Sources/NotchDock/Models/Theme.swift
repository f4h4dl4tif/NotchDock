import SwiftUI
import AppKit

struct RGBA: Codable, Hashable {
    var r: Double, g: Double, b: Double, a: Double

    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(hex: UInt32, alpha: Double = 1) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
        a = alpha
    }

    init(color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        r = Double(ns.redComponent); g = Double(ns.greenComponent); b = Double(ns.blueComponent); a = Double(ns.alphaComponent)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
}

struct DockTheme: Identifiable, Hashable {
    let id: String
    let name: String
    var background: RGBA
    var foreground: RGBA
    var accent: RGBA
    var border: RGBA
    var glow = false

    static let all: [DockTheme] = [
        DockTheme(id: "notch", name: "Notch", background: RGBA(0, 0, 0), foreground: RGBA(1, 1, 1),
                  accent: RGBA(hex: 0x0A84FF), border: RGBA(1, 1, 1, 0.08)),
        DockTheme(id: "classic", name: "Classic macOS", background: RGBA(0.93, 0.93, 0.95, 0.82), foreground: RGBA(0.1, 0.1, 0.12),
                  accent: RGBA(hex: 0x007AFF), border: RGBA(1, 1, 1, 0.6)),
        DockTheme(id: "dark", name: "Dark", background: RGBA(0.11, 0.11, 0.13, 0.9), foreground: RGBA(0.96, 0.96, 0.98),
                  accent: RGBA(hex: 0x0A84FF), border: RGBA(1, 1, 1, 0.12)),
        DockTheme(id: "graphite", name: "Graphite", background: RGBA(0.28, 0.29, 0.31, 0.9), foreground: RGBA(0.95, 0.95, 0.95),
                  accent: RGBA(hex: 0x98989D), border: RGBA(1, 1, 1, 0.15)),
        DockTheme(id: "ocean", name: "Ocean", background: RGBA(hex: 0x0B3D5C, alpha: 0.92), foreground: RGBA(0.9, 0.97, 1),
                  accent: RGBA(hex: 0x4FD1FF), border: RGBA(hex: 0x4FD1FF, alpha: 0.3)),
        DockTheme(id: "sunset", name: "Sunset", background: RGBA(hex: 0x6B2348, alpha: 0.92), foreground: RGBA(1, 0.94, 0.9),
                  accent: RGBA(hex: 0xFF9F43), border: RGBA(hex: 0xFF9F43, alpha: 0.35)),
        DockTheme(id: "forest", name: "Forest", background: RGBA(hex: 0x1E3B2C, alpha: 0.92), foreground: RGBA(0.9, 1, 0.92),
                  accent: RGBA(hex: 0x6EE7A0), border: RGBA(hex: 0x6EE7A0, alpha: 0.3)),
        DockTheme(id: "lavender", name: "Lavender", background: RGBA(hex: 0xE9E1FF, alpha: 0.88), foreground: RGBA(hex: 0x2D1B5A),
                  accent: RGBA(hex: 0x7C5CFF), border: RGBA(1, 1, 1, 0.7)),
        DockTheme(id: "candy", name: "Candy", background: RGBA(hex: 0xFFD6E8, alpha: 0.9), foreground: RGBA(hex: 0x5A1036),
                  accent: RGBA(hex: 0xFF3D8B), border: RGBA(1, 1, 1, 0.7)),
        DockTheme(id: "neon", name: "Neon Magenta", background: RGBA(0.04, 0.0, 0.06, 0.88), foreground: RGBA(1, 0.88, 1),
                  accent: RGBA(hex: 0xFF2BD6), border: RGBA(hex: 0xFF2BD6), glow: true),
        DockTheme(id: "neonCyan", name: "Neon Cyan", background: RGBA(0.0, 0.03, 0.06, 0.88), foreground: RGBA(0.85, 1, 1),
                  accent: RGBA(hex: 0x00F0FF), border: RGBA(hex: 0x00F0FF), glow: true),
        DockTheme(id: "matrix", name: "Neon Green", background: RGBA(0.0, 0.04, 0.0, 0.9), foreground: RGBA(0.75, 1, 0.75),
                  accent: RGBA(hex: 0x39FF14), border: RGBA(hex: 0x39FF14), glow: true),
    ]

    static func named(_ id: String) -> DockTheme { all.first { $0.id == id } ?? all[0] }
}

private struct DockThemeKey: EnvironmentKey { static let defaultValue = DockTheme.all[0] }
private struct DockActiveKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    var dockTheme: DockTheme {
        get { self[DockThemeKey.self] }
        set { self[DockThemeKey.self] = newValue }
    }
    /// True while the dock is expanded/visible; animated widgets pause when false.
    var dockActive: Bool {
        get { self[DockActiveKey.self] }
        set { self[DockActiveKey.self] = newValue }
    }
}
