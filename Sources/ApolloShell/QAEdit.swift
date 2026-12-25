import AppKit
import ApolloShellCore
import SwiftUI

@MainActor
@Observable
final class QAEdit {
    static let shared = QAEdit()
    static let space = "qaEdit"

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
    @ObservationIgnored var cardFrames: [UtilitiesCardKind: CGRect] = [:]
    @ObservationIgnored var size: CGSize = .zero
    @ObservationIgnored var setPanel: (Bool) -> Void = { _ in }

    @ObservationIgnored private(set) weak var store: ShellSettingsStore?
    @ObservationIgnored private var before: UtilitiesLayout?
    @ObservationIgnored private var bar: FloatingGlassPanel<QAEditToolbar>?
    @ObservationIgnored private var esc: GlobalHotKey?
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var space: (any NSObjectProtocol)?
    @ObservationIgnored private var up: Any?

    func begin(_ st: ShellSettingsStore) {
        guard !isOn, st.settings.features.utilities else { return }
        BarEdit.shared.done()
        BarEdit.endDashboard()
        store = st
        before = st.settings.utilities.layout
        selected = nil
        confirming = false
        isOn = true
        setPanel(true)
        let p = FloatingGlassPanel(cornerRadius: 22, takesKeyboard: false, level: EditModeLevel.controls) {
            QAEditToolbar(store: st, edit: self)
        }
        bar = p
        place(show: true)
        if case .success(let k) = GlobalHotKey.register(HotKey(keyCode: HotKeyKey.escape), action: { [weak self] in self?.escape() }) {
            esc = k
        }
        watch = Task { [weak self, st] in
            for await on in Observations({ st.settings.features.utilities }).distinct() where !on {
                self?.done()
            }
        }
        space = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.done() }
        }
        up = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] e in
            DispatchQueue.main.async { self?.drop() }
            return e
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
        before = nil
        watch?.cancel()
        watch = nil
        if let s = space { NSWorkspace.shared.notificationCenter.removeObserver(s) }
        space = nil
        frames = [:]
        cardFrames = [:]
        setPanel(false)
    }

    func cancel() {
        if let b = before, let st = store { st.settings.utilities.layout = b }
        done()
    }

    var changed: Bool {
        guard let b = before, let st = store else { return false }
        return st.settings.utilities.layout != b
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

    private func place(show: Bool) {
        guard let p = bar, let scr = NSScreen.main else { return }
        let v = scr.visibleFrame
        let pt = NSPoint(x: v.midX, y: v.maxY - 18 - p.size.height / 2)
        if show { p.show(on: scr, centeredAt: pt) } else { p.reposition(on: scr, centeredAt: pt) }
    }

    private func isOut(_ p: CGPoint) -> Bool {
        p.x < -40 || p.y < -40 || p.x > size.width + 40 || p.y > size.height + 40
    }

    private func start(_ id: String, _ f: CGRect, _ p: CGPoint) {
        grab = CGPoint(x: p.x - f.minX, y: p.y - f.minY)
        held = f.size
        dragging = id
        selected = nil
    }

    func drag(toggle id: String, at p: CGPoint) {
        guard let st = store, !confirming else { return }
        if dragging != id {
            guard let f = frames[id] else { return }
            start(id, f, p)
        }
        pointer = p
        let o = isOut(p)
        if o != outside { outside = o }
        if o || hold.busy { return }
        let l = st.settings.utilities.layout
        guard let t = frames.first(where: { $0.key != id && $0.value.contains(p) && l[toggle: $0.key] != nil })?.key else { return }
        hold.arm()
        withAnimation(UtilitiesMotion.toggle) { st.settings.utilities.layout.moveToggle(id, onto: t) }
    }

    func drag(card k: UtilitiesCardKind, at p: CGPoint) {
        guard let st = store, !confirming else { return }
        let key = "card:" + k.rawValue
        if dragging != key {
            guard let f = cardFrames[k] else { return }
            start(key, f, p)
        }
        pointer = p
        let o = isOut(p)
        if o != outside { outside = o }
        if o || hold.busy { return }
        let all = st.settings.utilities.layout.cards
        guard let from = all.firstIndex(where: { $0.kind == k }) else { return }
        let vis = all.enumerated().filter { $0.element.kind != k && $0.element.enabled && cardFrames[$0.element.kind] != nil }
        guard !vis.isEmpty else { return }
        let n = vis.filter { cardFrames[$0.element.kind]!.midY < p.y }.count
        let dest = n < vis.count ? vis[n].offset : vis[vis.count - 1].offset + 1
        guard dest != from, dest != from + 1 else { return }
        hold.arm()
        withAnimation(UtilitiesMotion.toggle) {
            st.settings.utilities.layout.moveCards(fromOffsets: IndexSet(integer: from), toOffset: dest)
        }
    }

    func drop() {
        if outside, let id = dragging, let st = store {
            withAnimation(UtilitiesMotion.toggle) {
                if id.hasPrefix("card:"), let k = UtilitiesCardKind(rawValue: String(id.dropFirst(5))) {
                    st.settings.utilities.layout.setCard(k, enabled: false)
                } else {
                    st.settings.utilities.layout.remove(toggle: id)
                }
            }
        }
        dragging = nil
        outside = false
    }

    func add(_ k: UtilitiesToggleKind) {
        guard let st = store else { return }
        withAnimation(UtilitiesMotion.toggle) {
            if let id = st.settings.utilities.layout.add(k), k.group == .custom { selected = id }
        }
    }

    func remove(_ id: String) {
        guard let st = store else { return }
        if selected == id { selected = nil }
        withAnimation(UtilitiesMotion.toggle) { st.settings.utilities.layout.remove(toggle: id) }
    }
}

struct QAEditToolbar: View {
    @Bindable var store: ShellSettingsStore
    let edit: QAEdit
    @State private var pending: LayoutPresetReplacement<UtilitiesPreset>?

    var body: some View {
        let l = store.settings.utilities.layout
        EditToolbarShell(confirming: edit.confirming, cancel: { edit.cancel() }, done: { edit.done() }, keep: { edit.keep() }) {
            EditAddMenu(help: String(localized: "Add Button")) {
                QAAddItems(edit: edit, layout: l)
            }
            Menu("Cards") {
                ForEach(l.cards) { c in
                    Toggle(c.kind.title, isOn: Binding(get: { c.enabled }, set: { v in
                        withAnimation(UtilitiesMotion.toggle) { store.settings.utilities.layout.setCard(c.kind, enabled: v) }
                    }))
                }
            }
            .fixedSize()
            Menu("Presets") {
                ForEach(Array(UtilitiesPreset.allCases)) { p in
                    Button(p.title) { pending = .preset(p) }
                }
                Divider()
                Button("Reset") { pending = .reset }
                    .disabled(l == UtilitiesPreset.default.layout)
            }
            .fixedSize()
        }
        .nexusPresetAlert($pending, title: UtilitiesEditorText.replacementTitle, message: UtilitiesEditorText.replacementMessage) { n in
            edit.selected = nil
            store.settings.utilities.layout = n
        }
    }
}

private struct QAAddItems: View {
    let edit: QAEdit
    let layout: UtilitiesLayout

    var body: some View {
        ForEach(UtilitiesToggleGroup.allCases) { g in
            Section(g.title) {
                ForEach(g.kinds) { k in
                    Button(k.title) { edit.add(k) }
                        .disabled(!layout.canAdd(k))
                }
            }
        }
    }
}

private struct QADash: View {
    let on: Bool
    let tint: Color
    var r: CGFloat = 12

    var body: some View {
        RoundedRectangle(cornerRadius: r, style: .continuous)
            .strokeBorder(on ? tint : Color.primary.opacity(0.6),
                          style: StrokeStyle(lineWidth: 1.5, dash: on ? [] : [5, 4]))
    }
}

struct QACardFrame: ViewModifier {
    let kind: UtilitiesCardKind
    let edit: QAEdit
    @Environment(\.shellStyle) private var style
    @Environment(\.editGhost) private var ghost

    func body(content: Content) -> some View {
        if edit.isOn && !ghost {
            let key = "card:" + kind.rawValue
            let d = edit.dragging == key
            let tint = d && edit.outside ? Color.red : style.accent
            content
                .allowsHitTesting(kind == .quickToggles)
                .opacity(d ? 0 : 1)
                .overlay { QADash(on: d, tint: tint, r: 22).padding(-4) }
                .contentShape(.rect)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(QAEdit.space)) } action: { edit.cardFrames[kind] = $0 }
                .onDisappear { edit.cardFrames[kind] = nil }
                .gesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .named(QAEdit.space))
                        .onChanged { edit.drag(card: kind, at: $0.location) }
                        .onEnded { _ in edit.drop() }
                )
                .contextMenu {
                    Button("Hide Card") { hide() }
                }
                .overlay(alignment: .topLeading) {
                    if !d { EditMinus(help: String(localized: "Hide Card")) { hide() } }
                }
        } else {
            content
        }
    }

    private func hide() {
        withAnimation(UtilitiesMotion.toggle) { edit.store?.settings.utilities.layout.setCard(kind, enabled: false) }
    }
}

struct QAToggleFrame: ViewModifier {
    let entry: UtilitiesToggleEntry
    let edit: QAEdit
    @Environment(\.shellStyle) private var style
    @Environment(\.editGhost) private var ghost

    func body(content: Content) -> some View {
        if edit.isOn && !ghost {
            let d = edit.dragging == entry.id
            let s = edit.selected == entry.id
            let tint = d && edit.outside ? Color.red : style.accent
            content
                .allowsHitTesting(false)
                .opacity(d ? 0 : 1)
                .overlay { QADash(on: d || s, tint: tint) }
                .contentShape(.rect)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(QAEdit.space)) } action: { edit.frames[entry.id] = $0 }
                .gesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .named(QAEdit.space))
                        .onChanged { edit.drag(toggle: entry.id, at: $0.location) }
                        .onEnded { _ in edit.drop() }
                )
                .onTapGesture { edit.selected = s ? nil : entry.id }
                .contextMenu {
                    Button("Remove", role: .destructive) { edit.remove(entry.id) }
                }
                .popover(isPresented: Binding(get: { edit.selected == entry.id && edit.dragging == nil },
                                              set: { if !$0, edit.selected == entry.id { edit.selected = nil } }),
                         arrowEdge: .top) {
                    if let st = edit.store {
                        QAEditOptions(store: st, id: entry.id, edit: edit)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if !d { EditMinus(help: String(localized: "Remove"), size: 16) { edit.remove(entry.id) } }
                }
        } else {
            content
        }
    }
}

struct QAAddMenu: View {
    let edit: QAEdit

    var body: some View {
        if let st = edit.store {
            let l = st.settings.utilities.layout
            Menu {
                QAAddItems(edit: edit, layout: l)
            } label: {
                Label("Add", systemImage: "plus")
            }
            .menuStyle(.button)
            .controlSize(.small)
            .fixedSize()
        }
    }
}

struct QAEditOptions: View {
    @Bindable var store: ShellSettingsStore
    let id: String
    let edit: QAEdit

    var body: some View {
        if let e = store.settings.utilities.layout[toggle: id] {
            Form {
                UtilitiesEditorOptions(store: store, entry: e) { edit.selected = nil }
            }
            .formStyle(.grouped)
            .frame(width: 360)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

