import AppKit
import SwiftUI
import Combine

struct ScreenInfo: Equatable {
    var size: CGSize
    var hasNotch: Bool
    var notchSize: CGSize
    var menuBarHeight: CGFloat

    init(screen: NSScreen) {
        size = screen.frame.size
        hasNotch = screen.hasNotch
        notchSize = screen.notchSize
        menuBarHeight = screen.menuBarHeight
    }
}

/// Shared state for one window: a group of docks that share a screen edge.
final class DockState: ObservableObject {
    @Published var configs: [DockConfig]
    @Published var screen: ScreenInfo
    @Published var expanded = false
    @Published var visible = true
    @Published var openTray: UUID?
    @Published var contentSize: CGSize = .zero
    @Published var dragOffset: CGSize = .zero

    init(configs: [DockConfig], screen: ScreenInfo) {
        self.configs = configs
        self.screen = screen
    }

    var primary: DockConfig { configs.first ?? DockConfig() }
    var edge: DockEdge { primary.edge }
    var isNotchStyle: Bool { primary.backgroundStyle == .notch }
    var isTopNotch: Bool { edge == .top && isNotchStyle }
    var isActive: Bool { primary.revealMode == .alwaysVisible || expanded }

    func updateContentSize(_ s: CGSize) {
        if abs(s.width - contentSize.width) > 0.5 || abs(s.height - contentSize.height) > 0.5 { contentSize = s }
    }

    var edgeInset: CGFloat {
        if edge == .floating || isNotchStyle { return 0 }
        return edge == .top ? screen.menuBarHeight + 6 : 6
    }

    var edgeAnchor: UnitPoint {
        switch edge {
        case .top: return .top
        case .bottom: return .bottom
        case .left: return .leading
        case .right: return .trailing
        case .floating: return .center
        }
    }

    /// Places a box of `size` on the screen (top-left origin, screen-local coordinates).
    func place(_ size: CGSize) -> CGRect {
        let W = screen.size.width, H = screen.size.height
        let p = primary
        let off = CGFloat(p.offset)
        let margin: CGFloat = 10
        func ax() -> CGFloat {
            switch p.alignment {
            case .leading: return margin + off
            case .center: return (W - size.width) / 2 + off
            case .trailing: return W - margin - size.width + off
            }
        }
        func ay() -> CGFloat {
            let top = screen.menuBarHeight + margin
            switch p.alignment {
            case .leading: return top + off
            case .center: return (H - size.height) / 2 + off
            case .trailing: return H - margin - size.height + off
            }
        }
        var origin: CGPoint
        switch edge {
        case .top: origin = CGPoint(x: ax(), y: edgeInset)
        case .bottom: origin = CGPoint(x: ax(), y: H - edgeInset - size.height)
        case .left: origin = CGPoint(x: edgeInset, y: ay())
        case .right: origin = CGPoint(x: W - edgeInset - size.width, y: ay())
        case .floating:
            origin = CGPoint(x: CGFloat(p.floatX) * max(0, W - size.width) + dragOffset.width,
                             y: CGFloat(p.floatY) * max(0, H - size.height) + dragOffset.height)
        }
        origin.x = min(max(0, origin.x), max(0, W - size.width))
        origin.y = min(max(0, origin.y), max(0, H - size.height))
        return CGRect(origin: origin, size: size)
    }

    var expandedRect: CGRect {
        place(contentSize == .zero ? CGSize(width: 240, height: 64) : contentSize)
    }

    var notchPillSize: CGSize {
        screen.hasNotch ? screen.notchSize : CGSize(width: 160, height: 6)
    }

    var collapsedSize: CGSize {
        let p = primary
        switch p.revealMode {
        case .alwaysVisible:
            return .zero
        case .collapsed:
            if isTopNotch {
                return screen.hasNotch
                    ? CGSize(width: screen.notchSize.width + 64, height: screen.notchSize.height)
                    : CGSize(width: 72, height: 26)
            }
            return CGSize(width: 36, height: 36)
        case .autoHide:
            if isTopNotch && screen.hasNotch { return screen.notchSize }
            guard p.showCollapsedIndicator else { return .zero }
            if isTopNotch { return notchPillSize }
            switch edge {
            case .left, .right: return CGSize(width: 5, height: 90)
            default: return CGSize(width: 90, height: 5)
            }
        }
    }

    var collapsedRect: CGRect {
        let s = collapsedSize
        return s == .zero ? .null : place(s)
    }

    /// Where the pointer has to go to reveal the dock.
    var triggerRect: CGRect {
        var r = collapsedRect.isNull ? CGRect.null : collapsedRect.insetBy(dx: -4, dy: -4)
        guard primary.revealMode == .autoHide else { return r }
        let er = expandedRect
        let t: CGFloat = 4
        let W = screen.size.width, H = screen.size.height
        switch edge {
        case .top: r = r.union(CGRect(x: er.minX, y: 0, width: er.width, height: t))
        case .bottom: r = r.union(CGRect(x: er.minX, y: H - t, width: er.width, height: t))
        case .left: r = r.union(CGRect(x: 0, y: er.minY, width: t, height: er.height))
        case .right: r = r.union(CGRect(x: W - t, y: er.minY, width: t, height: er.height))
        case .floating: break
        }
        return r
    }

    var groupPadding: EdgeInsets {
        guard isNotchStyle else { return EdgeInsets() }
        switch edge {
        case .top:
            let top = (screen.hasNotch ? screen.notchSize.height : 2) + 8
            return EdgeInsets(top: top, leading: 24, bottom: 14, trailing: 24)
        case .bottom: return EdgeInsets(top: 14, leading: 18, bottom: 10, trailing: 18)
        case .left: return EdgeInsets(top: 16, leading: 10, bottom: 16, trailing: 14)
        case .right: return EdgeInsets(top: 16, leading: 14, bottom: 16, trailing: 10)
        case .floating: return EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        }
    }

    var minContentWidth: CGFloat { isTopNotch ? notchPillSize.width + 60 : 0 }

    var keepMargin: CGFloat {
        let p = primary
        return 18 + CGFloat(max(0, p.magnification - 1)) * p.scaledIcon
    }
}

// MARK: - Panel

final class DockPanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        ignoresMouseEvents = true
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// MARK: - Controller

final class DockWindowController {
    let state: DockState
    private(set) var screen: NSScreen
    private let panel: DockPanel
    private var timer: Timer?
    private var hoverStart: Date?
    private var lastInside = Date()
    private var lastFullscreenCheck = Date.distantPast
    private var wasExpanded = false
    /// Screen-local pointer override used by the self-test (`NOTCHDOCK_SELFTEST=1`).
    var pointerOverride: CGPoint?
    var isPanelHot: Bool { !panel.ignoresMouseEvents }

    init(configs: [DockConfig], screen: NSScreen) {
        self.screen = screen
        state = DockState(configs: configs, screen: ScreenInfo(screen: screen))
        panel = DockPanel(frame: screen.frame)
        let host = NSHostingView(rootView: DockRootView(state: state))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: screen.frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()

        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func update(configs: [DockConfig], screen: NSScreen) {
        self.screen = screen
        if state.configs != configs { state.configs = configs }
        let info = ScreenInfo(screen: screen)
        if state.screen != info { state.screen = info }
        if panel.frame != screen.frame { panel.setFrame(screen.frame, display: true) }
        panel.orderFrontRegardless()
    }

    func close() {
        timer?.invalidate()
        timer = nil
        panel.orderOut(nil)
        panel.close()
    }

    private func setHot(_ hot: Bool) {
        if panel.ignoresMouseEvents == hot { panel.ignoresMouseEvents = !hot }
    }

    private func tick() {
        let now = Date()
        let p = state.primary

        if now.timeIntervalSince(lastFullscreenCheck) > 1 {
            lastFullscreenCheck = now
            let hide = p.hideOnFullscreen && FullscreenDetector.isFullscreenAppActive(on: screen)
            if state.visible == hide { state.visible = !hide }
        }
        guard state.visible else {
            setHot(false)
            if state.expanded { state.expanded = false }
            return
        }

        let m = NSEvent.mouseLocation
        let f = screen.frame
        let local = pointerOverride ?? CGPoint(x: m.x - f.minX, y: f.maxY - m.y)
        let dragging = (NSEvent.pressedMouseButtons & 1) == 1
        let exp = state.expandedRect
        let hotRect = exp.insetBy(dx: -state.keepMargin + 14, dy: -state.keepMargin + 14)

        if p.revealMode == .alwaysVisible {
            setHot(hotRect.contains(local))
            return
        }

        if state.expanded && !wasExpanded { lastInside = now }
        wasExpanded = state.expanded

        if state.expanded {
            let keep = exp.insetBy(dx: -state.keepMargin, dy: -state.keepMargin).contains(local)
                || state.triggerRect.contains(local)
                || MenuTracker.isTracking
            if keep {
                lastInside = now
            } else if now.timeIntervalSince(lastInside) > p.hideDelay {
                state.expanded = false
                state.openTray = nil
                wasExpanded = false
            }
            setHot(hotRect.contains(local) || (!state.collapsedRect.isNull && state.collapsedRect.contains(local)))
        } else {
            let inTrigger = state.triggerRect.contains(local)
            let hoverReveals = p.revealMode == .autoHide || (p.revealMode == .collapsed && p.collapseTrigger == .hover)
            if inTrigger && (hoverReveals || dragging) {
                if hoverStart == nil { hoverStart = now }
                if dragging || now.timeIntervalSince(hoverStart!) >= p.revealDelay {
                    state.expanded = true
                    hoverStart = nil
                }
            } else {
                hoverStart = nil
            }
            // Only the collapse button needs to take clicks while collapsed.
            setHot(p.revealMode == .collapsed && !state.collapsedRect.isNull && state.collapsedRect.contains(local))
        }
    }
}

// MARK: - Manager

final class DockManager {
    static let shared = DockManager()
    private var controllers: [String: DockWindowController] = [:]
    private var cancellables = Set<AnyCancellable>()

    func start() {
        DockStore.shared.$docks
            .receive(on: RunLoop.main)
            .sink { [weak self] docks in self?.rebuild(docks) }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.rebuild(DockStore.shared.docks)
        }
    }

    /// Debug aid: `NOTCHDOCK_SNAPSHOT=/path/dir` renders each dock group expanded to PNGs.
    func snapshotIfRequested() {
        guard let dir = ProcessInfo.processInfo.environment["NOTCHDOCK_SNAPSHOT"] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            for (i, c) in self.controllers.values.enumerated() {
                c.state.configs = c.state.configs.map { var d = $0; d.revealMode = .alwaysVisible; return d }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    let r = c.state.expandedRect.insetBy(dx: -60, dy: -60)
                    let view = DockRootView(state: c.state)
                        .offset(x: -max(0, r.minX), y: -max(0, r.minY))
                        .frame(width: r.width, height: r.height, alignment: .topLeading)
                        .background(Color(white: 0.55))
                        .clipped()
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    if let img = renderer.nsImage, let tiff = img.tiffRepresentation,
                       let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: "\(dir)/dock-\(i).png"))
                    }
                    FileHandle.standardError.write("snapshot \(i) configs=\(c.state.configs.count) items=\(c.state.configs.map{$0.items.count}) content=\(c.state.contentSize) rect=\(c.state.expandedRect) screen=\(c.state.screen) visible=\(c.state.visible) expanded=\(c.state.expanded)\n".data(using: .utf8)!)
                }
            }
        }
    }

    /// Scripted hover test: pointer into the notch → expands; pointer away → collapses.
    func selfTestIfRequested() {
        guard ProcessInfo.processInfo.environment["NOTCHDOCK_SELFTEST"] != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.runSelfTest() }
    }

    private func runSelfTest() {
        guard let c = controllers.values.first(where: { $0.state.isTopNotch }) else { print("SELFTEST no notch dock"); exit(1) }
        func log(_ s: String) { FileHandle.standardError.write("SELFTEST \(s) expanded=\(c.state.expanded) hot=\(c.isPanelHot)\n".data(using: .utf8)!) }
        let W = c.state.screen.size.width
        let steps: [(Double, CGPoint, String)] = [
            (0.5, CGPoint(x: 40, y: 600), "idle far away"),
            (1.0, CGPoint(x: W / 2, y: 2), "pointer in notch"),
            (1.6, CGPoint(x: W / 2, y: 90), "pointer over dock content"),
            (2.2, CGPoint(x: 40, y: 600), "pointer left (before hide delay)"),
            (3.4, CGPoint(x: 40, y: 600), "after hide delay"),
        ]
        for (t, pt, label) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + t - 0.45) { c.pointerOverride = pt }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + t) { log(label) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { exit(0) }
    }

    private func screens(for id: String) -> [NSScreen] {
        let all = NSScreen.screens
        switch id {
        case "all": return all
        case "auto":
            if let notch = all.first(where: { $0.hasNotch }) { return [notch] }
            return all.first.map { [$0] } ?? []
        default:
            // A disconnected display yields no screen: its docks hide until it returns.
            return all.filter { $0.stableID == id }
        }
    }

    func rebuild(_ docks: [DockConfig]) {
        var groups: [(key: String, screen: NSScreen, configs: [DockConfig])] = []
        for dock in docks where dock.enabled {
            for screen in screens(for: dock.screenID) {
                let key = dock.edge == .floating
                    ? "\(screen.stableID)|floating|\(dock.id)"
                    : "\(screen.stableID)|\(dock.edge.rawValue)|\(dock.alignment.rawValue)"
                if let i = groups.firstIndex(where: { $0.key == key }) {
                    groups[i].configs.append(dock)
                } else {
                    groups.append((key, screen, [dock]))
                }
            }
        }
        let keys = Set(groups.map(\.key))
        for (key, c) in controllers where !keys.contains(key) {
            c.close()
            controllers[key] = nil
        }
        for g in groups {
            if let c = controllers[g.key] {
                c.update(configs: g.configs, screen: g.screen)
            } else {
                controllers[g.key] = DockWindowController(configs: g.configs, screen: g.screen)
            }
        }
    }
}
