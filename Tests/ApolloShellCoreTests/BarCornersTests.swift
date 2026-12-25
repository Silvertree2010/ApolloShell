import CoreGraphics
import Testing
@testable import ApolloShellCore

@Suite("Leiste: Ecken unter angehaengten Fenstern")
struct BarCornersTests {
    let s = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let r: CGFloat = 12

    var bottom: CGRect { CGRect(x: s.minX, y: s.minY, width: s.width, height: 44) }
    var top: CGRect { CGRect(x: s.minX, y: s.maxY - 44, width: s.width, height: 44) }
    var left: CGRect { CGRect(x: s.minX, y: s.minY, width: 44, height: 876) }
    var right: CGRect { CGRect(x: s.maxX - 44, y: s.minY, width: 44, height: 876) }

    @Test("unten + Kontrollzentrum rechts: rechtes Ende eckig")
    func bottomRight() {
        let p = CGRect(x: s.maxX - 430, y: 44, width: 430, height: 426)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r, margin: 10) == BarEnds(start: false, end: true))
    }

    @Test("unten + Fenster links buendig: linkes Ende eckig")
    func bottomLeft() {
        let p = CGRect(x: 0, y: 44, width: 430, height: 426)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r) == BarEnds(start: true, end: false))
    }

    @Test("unten + Launcher mittig: nichts")
    func bottomCenter() {
        let p = CGRect(x: 420, y: 44, width: 600, height: 400)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r, margin: 10) == .none)
    }

    @Test("Uebergangsrundung reicht in die Ecke")
    func marginReaches() {
        let p = CGRect(x: s.maxX - 430 - 15, y: 44, width: 430, height: 400)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r) == .none)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r, margin: 10).end)
    }

    @Test("oben + Dashboard ueber die ganze Breite: beide Enden")
    func topFull() {
        let p = CGRect(x: 0, y: top.minY - 500, width: s.width, height: 500)
        #expect(BarCorners.square(side: .top, strip: top, panel: p, radius: r) == BarEnds(start: true, end: true))
    }

    @Test("oben + Dashboard mittig: nichts")
    func topCenter() {
        let p = CGRect(x: 320, y: top.minY - 500, width: 800, height: 500)
        #expect(BarCorners.square(side: .top, strip: top, panel: p, radius: r, margin: 10) == .none)
    }

    @Test("links: unten buendig = Ende, oben buendig = Anfang")
    func leftEnds() {
        let low = CGRect(x: 44, y: 0, width: 300, height: 200)
        let high = CGRect(x: 44, y: 876 - 200, width: 300, height: 200)
        #expect(BarCorners.square(side: .left, strip: left, panel: low, radius: r) == BarEnds(start: false, end: true))
        #expect(BarCorners.square(side: .left, strip: left, panel: high, radius: r) == BarEnds(start: true, end: false))
    }

    @Test("rechts gespiegelt: unten buendig = Ende")
    func rightMirrored() {
        let p = CGRect(x: s.maxX - 44 - 430, y: 0, width: 430, height: 426)
        #expect(BarCorners.square(side: .right, strip: right, panel: p, radius: r) == BarEnds(start: false, end: true))
    }

    @Test("Fenster nicht an der Innenkante: nichts")
    func notTouching() {
        let p = CGRect(x: s.maxX - 430, y: 0, width: 430, height: 426)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r) == .none)
        #expect(BarCorners.square(side: .left, strip: left, panel: CGRect(x: s.maxX - 430, y: 0, width: 430, height: 426),
                                  radius: r) == .none)
    }

    @Test("ohne Radius: nichts")
    func noRadius() {
        let p = CGRect(x: s.maxX - 430, y: 44, width: 430, height: 426)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: 0) == .none)
    }

    @Test("anderer Bildschirm daneben: nichts")
    func otherScreen() {
        let p = CGRect(x: s.maxX + 100, y: 44, width: 430, height: 426)
        #expect(BarCorners.square(side: .bottom, strip: bottom, panel: p, radius: r) == .none)
    }

    @Test("mehrere Fenster vereinigt")
    func many() {
        let a = (rect: CGRect(x: 0, y: 44, width: 300, height: 300), margin: CGFloat(10))
        let b = (rect: CGRect(x: s.maxX - 430, y: 44, width: 430, height: 426), margin: CGFloat(0))
        #expect(BarCorners.square(side: .bottom, strip: bottom, panels: [a, b], radius: r) == BarEnds(start: true, end: true))
        #expect(BarCorners.square(side: .bottom, strip: bottom, panels: [], radius: r) == .none)
    }

    @Test("Radien je Ende")
    func radii() {
        let v = BarCorners.radii(BarEnds(start: false, end: true), radius: r)
        #expect(v.start == r)
        #expect(v.end == 0)
    }
}
