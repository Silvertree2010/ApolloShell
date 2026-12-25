import Foundation

public enum SensorGroup: String, CaseIterable, Codable, Sendable, Identifiable {
    case cpu, gpu, soc, ssd, battery

    public var id: Self { self }

    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .soc: "SoC"
        case .ssd: "SSD"
        case .battery: String(localized: "Battery")
        }
    }

    public var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "square.stack.3d.up"
        case .soc: "memorychip"
        case .ssd: "internaldrive"
        case .battery: "battery.75percent"
        }
    }

    public static func of(_ name: String) -> SensorGroup? {
        let n = name.lowercased()
        if n.contains("nand") || n.contains("ssd") { return .ssd }
        if n.contains("battery") || n.contains("gas gauge") { return .battery }
        if n.contains("gpu") { return .gpu }
        if n.contains("pacc") || n.contains("eacc") || n.contains("cpu") || n.contains("tdie") { return .cpu }
        if n.contains("soc") || n.contains("pmgr") || n.contains("ane") || n.contains("tdev") { return .soc }
        return nil
    }
}

public struct SensorReading: Equatable, Sendable {
    public var name: String
    public var celsius: Double

    public init(_ name: String, _ celsius: Double) {
        self.name = name
        self.celsius = celsius
    }
}

public struct ThermalSummary: Equatable, Sendable {
    public var groups: [SensorGroup: Double]
    public var hottest: Double?

    public init(groups: [SensorGroup: Double] = [:], hottest: Double? = nil) {
        self.groups = groups
        self.hottest = hottest
    }

    public static let valid: ClosedRange<Double> = 1...130

    public static func make(_ list: [SensorReading]) -> ThermalSummary {
        let ok = list.filter { $0.celsius.isFinite && valid.contains($0.celsius) }
        var by: [SensorGroup: [SensorReading]] = [:]
        for r in ok {
            if let g = SensorGroup.of(r.name) { by[g, default: []].append(r) }
        }
        var out: [SensorGroup: Double] = [:]
        for (g, rs) in by {
            var use = rs
            if g == .cpu {
                let cores = rs.filter { let n = $0.name.lowercased(); return n.contains("pacc") || n.contains("eacc") }
                if !cores.isEmpty { use = cores }
            }
            let v = use.map(\.celsius)
            out[g] = (g == .ssd || g == .battery) ? v.max()! : v.reduce(0, +) / Double(v.count)
        }
        return ThermalSummary(groups: out, hottest: out.values.max())
    }

    public var isEmpty: Bool { groups.isEmpty }

    public var ordered: [(SensorGroup, Double)] {
        SensorGroup.allCases.compactMap { g in groups[g].map { (g, $0) } }
    }

    public func value(_ g: SensorGroup) -> Double? {
        groups[g] ?? (g == .cpu ? groups[.soc] : nil)
    }

    public func rounded() -> ThermalSummary {
        ThermalSummary(groups: groups.mapValues { $0.rounded() }, hottest: hottest?.rounded())
    }
}

public enum ThermalLevel: Int, Comparable, Sendable {
    case cool, warm, hot

    public static func of(_ celsius: Double) -> ThermalLevel {
        celsius >= 90 ? .hot : celsius >= 70 ? .warm : .cool
    }

    public static func < (a: ThermalLevel, b: ThermalLevel) -> Bool { a.rawValue < b.rawValue }
}

public enum SMCKey {
    public static func code(_ s: String) -> UInt32? {
        let b = Array(s.utf8)
        guard b.count == 4 else { return nil }
        return b.reduce(0) { $0 << 8 | UInt32($1) }
    }

    public static func name(_ code: UInt32) -> String {
        String(bytes: (0..<4).map { UInt8(truncatingIfNeeded: code >> (24 - 8 * $0)) }, encoding: .ascii) ?? ""
    }

    public static func fan(_ i: Int, _ suffix: String) -> String { "F\(i)\(suffix)" }

    public static func decode(type: UInt32, bytes: [UInt8]) -> Double? {
        switch name(type) {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            let v = Double(Float(bitPattern: bits))
            return v.isFinite ? v : nil
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        case "sp78":
            guard bytes.count >= 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256
        case "ui8 ":
            return bytes.first.map(Double.init)
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        case "ui32":
            guard bytes.count >= 4 else { return nil }
            return Double(bytes[0..<4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
        default:
            return nil
        }
    }
}

public struct FanReading: Equatable, Sendable, Identifiable {
    public var index: Int
    public var rpm: Double
    public var min: Double
    public var max: Double

    public var id: Int { index }

    public init(index: Int, rpm: Double, min: Double = 0, max: Double = 0) {
        self.index = index
        self.rpm = rpm
        self.min = min
        self.max = max
    }

    public var fraction: Double {
        guard max > min else { return rpm > 0 ? 1 : 0 }
        return Swift.min(Swift.max((rpm - min) / (max - min), 0), 1)
    }

    public var isSpinning: Bool { rpm >= 1 }

    public var title: String {
        index == 0 ? String(localized: "Fan") : String(localized: "Fan \(index + 1)")
    }
}

public enum SensorText {
    public static func temp(_ celsius: Double?, unit: TemperatureUnit = .celsius) -> String {
        guard let celsius else { return "–" }
        return "\(Int(unit.value(celsius).rounded()))°"
    }

    public static func rpm(_ v: Double?) -> String {
        guard let v else { return "–" }
        return v < 1 ? String(localized: "Off") : "\(Int(v.rounded())) rpm"
    }

    public static func rpmShort(_ v: Double?) -> String {
        guard let v else { return "–" }
        if v < 1 { return "0" }
        if v < 1000 { return "\(Int(v.rounded()))" }
        let k = (v / 100).rounded() / 10
        return k == k.rounded() ? "\(Int(k))k" : String(format: "%.1fk", k)
    }
}

public struct VolumeEntry: Equatable, Sendable, Identifiable {
    public var path: String
    public var name: String
    public var total: Int64
    public var free: Int64
    public var ejectable: Bool
    public var isRoot: Bool

    public var id: String { path }

    public init(path: String, name: String, total: Int64, free: Int64, ejectable: Bool, isRoot: Bool = false) {
        self.path = path
        self.name = name
        self.total = total
        self.free = free
        self.ejectable = ejectable
        self.isRoot = isRoot
    }

    public var used: Int64 { max(total - free, 0) }

    public var usedFraction: Double {
        total > 0 ? min(max(Double(total - free) / Double(total), 0), 1) : 0
    }

    public var percent: Int { Int((usedFraction * 100).rounded()) }
}

public enum VolumeList {
    public static func shown(path: String, browsable: Bool?, total: Int?) -> Bool {
        guard browsable != false, let total, total > 0 else { return false }
        return !path.hasPrefix("/System/Volumes")
    }

    public static func sorted(_ list: [VolumeEntry]) -> [VolumeEntry] {
        list.sorted { a, b in
            if a.isRoot != b.isRoot { return a.isRoot }
            if a.ejectable != b.ejectable { return !a.ejectable }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    public static func ejectable(_ list: [VolumeEntry]) -> [VolumeEntry] {
        list.filter { $0.ejectable && !$0.isRoot }
    }
}
