import AppKit
import ApolloShellCore
import os
import SwiftUI

/// Die Leiste EINES Bildschirms: ihr Fenster, ihre Ansicht und ihr
/// Statuspopout. Die Modelle darin gehoeren dem Verwalter und sind geteilt.
@MainActor
final class SidebarScreen {
    private let panel = SidebarPanel()
    private let log = Logger(category: "sidebar")
    /// Detailfenster der Statuskapsel (WLAN, Bluetooth, Akku). Liegt im
    /// Fenster dieser Leiste und macht es breiter, solange es offen ist.
    private let popout = StatusPopout()
    private let edges = SidebarEdges()
    /// Welcher Bildschirm das ist - wird bei jedem Umbau aufgefrischt.
    private(set) var info: ScreenInfo
    private var frame: NSRect
    private var visibleTop: CGFloat
    private weak var screen: NSScreen?
    private var display: CGDirectDisplayID
    /// Letzter gueltiger Rahmen. Ohne ihn zeigt sich die Leiste nicht.
    private var lastFrame: NSRect?
    private var expanded = false
    private let settings: ShellSettingsStore
    /// Vordergrund-App ist auf DIESEM Bildschirm im Vollbild.
    private(set) var isHiddenForFullscreen = false
    /// Dieses Popout geht auf - der Verwalter schliesst die anderen.
    var onPopoutOpen: (ObjectIdentifier) -> Void = { _ in }

    init(screen: ShellScreen, settings: ShellSettingsStore, context: BarModuleContext) {
        info = screen.info
        frame = screen.frame
        visibleTop = screen.visibleFrame.maxY
        self.screen = screen.screen
        display = screen.displayID
        self.settings = settings

        // Glas zeichnet SwiftUI (`SidebarRoot`), nicht NSGlassEffectView:
        // nur im selben GlassEffectContainer verschmilzt das Popout mit der
        // Leiste.
        let hosting = FirstMouseHostingView(
            rootView: SidebarRoot(settings: settings, context: context, popout: popout.model, edges: edges).shellTheme()
        )
        // Ohne das bestimmt die Ansicht die Fenstergroesse mit und kaempft mit
        // `layout()`, sobald das Fenster fuer ein Popout breiter wird.
        hosting.sizingOptions = []
        // Der durchsichtige Teil des breiten Fensters muss geleert werden,
        // sonst bleibt dort stehen, was vorher auf dem Bildschirm war.
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layer?.isOpaque = false
        panel.contentView = hosting
        popout.hostWindow = panel
        popout.lead = { [edges] in edges.left }
        popout.side = { [edges] in edges.side }
        popout.setExpanded = { [weak self] in self?.setExpanded($0) }
        popout.onOpen = { [weak self] in
            guard let self else { return }
            self.onPopoutOpen(ObjectIdentifier(self))
        }
        // SwiftUI meldet Symbolrahmen in Koordinaten der Ansicht (oben = 0,
        // NSHostingView ist geflippt); AppKit rechnet sie ueber das Fenster
        // auf den Bildschirm um.
        popout.screenRect = { [weak hosting] rect in
            guard let hosting, let window = hosting.window else { return nil }
            return window.convertToScreen(hosting.convert(rect, to: nil))
        }

        layout()
        showIfNeeded()
    }

    /// Derselbe Bildschirm, aber vielleicht mit neuen Massen oder an einer
    /// neuen Stelle.
    func update(screen: ShellScreen) {
        info = screen.info
        frame = screen.frame
        visibleTop = screen.visibleFrame.maxY
        self.screen = screen.screen
        display = screen.displayID
        layout()
        showIfNeeded()
    }

    func restore() {
        if let r = lastFrame, panel.frame != r { panel.setFrame(r, display: true) }
        showIfNeeded()
    }

    func refreshCorners(_ a: Animation? = nil) {
        let p = Sidebar.joins.values.filter { $0.display == display }.map { (rect: $0.rect, margin: $0.margin) }
        let e = BarCorners.square(side: edges.side, strip: strip, panels: p, radius: Sidebar.radius)
        guard e != edges.square else { return }
        withAnimation(a) { edges.square = e }
    }

    /// Bildschirm weg oder abgewaehlt: Popout zu, Fenster weg.
    func tearDown() {
        popout.close()
        panel.orderOut(nil)
        lastFrame = nil
    }

    func closePopout() {
        popout.close()
    }

    /// Vollbild an: weg. Vollbild aus: wieder her. `.canJoinAllSpaces` holt
    /// das Panel sonst auch in Vollbild-Spaces (siehe `SidebarPanel`).
    ///
    /// Unsichtbar und klickdurchlaessig statt `orderOut`: Die Meldung "kein
    /// Vollbild mehr" kommt mitten in der Wisch-Animation zurueck zum
    /// Schreibtisch. Ein dann wieder eingeblendetes Panel hing gemessen nur
    /// noch an diesem einen Space und fehlte auf allen anderen. Bleibt es
    /// eingeblendet, behaelt es alle Spaces.
    func setHiddenForFullscreen(_ hidden: Bool) {
        guard hidden != isHiddenForFullscreen else { return }
        isHiddenForFullscreen = hidden
        log.notice("Sidebar \(hidden ? "weg (Vollbild)" : "wieder da", privacy: .public)")
        if hidden {
            // Ohne Leiste haette das Popout nichts, woran es haengt.
            popout.close()
        }
        panel.alphaValue = hidden ? 0 : 1
        panel.ignoresMouseEvents = hidden
        if !hidden { showIfNeeded() }
    }

    /// Nur nach vorne holen, wenn sie sichtbar sein soll und es gerade nicht
    /// ist. Ein bedingungsloses orderFrontRegardless bei jedem Space-Wechsel
    /// kann waehrend Mission Control flackern. (Die erste Fassung tat das,
    /// weil Overlay-Panels nach Space-Wechseln gelegentlich verloren gingen;
    /// geht sie trotz `isVisible` verloren, ist hier die Stelle dafuer.)
    func arrive(after d: Double) {
        guard let v = panel.contentView, let l = v.layer else { return }
        panel.alphaValue = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in
            guard let self else { return }
            let rm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if !rm {
                let side = self.edges.side
                let a = CASpringAnimation(keyPath: side.isHorizontal ? "transform.translation.y" : "transform.translation.x")
                a.fromValue = switch side {
                case .left, .bottom: -60
                case .right, .top: 60
                }
                a.toValue = 0
                a.damping = 22
                a.stiffness = 170
                a.mass = 1
                a.duration = a.settlingDuration
                l.add(a, forKey: "arrive")
            }
            NSAnimationContext.runAnimationGroup { c in
                c.duration = rm ? 0.2 : 0.35
                self.panel.animator().alphaValue = self.isHiddenForFullscreen ? 0 : 1
            }
        }
    }

    private func showIfNeeded() {
        guard lastFrame != nil, !panel.isVisible else { return }
        panel.orderFrontRegardless()
        // Eigener Space: steht beim Schreibtischwechsel still (`StickySpace`).
        StickySpace.pin(panel)
    }

    /// Popout offen: Fenster breiter, die Leiste bleibt an ihrer Kante 44
    /// breit, der Rest ist durchsichtig, bis das Glas hineinwaechst.
    private func setExpanded(_ expanded: Bool) {
        guard expanded != self.expanded else { return }
        self.expanded = expanded
        layout()
    }

    /// Bereich der Kamera-Notch im Fenster (x ab linker Bildschirmkante),
    /// mit etwas Luft zu beiden Seiten. Ohne Notch `nil`.
    private func notch() -> ClosedRange<CGFloat>? {
        guard let screen, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea,
              r.minX > l.maxX
        else { return nil }
        // Je nach System in Bildschirm- oder in globalen Koordinaten.
        let off = abs(l.minX - frame.minX) < 1 ? frame.minX : 0
        return (l.maxX - off - 6)...(r.minX - off + 6)
    }

    /// Streifen der Leiste ohne Popout und ohne Glas ueber dem Rand.
    private(set) var strip: NSRect = .zero

    /// Links oder rechts: unten bis zum Rand, oben bis zur Unterkante der
    /// Menueleiste (ohne Menueleiste bis ganz oben). Oben: unter der
    /// Menueleiste oder, mit `overMenuBar`, ueber ihr an der Oberkante.
    /// Unten: an der Unterkante. Waagrecht geht die Leiste ueber die ganze
    /// Breite; ein offenes Popout macht das Fenster hoeher statt breiter.
    private func layout() {
        let bar = settings.settings.bar
        let side = bar.side
        let over = side == .top && bar.overMenuBar
        var e = SidebarBleed.edges(screen: frame, others: NSScreen.screens.map(\.frame), side: side)
        if side == .top, !over { e.left = 0 }
        if edges.side != side { edges.side = side }
        if edges.left != e.left { edges.left = e.left }
        if edges.bottom != e.bottom { edges.bottom = e.bottom }
        let t = Sidebar.width
        let rect: NSRect
        switch side {
        case .left, .right:
            let width = (expanded ? StatusPopout.expandedWidth : t) + e.left
            var r = NSRect(x: frame.minX - e.left, y: frame.minY - e.bottom, width: width,
                           height: visibleTop - frame.minY + e.bottom)
            var s = NSRect(x: frame.minX, y: frame.minY, width: t, height: visibleTop - frame.minY)
            if side == .right {
                r = BarSide.mirrored(r, in: frame)
                s = BarSide.mirrored(s, in: frame)
            }
            rect = r
            strip = s
        case .top:
            let top = over ? frame.maxY : visibleTop
            let h = (expanded ? StatusPopout.expandedHeight(screen: frame.height) : t) + e.left
            rect = NSRect(x: frame.minX, y: top + e.left - h, width: frame.width, height: h)
            strip = NSRect(x: frame.minX, y: top - t, width: frame.width, height: t)
        case .bottom:
            let h = (expanded ? StatusPopout.expandedHeight(screen: frame.height) : t) + e.left
            rect = NSRect(x: frame.minX, y: frame.minY - e.left, width: frame.width, height: h)
            strip = NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: t)
        }
        refreshCorners()
        let n = over ? notch() : nil
        if edges.notch != n { edges.notch = n }
        let level: NSWindow.Level = over ? SidebarPanel.overMenuBar : .floating
        if panel.level != level { panel.level = level }
        lastFrame = rect
        // Mit dem echten Panelrahmen vergleichen, nicht mit `lastFrame`: beim
        // Umstecken verschiebt macOS Fenster auch selbst.
        guard panel.frame != rect else { return }
        panel.setFrame(rect, display: true)
    }
}

@MainActor
@Observable
final class SidebarEdges {
    var side: BarSide = .left
    /// Ueberstand ueber die Bildschirmkante auf der Seite der Leiste.
    var left: CGFloat = 0
    /// Leiste oben ueber der Menueleiste: Bereich der Notch (x im Fenster).
    var notch: ClosedRange<CGFloat>?
    /// Ueberstand am Ende der Leiste (senkrecht: unten, waagrecht: keiner).
    var bottom: CGFloat = 0
    var square = BarEnds.none
}

/// Randloses Panel, das nie Fokus nimmt.
///
/// - Ebene `.floating`: ueber normalen Fenstern, unter Dock (20) und
///   Menueleiste (24). Weil die Leiste unter der Menueleiste endet, kommen
///   sich die beiden nicht in die Quere.
/// - Auf allen Spaces, bleibt beim Wischen zwischen Spaces stehen, nicht in
///   Cmd+Tab. Ohne `.fullScreenAuxiliary` - das allein haelt sie auf macOS 26
///   aber NICHT aus Vollbild-Spaces heraus (ein Vollbild-Space ist auch ein
///   Space, `.canJoinAllSpaces` gilt dort mit). Keine Kombination aus Ebene
///   und collectionBehavior schafft das; deshalb erkennt `FullscreenMonitor`
///   Vollbild selbst, und die Leiste wird dort unsichtbar und
///   klickdurchlaessig (siehe `setHiddenForFullscreen`).
/// - Kein Fensterschatten: gab beim Launcher einen zweiten, fast eckigen
///   Rahmen um das Glas.
/// - `canHide = false`: "Andere ausblenden" soll sie nicht verschwinden lassen.
final class SidebarPanel: ShellPanel {
    /// Leiste oben ueber der Menueleiste: ueber Menueleiste (24) und ihren
    /// Symbolen (25), unter Menues und Kantenfenstern.
    static let overMenuBar = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

    init() {
        super.init(level: .floating, behavior: [.canJoinAllSpaces, .stationary, .ignoresCycle], mayLeaveScreen: true,
                   deferred: false)
        canHide = false
        becomesKeyOnlyIfNeeded = true
    }
}
