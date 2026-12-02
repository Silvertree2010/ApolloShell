import Testing
@testable import ApolloShellCore

@Suite("Leiste oben ueber der Menueleiste: nichts unter der Notch")
struct NotchGapTests {
    @Test("flexibles Dock ueberspannt die Notch, rechte Gruppe rueckt nach")
    func spreadFlexible() {
        // links 40, Dock flexibel, rechts 40; Laenge 1000, Notch 450...550.
        let slots = BarFlex.slots(available: 900, heights: [40, nil, 40], spacing: 8)
        let r = NotchGap.spread(slots, flexible: [false, true, false], gap: 450...550)
        #expect(r[0] == BarSlot(y: 0, height: 40))
        #expect(r[1] == BarSlot(y: 48, height: 904))
        #expect(r[2] == BarSlot(y: 960, height: 40))
    }

    @Test("fester Baustein, der hineinragt, beginnt hinter der Notch")
    func spreadFixed() {
        let slots = BarFlex.slots(available: 900, heights: [440, 40, 40], spacing: 8)
        let r = NotchGap.spread(slots, flexible: [false, false, false], gap: 450...550)
        #expect(r[0] == BarSlot(y: 0, height: 440))
        #expect(r[1] == BarSlot(y: 550, height: 40))
        #expect(r[2] == BarSlot(y: 598, height: 40))
    }

    @Test("Reihe ohne Luecke: mittig")
    func rowPlain() {
        #expect(NotchGap.row(widths: [32, 32], spacing: 4, lo: 0, hi: 100, gap: nil) == [16, 52])
    }

    @Test("Reihe ueber der Notch: kein Teil liegt darin")
    func rowSkipsGap() {
        let xs = NotchGap.row(widths: Array(repeating: 32, count: 6), spacing: 4, lo: 0, hi: 600, gap: 250...350)
        for x in xs { #expect(x + 32 <= 250 || x >= 350) }
        #expect(xs == xs.sorted())
    }

    @Test("Reihe neben der Notch bleibt mittig")
    func rowBesideGap() {
        #expect(NotchGap.row(widths: [32, 32], spacing: 4, lo: 0, hi: 100, gap: 200...300) == [16, 52])
    }
}
