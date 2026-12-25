import ApolloShellCore
import Testing

@Suite("Nexus-Zeile passt sich an")
struct SplitFitTests {
    @Test("Genug Platz: volle Beschriftungsspalte")
    func wide() {
        #expect(SplitFit.pick(width: 700, label: 120, trailing: 100) == .row(label: 250))
        #expect(SplitFit.pick(width: 362, label: 120, trailing: 100) == .row(label: 250))
    }

    @Test("Knapp: Beschriftung so breit wie noetig")
    func tight() {
        #expect(SplitFit.pick(width: 300, label: 120, trailing: 100) == .row(label: 120))
        #expect(SplitFit.pick(width: 232, label: 120, trailing: 100) == .row(label: 120))
    }

    @Test("Zu schmal: untereinander")
    func narrow() {
        #expect(SplitFit.pick(width: 231, label: 120, trailing: 100) == .stack)
    }

    @Test("Ideale Breite: nebeneinander")
    func ideal() {
        #expect(SplitFit.pick(width: nil, label: 400, trailing: 100) == .row(label: 250))
    }
}

@Suite("Gleiche Werte auslassen")
struct DistinctTests {
    @Test("Erster Wert kommt, Wiederholungen nicht, Rueckkehr schon")
    func dedupes() async {
        let s = AsyncStream<Int> { c in
            for v in [1, 1, 2, 2, 2, 1, 3, 3] { c.yield(v) }
            c.finish()
        }
        var out: [Int] = []
        for await v in s.distinct() { out.append(v) }
        #expect(out == [1, 2, 1, 3])
    }

    @Test("Eigener Vergleich, z. B. fuer Tupel")
    func custom() async {
        let s = AsyncStream<(Int, String)> { c in
            for v in [(1, "a"), (1, "a"), (1, "b"), (1, "b")] { c.yield(v) }
            c.finish()
        }
        var out: [String] = []
        for await v in s.distinct(by: ==) { out.append(v.1) }
        #expect(out == ["a", "b"])
    }

    @Test("Leere Folge bleibt leer")
    func empty() async {
        let s = AsyncStream<Int> { $0.finish() }
        var n = 0
        for await _ in s.distinct() { n += 1 }
        #expect(n == 0)
    }
}
