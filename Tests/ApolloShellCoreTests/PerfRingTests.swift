import Foundation
import Testing
@testable import ApolloShellCore

@Suite("Performance history ring")
struct PerfRingTests {
    @Test("Keeps the newest points in order after wrapping")
    func wraps() {
        var r = PerfRing(capacity: 4)
        for i in 0..<6 { r.append(PerfPoint(time: Double(i) * 2, cpu: Double(i))) }
        #expect(r.count == 4)
        #expect(r.points.map(\.cpu) == [2, 3, 4, 5])
        #expect(r.last?.time == 10)
        r.removeAll()
        #expect(r.points.isEmpty && r.last == nil)
    }

    @Test("A time going backwards starts over")
    func backwards() {
        var r = PerfRing(capacity: 4)
        r.append(PerfPoint(time: 10, cpu: 1))
        r.append(PerfPoint(time: 3, cpu: 2))
        #expect(r.points.map(\.cpu) == [2])
    }

    @Test("Two-second points become one-second values, oldest first")
    func resamples() {
        var r = PerfRing(capacity: 10)
        for (t, v) in [(0.0, 0.0), (2, 0.2), (4, 0.4), (6, 0.6)] { r.append(PerfPoint(time: t, cpu: v)) }
        let s = r.series(\.cpu, at: 6, count: 5, step: 1, maxGap: 5)
        #expect(s.count == 5)
        for (a, b) in zip(s, [0.2, 0.3, 0.4, 0.5, 0.6]) { #expect(abs(a - b) < 1e-9) }
    }

    @Test("Stops at the oldest point and holds the newest until now")
    func edges() {
        var r = PerfRing(capacity: 10)
        r.append(PerfPoint(time: 10, gpu: 0.5))
        r.append(PerfPoint(time: 12, gpu: 0.7))
        let s = r.series(\.gpu, at: 13, count: 30, step: 1, maxGap: 5)
        #expect(s.count == 4)
        #expect(s.last == 0.7 && s.first == 0.5)
    }

    @Test("Missing values are skipped, a long gap cuts the line")
    func gaps() {
        var r = PerfRing(capacity: 10)
        r.append(PerfPoint(time: 0, down: 100))
        r.append(PerfPoint(time: 20, down: 300))
        r.append(PerfPoint(time: 22, down: nil))
        r.append(PerfPoint(time: 24, down: 500))
        let s = r.series(\.down, at: 24, count: 30, step: 1, maxGap: 5)
        #expect(s == [300, 350, 400, 450, 500])
    }

    @Test("Stale data seeds nothing")
    func stale() {
        var r = PerfRing(capacity: 10)
        r.append(PerfPoint(time: 0, cpu: 0.3))
        r.append(PerfPoint(time: 2, cpu: 0.4))
        #expect(r.series(\.cpu, at: 600, count: 30, step: 1, maxGap: 5).isEmpty)
        #expect(PerfRing(capacity: 3).series(\.cpu, at: 0, count: 30, step: 1, maxGap: 5).isEmpty)
    }

    @Test("Seeding a history keeps only what fits")
    func historyReplace() {
        var h = SampleHistory(capacity: 3)
        h.replace(with: [1, 2, 3, 4])
        #expect(h.values == [2, 3, 4])
        h.replace(with: [])
        #expect(h.values.isEmpty)
    }

    @Test("Only CPU, GPU and network widgets need the history")
    func kinds() {
        #expect(WidgetKind.allCases.filter(\.usesHistory) == [.performanceCPU, .performanceGPU, .performanceNetwork])
    }
}
