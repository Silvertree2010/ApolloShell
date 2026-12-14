import AppKit
import ApolloShellCore
import SwiftUI

@MainActor
@Observable
final class BarEdit {
    static let shared = BarEdit()
    static var endDashboard: () -> Void = {}

    private(set) var isOn = false
    var selected: String?
    var confirming = false
    private(set) var dragging: String?
    private(set) var outside = false
    private(set) var pointer: CGPoint = .zero
    private(set) var grab: CGPoint = .zero
    private(set) var held: CGSize = .zero
    @ObservationIgnored private var hold = EditHold()
    @ObservationIgnored var frames: [String: CGRect] = [:]
    @ObservationIgnored var depth: CGFloat = 44

    @ObservationIgnored private weak var store: ShellSettingsStore?
    @ObservationIgnored private var before: BarLayout?
    @ObservationIgnored private var bar: FloatingGlassPanel<BarEditToolbar>?
    @ObservationIgnored private var esc: GlobalHotKey?
    @ObservationIgnored private var up: Any?
    @ObservationIgnored private var obs: [any NSObjectProtocol] = []
    @ObservationIgnored private var watch: Task<Void, Never>?

    func begin(_ st: ShellSettingsStore) {
        guard !isOn, st.settings.features.bar else { return }
        QAEdit.shared.done()
        Self.endDashboard()
        store = st
        before = st.settings.bar.layout
        selected = nil
        confirming = false
        isOn = true
        let p = FloatingGlassPanel(cornerRadius: 22, takesKeyboard: false, level: EditModeLevel.controls) {
            BarEditToolbar(store: st, edit: self)
        }
        bar = p
        guard place(show: true) else {
            done()
            return
        }
        if case .success(let k) = GlobalHotKey.register(HotKey(keyCode: HotKeyKey.escape), action: { [weak self] in self?.escape() }) {
            esc = k
        }
        up = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] e in
            DispatchQueue.main.async { self?.drop() }
            return e
        }
        let c = NotificationCenter.default
        obs = [
            c.addObserver(forName: Sidebar.stripsChanged, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.place(show: false) }
            },
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.done() }
            },
        ]
        watch = Task { [weak self, st] in
            for await on in Observations({ st.settings.features.bar }).distinct() where !on {
                self?.done()
            }
        }
    }

    func done() {
        guard isOn else { return }
        isOn = false
        selected = nil
        confirming = false
        dragging = nil
        outside = false
        bar?.hide()
        bar = nil
        esc?.unregister()
        esc = nil
        if let u = up { NSEvent.removeMonitor(u) }
        up = nil
        for o in obs { NotificationCenter.default.removeObserver(o); NSWorkspace.shared.notificationCenter.removeObserver(o) }
        obs = []
        watch?.cancel()
        watch = nil
        frames = [:]
        before = nil
    }

    func cancel() {
        if let b = before, let st = store { st.settings.bar.layout = b }
        done()
    }

    var changed: Bool {
        guard let b = before, let st = store else { return false }
        return st.settings.bar.layout != b
    }

    private func escape() {
        if NSApp.modalWindow != nil || RunLoop.current.currentMode == .eventTracking { return }
        if selected != nil { selected = nil }
        else if confirming { keep() }
        else if changed { confirm(true) }
        else { cancel() }
    }

    func keep() { confirm(false) }

    private func confirm(_ on: Bool) {
        if on { selected = nil }
        confirming = on
        DispatchQueue.main.async { self.place(show: false) }
    }

    @discardableResult
    private func place(show: Bool) -> Bool {
        guard let p = bar else { return false }
        let all = [NSScreen.main].compactMap { $0 } + NSScreen.screens
        guard let scr = all.first(where: { s in ShellScreens.displayID(of: s).map { Sidebar.strips[$0] != nil } ?? false }),
              let id = ShellScreens.displayID(of: scr), let r = Sidebar.strips[id] else { return false }
        let s = p.size
        let g: CGFloat = 18
        let v = scr.visibleFrame
        let pt: NSPoint = switch Sidebar.side {
        case .left: NSPoint(x: v.maxX - g - s.width / 2, y: v.minY + g + s.height / 2)
        case .right: NSPoint(x: v.minX + g + s.width / 2, y: v.minY + g + s.height / 2)
        case .top: NSPoint(x: r.midX, y: v.minY + g + s.height / 2)
        case .bottom: NSPoint(x: r.midX, y: v.maxY - g - s.height / 2)
        }
        if show { p.show(on: scr, centeredAt: pt) } else { p.reposition(on: scr, centeredAt: pt) }
        return true
    }

    func relayout() { place(show: false) }

    func drag(_ id: String, at loc: CGPoint, horizontal h: Bool) {
        guard let st = store, !confirming else { return }
        if dragging != id {
            guard let f = frames[id] else { return }
            grab = CGPoint(x: loc.x - f.minX, y: loc.y - f.minY)
            held = f.size
            dragging = id
            selected = nil
        }
        pointer = loc
        let cross = h ? loc.y : loc.x
        let out = cross < -50 || cross > depth + 50
        if out != outside { outside = out }
        if out || hold.busy { return }
        let along = h ? loc.x : loc.y
        let all = st.settings.bar.layout.entries
        guard let from = all.firstIndex(where: { $0.id == id }) else { return }
        let vis = all.enumerated().filter { $0.element.id != id && frames[$0.element.id] != nil }
        guard !vis.isEmpty else { return }
        let k = vis.filter { e in
            let f = frames[e.element.id]!
            return (h ? f.midX : f.midY) < along
        }.count
        let dest = k < vis.count ? vis[k].offset : vis[vis.count - 1].offset + 1
        guard dest != from, dest != from + 1 else { return }
        hold.arm()
        withAnimation(SidebarMotion.spatial) {
            st.settings.bar.layout.move(fromOffsets: IndexSet(integer: from), toOffset: dest)
        }
    }

    func drop() {
        if outside, let id = dragging, let st = store {
            withAnimation(SidebarMotion.spatial) { st.settings.bar.layout.remove(id: id) }
        }
        dragging = nil
        outside = false
    }

    func add(_ k: BarModuleKind) {
        guard let st = store else { return }
        withAnimation(SidebarMotion.spatial) {
            if let id = st.settings.bar.layout.add(k), BarModule(k).hasOptions { selected = id }
        }
    }

    func remove(_ id: String) {
        guard let st = store else { return }
        if selected == id { selected = nil }
        withAnimation(SidebarMotion.spatial) { st.settings.bar.layout.remove(id: id) }
    }
}

struct BarEditToolbar: View {
    @Bindable var store: ShellSettingsStore
    let edit: BarEdit
    @State private var pending: LayoutPresetReplacement<BarPreset>?

    var body: some View {
        EditToolbarShell(confirming: edit.confirming, cancel: { edit.cancel() }, done: { edit.done() }, keep: { edit.keep() }) {
            EditAddMenu(help: String(localized: "Add Block")) {
                ForEach(BarModuleKind.allCases) { k in
                    Button {
                        edit.add(k)
                    } label: {
                        Label(k.title, systemImage: k.symbol(for: store.settings.bar.side))
                    }
                    .disabled(!store.settings.bar.layout.canAdd(k))
                }
            }
            Menu("Presets") {
                ForEach(Array(BarPreset.allCases)) { p in
                    Button(p.title) { pending = .preset(p) }
                }
                Divider()
                Button("Reset") { pending = .reset }
                    .disabled(store.settings.bar.layout == BarPreset.default.layout)
            }
            .fixedSize()
        }
        .nexusPresetAlert($pending, title: NexusBarText.replacementTitle, message: NexusBarText.replacementMessage) { l in
            edit.selected = nil
            store.settings.bar.layout = l
        }
    }
}

struct BarEditFrame: ViewModifier {
    let entry: BarEntry
    let store: ShellSettingsStore
    let edit: BarEdit
    @State private var len: CGFloat = 0
    @Environment(\.barSide) private var side
    @Environment(\.shellStyle) private var style

    func body(content: Content) -> some View {
        if edit.isOn {
            framed(content)
        } else {
            content
        }
    }

    private func framed(_ content: Content) -> some View {
        let h = side.isHorizontal
        let drag = edit.dragging == entry.id
        let sel = edit.selected == entry.id
        let tint = drag && edit.outside ? Color.red : style.accent
        return content
            .allowsHitTesting(false)
            .opacity(drag ? 0 : 1)
            .frame(minWidth: h ? 14 : nil, maxWidth: h ? nil : .infinity, minHeight: h ? nil : 14, maxHeight: h ? .infinity : nil)
            .padding(h ? .vertical : .horizontal, 3)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(tint.opacity(drag || sel ? 0.22 : 0.06))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(drag || sel ? tint : Color.primary.opacity(0.6),
                                  style: StrokeStyle(lineWidth: 1.5, dash: drag || sel ? [] : [4, 3]))
            }
            .contentShape(.rect)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BarEdit.space)) } action: { edit.frames[entry.id] = $0 }
            .onGeometryChange(for: CGFloat.self) { h ? $0.size.width : $0.size.height } action: { len = $0 }
            .onDisappear { edit.frames[entry.id] = nil }
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named(BarEdit.space))
                    .onChanged { edit.drag(entry.id, at: $0.location, horizontal: h) }
                    .onEnded { _ in edit.drop() }
            )
            .onTapGesture { edit.selected = sel ? nil : entry.id }
            .overlay(alignment: h ? .trailing : .bottom) {
                if case .gap(let o) = entry.module, !drag {
                    GapHandle(id: entry.id, value: o.height, horizontal: h, store: store, tint: style.accent)
                }
            }
            .contextMenu {
                if entry.module.hasOptions { Button("Options…") { edit.selected = entry.id } }
                Button("Remove", role: .destructive) { edit.remove(entry.id) }
            }
            .overlay(alignment: .topLeading) {
                if !drag, len >= 20 { EditMinus(help: String(localized: "Remove"), size: 14, inset: true) { edit.remove(entry.id) } }
            }
            .popover(isPresented: Binding(get: { edit.selected == entry.id && edit.dragging == nil },
                                          set: { if !$0, edit.selected == entry.id { edit.selected = nil } }),
                     arrowEdge: side.arrow) {
                BarEditOptions(store: store, entry: entry, edit: edit)
            }
    }
}

private struct GapHandle: View {
    let id: String
    let value: Double
    let horizontal: Bool
    let store: ShellSettingsStore
    let tint: Color
    @State private var start: Double?

    var body: some View {
        Capsule()
            .fill(tint)
            .frame(width: horizontal ? 4 : 16, height: horizontal ? 16 : 4)
            .frame(width: horizontal ? 12 : 24, height: horizontal ? 24 : 12)
            .contentShape(.rect)
            .offset(x: horizontal ? 6 : 0, y: horizontal ? 0 : 6)
            .pointerStyle(horizontal ? .columnResize : .rowResize)
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { g in
                        let s = start ?? value
                        if start == nil { start = s }
                        let t = horizontal ? g.translation.width : g.translation.height
                        let r = BarGapOptions.range
                        let n = min(max(((s + t) / 4).rounded() * 4, r.lowerBound), r.upperBound)
                        guard n != value else { return }
                        store.settings.bar.layout.update(id: id, to: .gap(BarGapOptions(height: n)))
                    }
                    .onEnded { _ in start = nil }
            )
            .help("Drag to change the size")
    }
}

extension BarEdit {
    static let space = "barEdit"
}

private extension BarSide {
    var arrow: Edge {
        switch self {
        case .left: .trailing
        case .right: .leading
        case .top: .bottom
        case .bottom: .top
        }
    }
}

struct BarEditOptions: View {
    @Bindable var store: ShellSettingsStore
    let entry: BarEntry
    let edit: BarEdit

    var body: some View {
        let cur = store.settings.bar.layout.entries.first { $0.id == entry.id } ?? entry
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                NexusTile(symbol: cur.kind.symbol(for: store.settings.bar.side), tint: cur.kind.tint, size: 26)
                Text(cur.kind.title).font(.headline)
                Spacer(minLength: 12)
                Button(role: .destructive) {
                    edit.remove(cur.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .focusable(false)
                .help("Remove")
            }
            if cur.module.hasOptions {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    NexusBarOptions(store: store, entry: cur)
                }
            } else {
                Text("This building block has no options.")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}

extension BarModuleKind {
    func symbol(for side: BarSide) -> String {
        guard side.isHorizontal else { return symbol }
        return switch self {
        case .spacer: "arrow.left.and.right"
        case .gap: "arrow.left.and.line.vertical.and.arrow.right"
        default: symbol
        }
    }
}

extension BarEntry {
    var flexible: Bool {
        switch module {
        case .dock, .spacer: true
        default: false
        }
    }
}
