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
    private(set) var dragging: String?
    private(set) var outside = false
    private(set) var pointer: CGPoint = .zero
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
        isOn = true
        setPanel(true)
        let p = FloatingGlassPanel(cornerRadius: 22, takesKeyboard: false, level: EditModeLevel.controls) {
            QAEditToolbar(store: st, edit: self)
        }
        bar = p
        if let scr = NSScreen.main {
            let v = scr.visibleFrame
            p.show(on: scr, centeredAt: NSPoint(x: v.midX, y: v.maxY - 18 - p.size.height / 2))
        }
        if case .success(let k) = GlobalHotKey.register(HotKey(keyCode: HotKeyKey.escape), action: { [weak self] in self?.escape() }) {
            esc = k
        }
        watch = Task { [weak self, st] in
            for await on in Observations({ st.settings.features.utilities }) where !on {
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

    private func escape() {
        if selected != nil { selected = nil } else { done() }
    }

    private func isOut(_ p: CGPoint) -> Bool {
        p.x < -40 || p.y < -40 || p.x > size.width + 40 || p.y > size.height + 40
    }

    func drag(toggle id: String, at p: CGPoint) {
        guard let st = store else { return }
        if dragging != id { dragging = id; selected = nil }
        pointer = p
        let o = isOut(p)
        if o != outside { outside = o }
        if o { return }
        guard let t = frames.first(where: { $0.key != id && $0.value.contains(p) })?.key else { return }
        withAnimation(UtilitiesMotion.toggle) { st.settings.utilities.layout.moveToggle(id, onto: t) }
    }

    func drag(card k: UtilitiesCardKind, at p: CGPoint) {
        guard let st = store else { return }
        let key = "card:" + k.rawValue
        if dragging != key { dragging = key; selected = nil }
        pointer = p
        let o = isOut(p)
        if o != outside { outside = o }
        if o { return }
        let all = st.settings.utilities.layout.cards
        guard let from = all.firstIndex(where: { $0.kind == k }) else { return }
        let vis = all.enumerated().filter { $0.element.kind != k && $0.element.enabled && cardFrames[$0.element.kind] != nil }
        guard !vis.isEmpty else { return }
        let n = vis.filter { cardFrames[$0.element.kind]!.midY < p.y }.count
        let dest = n < vis.count ? vis[n].offset : vis[vis.count - 1].offset + 1
        guard dest != from, dest != from + 1 else { return }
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
        HStack(spacing: 10) {
            Menu {
                ForEach(UtilitiesToggleGroup.allCases) { g in
                    Section(g.title) {
                        ForEach(g.kinds) { k in
                            Button(k.title) { edit.add(k) }
                                .disabled(!l.canAdd(k))
                        }
                    }
                }
            } label: {
                Label("Add Button", systemImage: "plus")
            }
            .fixedSize()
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
            Divider().frame(height: 18)
            Text("Drag to move, − to remove, click a button for options")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize()
            Divider().frame(height: 18)
            Button("Cancel") { edit.cancel() }
            Button("Done") { edit.done() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .nexusPresetAlert($pending, title: UtilitiesEditorText.replacementTitle, message: UtilitiesEditorText.replacementMessage) { n in
            edit.selected = nil
            store.settings.utilities.layout = n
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

    func body(content: Content) -> some View {
        if edit.isOn {
            let key = "card:" + kind.rawValue
            let d = edit.dragging == key
            let tint = d && edit.outside ? Color.red : style.accent
            content
                .allowsHitTesting(kind == .quickToggles)
                .overlay { QADash(on: d, tint: tint, r: 22).padding(-4) }
                .opacity(d && edit.outside ? 0.5 : 1)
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
                .offset(d ? follow(edit.cardFrames[kind]) : .zero)
                .zIndex(d ? 2 : 0)
                .overlay(alignment: .topLeading) {
                    QAMinus(help: "Hide Card") { hide() }.offset(x: -10, y: -10)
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

    func body(content: Content) -> some View {
        if edit.isOn {
            let d = edit.dragging == entry.id
            let s = edit.selected == entry.id
            let tint = d && edit.outside ? Color.red : style.accent
            content
                .allowsHitTesting(false)
                .overlay { QADash(on: d || s, tint: tint) }
                .opacity(d && edit.outside ? 0.5 : 1)
                .contentShape(.rect)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(QAEdit.space)) } action: { edit.frames[entry.id] = $0 }
                .onDisappear { edit.frames[entry.id] = nil }
                .gesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .named(QAEdit.space))
                        .onChanged { edit.drag(toggle: entry.id, at: $0.location) }
                        .onEnded { _ in edit.drop() }
                )
                .onTapGesture { edit.selected = s ? nil : entry.id }
                .contextMenu {
                    Button("Remove", role: .destructive) { edit.remove(entry.id) }
                }
                .offset(d ? follow(edit.frames[entry.id]) : .zero)
                .zIndex(d ? 2 : 0)
                .popover(isPresented: Binding(get: { edit.selected == entry.id && edit.dragging == nil },
                                              set: { if !$0, edit.selected == entry.id { edit.selected = nil } }),
                         arrowEdge: .top) {
                    if let st = edit.store {
                        QAEditOptions(store: st, id: entry.id, edit: edit)
                    }
                }
                .overlay(alignment: .topLeading) {
                    QAMinus(help: "Remove") { edit.remove(entry.id) }.offset(x: -7, y: -7)
                }
        } else {
            content
        }
    }
}

@MainActor
private func follow(_ f: CGRect?) -> CGSize {
    guard let f else { return .zero }
    let p = QAEdit.shared.pointer
    return CGSize(width: p.x - f.midX, height: p.y - f.midY)
}

private struct QAMinus: View {
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
                .font(.system(size: 17))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .red)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct QAAddMenu: View {
    let edit: QAEdit

    var body: some View {
        if let st = edit.store {
            let l = st.settings.utilities.layout
            Menu {
                ForEach(UtilitiesToggleGroup.allCases) { g in
                    Section(g.title) {
                        ForEach(g.kinds) { k in
                            Button(k.title) { edit.add(k) }
                                .disabled(!l.canAdd(k))
                        }
                    }
                }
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
