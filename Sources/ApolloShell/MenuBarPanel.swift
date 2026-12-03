import AppKit
import ApolloShellCore
import SwiftUI

@MainActor
final class MenuBarPanel {
    struct Acts {
        let about: () -> Void
        let settings: () -> Void
        let themes: () -> Void
        let market: (() -> Void)?
    }

    private var win: KeyPanel?
    private var mons: [Any] = []
    private var resign: (any NSObjectProtocol)?
    private weak var btn: NSStatusBarButton?
    private let acts: Acts
    private let themes: ThemeStore?

    var isShown: Bool { win?.isVisible == true }

    init(acts: Acts, themes: ThemeStore?) {
        self.acts = acts
        self.themes = themes
    }

    private var hid = Date.distantPast

    func toggle(from b: NSStatusBarButton) {
        if isShown { hide() } else if Date().timeIntervalSince(hid) > 0.25 { show(from: b) }
    }

    func show(from b: NSStatusBarButton) {
        guard let bw = b.window else { return }
        btn = b
        let w = win ?? make()
        win = w
        let fit = w.contentView?.fittingSize ?? NSSize(width: 340, height: 480)
        let anchor = bw.convertToScreen(b.convert(b.bounds, to: nil))
        let scr = bw.screen ?? NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main
        var x = anchor.midX - fit.width / 2
        if let f = scr?.frame { x = min(max(x, f.minX + 8), f.maxX - fit.width - 8) }
        w.setFrame(NSRect(x: x, y: anchor.minY - 6 - fit.height, width: fit.width, height: fit.height), display: true)
        w.makeKeyAndOrderFront(nil)
        b.highlight(true)
        watch()
    }

    func hide() {
        if isShown { hid = Date() }
        unwatch()
        win?.orderOut(nil)
        btn?.highlight(false)
    }

    private func make() -> KeyPanel {
        let p = KeyPanel(level: .popUpMenu, behavior: [.canJoinAllSpaces, .fullScreenAuxiliary, .transient],
                         takesKeyboard: true, deferred: false)
        p.hasShadow = true
        p.onEsc = { [weak self] in self?.hide() }
        let root = MenuBarPanelView(acts: acts, themes: themes, close: { [weak self] in self?.hide() })
            .shellTheme(themes)
            .environment(\.colorScheme, .dark)
        p.contentView = FirstMouseHostingView(rootView: AnyView(root))
        return p
    }

    private func watch() {
        unwatch()
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.hide() }
        }) { mons.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, e.window !== self.win, e.window !== self.btn?.window else { return }
                self.hide()
            }
            return e
        }) { mons.append(l) }
        resign = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: win, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.hide() }
        }
    }

    private func unwatch() {
        for m in mons { NSEvent.removeMonitor(m) }
        mons = []
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
    }
}

final class KeyPanel: ShellPanel {
    var onEsc: (() -> Void)?

    override func cancelOperation(_ sender: Any?) {
        onEsc?()
    }

    override func sendEvent(_ e: NSEvent) {
        if e.type == .keyDown, e.keyCode == 53 {
            onEsc?()
            return
        }
        super.sendEvent(e)
    }
}

private struct MenuBarPanelView: View {
    let acts: MenuBarPanel.Acts
    let themes: ThemeStore?
    let close: () -> Void

    private var ver: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func run(_ f: @escaping () -> Void) -> () -> Void {
        { close(); f() }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                ApolloMark()
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                Text(verbatim: "ApolloShell v\(ver)")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(.top, 2)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)

            if let st = LauncherActions.store {
                MBQuick(st: st)
            }
            if let themes {
                MBThemes(themes: themes, acts: acts, run: run)
                    .padding(.top, 10)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 14, bottom: 14, trailing: 14))
        .overlay(alignment: .topLeading) {
            HStack(spacing: 6) {
                MBCorner(sym: "info", tip: String(localized: "About ApolloShell"), lead: true, act: run(acts.about))
                MBCorner(sym: "gearshape", tip: String(localized: "Settings"), lead: true, act: run(acts.settings))
            }
            .padding(10)
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 6) {
                MBCorner(sym: "arrow.clockwise", tip: String(localized: "Restart ApolloShell"), lead: false) {
                    close()
                    AppRestartModel().restart()
                }
                MBCorner(sym: "power", tip: String(localized: "Quit ApolloShell"), lead: false) {
                    NSApp.terminate(nil)
                }
            }
            .padding(10)
        }
        .frame(width: 340)
        .background(Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255).opacity(0.97), in: .rect(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.09)))
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MBCard<C: View>: View {
    @ViewBuilder let c: () -> C

    var body: some View {
        VStack(alignment: .leading, spacing: 10, content: c)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.05), in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.09)))
    }
}

private struct MBCorner: View {
    let sym: String
    let tip: String
    let lead: Bool
    let act: () -> Void
    @State private var hov = false
    @State private var tipOn = false

    var body: some View {
        Button(action: act) {
            Image(systemName: sym)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(hov ? 1 : 0.75))
                .frame(width: 28, height: 28)
                .background(.white.opacity(hov ? 0.16 : 0.08), in: .circle)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(tip)
        .onHover { h in
            hov = h
            withAnimation(.easeOut(duration: 0.15).delay(h ? 0.4 : 0)) { tipOn = h }
        }
        .overlay(alignment: lead ? .topLeading : .topTrailing) {
            Text(tip)
                .font(.system(size: 11))
                .foregroundStyle(.white)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.black.opacity(0.85), in: .rect(cornerRadius: 7))
                .offset(y: 34)
                .opacity(tipOn ? 1 : 0)
                .allowsHitTesting(false)
        }
        .zIndex(hov ? 1 : 0)
    }
}

private struct MBQuick: View {
    @Bindable var st: ShellSettingsStore
    @Environment(\.shellStyle) private var style

    var body: some View {
        MBCard {
            row("sidebar.left", String(localized: "Bar"), $st.settings.features.bar)
            row("square.grid.2x2", String(localized: "Dashboard"), $st.settings.features.dashboard)
            row("slider.horizontal.3", String(localized: "Quick Actions"), $st.settings.features.utilities)
        }
    }

    private func row(_ sym: String, _ t: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: sym)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.5))
                .frame(width: 18)
            Text(t).font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            Toggle(t, isOn: on)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(style.accent)
                .focusable(false)
        }
    }
}

private struct MBThemes: View {
    let themes: ThemeStore
    let acts: MenuBarPanel.Acts
    let run: (@escaping () -> Void) -> () -> Void
    @State private var page: Int?
    @Environment(\.shellStyle) private var style

    private static let per = 3
    private static let gap: CGFloat = 8

    private var items: [Theme?] { [nil] + themes.available.map { Optional($0) } }
    private var pages: Int { max(1, (items.count + Self.per - 1) / Self.per) }

    private var selIdx: Int {
        guard let s = themes.selection else { return 0 }
        return items.firstIndex { $0?.identifier == s } ?? 0
    }

    private func start(_ p: Int) -> Int {
        max(0, min(p * Self.per, items.count - Self.per))
    }

    private var curName: String {
        guard let s = themes.selection else { return String(localized: "Default") }
        return themes.available.first { $0.identifier == s }?.title ?? s
    }

    var body: some View {
        let p = min(page ?? selIdx / Self.per, pages - 1)
        MBCard {
            HStack {
                Text("Theme").font(.system(size: 13, weight: .semibold))
                    + Text(verbatim: "  \(curName)").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
                Spacer()
                if pages > 1 {
                    HStack(spacing: 4) {
                        nav("chevron.left", p > 0) { page = p - 1 }
                        nav("chevron.right", p < pages - 1) { page = p + 1 }
                    }
                }
            }
            .padding(.horizontal, 2)

            GeometryReader { g in
                let w = (g.size.width - Self.gap * CGFloat(Self.per - 1)) / CGFloat(Self.per)
                HStack(alignment: .top, spacing: Self.gap) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                        tile(t, on: i == selIdx).frame(width: w)
                    }
                }
                .offset(x: -CGFloat(start(p)) * (w + Self.gap))
                .animation(page == nil ? nil : .timingCurve(0.3, 0.7, 0.2, 1, duration: 0.28), value: p)
            }
            .frame(height: tileH)
            .clipped()

            if pages > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<pages, id: \.self) { i in
                        Capsule()
                            .fill(.white.opacity(i == p ? 0.75 : 0.2))
                            .frame(width: i == p ? 12 : 5, height: 5)
                    }
                }
                .frame(maxWidth: .infinity)
                .animation(.easeOut(duration: 0.2), value: p)
            }

            HStack(spacing: 8) {
                btn(String(localized: "Open Themes"), run(acts.themes))
                if let m = acts.market { btn(String(localized: "Open Marketplace"), run(m)) }
            }
        }
    }

    private var tileH: CGFloat {
        let w = (288 - Self.gap * CGFloat(Self.per - 1)) / CGFloat(Self.per)
        return w * 200 / 320 + 5 + 14
    }

    private func tile(_ t: Theme?, on: Bool) -> some View {
        let th = t ?? .standard
        let ac = ShellStyle(theme: th, dark: true).accent
        let name = t?.title ?? String(localized: "Default")
        return Button {
            themes.select(t?.identifier)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                ThemePreview(theme: th, dark: true)
                    .allowsHitTesting(false)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(on ? ac : .white.opacity(0.1), lineWidth: on ? 2 : 1)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if on {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 16, height: 16)
                                .background(ac, in: .circle)
                                .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                                .padding(5)
                        }
                    }
                Text(name)
                    .font(.system(size: 11, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? .white : .white.opacity(0.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(name)
    }

    private func nav(_ sym: String, _ ok: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: sym)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.08), in: .circle)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!ok)
        .opacity(ok ? 1 : 0.3)
    }

    private func btn(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t)
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 11, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}
