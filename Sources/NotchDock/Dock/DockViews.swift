import SwiftUI
import AppKit

// MARK: - Geometry helpers

extension View {
    func readSize(_ onChange: @escaping (CGSize) -> Void) -> some View {
        onGeometryChange(for: CGSize.self, of: { $0.size }, action: onChange)
    }
}

// MARK: - Shapes

/// Black notch silhouette: flared top corners that blend into the screen edge, rounded bottom corners.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let tr = max(0, min(topRadius, rect.width / 4, rect.height / 2))
        let br = max(0, min(bottomRadius, (rect.width - 2 * tr) / 2, rect.height - tr))
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + tr, y: rect.minY + tr), control: CGPoint(x: rect.minX + tr, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + tr, y: rect.maxY - br))
        p.addQuadCurve(to: CGPoint(x: rect.minX + tr + br, y: rect.maxY), control: CGPoint(x: rect.minX + tr, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - tr - br, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - tr, y: rect.maxY - br), control: CGPoint(x: rect.maxX - tr, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY + tr))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - tr, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

func attachedShape(edge: DockEdge, radius r: CGFloat, expanded: Bool) -> AnyShape {
    switch edge {
    case .top: return AnyShape(NotchShape(topRadius: expanded ? 12 : 6, bottomRadius: r))
    case .bottom: return AnyShape(UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: r, style: .continuous))
    case .left: return AnyShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: r, topTrailingRadius: r, style: .continuous))
    case .right: return AnyShape(UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r, bottomTrailingRadius: 0, topTrailingRadius: 0, style: .continuous))
    case .floating: return AnyShape(RoundedRectangle(cornerRadius: r, style: .continuous))
    }
}

// MARK: - Backgrounds

struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

struct GlassFill<S: Shape>: View {
    let shape: S
    let tint: Color
    var body: some View {
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular.tint(tint.opacity(0.18)), in: shape)
        } else {
            VisualEffectBlur(material: .hudWindow).clipShape(shape).overlay(shape.fill(tint.opacity(0.25)))
        }
    }
}

struct DockBackground: View {
    let style: BackgroundStyle
    let shape: AnyShape
    let theme: DockTheme
    let effect: DockEffect
    let active: Bool

    var body: some View {
        ZStack {
            switch style {
            case .notch: shape.fill(Color.black)
            case .solid: shape.fill(theme.background.color.opacity(max(theme.background.a, 0.96)))
            case .transparent: shape.fill(theme.background.color.opacity(0.4))
            case .glass: GlassFill(shape: shape, tint: theme.background.color)
            }
            if effect != .none {
                EffectLayer(effect: effect, tint: theme.accent.color, active: active).clipShape(shape)
            }
            if style != .notch || theme.glow {
                shape.stroke(theme.border.color, lineWidth: theme.glow ? 1.5 : 0.6)
            }
        }
        .shadow(color: theme.glow ? theme.border.color.opacity(0.75) : .black.opacity(style == .notch ? 0.35 : 0.22),
                radius: theme.glow ? 12 : 10, y: theme.glow ? 0 : 4)
    }
}

// MARK: - Root

struct DockRootView: View {
    @ObservedObject var state: DockState

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if state.visible && !state.configs.isEmpty {
                if state.isNotchStyle { NotchIsland(state: state) } else { SlidingDocks(state: state) }
            }
        }
        .frame(width: state.screen.size.width, height: state.screen.size.height, alignment: .topLeading)
        .environment(\.dockActive, state.isActive)
    }
}

/// Notch-style: a single black island that morphs from the notch (or a small tab) into the full dock.
struct NotchIsland: View {
    @ObservedObject var state: DockState

    var body: some View {
        let p = state.primary
        let exp = state.isActive
        let er = state.expandedRect
        let cr = state.collapsedRect.isNull ? state.place(CGSize(width: max(state.notchPillSize.width, 1), height: 0)) : state.collapsedRect
        let cur = exp ? er : cr
        let radius = exp ? CGFloat(p.cornerRadius) : min(10, cur.height / 2)
        let theme = p.theme

        ZStack(alignment: .topLeading) {
            DockBackground(style: .notch, shape: attachedShape(edge: state.edge, radius: radius, expanded: exp),
                           theme: theme, effect: p.effect, active: exp)
                .frame(width: max(cur.width, 1), height: max(cur.height, 0.1))
                .offset(x: cur.minX, y: cur.minY)
                .opacity(cur.height < 1 ? 0 : 1)

            DockGroupContent(state: state)
                .fixedSize()
                .readSize { state.updateContentSize($0) }
                .scaleEffect(exp ? 1 : 0.55, anchor: state.edgeAnchor)
                .opacity(exp ? 1 : 0)
                .offset(x: er.minX, y: er.minY)
                .allowsHitTesting(exp)

            if !exp && p.revealMode == .collapsed && !state.collapsedRect.isNull {
                CollapsedButton(state: state)
                    .frame(width: cr.width, height: cr.height)
                    .offset(x: cr.minX, y: cr.minY)
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.8), value: exp)
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: state.contentSize)
        .animation(.interactiveSpring, value: state.dragOffset)
    }
}

/// Solid / transparent / glass: each dock has its own panel and slides in from its edge.
struct SlidingDocks: View {
    @ObservedObject var state: DockState

    var body: some View {
        let p = state.primary
        let exp = state.isActive
        let er = state.expandedRect
        let cr = state.collapsedRect
        let hidden = hiddenOffset(er)

        ZStack(alignment: .topLeading) {
            DockGroupContent(state: state)
                .fixedSize()
                .readSize { state.updateContentSize($0) }
                .scaleEffect(exp ? 1 : (state.edge == .floating ? 0.85 : 1), anchor: state.edgeAnchor)
                .opacity(exp ? 1 : 0)
                .offset(x: er.minX + (exp ? 0 : hidden.width), y: er.minY + (exp ? 0 : hidden.height))
                .allowsHitTesting(exp)

            if !exp && !cr.isNull {
                Group {
                    if p.revealMode == .collapsed {
                        CollapsedButton(state: state)
                    } else {
                        Capsule().fill(p.theme.foreground.color.opacity(0.45))
                            .overlay(Capsule().stroke(p.theme.background.color.opacity(0.6), lineWidth: 0.5))
                    }
                }
                .frame(width: cr.width, height: cr.height)
                .offset(x: cr.minX, y: cr.minY)
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: exp)
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: state.contentSize)
        .animation(.interactiveSpring, value: state.dragOffset)
    }

    private func hiddenOffset(_ er: CGRect) -> CGSize {
        let d = state.edgeInset + 16
        switch state.edge {
        case .top: return CGSize(width: 0, height: -(er.height + d))
        case .bottom: return CGSize(width: 0, height: er.height + d)
        case .left: return CGSize(width: -(er.width + d), height: 0)
        case .right: return CGSize(width: er.width + d, height: 0)
        case .floating: return .zero
        }
    }
}

struct CollapsedButton: View {
    @ObservedObject var state: DockState

    var body: some View {
        let theme = state.primary.theme
        ZStack {
            if state.isTopNotch {
                NotchShape(topRadius: 6, bottomRadius: 10).fill(Color.black)
                HStack {
                    if state.screen.hasNotch { Spacer() }
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.accent.color)
                        .padding(.trailing, state.screen.hasNotch ? 14 : 0)
                }
            } else {
                if state.primary.backgroundStyle == .glass {
                    GlassFill(shape: Circle(), tint: theme.background.color)
                } else {
                    Circle().fill(theme.background.color.opacity(max(0.85, theme.background.a)))
                }
                Circle().stroke(theme.border.color, lineWidth: theme.glow ? 1.5 : 0.6)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.foreground.color)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { state.expanded = true }
        .help(state.primary.name)
    }
}

// MARK: - Group content

struct DockGroupContent: View {
    @ObservedObject var state: DockState

    var body: some View {
        let sideBySide = state.edge == .left || state.edge == .right
        let layout = sideBySide
            ? AnyLayout(HStackLayout(alignment: .center, spacing: state.isNotchStyle ? 10 : 10))
            : AnyLayout(VStackLayout(alignment: .center, spacing: state.isNotchStyle ? 10 : 10))
        layout {
            ForEach(Array(state.configs.enumerated()), id: \.element.id) { idx, dock in
                if idx > 0 && state.isNotchStyle {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: sideBySide ? 1 : nil, height: sideBySide ? nil : 1)
                        .frame(maxWidth: sideBySide ? nil : .infinity, maxHeight: sideBySide ? .infinity : nil)
                }
                DockPanelView(dock: dock, state: state)
            }
        }
        .padding(state.groupPadding)
        .frame(minWidth: state.minContentWidth)
    }
}

// MARK: - A single dock

struct DockPanelView: View {
    let dock: DockConfig
    @ObservedObject var state: DockState
    @VState private var hover: CGPoint?
    @VState private var frames: [UUID: CGRect] = [:]
    @VState private var dropTargeted = false

    var body: some View {
        let theme = dock.theme
        let trayItem = dock.items.first { $0.id == state.openTray }

        trayLayout {
            itemsRow
            if let trayItem {
                TrayView(item: trayItem, dock: dock, state: state)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: state.edgeAnchor)))
            }
        }
        .padding(state.isNotchStyle ? 0 : dock.scaledIcon * 0.2 + 4)
        .background {
            if !state.isNotchStyle {
                DockBackground(style: dock.backgroundStyle,
                               shape: AnyShape(RoundedRectangle(cornerRadius: CGFloat(dock.cornerRadius), style: .continuous)),
                               theme: theme, effect: dock.effect, active: state.isActive)
            }
        }
        .overlay(alignment: dock.orientation == .horizontal ? .leading : .top) {
            if dock.edge == .floating { grip }
        }
        .environment(\.dockTheme, theme)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.openTray)
    }

    private var trayLayout: AnyLayout {
        switch dock.edge {
        case .left, .right: return AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        default: return AnyLayout(VStackLayout(alignment: .center, spacing: 10))
        }
    }

    private var itemsRow: some View {
        let horizontal = dock.orientation == .horizontal
        let layout = horizontal
            ? AnyLayout(HStackLayout(alignment: .center, spacing: dock.scaledGap))
            : AnyLayout(VStackLayout(alignment: .center, spacing: dock.scaledGap))
        return layout {
            if dock.items.isEmpty {
                Text("Drop apps, files or folders here")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(dock.theme.foreground.color.opacity(0.6))
                    .frame(height: dock.scaledIcon)
                    .padding(.horizontal, 12)
            }
            ForEach(dock.items) { item in
                DockItemView(item: item, dock: dock, state: state, magnification: magnification(for: item))
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(dock.id)) }) { frames[item.id] = $0 }
                    .zIndex(Double(magnification(for: item)))
            }
        }
        .coordinateSpace(.named(dock.id))
        .onContinuousHover(coordinateSpace: .named(dock.id)) { phase in
            switch phase {
            case .active(let p): hover = p
            case .ended: hover = nil
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            loadFileURLs(providers) { urls in
                DockStore.shared.addItems(dockID: dock.id, DockStore.items(for: urls))
            }
            return true
        }
        .background(
            RoundedRectangle(cornerRadius: 12).fill(dock.theme.accent.color.opacity(dropTargeted ? 0.18 : 0))
        )
    }

    private var grip: some View {
        Capsule()
            .fill(dock.theme.foreground.color.opacity(0.35))
            .frame(width: dock.orientation == .horizontal ? 4 : 28, height: dock.orientation == .horizontal ? 28 : 4)
            .padding(4)
            .contentShape(Rectangle().inset(by: -6))
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { v in state.dragOffset = v.translation }
                    .onEnded { v in
                        let er = state.expandedRect
                        let W = state.screen.size.width, H = state.screen.size.height
                        let nx = er.minX / max(1, W - er.width)
                        let ny = er.minY / max(1, H - er.height)
                        state.dragOffset = .zero
                        DockStore.shared.updateDock(dock.id) {
                            $0.floatX = Double(min(1, max(0, nx)))
                            $0.floatY = Double(min(1, max(0, ny)))
                        }
                        _ = v
                    }
            )
            .onHover { inside in inside ? NSCursor.openHand.push() : NSCursor.pop() }
    }

    private func magnification(for item: DockItem) -> CGFloat {
        guard dock.magnification > 1.01, item.isIconLike, let h = hover, let f = frames[item.id] else { return 1 }
        let horizontal = dock.orientation == .horizontal
        let d = horizontal ? abs(h.x - f.midX) : abs(h.y - f.midY)
        let range = dock.scaledIcon * 2.6
        let t = max(0, 1 - d / range)
        let smooth = t * t * (3 - 2 * t)
        return 1 + CGFloat(dock.magnification - 1) * smooth
    }
}
