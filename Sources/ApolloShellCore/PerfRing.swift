import Foundation

public struct PerfPoint: Equatable, Sendable {
    public var time: TimeInterval
    public var cpu: Double?
    public var gpu: Double?
    public var down: Double?
    public var up: Double?

    public init(time: TimeInterval, cpu: Double? = nil, gpu: Double? = nil, down: Double? = nil, up: Double? = nil) {
        self.time = time
        self.cpu = cpu
        self.gpu = gpu
        self.down = down
        self.up = up
    }
}

public struct PerfRing: Sendable {
    public let capacity: Int
    private var buf: [PerfPoint] = []
    private var head = 0

    public init(capacity: Int) {
        precondition(capacity > 0, "Ring needs room for at least one point")
        self.capacity = capacity
        buf.reserveCapacity(capacity)
    }

    public var count: Int { buf.count }

    public var last: PerfPoint? { buf.isEmpty ? nil : buf[(head + buf.count - 1) % buf.count] }

    public var points: [PerfPoint] {
        buf.count < capacity ? buf : Array(buf[head...] + buf[..<head])
    }

    public mutating func append(_ p: PerfPoint) {
        if let l = last, p.time < l.time { removeAll() }
        if buf.count < capacity {
            buf.append(p)
        } else {
            buf[head] = p
            head = (head + 1) % capacity
        }
    }

    public mutating func removeAll() {
        buf.removeAll(keepingCapacity: true)
        head = 0
    }

    public func series(_ key: KeyPath<PerfPoint, Double?>, at now: TimeInterval, count n: Int,
                       step: TimeInterval, maxGap: TimeInterval) -> [Double] {
        let ps = points.compactMap { p in p[keyPath: key].map { (t: p.time, v: $0) } }
        guard n > 0, step > 0, let newest = ps.last, now - newest.t <= maxGap else { return [] }
        var out: [Double] = []
        var j = ps.count - 1
        for i in 0..<n {
            let t = now - Double(i) * step
            if t >= newest.t {
                out.append(newest.v)
                continue
            }
            while j > 0, ps[j - 1].t > t { j -= 1 }
            guard j > 0 else { break }
            let a = ps[j - 1], b = ps[j]
            guard b.t - a.t <= maxGap else { break }
            let f = b.t > a.t ? (t - a.t) / (b.t - a.t) : 1
            out.append(a.v + (b.v - a.v) * f)
        }
        return out.reversed()
    }
}
