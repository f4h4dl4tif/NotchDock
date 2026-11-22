import SwiftUI
import AppKit

final class SettingsModel: ObservableObject {
    static let shared = SettingsModel()
    enum Selection: Hashable { case general, dock(UUID) }
    @Published var selection: Selection?
}

final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show(dockID: UUID? = nil) {
        if let dockID { SettingsModel.shared.selection = .dock(dockID) }
        if SettingsModel.shared.selection == nil, let first = DockStore.shared.docks.first {
            SettingsModel.shared.selection = .dock(first.id)
        }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "NotchDock"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.minSize = NSSize(width: 760, height: 520)
            w.contentViewController = NSHostingController(
                rootView: SettingsView().environmentObject(DockStore.shared).environmentObject(SettingsModel.shared))
            w.setContentSize(NSSize(width: 920, height: 640))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: DockStore
    @EnvironmentObject var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selection) {
                Section("Docks") {
                    ForEach(store.docks) { dock in
                        HStack {
                            Label(dock.name, systemImage: dock.edge.symbol)
                            Spacer()
                            if !dock.enabled { Text("Off").font(.caption).foregroundStyle(.secondary) }
                        }
                        .tag(SettingsModel.Selection.dock(dock.id))
                        .contextMenu {
                            Button("Duplicate") { duplicate(dock) }
                            Button("Delete", role: .destructive) { delete(dock.id) }
                        }
                    }
                    .onMove { store.docks.move(fromOffsets: $0, toOffset: $1) }
                }
                Section("App") {
                    Label("General", systemImage: "gearshape").tag(SettingsModel.Selection.general)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 4) {
                    Menu {
                        Button("Notch App Dock") { add(.notchAppDock()) }
                        Button("Notch Widget Dock") { add(.notchWidgetDock()) }
                        Button("Glass Bottom Dock (Live Dock)") { add(.bottomGlassDock()) }
                        Button("Side Dock (Space Awareness)") { add(.sideDock()) }
                        Button("Floating Neon Dock") { add(.floatingDock()) }
                        Divider()
                        Button("Empty Dock") { add(.blank()) }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    Button {
                        if case .dock(let id) = model.selection { delete(id) }
                    } label: { Image(systemName: "minus") }
                    .buttonStyle(.borderless)
                    Spacer()
                }
                .padding(10)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            switch model.selection {
            case .general:
                GeneralSettingsView()
            case .dock(let id):
                if let binding = store.binding(for: id) {
                    DockEditor(dock: binding).id(id)
                } else {
                    placeholder
                }
            case .none:
                placeholder
            }
        }
    }

    private var placeholder: some View {
        Text("Select a dock or create a new one with +").foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func add(_ d: DockConfig) {
        var d = d
        // Avoid stacking on top of an existing dock at the same place.
        if store.docks.contains(where: { $0.edge == d.edge && $0.alignment == d.alignment && $0.edge != .floating }) && d.edge != .top {
            d.alignment = .trailing
        }
        store.docks.append(d)
        model.selection = .dock(d.id)
    }

    private func duplicate(_ d: DockConfig) {
        var copy = d
        copy.id = UUID()
        copy.name = d.name + " Copy"
        copy.items = d.items.map { var i = $0; i.id = UUID(); return i }
        store.docks.append(copy)
        model.selection = .dock(copy.id)
    }

    private func delete(_ id: UUID) {
        store.docks.removeAll { $0.id == id }
        model.selection = store.docks.first.map { .dock($0.id) } ?? .general
    }
}

// MARK: - Dock editor

struct DockEditor: View {
    @Binding var dock: DockConfig
    @VState private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: dock.edge.symbol).font(.title2).foregroundStyle(.secondary)
                TextField("Dock name", text: $dock.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .semibold))
                Spacer()
                Toggle("Enabled", isOn: $dock.enabled).toggleStyle(.switch)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 10)

            Picker("", selection: $tab) {
                Text("Items").tag(0)
                Text("Position").tag(1)
                Text("Behavior").tag(2)
                Text("Appearance").tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            Divider()

            Group {
                switch tab {
                case 0: ItemsEditor(dock: $dock)
                case 1: PositionEditor(dock: $dock)
                case 2: BehaviorEditor(dock: $dock)
                default: AppearanceEditor(dock: $dock)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var format: (Double) -> String = { String(Int($0)) }

    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: $value, in: range, step: step)
                Text(format(value)).monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: Position

struct PositionEditor: View {
    @Binding var dock: DockConfig

    var body: some View {
        Form {
            Section {
                Picker("Screen", selection: $dock.screenID) {
                    Text("Automatic (notch display, else main)").tag("auto")
                    Text("All screens").tag("all")
                    Divider()
                    ForEach(NSScreen.screens, id: \.stableID) { s in
                        Text(s.localizedName + (s.hasNotch ? "  · notch" : "")).tag(s.stableID)
                    }
                    if !["auto", "all"].contains(dock.screenID) && !NSScreen.screens.contains(where: { $0.stableID == dock.screenID }) {
                        Text("Disconnected display").tag(dock.screenID)
                    }
                }
            } header: { Text("Display") } footer: {
                Text("When a display disconnects, its docks hide automatically and return to their exact spot when it's back.")
            }

            Section("Edge") {
                Picker("Position", selection: $dock.edge) {
                    ForEach(DockEdge.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                if dock.edge == .floating {
                    Picker("Orientation", selection: $dock.floatingOrientation) {
                        ForEach(DockOrientation.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    SliderRow(title: "Horizontal", value: $dock.floatX, range: 0...1, step: 0.01) { "\(Int($0 * 100))%" }
                    SliderRow(title: "Vertical", value: $dock.floatY, range: 0...1, step: 0.01) { "\(Int($0 * 100))%" }
                    Text("Tip: drag the grip on the dock to move it anywhere.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Picker("Alignment", selection: $dock.alignment) {
                        ForEach(DockAlignment.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    SliderRow(title: "Offset", value: $dock.offset, range: -800...800, step: 1) { "\(Int($0))" }
                    if dock.offset != 0 { Button("Reset Offset") { dock.offset = 0 } }
                }
            }

            Section {
                Text("Docks placed on the same screen, edge and alignment are combined into one stack — e.g. the notch app dock and the notch widget dock reveal together from the notch. The first dock in the sidebar sets the stack's position, behavior and notch style.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Behavior

struct BehaviorEditor: View {
    @Binding var dock: DockConfig

    var body: some View {
        Form {
            Section("Visibility") {
                Picker("Mode", selection: $dock.revealMode) {
                    ForEach(RevealMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                if dock.revealMode == .collapsed {
                    Picker("Expand with", selection: $dock.collapseTrigger) {
                        ForEach(CollapseTrigger.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if dock.revealMode == .autoHide {
                    Toggle("Show a small indicator while hidden", isOn: $dock.showCollapsedIndicator)
                    Text("On a display with a notch, the hidden dock lives inside the notch itself — hover the notch to reveal it.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Timing") {
                SliderRow(title: "Reveal delay", value: $dock.revealDelay, range: 0...1, step: 0.02) { String(format: "%.2fs", $0) }
                SliderRow(title: "Hide delay", value: $dock.hideDelay, range: 0...3, step: 0.05) { String(format: "%.2fs", $0) }
            }
            Section("Fullscreen") {
                Toggle("Hide when an app is fullscreen", isOn: $dock.hideOnFullscreen)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Appearance

struct AppearanceEditor: View {
    @Binding var dock: DockConfig

    var body: some View {
        Form {
            Section("Theme") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(DockTheme.all) { t in
                        ThemeSwatch(theme: t, selected: dock.themeID == t.id)
                            .onTapGesture { dock.themeID = t.id }
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Background") {
                Picker("Style", selection: $dock.backgroundStyle) {
                    ForEach(BackgroundStyle.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                ColorOverrideRow(title: "Custom background", value: $dock.customBackground, fallback: DockTheme.named(dock.themeID).background)
                ColorOverrideRow(title: "Custom icon & text color", value: $dock.customForeground, fallback: DockTheme.named(dock.themeID).foreground)
                ColorOverrideRow(title: "Custom accent", value: $dock.customAccent, fallback: DockTheme.named(dock.themeID).accent)
                SliderRow(title: "Corner radius", value: $dock.cornerRadius, range: 0...40)
            }
            Section("Size") {
                SliderRow(title: "Icon size", value: $dock.iconSize, range: 20...96)
                SliderRow(title: "Gap", value: $dock.gap, range: 0...30)
                SliderRow(title: "Dock scale", value: $dock.scale, range: 0.5...2, step: 0.05) { String(format: "%.2f×", $0) }
                SliderRow(title: "Hover magnification", value: $dock.magnification, range: 1...2.5, step: 0.05) {
                    $0 <= 1.01 ? "Off" : String(format: "%.2f×", $0)
                }
            }
            Section("Details") {
                Toggle("Show running-app indicators", isOn: $dock.showRunningIndicators)
                Toggle("Show labels on hover", isOn: $dock.showLabels)
                Picker("Background effect", selection: $dock.effect) {
                    ForEach(DockEffect.allCases) { Text($0.label).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct ColorOverrideRow: View {
    let title: String
    @Binding var value: RGBA?
    let fallback: RGBA

    var body: some View {
        HStack {
            Toggle(title, isOn: Binding(get: { value != nil }, set: { value = $0 ? fallback : nil }))
            Spacer()
            if value != nil {
                ColorPicker("", selection: Binding(get: { (value ?? fallback).color }, set: { value = RGBA(color: $0) }),
                            supportsOpacity: true)
                    .labelsHidden()
            }
        }
    }
}

struct ThemeSwatch: View {
    let theme: DockTheme
    let selected: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(theme.background.color)
                RoundedRectangle(cornerRadius: 10).stroke(theme.border.color, lineWidth: theme.glow ? 1.5 : 0.5)
                HStack(spacing: 4) {
                    Circle().fill(theme.accent.color).frame(width: 12)
                    RoundedRectangle(cornerRadius: 3).fill(theme.foreground.color).frame(width: 12, height: 12)
                    RoundedRectangle(cornerRadius: 3).fill(theme.foreground.color.opacity(0.5)).frame(width: 12, height: 12)
                }
            }
            .frame(height: 40)
            .shadow(color: theme.glow ? theme.border.color.opacity(0.6) : .clear, radius: 5)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor, lineWidth: selected ? 2.5 : 0).padding(-3))
            Text(theme.name).font(.caption).lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    @EnvironmentObject var store: DockStore
    @VState private var confirmReset = false

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch NotchDock at login", isOn: Binding(
                    get: { store.general.launchAtLogin },
                    set: { store.general.launchAtLogin = $0; SystemIntegration.setLaunchAtLogin($0) }))
            }
            Section {
                Toggle("Hide the macOS Dock", isOn: Binding(
                    get: { store.general.hideNativeDock },
                    set: { store.general.hideNativeDock = $0; SystemIntegration.setNativeDockHidden($0) }))
            } header: { Text("Native Dock") } footer: {
                Text("NotchDock works independently of the native Dock. Run both, or hide the native Dock and let NotchDock take over. Turning this off restores the native Dock.")
            }
            Section("Data") {
                Button("Reveal Settings Folder in Finder") { NSWorkspace.shared.open(DockStore.supportDir) }
                Button("Reset All Docks to Defaults…", role: .destructive) { confirmReset = true }
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                Text("Hover the notch (or the edge of the screen) to reveal your docks. Right-click any icon or widget for more options.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset all docks?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { store.resetToDefaults() }
        } message: { Text("This replaces all your docks with the default notch app and widget docks.") }
    }
}
