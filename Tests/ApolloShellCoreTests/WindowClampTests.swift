import CoreGraphics
import Testing
@testable import ApolloShellCore

@Suite("Fenster vor der linken Leiste zurechtruecken")
struct WindowClampTests {
    /// MacBook-Bildschirm in Bedienungshilfen-Koordinaten, Menueleiste 30 pt.
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let bar: CGFloat = 44

    func clamp(_ window: CGRect, minWidth: CGFloat = 0) -> CGRect? {
        WindowClamp.clampedFrame(window: window, screen: screen, reservedWidth: bar, minWidth: minWidth)
    }

    @Test("Fenster rechts der Leiste bleibt, wie es ist")
    func outsideIsUntouched() {
        #expect(clamp(CGRect(x: 200, y: 100, width: 800, height: 600)) == nil)
    }

    @Test("genau an der Leiste anliegend ist nichts zu tun")
    func touchingIsUntouched() {
        #expect(clamp(CGRect(x: 44, y: 30, width: 1468, height: 952)) == nil)
    }

    @Test("Rundungsreste unter einem halben Punkt werden ignoriert")
    func toleranceIgnored() {
        #expect(clamp(CGRect(x: 43.6, y: 30, width: 500, height: 400)) == nil)
        #expect(clamp(CGRect(x: 43.4, y: 30, width: 500, height: 400)) != nil)
    }

    @Test("gefuelltes Fenster wird schmaler, rechte Kante bleibt")
    func filledWindowShrinks() {
        let filled = CGRect(x: 0, y: 30, width: 1512, height: 952)
        #expect(clamp(filled) == CGRect(x: 44, y: 30, width: 1468, height: 952))
    }

    @Test("linke Kachel waechst nicht in die rechte hinein")
    func leftTileKeepsRightEdge() {
        let leftHalf = CGRect(x: 0, y: 30, width: 756, height: 952)
        #expect(clamp(leftHalf) == CGRect(x: 44, y: 30, width: 712, height: 952))
    }

    @Test("halb daruntergezogenes Fenster wird verschoben, Groesse bleibt")
    func draggedWindowMoves() {
        let dragged = CGRect(x: 10, y: 200, width: 600, height: 400)
        #expect(clamp(dragged) == CGRect(x: 44, y: 200, width: 600, height: 400))
    }

    @Test("links ueber den Rand haengendes Fenster kommt ganz hervor")
    func hangingWindowMoves() {
        let hanging = CGRect(x: -200, y: 200, width: 600, height: 400)
        #expect(clamp(hanging) == CGRect(x: 44, y: 200, width: 600, height: 400))
    }

    @Test("beim Verschieben nicht rechts ueber den Bildschirm hinaus")
    func moveStopsAtRightEdge() {
        let wide = CGRect(x: -20, y: 30, width: 1520, height: 900)
        #expect(clamp(wide) == CGRect(x: 44, y: 30, width: 1468, height: 900))
    }

    @Test("reichte es schon rechts hinaus, darf es dort bleiben")
    func alreadyBeyondRightEdgeKeepsIt() {
        let beyond = CGRect(x: -10, y: 30, width: 1622, height: 900) // bis 1612
        #expect(clamp(beyond) == CGRect(x: 44, y: 30, width: 1568, height: 900))
    }

    @Test("nie schmaler als die App erlaubt, dann nur verschieben")
    func respectsMinimumWidth() {
        let filled = CGRect(x: 0, y: 30, width: 400, height: 500)
        #expect(clamp(filled, minWidth: 380) == CGRect(x: 44, y: 30, width: 380, height: 500))
        let dragged = CGRect(x: -200, y: 30, width: 1600, height: 500)
        #expect(clamp(dragged, minWidth: 1550) == CGRect(x: 44, y: 30, width: 1550, height: 500))
    }

    @Test("winziges Fenster ganz im Streifen wird nur verschoben")
    func tinyWindowInsideStrip() {
        let tiny = CGRect(x: 0, y: 300, width: 30, height: 30)
        #expect(clamp(tiny) == CGRect(x: 44, y: 300, width: 30, height: 30))
    }

    @Test("Bildschirm nicht bei x = 0: Leiste zaehlt ab seinem linken Rand")
    func offsetScreen() {
        let other = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let window = CGRect(x: 1512, y: 25, width: 1920, height: 1055)
        let result = WindowClamp.clampedFrame(window: window, screen: other, reservedWidth: bar)
        #expect(result == CGRect(x: 1556, y: 25, width: 1876, height: 1055))
    }

    @Test("ohne Leiste oder bei leerem Fenster nichts tun")
    func degenerateInput() {
        #expect(WindowClamp.clampedFrame(window: CGRect(x: 0, y: 0, width: 500, height: 500),
                                         screen: screen, reservedWidth: 0) == nil)
        #expect(clamp(CGRect(x: 0, y: 0, width: 0, height: 500)) == nil)
    }

    @Test("Bildschirm mit dem groessten Anteil gewinnt")
    func dominantScreen() {
        let right = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let screens = [screen, right]
        #expect(WindowClamp.dominantScreen(for: CGRect(x: 100, y: 100, width: 500, height: 500), among: screens) == 0)
        #expect(WindowClamp.dominantScreen(for: CGRect(x: 1400, y: 100, width: 500, height: 500), among: screens) == 1)
        #expect(WindowClamp.dominantScreen(for: CGRect(x: 1300, y: 100, width: 400, height: 500), among: screens) == 0)
        #expect(WindowClamp.dominantScreen(for: CGRect(x: -900, y: 100, width: 500, height: 500), among: screens) == nil)
    }

    @Test("Zipfel of einem linken Nachbarbildschirm gehoert dem Nachbarn")
    func leftNeighbourOwnsWindow() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let window = CGRect(x: -800, y: 100, width: 830, height: 500) // 30 pt auf dem Hauptbildschirm
        #expect(WindowClamp.dominantScreen(for: window, among: [screen, left]) == 1)
    }

    @Test("AppKit und Bedienungshilfen: y gespiegelt, hin und zurueck identisch")
    func flip() {
        let menuBarStrip = CGRect(x: 0, y: 952, width: 1512, height: 30) // AppKit, oben
        let ax = WindowClamp.flipped(menuBarStrip, primaryHeight: 982)
        #expect(ax == CGRect(x: 0, y: 0, width: 1512, height: 30))
        #expect(WindowClamp.flipped(ax, primaryHeight: 982) == menuBarStrip)
        // Bildschirm unterhalb des Hauptbildschirms: in AppKit negatives y.
        let below = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
        #expect(WindowClamp.flipped(below, primaryHeight: 982) == CGRect(x: 0, y: 982, width: 1920, height: 1080))
    }
}

@Suite("Keine Schleifen beim Zurechtruecken")
struct ClampLedgerTests {
    let frame = CGRect(x: 44, y: 30, width: 800, height: 600)

    // #expect darf nichts Mutierendes aufrufen, deshalb erst in eine Konstante.

    @Test("unbekanntes Fenster darf angefasst werden")
    func freshWindow() {
        var ledger = ClampLedger<Int>()
        let allowed = ledger.shouldClamp(1, current: frame, now: 0)
        #expect(allowed)
    }

    @Test("eigenes Echo: steht es noch da, wo es nach dem Eingriff stand, nichts tun")
    func ignoresOwnEcho() {
        var ledger = ClampLedger<Int>()
        ledger.record(1, result: frame, now: 0)
        let same = ledger.shouldClamp(1, current: frame, now: 0.2)
        let rounded = ledger.shouldClamp(1, current: frame.offsetBy(dx: 0.3, dy: 0), now: 0.2)
        let movedAgain = ledger.shouldClamp(1, current: frame.offsetBy(dx: -30, dy: 0), now: 0.2)
        #expect(!same)
        #expect(!rounded)
        #expect(movedAgain)
    }

    @Test("wehrt sich die App, nach drei Versuchen Ruhe bis die Frist um ist")
    func givesUpOnFightingApp() {
        var ledger = ClampLedger<Int>(maxAttempts: 3, period: 5)
        let snappedBack = CGRect(x: 0, y: 30, width: 800, height: 600)
        for t in 0..<3 {
            let allowed = ledger.shouldClamp(1, current: snappedBack, now: Double(t))
            #expect(allowed)
            ledger.record(1, result: frame, now: Double(t))
        }
        let fourth = ledger.shouldClamp(1, current: snappedBack, now: 3)
        let afterPeriod = ledger.shouldClamp(1, current: snappedBack, now: 7.5)
        #expect(!fourth)
        #expect(afterPeriod)
    }

    @Test("Fenster sind voneinander unabhaengig, vergessen raeumt auf")
    func perWindowAndForget() {
        var ledger = ClampLedger<Int>(maxAttempts: 1, period: 5)
        ledger.record(1, result: frame, now: 0)
        let other = ledger.shouldClamp(2, current: frame, now: 0)
        #expect(other)
        #expect(ledger.count == 1)
        ledger.forget(1)
        #expect(ledger.count == 0)
        let forgotten = ledger.shouldClamp(1, current: frame, now: 0)
        #expect(forgotten)
        ledger.record(10, result: frame, now: 0)
        ledger.record(11, result: frame, now: 0)
        ledger.forget(where: { $0 >= 10 })
        #expect(ledger.count == 0)
    }
}

@Suite("Fensterwache bei Leiste oben und unten")
struct WindowClampHorizontalTests {
    let frame = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 949)
    let bar: CGFloat = 44

    func area(_ side: BarSide, over: Bool = false, visible v: CGRect? = nil, frame f: CGRect? = nil,
              primary: CGFloat = 982) -> CGRect {
        let a = WindowClamp.area(frame: f ?? frame, visible: v ?? visible, side: side, overMenuBar: over)
        return WindowClamp.flipped(a, primaryHeight: primary)
    }

    func clamp(_ window: CGRect, _ side: BarSide, over: Bool = false, minHeight: CGFloat = 0) -> CGRect? {
        WindowClamp.clampedFrame(window: window, screen: area(side, over: over), reservedWidth: bar,
                                 side: side, minWidth: minHeight)
    }

    @Test("Bereich: oben ohne Over Menu Bar beginnt unter der Menueleiste")
    func areaTop() {
        #expect(area(.top) == CGRect(x: 0, y: 33, width: 1512, height: 949))
        #expect(area(.top, over: true) == CGRect(x: 0, y: 0, width: 1512, height: 982))
    }

    @Test("Bereich: unten reicht bis zur Menueleiste, nicht darunter")
    func areaBottom() {
        #expect(area(.bottom) == CGRect(x: 0, y: 33, width: 1512, height: 949))
        #expect(area(.bottom, over: true) == CGRect(x: 0, y: 33, width: 1512, height: 949))
    }

    @Test("Bereich: gegenueber der Leiste endet er am Dock")
    func areaDock() {
        let dockBottom = CGRect(x: 0, y: 70, width: 1512, height: 879)
        #expect(area(.top, visible: dockBottom) == CGRect(x: 0, y: 33, width: 1512, height: 879))
        let dockRight = CGRect(x: 0, y: 0, width: 1440, height: 949)
        #expect(area(.left, visible: dockRight) == CGRect(x: 0, y: 33, width: 1440, height: 949))
        let dockLeft = CGRect(x: 72, y: 0, width: 1440, height: 949)
        #expect(area(.right, visible: dockLeft) == CGRect(x: 72, y: 33, width: 1440, height: 949))
    }

    @Test("unten: Fenster in voller Hoehe wird gekuerzt, Oberkante bleibt")
    func bottomFullHeight() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 949)
        let r = clamp(w, .bottom)
        #expect(r == CGRect(x: 0, y: 33, width: 1512, height: 905))
        #expect(r.map { WindowClamp.resizes($0, from: w) } == true)
    }

    @Test("oben: Fenster in voller Hoehe rueckt unter die Leiste und wird gekuerzt")
    func topFullHeight() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 949)
        let r = clamp(w, .top)
        #expect(r == CGRect(x: 0, y: 77, width: 1512, height: 905))
        #expect(r.map { WindowClamp.resizes($0, from: w) } == true)
    }

    @Test("oben ueber der Menueleiste: Fenster ab Menueleiste wird gekuerzt, nicht unten hinausgeschoben")
    func topOverMenuBar() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 949)
        #expect(clamp(w, .top, over: true) == CGRect(x: 0, y: 44, width: 1512, height: 938))
        let small = CGRect(x: 200, y: 33, width: 600, height: 400)
        #expect(clamp(small, .top, over: true) == CGRect(x: 200, y: 44, width: 600, height: 400))
    }

    @Test("schon passende Fenster bleiben unberuehrt")
    func fitting() {
        #expect(clamp(CGRect(x: 0, y: 33, width: 1512, height: 905), .bottom) == nil)
        #expect(clamp(CGRect(x: 0, y: 77, width: 1512, height: 905), .top) == nil)
        #expect(clamp(CGRect(x: 0, y: 44, width: 1512, height: 938), .top, over: true) == nil)
        #expect(clamp(CGRect(x: 100, y: 200, width: 800, height: 500), .top) == nil)
        #expect(clamp(CGRect(x: 100, y: 200, width: 800, height: 500), .bottom) == nil)
        #expect(clamp(CGRect(x: 0, y: 33, width: 1512, height: 904.6), .bottom) == nil)
    }

    @Test("unten teilweise im Streifen: nach oben geschoben, Groesse bleibt")
    func bottomPartial() {
        let w = CGRect(x: 300, y: 500, width: 700, height: 460)
        #expect(clamp(w, .bottom) == CGRect(x: 300, y: 478, width: 700, height: 460))
    }

    @Test("unten teilweise und zu hoch: nie unter die Menueleiste, dann kuerzer")
    func bottomPartialTall() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 939)
        #expect(clamp(w, .bottom) == CGRect(x: 0, y: 33, width: 1512, height: 905))
    }

    @Test("oben teilweise im Streifen: nach unten geschoben, Groesse bleibt")
    func topPartial() {
        let w = CGRect(x: 300, y: 50, width: 700, height: 400)
        #expect(clamp(w, .top) == CGRect(x: 300, y: 77, width: 700, height: 400))
    }

    @Test("oben teilweise und unten am Rand: kuerzer statt unten hinaus")
    func topPartialTall() {
        let w = CGRect(x: 0, y: 50, width: 1512, height: 932)
        #expect(clamp(w, .top) == CGRect(x: 0, y: 77, width: 1512, height: 905))
    }

    @Test("Mindesthoehe der App: nie kuerzer; unten nie unter die Menueleiste")
    func minHeight() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 949)
        #expect(clamp(w, .bottom, minHeight: 920) == CGRect(x: 0, y: 33, width: 1512, height: 920))
        #expect(clamp(w, .top, minHeight: 920) == CGRect(x: 0, y: 77, width: 1512, height: 920))
    }

    @Test("nur verschoben: keine Groessenaenderung noetig")
    func moveOnly() {
        let w = CGRect(x: 300, y: 500, width: 700, height: 460)
        let r = clamp(w, .bottom)
        #expect(r.map { WindowClamp.resizes($0, from: w) } == false)
    }

    @Test("zweiter Bildschirm darunter: Leiste unten zaehlt ab seinem unteren Rand")
    func secondScreenBelow() {
        let f = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
        let a = area(.bottom, visible: f, frame: f)
        #expect(a == CGRect(x: 0, y: 982, width: 1920, height: 1080))
        let w = CGRect(x: 0, y: 982, width: 1920, height: 1080)
        let r = WindowClamp.clampedFrame(window: w, screen: a, reservedWidth: bar, side: .bottom)
        #expect(r == CGRect(x: 0, y: 982, width: 1920, height: 1036))
    }

    @Test("zweiter Bildschirm daneben mit eigener Menueleiste: Leiste oben darunter")
    func secondScreenBeside() {
        let f = CGRect(x: 1512, y: -98, width: 1920, height: 1080)
        let v = CGRect(x: 1512, y: -98, width: 1920, height: 1055)
        let a = area(.top, visible: v, frame: f)
        #expect(a == CGRect(x: 1512, y: 25, width: 1920, height: 1055))
        let w = CGRect(x: 1512, y: 25, width: 1920, height: 1055)
        let r = WindowClamp.clampedFrame(window: w, screen: a, reservedWidth: bar, side: .top)
        #expect(r == CGRect(x: 1512, y: 69, width: 1920, height: 1011))
    }

    @Test("Seitenleiste: senkrechte Lage bleibt trotz Menueleiste unberuehrt")
    func sideUnchanged() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 949)
        let r = WindowClamp.clampedFrame(window: w, screen: area(.left), reservedWidth: bar, side: .left)
        #expect(r == CGRect(x: 44, y: 33, width: 1468, height: 949))
    }
}

@Suite("Fensterwache unten: zu hohe Fenster")
struct WindowClampBottomMinTests {
    let area = CGRect(x: 0, y: 33, width: 1512, height: 949)

    @Test("App laesst sich nicht kuerzen und steht schon oben: nichts mehr zu tun")
    func stuckWindowLeftAlone() {
        let w = CGRect(x: 0, y: 33, width: 1512, height: 949)
        #expect(WindowClamp.clampedFrame(window: w, screen: area, reservedWidth: 44, side: .bottom, minWidth: 949) == nil)
    }
}
