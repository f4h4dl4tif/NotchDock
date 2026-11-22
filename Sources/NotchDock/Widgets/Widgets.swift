import SwiftUI
import AppKit

// MARK: - Host

struct WidgetHost: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat

    var body: some View {
        let s = dock.scaledIcon
        switch item.widget ?? .clock {
        case .clock: ClockWidget(item: item, dock: dock, size: s)
        case .date: DateWidget(item: item, dock: dock, size: s)
        case .battery: BatteryWidget(item: item, dock: dock, size: s)
        case .cpu: StatWidget(item: item, dock: dock, size: s, kind: .cpu)
        case .ram: StatWidget(item: item, dock: dock, size: s, kind: .ram)
        case .gpu: StatWidget(item: item, dock: dock, size: s, kind: .gpu)
        case .network: NetworkWidget(item: item, dock: dock, size: s)
        case .pomodoro: PomodoroWidget(item: item, dock: dock, size: s, model: WidgetRuntime.shared.pomodoro(for: item))
        case .clickCounter: CounterWidget(item: item, dock: dock, size: s)
        case .metronome: MetronomeWidget(item: item, dock: dock, size: s, model: WidgetRuntime.shared.metronome(for: item))
        case .stripe: StripeWidget(item: item, dock: dock, size: s, model: WidgetRuntime.shared.stripe(for: item))
        case .shelf: ShelfWidget(item: item, dock: dock, state: state, magnification: magnification)
        case .appsStack: AppsStackWidget(item: item, dock: dock, state: state, magnification: magnification)
        case .trash: TrashWidget(item: item, dock: dock, magnification: magnification)
        case .liveDock: AppCollectionWidget(item: item, dock: dock, mode: .live)
        case .spaceApps: AppCollectionWidget(item: item, dock: dock, mode: .space)
        case .pet: PetWidget(item: item, dock: dock, size: s)
        }
    }
}

struct WidgetTile<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder var content: () -> Content
    @Environment(\.dockTheme) private var theme

    var body: some View {
        content()
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: min(height * 0.28, 14), style: .continuous)
                .fill(theme.foreground.color.opacity(0.08)))
            .foregroundStyle(theme.foreground.color)
            .contentShape(Rectangle())
    }
}

struct RingGauge: View {
    let value: Double
    let label: String
    let size: CGFloat
    var tint: Color
    @Environment(\.dockTheme) private var theme

    var body: some View {
        let lw = max(2.5, size * 0.075)
        ZStack {
            Circle().stroke(theme.foreground.color.opacity(0.15), lineWidth: lw)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(tint, style: StrokeStyle(lineWidth: lw, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.6), value: value)
            VStack(spacing: -1) {
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: size * 0.22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(label)
                    .font(.system(size: size * 0.14, weight: .medium))
                    .opacity(0.7)
            }
        }
        .padding(size * 0.1)
    }
}

private func gaugeColor(_ v: Double, accent: Color) -> Color {
    v > 0.85 ? .red : (v > 0.65 ? .orange : accent)
}

// MARK: - Time

struct ClockWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @Environment(\.dockActive) private var active

    var body: some View {
        let h24 = item.options["h24"] == "1"
        let seconds = item.options["seconds"] == "1"
        WidgetTile(width: size * WidgetKind.clock.widthUnits, height: size) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let f = DateFormatter()
                let _ = f.dateFormat = h24 ? (seconds ? "HH:mm:ss" : "HH:mm") : (seconds ? "h:mm:ss" : "h:mm")
                VStack(spacing: 0) {
                    Text(f.string(from: ctx.date))
                        .font(.system(size: size * (seconds ? 0.3 : 0.38), weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(subtitle(ctx.date, h24: h24))
                        .font(.system(size: size * 0.16, weight: .medium))
                        .opacity(0.65)
                }
            }
        }
        .onTapGesture { Launcher.openPath("/System/Applications/Clock.app") }
        .contextMenu {
            Button(h24 ? "Use 12-hour" : "Use 24-hour") { toggle("h24") }
            Button(seconds ? "Hide Seconds" : "Show Seconds") { toggle("seconds") }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }

    private func subtitle(_ d: Date, h24: Bool) -> String {
        let f = DateFormatter()
        f.dateFormat = h24 ? "EEE d" : "a · EEE"
        return f.string(from: d).uppercased()
    }

    private func toggle(_ key: String) {
        DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) {
            $0.options[key] = $0.options[key] == "1" ? "0" : "1"
        }
    }
}

struct DateWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @Environment(\.dockTheme) private var theme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            WidgetTile(width: size, height: size) {
                VStack(spacing: 0) {
                    Text(ctx.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size: size * 0.17, weight: .bold))
                        .foregroundStyle(Color.red)
                    Text(ctx.date.formatted(.dateTime.day()))
                        .font(.system(size: size * 0.44, weight: .medium, design: .rounded))
                        .padding(.top, -2)
                }
            }
        }
        .onTapGesture { Launcher.openPath("/System/Applications/Calendar.app") }
        .contextMenu { CommonItemMenu(item: item, dock: dock) }
    }
}

// MARK: - System

struct BatteryWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @ObservedObject private var monitor = SystemMonitor.shared
    @Environment(\.dockTheme) private var theme

    var body: some View {
        WidgetTile(width: size, height: size) {
            if let b = monitor.battery {
                let tint: Color = b.charging || b.onAC ? .green : (b.percent < 0.2 ? .red : theme.accent.color)
                ZStack {
                    RingGauge(value: b.percent, label: "", size: size, tint: tint)
                    if b.charging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: size * 0.14))
                            .foregroundStyle(tint)
                            .offset(y: size * 0.2)
                    }
                }
            } else {
                VStack(spacing: 2) {
                    Image(systemName: "powerplug.fill").font(.system(size: size * 0.3))
                    Text("AC").font(.system(size: size * 0.16, weight: .medium)).opacity(0.7)
                }
            }
        }
        .onTapGesture {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
        }
        .contextMenu { CommonItemMenu(item: item, dock: dock) }
        .help(monitor.battery.map { "Battery \(Int($0.percent * 100))%\($0.charging ? " · charging" : "")" } ?? "Power adapter")
    }
}

struct StatWidget: View {
    enum Kind { case cpu, ram, gpu }
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    let kind: Kind
    @ObservedObject private var monitor = SystemMonitor.shared
    @Environment(\.dockTheme) private var theme

    var body: some View {
        let (value, label): (Double, String) = {
            switch kind {
            case .cpu: return (monitor.cpu, "CPU")
            case .ram: return (monitor.ram, "RAM")
            case .gpu: return (monitor.gpu ?? 0, "GPU")
            }
        }()
        WidgetTile(width: size, height: size) {
            RingGauge(value: value, label: label, size: size, tint: gaugeColor(value, accent: theme.accent.color))
        }
        .onTapGesture { Launcher.openPath("/System/Applications/Utilities/Activity Monitor.app") }
        .contextMenu { CommonItemMenu(item: item, dock: dock) }
        .help(kind == .ram ? String(format: "%.1f GB used", monitor.ramUsedGB) : label)
    }
}

struct NetworkWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @ObservedObject private var monitor = SystemMonitor.shared
    @VState private var copied = false

    var body: some View {
        let usePublic = item.options["public"] == "1"
        let ip = (usePublic ? monitor.publicIP : monitor.localIP) ?? "Offline"
        WidgetTile(width: size * WidgetKind.network.widthUnits, height: size) {
            VStack(spacing: 2) {
                Text(copied ? "Copied!" : ip)
                    .font(.system(size: size * 0.24, weight: .semibold, design: .monospaced))
                    .lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 3) {
                    Image(systemName: monitor.wifiName != nil ? "wifi" : "network")
                    Text(monitor.wifiName ?? (usePublic ? "Public IP" : "Local IP")).lineLimit(1)
                }
                .font(.system(size: size * 0.15, weight: .medium))
                .opacity(0.7)
            }
            .padding(.horizontal, 6)
        }
        .onAppear { if usePublic { monitor.wantsPublicIP = true } }
        .onChange(of: usePublic) { _, v in if v { monitor.wantsPublicIP = true } }
        .onTapGesture {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(ip, forType: .string)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        }
        .contextMenu {
            Button(usePublic ? "Show Local IP" : "Show Public IP") {
                DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.options["public"] = usePublic ? "0" : "1" }
            }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }
}

// MARK: - Productivity

struct PomodoroWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @ObservedObject var model: PomodoroModel
    @Environment(\.dockTheme) private var theme

    var body: some View {
        WidgetTile(width: size * WidgetKind.pomodoro.widthUnits, height: size) {
            HStack(spacing: size * 0.12) {
                ZStack {
                    Circle().stroke(theme.foreground.color.opacity(0.15), lineWidth: 3)
                    Circle().trim(from: 0, to: model.progress)
                        .stroke(model.isBreak ? Color.green : Color.red, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: model.running ? "pause.fill" : "play.fill")
                        .font(.system(size: size * 0.16))
                }
                .frame(width: size * 0.48, height: size * 0.48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.timeString)
                        .font(.system(size: size * 0.27, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(model.isBreak ? "Break" : "Pomodoro")
                        .font(.system(size: size * 0.15, weight: .medium))
                        .opacity(0.65)
                }
            }
        }
        .onTapGesture { model.toggle() }
        .onAppear { model.configure(item: item) }
        .onChange(of: item.options) { _, _ in model.configure(item: item) }
        .contextMenu {
            Button(model.running ? "Pause" : "Start") { model.toggle() }
            Button("Reset") { model.reset() }
            Button(model.isBreak ? "Skip to Focus" : "Skip to Break") { model.skip() }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }
}

struct CounterWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @VState private var pop = false

    var body: some View {
        let count = Int(item.options["count"] ?? "0") ?? 0
        WidgetTile(width: size * WidgetKind.clickCounter.widthUnits, height: size) {
            VStack(spacing: 0) {
                Text("\(count)")
                    .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .scaleEffect(pop ? 1.18 : 1)
                Text(count == 1 ? "Click" : "Clicks")
                    .font(.system(size: size * 0.15, weight: .medium))
                    .opacity(0.65)
            }
        }
        .onTapGesture {
            set(count + 1)
            withAnimation(.spring(response: 0.15, dampingFraction: 0.4)) { pop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation(.spring) { pop = false } }
        }
        .contextMenu {
            Button("Reset") { set(0) }
            Button("Subtract One") { set(max(0, count - 1)) }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }

    private func set(_ v: Int) {
        DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.options["count"] = String(v) }
    }
}

struct MetronomeWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @ObservedObject var model: MetronomeModel
    @Environment(\.dockTheme) private var theme

    var body: some View {
        WidgetTile(width: size * WidgetKind.metronome.widthUnits, height: size) {
            HStack(spacing: size * 0.1) {
                Circle()
                    .fill(model.running && model.beat ? theme.accent.color : theme.foreground.color.opacity(0.2))
                    .frame(width: size * 0.16, height: size * 0.16)
                VStack(spacing: 0) {
                    Text("\(model.bpm)")
                        .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("BPM").font(.system(size: size * 0.15, weight: .medium)).opacity(0.65)
                }
            }
        }
        .onTapGesture { model.toggle() }
        .onAppear { model.bpm = Int(item.options["bpm"] ?? "120") ?? 120 }
        .contextMenu {
            Button(model.running ? "Stop" : "Start") { model.toggle() }
            Button("Tap Tempo") { model.tap(); save() }
            Menu("Tempo") {
                ForEach([60, 80, 90, 100, 110, 120, 128, 140, 160, 180], id: \.self) { b in
                    Button("\(b) BPM") { model.bpm = b; save() }
                }
            }
            Button("Faster (+5)") { model.bpm = min(300, model.bpm + 5); save() }
            Button("Slower (−5)") { model.bpm = max(30, model.bpm - 5); save() }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }

    private func save() {
        let b = model.bpm
        DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.options["bpm"] = String(b) }
    }
}

struct StripeWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @ObservedObject var model: StripeModel

    var body: some View {
        WidgetTile(width: size * WidgetKind.stripe.widthUnits, height: size) {
            HStack(spacing: size * 0.12) {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.1).fill(Color(red: 0.39, green: 0.36, blue: 1))
                    Text("S").font(.system(size: size * 0.26, weight: .heavy)).foregroundStyle(.white)
                }
                .frame(width: size * 0.42, height: size * 0.42)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.text)
                        .font(.system(size: size * 0.26, weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(model.subtitle).font(.system(size: size * 0.14, weight: .medium)).opacity(0.65)
                }
            }
            .padding(.horizontal, 6)
        }
        .onAppear { model.start(metric: item.options["metric"] ?? "today") }
        .onTapGesture { NSWorkspace.shared.open(URL(string: "https://dashboard.stripe.com")!) }
        .contextMenu {
            Button("Refresh") { model.refresh() }
            Button("Set API Key…") { SettingsWindowController.shared.show(dockID: dock.id) }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }
}

// MARK: - Files & apps

struct ShelfWidget: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat
    @VState private var targeted = false

    var body: some View {
        IconTile(image: IconProvider.icon(for: item), symbol: item.paths.isEmpty ? "tray" : "tray.full.fill",
                 size: dock.scaledIcon, magnification: magnification,
                 label: item.paths.isEmpty ? "Shelf" : "Shelf · \(item.paths.count)", showLabel: dock.showLabels,
                 targeted: targeted || state.openTray == item.id,
                 badge: item.paths.isEmpty ? nil : "\(item.paths.count)", edge: dock.edge, orientation: dock.orientation)
            .onTapGesture { state.openTray = state.openTray == item.id ? nil : item.id }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                loadFileURLs(providers) { urls in
                    DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { it in
                        for u in urls where !it.paths.contains(u.path) { it.paths.append(u.path) }
                    }
                }
                return true
            }
            .contextMenu {
                if !item.paths.isEmpty {
                    Button("Clear Shelf") { DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.paths.removeAll() } }
                    Divider()
                }
                CommonItemMenu(item: item, dock: dock)
            }
    }
}

struct AppsStackWidget: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat

    var body: some View {
        Group {
            if item.customIconPath != nil || item.paths.isEmpty {
                IconTile(image: IconProvider.icon(for: item), symbol: "square.stack.3d.up.fill",
                         size: dock.scaledIcon, magnification: magnification,
                         label: item.displayName, showLabel: dock.showLabels,
                         targeted: state.openTray == item.id, edge: dock.edge, orientation: dock.orientation)
            } else {
                stackPreview
            }
        }
        .onTapGesture { state.openTray = state.openTray == item.id ? nil : item.id }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            loadFileURLs(providers) { urls in
                DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { it in
                    for u in urls where u.pathExtension == "app" && !it.paths.contains(u.path) { it.paths.append(u.path) }
                }
            }
            return true
        }
        .contextMenu { CommonItemMenu(item: item, dock: dock) }
        .help(item.displayName)
    }

    private var stackPreview: some View {
        let s = dock.scaledIcon
        let first = Array(item.paths.prefix(3))
        return ZStack {
            ForEach(Array(first.enumerated().reversed()), id: \.offset) { idx, p in
                Image(nsImage: IconProvider.fileIcon(p)).resizable().interpolation(.high)
                    .frame(width: s * 0.72, height: s * 0.72)
                    .rotationEffect(.degrees(Double(idx) * 9 - 9))
                    .offset(x: CGFloat(idx) * s * 0.08 - s * 0.08)
            }
        }
        .frame(width: s, height: s)
        .scaleEffect(magnification, anchor: dock.edge == .top ? .top : .bottom)
    }
}

struct TrashWidget: View {
    let item: DockItem
    let dock: DockConfig
    let magnification: CGFloat
    @VState private var targeted = false
    @VState private var full = false

    var body: some View {
        let img = item.customIconPath.flatMap { IconProvider.image(atPath: $0) }
            ?? NSImage(named: full ? NSImage.trashFullName : NSImage.trashEmptyName)
        IconTile(image: img, symbol: "trash", size: dock.scaledIcon, magnification: magnification,
                 label: "Trash", showLabel: dock.showLabels, targeted: targeted,
                 edge: dock.edge, orientation: dock.orientation)
            .onTapGesture { Launcher.openTrash() }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                loadFileURLs(providers) { urls in Launcher.trash(urls); full = true }
                return true
            }
            .onAppear(perform: refresh)
            .contextMenu {
                Button("Open Trash") { Launcher.openTrash() }
                Button("Empty Trash…") { Launcher.emptyTrash(); full = false }
                Divider()
                CommonItemMenu(item: item, dock: dock)
            }
    }

    private func refresh() {
        let trash = URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")
        let n = (try? FileManager.default.contentsOfDirectory(atPath: trash.path).filter { !$0.hasPrefix(".") }.count) ?? 0
        full = n > 0
    }
}

/// Live Dock (mirror native Dock / running apps) and Space Awareness (apps in the current Space).
struct AppCollectionWidget: View {
    enum Mode { case live, space }
    let item: DockItem
    let dock: DockConfig
    let mode: Mode
    @ObservedObject private var running = RunningApps.shared

    var body: some View {
        let paths = currentPaths
        let layout = dock.orientation == .horizontal
            ? AnyLayout(HStackLayout(spacing: dock.scaledGap))
            : AnyLayout(VStackLayout(spacing: dock.scaledGap))
        layout {
            if paths.isEmpty {
                WidgetTile(width: dock.scaledIcon, height: dock.scaledIcon) {
                    Image(systemName: item.widget?.symbol ?? "app").font(.system(size: dock.scaledIcon * 0.4)).opacity(0.5)
                }
            }
            ForEach(paths, id: \.self) { p in
                MiniAppIcon(path: p, dock: dock, running: running.isRunning(path: p))
            }
        }
        .contextMenu {
            if mode == .live {
                let full = item.options["mode"] == "full"
                Button(full ? "Show Running Apps Only" : "Mirror the Full Dock") {
                    DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.options["mode"] = full ? "running" : "full" }
                }
                Divider()
            }
            CommonItemMenu(item: item, dock: dock)
        }
    }

    private var currentPaths: [String] {
        switch mode {
        case .space:
            return running.spacePaths
        case .live:
            if item.options["mode"] == "full" {
                var out = running.pinnedPaths
                for p in running.runningPaths where !out.contains(p) && !out.contains(where: { running.runningApp(path: $0)?.bundleURL?.path == p }) {
                    out.append(p)
                }
                return out
            }
            return running.runningPaths
        }
    }
}

struct MiniAppIcon: View {
    let path: String
    let dock: DockConfig
    let running: Bool
    @VState private var hovering = false
    @VState private var targeted = false

    var body: some View {
        IconTile(image: IconProvider.fileIcon(path), size: dock.scaledIcon, magnification: hovering ? min(1.25, CGFloat(dock.magnification)) : 1,
                 label: FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""),
                 showLabel: dock.showLabels, running: dock.showRunningIndicators && running, targeted: targeted,
                 edge: dock.edge, orientation: dock.orientation)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovering)
            .onHover { hovering = $0 }
            .onTapGesture { Launcher.openPath(path) }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                loadFileURLs(providers) { Launcher.open($0, withApp: path) }
                return true
            }
            .contextMenu {
                if let app = RunningApps.shared.runningApp(path: path) {
                    Button("Quit") { app.terminate() }
                }
                Button("Keep in This Dock") { DockStore.shared.addItems(dockID: dock.id, [.app(path)]) }
                Button("Show in Finder") { Launcher.revealInFinder(path) }
            }
    }
}

// MARK: - Fun

struct PetWidget: View {
    let item: DockItem
    let dock: DockConfig
    let size: CGFloat
    @Environment(\.dockActive) private var active
    @Environment(\.dockTheme) private var theme
    @VState private var reaction: (symbol: String, date: Date)?

    var body: some View {
        let now = Date()
        let lastFed = Double(item.options["lastFed"] ?? "") ?? now.timeIntervalSince1970
        let lastPet = Double(item.options["lastPet"] ?? "") ?? now.timeIntervalSince1970
        let hunger = max(0, 100 - (now.timeIntervalSince1970 - lastFed) / 180)      // empties over ~5h
        let joy = max(0, 100 - (now.timeIntervalSince1970 - lastPet) / 120)
        let hour = Calendar.current.component(.hour, from: now)
        let mood: PetMood = (hour < 7) ? .sleepy : (hunger < 30 ? .hungry : (joy < 30 ? .sad : .happy))
        let name = item.options["name"] ?? "Dot"

        WidgetTile(width: size * 1.1, height: size) {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !active)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                ZStack {
                    PetBody(mood: mood, t: t, color: theme.accent.color)
                        .frame(width: size * 0.66, height: size * 0.6)
                        .offset(y: mood == .sleepy ? 2 : -abs(sin(t * (mood == .happy ? 3 : 1.5))) * size * 0.06)
                    if let r = reaction, tl.date.timeIntervalSince(r.date) < 1.2 {
                        let p = tl.date.timeIntervalSince(r.date) / 1.2
                        Image(systemName: r.symbol)
                            .font(.system(size: size * 0.2))
                            .foregroundStyle(r.symbol == "heart.fill" ? Color.pink : Color.orange)
                            .offset(x: size * 0.25, y: -size * 0.2 - p * size * 0.25)
                            .opacity(1 - p)
                    }
                    if mood == .sleepy {
                        Text("z").font(.system(size: size * 0.16, weight: .bold))
                            .offset(x: size * 0.28, y: -size * 0.25 - CGFloat(sin(t)) * 3)
                            .opacity(0.7)
                    }
                }
            }
        }
        .help("\(name) · \(mood.label) · food \(Int(hunger))% · joy \(Int(joy))%")
        .onTapGesture {
            reaction = ("heart.fill", Date())
            save("lastPet")
        }
        .contextMenu {
            Text("\(name) is \(mood.label.lowercased())")
            Button("Feed \(name)") { reaction = ("carrot.fill", Date()); save("lastFed") }
            Button("Pet \(name)") { reaction = ("heart.fill", Date()); save("lastPet") }
            Divider()
            CommonItemMenu(item: item, dock: dock)
        }
    }

    private func save(_ key: String) {
        let ts = String(Date().timeIntervalSince1970)
        DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.options[key] = ts }
    }
}

enum PetMood {
    case happy, hungry, sad, sleepy
    var label: String {
        switch self {
        case .happy: return "Happy"
        case .hungry: return "Hungry"
        case .sad: return "Lonely"
        case .sleepy: return "Sleeping"
        }
    }
}

struct PetBody: View {
    let mood: PetMood
    let t: Double
    let color: Color

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let blink = mood == .sleepy || (t.truncatingRemainder(dividingBy: 4) < 0.15)
            ZStack {
                Ellipse()
                    .fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w, height: h * (1 + 0.03 * sin(t * 2)))
                // ears
                HStack(spacing: w * 0.38) {
                    Circle().fill(color.opacity(0.9)).frame(width: w * 0.22)
                    Circle().fill(color.opacity(0.9)).frame(width: w * 0.22)
                }
                .offset(y: -h * 0.42)
                // eyes
                HStack(spacing: w * 0.22) {
                    eye(w: w, h: h, closed: blink)
                    eye(w: w, h: h, closed: blink)
                }
                .offset(y: -h * 0.06)
                // mouth
                Mouth(mood: mood)
                    .stroke(Color.black.opacity(0.75), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: w * 0.22, height: h * 0.12)
                    .offset(y: h * 0.18)
                // cheeks
                if mood == .happy {
                    HStack(spacing: w * 0.46) {
                        Circle().fill(Color.pink.opacity(0.5)).frame(width: w * 0.12)
                        Circle().fill(Color.pink.opacity(0.5)).frame(width: w * 0.12)
                    }
                    .offset(y: h * 0.1)
                }
            }
            .frame(width: w, height: h)
        }
    }

    @ViewBuilder private func eye(w: CGFloat, h: CGFloat, closed: Bool) -> some View {
        if closed {
            Capsule().fill(Color.black.opacity(0.8)).frame(width: w * 0.12, height: 1.6)
        } else {
            Ellipse().fill(Color.black.opacity(0.85)).frame(width: w * 0.1, height: h * 0.18)
                .overlay(Circle().fill(.white).frame(width: w * 0.035).offset(x: w * 0.015, y: -h * 0.03))
        }
    }
}

struct Mouth: Shape {
    let mood: PetMood
    func path(in r: CGRect) -> Path {
        var p = Path()
        switch mood {
        case .happy:
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY * 1.6))
        case .sad, .hungry:
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.4))
        case .sleepy:
            p.addEllipse(in: CGRect(x: r.midX - r.height * 0.3, y: r.minY, width: r.height * 0.6, height: r.height * 0.6))
        }
        return p
    }
}
