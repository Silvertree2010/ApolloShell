import Foundation
import ApolloShellCore

@MainActor
final class PerfRecorder {
    static let span = 150

    private(set) var ring = PerfRing(capacity: PerfRecorder.span)
    var onWanted: (Bool) -> Void = { _ in }
    var wanted = false {
        didSet {
            guard wanted != oldValue else { return }
            if !wanted { reset() }
            onWanted(wanted)
        }
    }

    private var net: NetCounters?
    private var netTime: TimeInterval = 0

    func record(cpu: Double?, at t: TimeInterval) {
        var p = PerfPoint(time: t, cpu: cpu, gpu: PerformanceSampler.gpuUsage())
        if let c = PerformanceSampler.networkCounters() {
            if let old = net, let r = NetworkMath.rate(from: old, to: c, seconds: t - netTime) {
                p.down = r.download
                p.up = r.upload
            }
            net = c
            netTime = t
        }
        ring.append(p)
    }

    func pause() {
        net = nil
    }

    private func reset() {
        ring.removeAll()
        net = nil
    }
}
