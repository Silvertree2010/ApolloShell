import Foundation

public struct ToastLatch: Sendable, Equatable {
    public private(set) var armed = true

    public init() {}

    public mutating func update(low: Bool, recovered: Bool) -> Bool {
        if low {
            guard armed else { return false }
            armed = false
            return true
        }
        if recovered { armed = true }
        return false
    }
}

public struct DiskToastTracker: Sendable, Equatable {
    public let threshold: Int64
    public private(set) var latch = ToastLatch()

    public init(thresholdGB: Double) {
        threshold = Int64(thresholdGB * 1_000_000_000)
    }

    public var margin: Int64 { max(threshold / 5, 1_000_000_000) }

    public mutating func update(free: Int64) -> Bool {
        latch.update(low: free < threshold, recovered: free >= threshold + margin)
    }
}

public struct LevelToastTracker: Sendable, Equatable {
    public let cooldown: TimeInterval
    public private(set) var level: Int
    public private(set) var fired: Date?

    public init(level: Int, cooldown: TimeInterval = 600) {
        self.level = level
        self.cooldown = cooldown
    }

    public mutating func update(level new: Int, threshold: Int, now: Date) -> Bool {
        defer { level = new }
        guard new >= threshold, level < threshold else { return false }
        if let fired, now.timeIntervalSince(fired) < cooldown { return false }
        fired = now
        return true
    }
}

public struct SettledState<V: Equatable & Sendable>: Sendable {
    public let grace: TimeInterval
    public private(set) var reported: V
    public private(set) var pending: V?
    public private(set) var since: Date?

    public init(_ v: V, grace: TimeInterval) {
        reported = v
        self.grace = grace
    }

    public mutating func update(_ v: V, now: Date) -> Date? {
        guard v != reported else {
            pending = nil
            since = nil
            return nil
        }
        if v != pending || since == nil {
            pending = v
            since = now
        }
        return since?.addingTimeInterval(grace)
    }

    public mutating func settle(now: Date) -> V? {
        guard let p = pending, let s = since, now.timeIntervalSince(s) >= grace - 0.01 else { return nil }
        reported = p
        pending = nil
        since = nil
        return p
    }
}

public struct NetInterface: Sendable, Equatable {
    public let name: String
    public let address: String
    public let up: Bool

    public init(name: String, address: String, up: Bool = true) {
        self.name = name
        self.address = address
        self.up = up
    }
}

public enum VPNDetect {
    static let prefixes = ["utun", "ipsec", "ppp", "tun", "tap", "wg"]

    public static func isTunnel(_ name: String) -> Bool {
        prefixes.contains { name.hasPrefix($0) }
    }

    public static func routable(_ a: String) -> Bool {
        let l = a.lowercased()
        if l.isEmpty || l.hasPrefix("fe80") || l == "::1" || l.hasPrefix("127.") || l.hasPrefix("169.254.") { return false }
        return true
    }

    public static func active(_ list: [NetInterface]) -> Bool {
        list.contains { $0.up && isTunnel($0.name) && routable($0.address) }
    }
}

public struct DeviceBatteryReading: Sendable, Equatable {
    public let device: String
    public let part: StatusPopoutBluetoothBattery.Part
    public let percent: Int

    public init(device: String, part: StatusPopoutBluetoothBattery.Part, percent: Int) {
        self.device = device
        self.part = part
        self.percent = percent
    }

    public var key: String { device + "|" + part.rawValue }
}

public struct DeviceBatteryTracker: Sendable, Equatable {
    public static let rearm = 10
    public private(set) var latches: [String: ToastLatch] = [:]

    public init() {}

    public static func readings(_ s: StatusPopoutBluetoothSnapshot) -> [DeviceBatteryReading] {
        s.connected.flatMap { d in
            d.batteries.filter { $0.part != .case }.map { DeviceBatteryReading(device: d.name, part: $0.part, percent: $0.percent) }
        }
    }

    public mutating func update(_ list: [DeviceBatteryReading], threshold: Int) -> [String: [DeviceBatteryReading]] {
        var out: [String: [DeviceBatteryReading]] = [:]
        for r in list {
            var l = latches[r.key] ?? ToastLatch()
            if l.update(low: r.percent <= threshold, recovered: r.percent >= threshold + Self.rearm) {
                out[r.device, default: []].append(r)
            }
            latches[r.key] = l
        }
        return out
    }
}

public struct BatteryHealth: Sendable, Equatable {
    public let percent: Int?
    public let condition: String?

    public init(percent: Int?, condition: String?) {
        self.percent = percent
        self.condition = condition
    }

    public init?(design: Int?, nominal: Int?, raw: Int?, condition: String?) {
        let full = nominal ?? raw
        var p: Int?
        if let full, let design, design > 0, full > 0 { p = Int((Double(full) / Double(design) * 100).rounded()) }
        let c = condition.flatMap { ["", "good", "normal"].contains($0.lowercased()) ? nil : $0 }
        guard p != nil || c != nil else { return nil }
        self.init(percent: p, condition: c)
    }

    public func warning(threshold: Int, warned: Set<String>) -> String? {
        if let condition, !warned.contains("c:" + condition) { return "c:" + condition }
        if let percent, percent < threshold, !warned.contains("p:\(threshold)") { return "p:\(threshold)" }
        return nil
    }
}

extension ToastText {
    public static func diskLow(freeGB: Double) -> Content {
        Content(title: String(localized: "Disk Almost Full"),
                message: String(localized: "Only \(gb(freeGB)) left on the startup disk"),
                symbol: "internaldrive.fill", kind: .warning)
    }

    public static func thermal(_ level: Int) -> Content {
        Content(title: String(localized: "Mac Is Running Hot"),
                message: level >= 3 ? String(localized: "Critical temperature, performance is heavily reduced")
                    : String(localized: "Performance is being throttled to cool down"),
                symbol: "thermometer.high", kind: level >= 3 ? .error : .warning)
    }

    public static func memory(_ level: Int) -> Content {
        Content(title: String(localized: "Memory Pressure"),
                message: level >= 2 ? String(localized: "Memory is critically low, quit some apps")
                    : String(localized: "Memory is getting tight"),
                symbol: "memorychip.fill", kind: level >= 2 ? .error : .warning)
    }

    public static func network(online: Bool) -> Content {
        online
            ? Content(title: String(localized: "Back Online"), message: String(localized: "Network connection restored"),
                      symbol: "wifi", kind: .success)
            : Content(title: String(localized: "Network Lost"), message: String(localized: "No internet connection"),
                      symbol: "wifi.slash", kind: .warning)
    }

    public static func vpn(up: Bool) -> Content {
        up
            ? Content(title: String(localized: "VPN Connected"), message: String(localized: "Traffic goes through a tunnel"),
                      symbol: "lock.shield.fill", kind: .info)
            : Content(title: String(localized: "VPN Disconnected"), message: String(localized: "The tunnel is down"),
                      symbol: "lock.open.fill", kind: .info)
    }

    public static func deviceBattery(_ list: [DeviceBatteryReading]) -> Content {
        let name = deviceName(list.first?.device ?? "")
        let parts = list.map { r -> String in
            switch r.part {
            case .left: String(localized: "Left \(r.percent) %")
            case .right: String(localized: "Right \(r.percent) %")
            case .main, .case: "\(r.percent) %"
            }
        }
        return Content(title: String(localized: "\(name) Battery Low"), message: parts.joined(separator: ", "),
                       symbol: "battery.25percent", kind: .warning)
    }

    public static func health(_ h: BatteryHealth) -> Content {
        let msg: String = if let c = h.condition {
            String(localized: "macOS reports: \(c)")
        } else {
            String(localized: "Maximum capacity is down to \(h.percent ?? 0) %")
        }
        return Content(title: String(localized: "Battery Health"), message: msg,
                       symbol: "battery.100percent.circle", kind: .warning)
    }

    static func gb(_ v: Double) -> String {
        v < 10 ? String(format: "%.1f GB", v) : "\(Int(v)) GB"
    }
}
