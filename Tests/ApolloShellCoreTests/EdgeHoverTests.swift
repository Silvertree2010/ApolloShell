import CoreGraphics
import Foundation
import ApolloShellCore
import Testing

@Suite("Kantenfenster per Maus")
struct EdgeHoverTests {
    @Test("Maus-Regel: rein sichtbar, raus weg")
    func hoverRule() {
        let shown = EdgeHoverState.hidden.moved(inArea: true)
        #expect(shown == EdgeHoverState(visible: true, shortcutActive: false))
        #expect(shown.moved(inArea: false) == .hidden)
    }

    @Test("per Tastenkombination offen: Maus ausserhalb schliesst nicht")
    func shortcutStaysOpen() {
        let opened = EdgeHoverState.openedByShortcut(mouseInArea: false)
        #expect(opened == EdgeHoverState(visible: true, shortcutActive: true))
        #expect(opened.moved(inArea: false) == opened)
    }

    @Test("Shortcut-Modus: einmal hineinfahren, dann gilt die Maus-Regel")
    func shortcutTurnsIntoHover() {
        let entered = EdgeHoverState.openedByShortcut(mouseInArea: false).moved(inArea: true)
        #expect(entered == EdgeHoverState(visible: true, shortcutActive: false))
        #expect(entered.moved(inArea: false) == .hidden)
    }

    @Test("Maus beim Oeffnen schon im Bereich: gleich Maus-Regel")
    func shortcutWithMouseInside() {
        #expect(EdgeHoverState.openedByShortcut(mouseInArea: true) == EdgeHoverState(visible: true, shortcutActive: false))
    }

    @Test("Bereich oben: zu nur die Kante, offen das ganze Fenster")
    func topArea() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let closed = EdgeHoverArea.top(screen: screen, width: 871, depth: 516, margin: 25, open: false)
        #expect(closed.contains(CGPoint(x: 864, y: 1117)))
        #expect(closed.contains(CGPoint(x: 864, y: 1115.5)))
        #expect(!closed.contains(CGPoint(x: 864, y: 1110)))
        #expect(closed.contains(CGPoint(x: 405, y: 1117)))
        #expect(!closed.contains(CGPoint(x: 400, y: 1117)))

        let open = EdgeHoverArea.top(screen: screen, width: 871, depth: 516, margin: 25, open: true)
        #expect(open.contains(CGPoint(x: 864, y: 700)))
        #expect(!open.contains(CGPoint(x: 864, y: 500)))
    }

    @Test("Bereich unten rechts: Rand ja, Ecke fuer die Schnellnotiz frei")
    func bottomRightArea() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let closed = EdgeHoverArea.bottomRight(screen: screen, width: 430, height: 217, margin: 25, open: false,
                                               corners: HotCorners([.bottomRight: 14]))
        #expect(closed.contains(CGPoint(x: 1500, y: 0)))
        #expect(closed.contains(CGPoint(x: 1274, y: 1)))
        #expect(!closed.contains(CGPoint(x: 1260, y: 0)))
        #expect(!closed.contains(CGPoint(x: 1720, y: 0)))
        #expect(!closed.contains(CGPoint(x: 1700, y: 0)))
        let free = EdgeHoverArea.bottomRight(screen: screen, width: 430, height: 217, margin: 25, open: false)
        #expect(free.contains(CGPoint(x: 1727, y: 0)))
        #expect(!closed.contains(CGPoint(x: 1500, y: 10)))

        let open = EdgeHoverArea.bottomRight(screen: screen, width: 430, height: 217, margin: 25, open: true)
        #expect(open.contains(CGPoint(x: 1500, y: 150)))
        #expect(open.contains(CGPoint(x: 1727, y: 100)))
        #expect(!open.contains(CGPoint(x: 1500, y: 230)))
    }

    /// Das Panel bleibt klickbar, solange es ausblendet. Ein Doppelklick auf
    /// Bildschirmfoto oder Sperren lief deshalb einmal sofort (Glas noch zu
    /// sehen) und einmal nach dem Ausblenden.
    @Test("Schliessen mit Aktion: nie vor dem Ausblenden, nie doppelt", arguments: [
        (true, false, false, DrawerCloseStep.closeThenRun),
        (true, true, false, DrawerCloseStep.closeThenRun),
        (false, true, false, DrawerCloseStep.runAfterFade),
        (false, true, true, DrawerCloseStep.drop),
        (false, false, false, DrawerCloseStep.runNow),
    ])
    func closeStep(isOpen: Bool, isVisible: Bool, hasPendingAction: Bool, expected: DrawerCloseStep) {
        #expect(DrawerCloseStep(isOpen: isOpen, isVisible: isVisible, hasPendingAction: hasPendingAction) == expected)
    }

    @Test("Panel an der Leiste unten rechts: Leistenstueck des Panels, Ecke frei")
    func attachedBottomRight() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let strip = CGRect(x: 0, y: 0, width: 1728, height: 44)
        let span = AttachedHoverArea.span(screen: screen, width: 430, centered: false)
        #expect(span == 1298...1728)
        let hc = HotCorners([.bottomRight: 14])
        let closed = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 217, open: false, corners: hc)
        #expect(closed.contains(CGPoint(x: 1500, y: 20)))
        #expect(closed.contains(CGPoint(x: 1500, y: 0)))
        #expect(!closed.contains(CGPoint(x: 1200, y: 20)))
        #expect(!closed.contains(CGPoint(x: 1500, y: 50)))
        #expect(!closed.contains(CGPoint(x: 1720, y: 10)))
        #expect(!closed.contains(CGPoint(x: 1728 - HotCorners.reach + 1, y: 20)))
        let free = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 217, open: false)
        #expect(free.contains(CGPoint(x: 1720, y: 10)))

        let open = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 217, open: true, corners: hc)
        #expect(open.contains(CGPoint(x: 1500, y: 200)))
        #expect(open.contains(CGPoint(x: 1720, y: 10)))
        #expect(!open.contains(CGPoint(x: 1500, y: 270)))
        #expect(!open.contains(CGPoint(x: 1200, y: 100)))
    }

    @Test("Panel an der Leiste oben: mittig, Ecken bleiben unberuehrt")
    func attachedTop() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let strip = CGRect(x: 0, y: 1073, width: 1728, height: 44)
        let span = AttachedHoverArea.span(screen: screen, width: 871, centered: true)
        let all = HotCorners([.topLeft: 2, .topRight: 5])
        let closed = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 392, open: false, corners: all)
        #expect(closed.contains(CGPoint(x: 864, y: 1080)))
        #expect(closed.contains(CGPoint(x: 864, y: 1117)))
        #expect(!closed.contains(CGPoint(x: 864, y: 1060)))
        #expect(!closed.contains(CGPoint(x: 300, y: 1100)))
        #expect(!all.isReserved(CGPoint(x: closed.minX, y: closed.maxY), in: screen))
        #expect(!all.isReserved(CGPoint(x: closed.maxX - 1, y: closed.maxY), in: screen))
        let open = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 392, open: true)
        #expect(open.contains(CGPoint(x: 864, y: 700)))
        #expect(!open.contains(CGPoint(x: 864, y: 670)))
    }

    @Test("Leiste unter der Menueleiste: die Menues oeffnen nichts")
    func attachedBelowMenuBar() {
        let screen = CGRect(x: 0, y: 0, width: 1024, height: 768)
        let strip = CGRect(x: 0, y: 693, width: 1024, height: 44)
        let span = AttachedHoverArea.span(screen: screen, width: 880, centered: true)
        let closed = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 600, open: false)
        #expect(closed.contains(CGPoint(x: 200, y: 715)))
        #expect(!closed.contains(CGPoint(x: 200, y: 755)))
        let open = AttachedHoverArea.area(strip: strip, screen: screen, span: span, depth: 600, open: true)
        #expect(open.contains(CGPoint(x: 200, y: 100)))
        #expect(!open.contains(CGPoint(x: 200, y: 755)))
        let low = AttachedHoverArea.area(strip: CGRect(x: 0, y: 70, width: 1024, height: 44), screen: screen,
                                         span: span, depth: 300, open: false)
        #expect(!low.contains(CGPoint(x: 512, y: 30)))
    }

    @Test("Panel so breit wie der Bildschirm: aktive Ecken bleiben frei")
    func attachedFullWidthKeepsCorners() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let strip = CGRect(x: 0, y: 1073, width: 1728, height: 44)
        let hc = HotCorners([.topLeft: 2, .topRight: 5, .bottomLeft: 1])
        let r = AttachedHoverArea.area(strip: strip, screen: screen, span: -50...1800, depth: 300, open: false, corners: hc)
        #expect(r.minX == HotCorners.reach)
        #expect(r.maxX == 1728 - HotCorners.reach)
        for c in hc.reserved {
            #expect(!r.contains(c.point(in: screen)))
        }
    }

    @Test("Wachbereich: ganze Leiste plus Rand, damit die Maus aus dem Bild nicht entwischt")
    func attachedWatch() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let w = AttachedHoverArea.watch(strip: CGRect(x: 0, y: 0, width: 1728, height: 44), screen: screen)
        #expect(w.contains(CGPoint(x: 10, y: 44 + AttachedHoverArea.watchPad - 1)))
        #expect(!w.contains(CGPoint(x: 10, y: 44 + AttachedHoverArea.watchPad + 1)))
        #expect(w.contains(CGPoint(x: 1727, y: 0)))
        #expect(AttachedHoverArea.delay > 0 && AttachedHoverArea.delay <= 0.3)
    }

    @Test("Option ist neu und aus: alte Einstellungen bleiben, ohne Schluessel aus")
    func attachedHoverSetting() {
        #expect(!ShellSettings.Features().attachedHover)
        let old = ShellSettings.load(from: Data(#"{"features":{"dashboardHover":false}}"#.utf8))
        #expect(!old.features.attachedHover && !old.features.dashboardHover)
        let on = ShellSettings.load(from: Data(#"{"features":{"attachedHover":true}}"#.utf8))
        #expect(on.features.attachedHover && on.features.utilitiesHover)
        let junk = ShellSettings.load(from: Data(#"{"features":{"attachedHover":"x","osd":false}}"#.utf8))
        #expect(!junk.features.attachedHover && !junk.features.osd)
        #expect(SettingsIndex.find("hover.attached")?.isOn(in: on) == true)
    }
}
