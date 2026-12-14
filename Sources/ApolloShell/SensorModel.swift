import ApolloShellCore
import Foundation
import IOKit
import Observation

final class HIDThermal: @unchecked Sendable {
    private typealias Create = @convention(c) (CFAllocator?) -> OpaquePointer?
    private typealias SetMatching = @convention(c) (OpaquePointer, CFDictionary) -> Int32
    private typealias CopyServices = @convention(c) (OpaquePointer) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (UnsafeRawPointer, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (UnsafeRawPointer, Int64, Int32, Int64) -> OpaquePointer?
    private typealias FloatValue = @convention(c) (OpaquePointer, Int32) -> Double

    private let client: OpaquePointer
    private let services: CopyServices
    private let property: CopyProperty
    private let event: CopyEvent
    private let float: FloatValue

    init?() {
        guard let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY) else { return nil }
        func sym<T>(_ n: String, _: T.Type) -> T? { dlsym(h, n).map { unsafeBitCast($0, to: T.self) } }
        guard let create = sym("IOHIDEventSystemClientCreate", Create.self),
              let match = sym("IOHIDEventSystemClientSetMatching", SetMatching.self),
              let services = sym("IOHIDEventSystemClientCopyServices", CopyServices.self),
              let property = sym("IOHIDServiceClientCopyProperty", CopyProperty.self),
              let event = sym("IOHIDServiceClientCopyEvent", CopyEvent.self),
              let float = sym("IOHIDEventGetFloatValue", FloatValue.self),
              let client = create(kCFAllocatorDefault)
        else { return nil }
        let dict = ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary
        _ = match(client, dict)
        self.client = client
        self.services = services
        self.property = property
        self.event = event
        self.float = float
    }

    deinit {
        Unmanaged<AnyObject>.fromOpaque(UnsafeRawPointer(client)).release()
    }

    private var list: CFArray?
    private var picked: [(UnsafeRawPointer, String)] = []

    func read() -> [SensorReading] {
        if list == nil {
            guard let arr = services(client)?.takeRetainedValue() else { return [] }
            list = arr
            for i in 0..<CFArrayGetCount(arr) {
                guard let s = CFArrayGetValueAtIndex(arr, i),
                      let name = property(s, "Product" as CFString)?.takeRetainedValue() as? String,
                      SensorGroup.of(name) != nil, !name.contains("tdev")
                else { continue }
                picked.append((s, name))
            }
        }
        return picked.compactMap { s, name in
            guard let e = event(s, 15, 0, 0) else { return nil }
            defer { Unmanaged<AnyObject>.fromOpaque(UnsafeRawPointer(e)).release() }
            return SensorReading(name, float(e, 15 << 16))
        }
    }
}

final class SMCFans: @unchecked Sendable {
    private struct Vers { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0, release: UInt16 = 0 }
    private struct Limit { var version: UInt16 = 0, length: UInt16 = 0, cpu: UInt32 = 0, gpu: UInt32 = 0, mem: UInt32 = 0 }
    private struct Info { var size: UInt32 = 0, type: UInt32 = 0, attr: UInt8 = 0 }
    private struct Param {
        var key: UInt32 = 0
        var vers = Vers()
        var limit = Limit()
        var info = Info()
        var pad: UInt16 = 0
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
            = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }

    private var conn: io_connect_t = 0

    init?() {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard svc != 0 else { return nil }
        defer { IOObjectRelease(svc) }
        guard IOServiceOpen(svc, mach_task_self_, 0, &conn) == kIOReturnSuccess else { return nil }
    }

    deinit { IOServiceClose(conn) }

    private func call(_ p: inout Param) -> Bool {
        var out = Param()
        var size = MemoryLayout<Param>.stride
        let r = IOConnectCallStructMethod(conn, 2, &p, MemoryLayout<Param>.stride, &out, &size)
        guard r == kIOReturnSuccess, out.result == 0 else { return false }
        p = out
        return true
    }

    func value(_ key: String) -> Double? {
        guard let code = SMCKey.code(key) else { return nil }
        var p = Param()
        p.key = code
        p.data8 = 9
        guard call(&p) else { return nil }
        let info = p.info
        var q = Param()
        q.key = code
        q.info.size = info.size
        q.data8 = 5
        guard call(&q) else { return nil }
        let bytes = withUnsafeBytes(of: q.bytes) { Array($0.prefix(Int(min(info.size, 32)))) }
        return SMCKey.decode(type: info.type, bytes: bytes)
    }

    func fans() -> [FanReading] {
        let n = Int(value("FNum") ?? 0)
        return (0..<min(n, 4)).compactMap { i in
            guard let ac = value(SMCKey.fan(i, "Ac")) else { return nil }
            return FanReading(index: i, rpm: ac, min: value(SMCKey.fan(i, "Mn")) ?? 0, max: value(SMCKey.fan(i, "Mx")) ?? 0)
        }
    }
}

final class SensorReaders: @unchecked Sendable {
    private var hid: HIDThermal?
    private var smc: SMCFans?
    private var opened = false

    func read() -> (ThermalSummary, [FanReading]) {
        if !opened {
            opened = true
            hid = HIDThermal()
            smc = SMCFans()
        }
        let th = ThermalSummary.make(hid?.read() ?? []).rounded()
        let fs = (smc?.fans() ?? []).map { FanReading(index: $0.index, rpm: ($0.rpm / 10).rounded() * 10, min: $0.min, max: $0.max) }
        return (th, fs)
    }
}

@MainActor
@Observable
final class SensorModel {
    static let shared = SensorModel()

    private(set) var thermal = ThermalSummary()
    private(set) var fans: [FanReading] = []
    private(set) var loaded = false

    static let interval: TimeInterval = 5

    @ObservationIgnored private let live: Bool
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var barUsers = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored var paused = false { didSet { sync() } }
    @ObservationIgnored private let queue = DispatchQueue(label: "apollo.sensors", qos: .utility)
    @ObservationIgnored private let readers = SensorReaders()

    init() { live = true }

    init(preview thermal: ThermalSummary, fans: [FanReading]) {
        live = false
        self.thermal = thermal
        self.fans = fans
        loaded = true
    }

    var hasData: Bool { !thermal.isEmpty || !fans.isEmpty }

    func acquire(bar: Bool = false) {
        if bar { barUsers += 1 } else { users += 1 }
        sync()
    }

    func release(bar: Bool = false) {
        if bar { barUsers = max(barUsers - 1, 0) } else { users = max(users - 1, 0) }
        sync()
    }

    private func sync() {
        guard live else { return }
        let on = users > 0 || (barUsers > 0 && !paused)
        if on, timer == nil {
            sample()
            let t = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.sample() }
            }
            t.tolerance = 1
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if !on, let t = timer {
            t.invalidate()
            timer = nil
        }
    }

    private func sample() {
        let r = readers
        queue.async {
            let (th, fs) = r.read()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if th != thermal { thermal = th }
                if fs != fans { fans = fs }
                if !loaded { loaded = true }
            }
        }
    }
}

@MainActor
@Observable
final class DiskModel {
    static let shared = DiskModel()

    private(set) var root: VolumeEntry?

    @ObservationIgnored private let live: Bool
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var timer: Timer?

    init() { live = true }

    init(preview root: VolumeEntry) {
        live = false
        self.root = root
    }

    func acquire() { users += 1; sync() }
    func release() { users = max(users - 1, 0); sync() }

    private func sync() {
        guard live else { return }
        if users > 0, timer == nil {
            read()
            let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.read() }
            }
            t.tolerance = 10
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if users == 0, let t = timer {
            t.invalidate()
            timer = nil
        }
    }

    func read() {
        let url = URL(fileURLWithPath: "/")
        guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                                        .volumeLocalizedNameKey]),
              let total = v.volumeTotalCapacity
        else { return }
        let e = VolumeEntry(path: "/", name: v.volumeLocalizedName ?? "Macintosh HD", total: Int64(total),
                            free: v.volumeAvailableCapacityForImportantUsage ?? 0, ejectable: false, isRoot: true)
        if e.percent != root?.percent || e.name != root?.name || abs(e.free - (root?.free ?? 0)) > 500_000_000 { root = e }
    }
}
