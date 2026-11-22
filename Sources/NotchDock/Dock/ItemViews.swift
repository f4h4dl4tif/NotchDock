import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Item router

struct DockItemView: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat

    var body: some View {
        switch item.kind {
        case .app: AppItemView(item: item, dock: dock, state: state, magnification: magnification)
        case .folder: FolderItemView(item: item, dock: dock, state: state, magnification: magnification)
        case .link: LinkItemView(item: item, dock: dock, state: state, magnification: magnification)
        case .separator: SeparatorView(item: item, dock: dock)
        case .widget: WidgetHost(item: item, dock: dock, state: state, magnification: magnification)
        }
    }
}

// MARK: - Icon tile

struct IconTile: View {
    let image: NSImage?
    var symbol: String = "questionmark.app"
    let size: CGFloat
    let magnification: CGFloat
    let label: String
    let showLabel: Bool
    var running = false
    var targeted = false
    var badge: String? = nil
    let edge: DockEdge
    let orientation: DockOrientation

    @Environment(\.dockTheme) private var theme
    @VState private var hovering = false

    private var anchor: UnitPoint {
        switch edge {
        case .top: return .top
        case .bottom: return .bottom
        case .left: return .leading
        case .right: return .trailing
        case .floating: return orientation == .horizontal ? .bottom : .leading
        }
    }

    var body: some View {
        let m = magnification * (targeted ? 1.15 : 1)
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(theme.foreground.color.opacity(0.1))
                Image(systemName: symbol)
                    .resizable().scaledToFit()
                    .padding(size * 0.24)
                    .foregroundStyle(theme.foreground.color)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            if let badge {
                Text(badge)
                    .font(.system(size: max(9, size * 0.22), weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(Color.red))
                    .offset(x: 4, y: -4)
            }
        }
        .scaleEffect(m, anchor: anchor)
        .overlay(alignment: indicatorAlignment) {
            if running {
                Circle().fill(theme.foreground.color.opacity(0.85))
                    .frame(width: 4, height: 4)
                    .offset(indicatorOffset(m))
            }
        }
        .overlay(alignment: labelAlignment) {
            if hovering && showLabel {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.foreground.color)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(theme.background.color.opacity(max(theme.background.a, 0.92))))
                    .overlay(Capsule().stroke(theme.border.color.opacity(0.6), lineWidth: 0.5))
                    .fixedSize()
                    .offset(labelOffset(m))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }

    private var indicatorAlignment: Alignment {
        switch edge {
        case .left: return .leading
        case .right: return .trailing
        case .top: return .top
        default: return .bottom
        }
    }

    private func indicatorOffset(_ m: CGFloat) -> CGSize {
        switch edge {
        case .left: return CGSize(width: -5, height: 0)
        case .right: return CGSize(width: 5, height: 0)
        case .top: return CGSize(width: 0, height: -4)
        default: return CGSize(width: 0, height: 5)
        }
    }

    private var labelAlignment: Alignment {
        switch edge {
        case .top: return .bottom
        case .left: return .trailing
        case .right: return .leading
        default: return .top
        }
    }

    private func labelOffset(_ m: CGFloat) -> CGSize {
        let grow = (m - 1) * size
        switch edge {
        case .top: return CGSize(width: 0, height: 28 + grow)
        case .left: return CGSize(width: 0, height: 0).applying(x: size * 0.5 + 36 + grow)
        case .right: return CGSize(width: 0, height: 0).applying(x: -(size * 0.5 + 36 + grow))
        default: return CGSize(width: 0, height: -(28 + grow))
        }
    }
}

private extension CGSize {
    func applying(x: CGFloat) -> CGSize { CGSize(width: width + x, height: height) }
}

// MARK: - Context menu shared by all items

struct CommonItemMenu: View {
    let item: DockItem
    let dock: DockConfig

    var body: some View {
        if let p = item.path {
            Button("Show in Finder") { Launcher.revealInFinder(p) }
        }
        if item.supportsCustomIcon {
            Button("Change Icon…") { Pickers.chooseIcon(dockID: dock.id, itemID: item.id) }
            if item.customIconPath != nil {
                Button("Reset Icon") {
                    DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.customIconPath = nil }
                }
            }
        }
        Divider()
        Button("Remove from Dock") { DockStore.shared.removeItem(dockID: dock.id, itemID: item.id) }
        Button("Dock Settings…") { SettingsWindowController.shared.show(dockID: dock.id) }
    }
}

// MARK: - App / file

struct AppItemView: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat
    @ObservedObject private var running = RunningApps.shared
    @VState private var targeted = false
    @VState private var bounce = false

    var body: some View {
        let path = item.path ?? ""
        let isApp = path.hasSuffix(".app")
        let runningApp = isApp ? running.runningApp(path: path) : nil

        IconTile(image: IconProvider.icon(for: item), size: dock.scaledIcon, magnification: magnification,
                 label: item.displayName, showLabel: dock.showLabels,
                 running: dock.showRunningIndicators && runningApp != nil, targeted: targeted,
                 edge: dock.edge, orientation: dock.orientation)
            .offset(bounceOffset)
            .onTapGesture {
                Launcher.open(item)
                if runningApp == nil && isApp { animateBounce() }
            }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                guard isApp else { return false }
                loadFileURLs(providers) { Launcher.open($0, withApp: path) }
                return true
            }
            .contextMenu {
                if let app = runningApp {
                    Button(app.isHidden ? "Unhide" : "Hide") { if app.isHidden { app.unhide() } else { app.hide() } }
                    Button("Quit") { app.terminate() }
                    Divider()
                } else {
                    Button("Open") { Launcher.open(item) }
                    Divider()
                }
                CommonItemMenu(item: item, dock: dock)
            }
    }

    private var bounceOffset: CGSize {
        guard bounce else { return .zero }
        switch dock.edge {
        case .top: return CGSize(width: 0, height: 8)
        case .left: return CGSize(width: 8, height: 0)
        case .right: return CGSize(width: -8, height: 0)
        default: return CGSize(width: 0, height: -8)
        }
    }

    private func animateBounce() {
        for i in 0..<4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.36) {
                withAnimation(.easeOut(duration: 0.18)) { bounce = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    withAnimation(.easeIn(duration: 0.18)) { bounce = false }
                }
            }
        }
    }
}

// MARK: - Folder stack

struct FolderItemView: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat
    @VState private var targeted = false

    var body: some View {
        IconTile(image: IconProvider.icon(for: item), size: dock.scaledIcon, magnification: magnification,
                 label: item.displayName, showLabel: dock.showLabels, targeted: targeted || state.openTray == item.id,
                 edge: dock.edge, orientation: dock.orientation)
            .onTapGesture { state.openTray = state.openTray == item.id ? nil : item.id }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                guard let folder = item.path else { return false }
                loadFileURLs(providers) { urls in
                    Launcher.transfer(urls, into: folder)
                    NotificationCenter.default.post(name: .folderContentsChanged, object: folder)
                }
                return true
            }
            .contextMenu {
                Button("Open in Finder") { Launcher.open(item) }
                CommonItemMenu(item: item, dock: dock)
            }
    }
}

extension Notification.Name {
    static let folderContentsChanged = Notification.Name("NotchDock.folderContentsChanged")
}

// MARK: - Link

struct LinkItemView: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    let magnification: CGFloat

    var body: some View {
        IconTile(image: IconProvider.icon(for: item), symbol: "link", size: dock.scaledIcon, magnification: magnification,
                 label: item.displayName, showLabel: dock.showLabels, edge: dock.edge, orientation: dock.orientation)
            .onTapGesture { Launcher.open(item) }
            .contextMenu {
                Button("Open Link") { Launcher.open(item) }
                Button("Copy Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.url ?? "", forType: .string)
                }
                CommonItemMenu(item: item, dock: dock)
            }
    }
}

struct SeparatorView: View {
    let item: DockItem
    let dock: DockConfig
    @Environment(\.dockTheme) private var theme
    var body: some View {
        let horizontal = dock.orientation == .horizontal
        Rectangle()
            .fill(theme.foreground.color.opacity(0.25))
            .frame(width: horizontal ? 1 : dock.scaledIcon * 0.7, height: horizontal ? dock.scaledIcon * 0.7 : 1)
            .padding(horizontal ? .horizontal : .vertical, 2)
            .contentShape(Rectangle().inset(by: -4))
            .contextMenu { CommonItemMenu(item: item, dock: dock) }
    }
}

// MARK: - Trays (folder stack, apps stack, shelf)

struct TrayView: View {
    let item: DockItem
    let dock: DockConfig
    @ObservedObject var state: DockState
    @Environment(\.dockTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: headerSymbol).foregroundStyle(theme.accent.color)
                Text(item.displayName).font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 12)
                headerActions
                Button { state.openTray = nil } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                }
                .buttonStyle(.plain)
                .opacity(0.7)
            }
            content
        }
        .foregroundStyle(theme.foreground.color)
        .padding(12)
        .frame(width: 5 * 70 + 24)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.foreground.color.opacity(0.07)))
    }

    private var headerSymbol: String {
        switch item.kind {
        case .folder: return "folder"
        default: return item.widget?.symbol ?? "square.grid.2x2"
        }
    }

    @ViewBuilder private var headerActions: some View {
        switch item.kind {
        case .folder:
            Button("Open") { Launcher.open(item) }.buttonStyle(.plain).font(.system(size: 11, weight: .medium)).opacity(0.8)
        case .widget where item.widget == .shelf:
            if !item.paths.isEmpty {
                Button("Clear") {
                    DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.paths.removeAll() }
                }
                .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).opacity(0.8)
            }
        default: EmptyView()
        }
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .folder:
            FolderGrid(path: item.path ?? "", sort: item.options["sort"] ?? "dateAdded")
        case .widget where item.widget == .appsStack:
            FileGrid(paths: item.paths, emptyText: "Add apps to this stack in Dock Settings.", onRemove: nil)
        case .widget where item.widget == .shelf:
            FileGrid(paths: item.paths, emptyText: "Drop files on the shelf to park them here.") { path in
                DockStore.shared.updateItem(dockID: dock.id, itemID: item.id) { $0.paths.removeAll { $0 == path } }
            }
        default:
            EmptyView()
        }
    }
}

struct FolderGrid: View {
    let path: String
    let sort: String
    @VState private var entries: [String] = []

    var body: some View {
        FileGrid(paths: entries, emptyText: "This folder is empty.", onRemove: nil)
            .onAppear(perform: load)
            .onReceive(NotificationCenter.default.publisher(for: .folderContentsChanged)) { _ in load() }
    }

    private func load() {
        let url = URL(fileURLWithPath: path)
        let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey, .nameKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys,
                                                                  options: [.skipsHiddenFiles])) ?? []
        let sorted: [URL]
        switch sort {
        case "name":
            sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        case "modified":
            sorted = urls.sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return a > b
            }
        default:
            sorted = urls.sorted {
                let a = (try? $0.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate) ?? .distantPast
                return a > b
            }
        }
        entries = Array(sorted.prefix(60)).map(\.path)
    }
}

struct FileGrid: View {
    let paths: [String]
    let emptyText: String
    let onRemove: ((String) -> Void)?

    private let cols = 5
    private let cell = CGSize(width: 64, height: 78)

    var body: some View {
        if paths.isEmpty {
            Text(emptyText)
                .font(.system(size: 12))
                .opacity(0.6)
                .frame(maxWidth: .infinity, minHeight: 60)
        } else {
            let rows = Int(ceil(Double(paths.count) / Double(cols)))
            let height = min(CGFloat(rows) * (cell.height + 6), 3.3 * (cell.height + 6))
            ScrollView(.vertical, showsIndicators: rows > 3) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell.width), spacing: 6), count: cols), spacing: 6) {
                    ForEach(paths, id: \.self) { path in
                        FileCell(path: path, size: cell, onRemove: onRemove)
                    }
                }
            }
            .frame(height: height)
        }
    }
}

struct FileCell: View {
    let path: String
    let size: CGSize
    let onRemove: ((String) -> Void)?
    @VState private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: IconProvider.fileIcon(path)).resizable().interpolation(.high).frame(width: 42, height: 42)
            Text(FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""))
                .font(.system(size: 10))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: size.width)
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(hovering ? 0.1 : 0)))
        .overlay(alignment: .topTrailing) {
            if hovering, let onRemove {
                Button { onRemove(path) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)) }
                    .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { Launcher.openPath(path) }
        .onDrag { NSItemProvider(contentsOf: URL(fileURLWithPath: path)) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { Launcher.openPath(path) }
            Button("Show in Finder") { Launcher.revealInFinder(path) }
            Button("Move to Trash") { Launcher.trash([URL(fileURLWithPath: path)]); onRemove?(path) }
        }
        .help(path)
    }
}

// MARK: - Effects

struct EffectLayer: View {
    let effect: DockEffect
    let tint: Color
    let active: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                switch effect {
                case .none: break
                case .snow: drawSnow(ctx, size, t)
                case .fireworks: drawFireworks(ctx, size, t)
                case .sparkles: drawSparkles(ctx, size, t)
                case .bubbles: drawBubbles(ctx, size, t)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func rnd(_ i: Int, _ s: Int) -> Double {
        var x = UInt64(bitPattern: Int64(i &* 73856093 ^ s &* 19349663 &+ 0x9E3779B9))
        x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; x = x &* 0xc4ceb9fe1a85ec53; x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }

    private func drawSnow(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for i in 0..<45 {
            let speed = 8 + rnd(i, 2) * 18
            let y = (rnd(i, 3) * size.height + t * speed).truncatingRemainder(dividingBy: size.height + 6) - 3
            let x = rnd(i, 1) * size.width + sin(t * 0.7 + Double(i)) * 6
            let r = 0.8 + rnd(i, 4) * 1.6
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.85)))
        }
    }

    private func drawFireworks(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        let period = 1.8
        for k in 0..<3 {
            let tt = t + Double(k) * period / 3
            let cycle = Int(floor(tt / period))
            let phase = tt / period - floor(tt / period)
            let cx = rnd(cycle, k) * size.width
            let cy = (0.2 + rnd(cycle, k + 7) * 0.6) * size.height
            let hue = rnd(cycle, k + 3)
            let maxR = 14 + rnd(cycle, k + 5) * 26
            for p in 0..<16 {
                let a = Double(p) / 16 * 2 * .pi
                let d = phase * maxR
                let x = cx + cos(a) * d, y = cy + sin(a) * d + phase * phase * 6
                let r = 1.6 * (1 - phase) + 0.4
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color(Color(hue: hue, saturation: 0.8, brightness: 1).opacity(1 - phase)))
            }
        }
    }

    private func drawSparkles(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for i in 0..<24 {
            let a = max(0, sin(t * (1.5 + rnd(i, 9)) + Double(i) * 1.7))
            guard a > 0.05 else { continue }
            let x = rnd(i, 1) * size.width, y = rnd(i, 2) * size.height
            let s = 1.5 + 3 * a
            var p = Path()
            p.move(to: CGPoint(x: x, y: y - s)); p.addLine(to: CGPoint(x: x + s * 0.25, y: y))
            p.addLine(to: CGPoint(x: x, y: y + s)); p.addLine(to: CGPoint(x: x - s * 0.25, y: y)); p.closeSubpath()
            p.move(to: CGPoint(x: x - s, y: y)); p.addLine(to: CGPoint(x: x, y: y + s * 0.25))
            p.addLine(to: CGPoint(x: x + s, y: y)); p.addLine(to: CGPoint(x: x, y: y - s * 0.25)); p.closeSubpath()
            ctx.fill(p, with: .color(tint.opacity(a)))
        }
    }

    private func drawBubbles(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for i in 0..<18 {
            let speed = 6 + rnd(i, 2) * 12
            let r = 2 + rnd(i, 4) * 5
            let y = size.height + r - (rnd(i, 3) * size.height + t * speed).truncatingRemainder(dividingBy: size.height + 2 * r)
            let x = rnd(i, 1) * size.width + sin(t + Double(i)) * 4
            ctx.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                       with: .color(tint.opacity(0.55)), lineWidth: 1)
        }
    }
}
