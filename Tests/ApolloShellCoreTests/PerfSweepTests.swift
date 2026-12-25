import ApolloShellCore
import CoreGraphics
import Foundation
import Testing

@Suite("Gleiche Werte auslassen, Startwert schon gesehen")
struct DistinctSeedTests {
    @Test("Erster Wert gleich Startwert faellt weg")
    func dropsSeed() async {
        let s = AsyncStream<Int> { c in
            for v in [1, 1, 2, 1] { c.yield(v) }
            c.finish()
        }
        var out: [Int] = []
        for await v in s.distinct(after: 1) { out.append(v) }
        #expect(out == [2, 1])
    }

    @Test("Anderer erster Wert kommt durch")
    func keepsChange() async {
        let s = AsyncStream<Int> { c in
            for v in [3, 3] { c.yield(v) }
            c.finish()
        }
        var out: [Int] = []
        for await v in s.distinct(after: 1) { out.append(v) }
        #expect(out == [3])
    }

    @Test("Tupel mit eigenem Vergleich")
    func tuples() async {
        let s = AsyncStream<(Int, Bool)> { c in
            for v in [(1, true), (1, false)] { c.yield(v) }
            c.finish()
        }
        var out: [Bool] = []
        for await v in s.distinct(after: (1, true), by: ==) { out.append(v.1) }
        #expect(out == [false])
    }
}

@Suite("App-Pfade merken")
struct AppURLCacheTests {
    let a = URL(fileURLWithPath: "/Applications/A.app")

    @Test("Zweite Frage ohne neues Nachschlagen")
    func hit() {
        var c = AppURLCache()
        var n = 0
        let r: (String) -> URL? = { _ in n += 1; return a }
        #expect(c.url(for: "a", exists: { _ in true }, resolve: r) == a)
        #expect(c.url(for: "a", exists: { _ in true }, resolve: r) == a)
        #expect(n == 1)
    }

    @Test("Nicht gefunden wird auch gemerkt")
    func miss() {
        var c = AppURLCache()
        var n = 0
        let r: (String) -> URL? = { _ in n += 1; return nil }
        #expect(c.url(for: "x", exists: { _ in true }, resolve: r) == nil)
        #expect(c.url(for: "x", exists: { _ in true }, resolve: r) == nil)
        #expect(n == 1)
    }

    @Test("Geloeschte App: neu nachschlagen")
    func gone() {
        var c = AppURLCache()
        var n = 0
        let r: (String) -> URL? = { _ in n += 1; return n == 1 ? a : nil }
        _ = c.url(for: "a", exists: { _ in true }, resolve: r)
        #expect(c.url(for: "a", exists: { _ in false }, resolve: r) == nil)
        #expect(n == 2)
    }

    @Test("Zuruecksetzen vergisst alles")
    func reset() {
        var c = AppURLCache()
        var n = 0
        let r: (String) -> URL? = { _ in n += 1; return nil }
        _ = c.url(for: "x", exists: { _ in true }, resolve: r)
        c.reset()
        _ = c.url(for: "x", exists: { _ in true }, resolve: r)
        #expect(n == 2)
    }
}

@Suite("Leisten nur bei neuen Bildschirmen umbauen")
struct ScreenFootprintTests {
    func fp(_ id: UInt32 = 1, frame: CGRect = CGRect(x: 0, y: 0, width: 1512, height: 982),
            visible: CGRect = CGRect(x: 0, y: 0, width: 1512, height: 949)) -> ScreenFootprint {
        ScreenFootprint(display: id, frame: frame, visibleFrame: visible,
                        info: ScreenInfo(name: "Built-in", frame: frame, isPrimary: id == 1))
    }

    @Test("Gleiche Bildschirme: kein Umbau")
    func same() {
        #expect(!ScreenFootprint.needsRebuild(built: [fp()], now: [fp()]))
    }

    @Test("Noch nie gebaut: Umbau")
    func never() {
        #expect(ScreenFootprint.needsRebuild(built: nil, now: [fp()]))
    }

    @Test("Andere Aufloesung, Menueleiste, Bildschirm dazu oder neue Kennung: Umbau")
    func changed() {
        #expect(ScreenFootprint.needsRebuild(built: [fp()], now: [fp(frame: CGRect(x: 0, y: 0, width: 1800, height: 1169))]))
        #expect(ScreenFootprint.needsRebuild(built: [fp()], now: [fp(visible: CGRect(x: 0, y: 0, width: 1512, height: 982))]))
        #expect(ScreenFootprint.needsRebuild(built: [fp()], now: [fp(), fp(2, frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080))]))
        #expect(ScreenFootprint.needsRebuild(built: [fp()], now: [fp(5)]))
    }

    @Test("Gerade kein Bildschirm: stehen lassen")
    func empty() {
        #expect(!ScreenFootprint.needsRebuild(built: [fp()], now: []))
    }
}
