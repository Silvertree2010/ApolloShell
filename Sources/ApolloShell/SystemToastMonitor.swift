import Foundation
import IOKit
import IOKit.ps
import Network
import ApolloShellCore

@MainActor
final class SystemToastMonitor {
    private static let diskEvery: TimeInterval = 300
    private static let btEvery: TimeInterval = 300
    private static let healthEvery: TimeInterval = 6 * 3600
    private static let warnedKey = "toastHealthWarned"

    private let toaster: Toaster
    private let settings: ShellSettingsStore
    private let queue = DispatchQueue(label: AppIdentity.scoped("systemtoasts"), qos: .utility)
    private var observation: Task<Void, Never>?

    private var disk: DiskToastTracker?
    private var diskTimer: Timer?
    private var thermal: LevelToastTracker?
    private var thermalObs: (any NSObjectProtocol)?
    private var memory: LevelToastTracker?
    private var memorySource: (any DispatchSourceMemoryPressure)?
    private var path: NWPathMonitor?
    private var net: SettledState<Bool>?
    private var vpn: SettledState<Bool>?
    private var bt = DeviceBatteryTracker()
    private var btTimer: Timer?
    private var healthTimer: Timer?

    init(toaster: Toaster, settings: ShellSettingsStore) {
        self.toaster = toaster
        self.settings = settings
        observation = Task { [weak self, settings] in
            for await t in Observations({ settings.settings.toasts }).distinct() {
                self?.apply(t)
            }
        }
    }

    private func on(_ id: String) -> Bool { settings.settings.toasts.isOn(id) }

    private func show(_ id: String, _ c: ToastText.Content) {
        toaster.toast(c)
        ShellSound.play(id)
    }

    private func apply(_ t: ShellSettings.Toasts) {
        applyDisk(t)
        applyThermal(t)
        applyMemory(t)
        applyNetwork(t)
        applyBluetooth(t)
        applyHealth(t)
    }

    private func applyDisk(_ t: ShellSettings.Toasts) {
        guard t.isOn("disk") else {
            diskTimer?.invalidate()
            diskTimer = nil
            disk = nil
            return
        }
        let gb = t.threshold("disk") ?? 10
        if disk?.threshold != DiskToastTracker(thresholdGB: gb).threshold { disk = DiskToastTracker(thresholdGB: gb) }
        if diskTimer == nil {
            diskTimer = .repeating(every: Self.diskEvery, tolerance: 60, owner: self) { $0.checkDisk() }
        }
        checkDisk()
    }

    private func checkDisk() {
        queue.async { [weak self] in
            let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            guard let free = v?.volumeAvailableCapacityForImportantUsage else { return }
            Task { @MainActor in self?.diskRead(free) }
        }
    }

    private func diskRead(_ free: Int64) {
        guard on("disk"), var d = disk else { return }
        let fire = d.update(free: free)
        disk = d
        if fire { show("disk", ToastText.diskLow(freeGB: Double(free) / 1_000_000_000)) }
    }

    private func applyThermal(_ t: ShellSettings.Toasts) {
        guard t.isOn("thermal") else {
            if let thermalObs { NotificationCenter.default.removeObserver(thermalObs) }
            thermalObs = nil
            thermal = nil
            return
        }
        guard thermalObs == nil else { return }
        thermal = LevelToastTracker(level: ProcessInfo.processInfo.thermalState.rawValue)
        thermalObs = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.thermalChanged() }
        }
    }

    private func thermalChanged() {
        guard var tr = thermal else { return }
        let lv = ProcessInfo.processInfo.thermalState.rawValue
        let fire = tr.update(level: lv, threshold: Int(settings.settings.toasts.threshold("thermal") ?? 2), now: .now)
        thermal = tr
        if fire, on("thermal") { show("thermal", ToastText.thermal(lv)) }
    }

    private func applyMemory(_ t: ShellSettings.Toasts) {
        guard t.isOn("memory") else {
            memorySource?.cancel()
            memorySource = nil
            memory = nil
            return
        }
        guard memorySource == nil else { return }
        memory = LevelToastTracker(level: 0)
        let s = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        s.setEventHandler { [weak self, weak s] in
            guard let e = s?.data else { return }
            let lv = e.contains(.critical) ? 2 : e.contains(.warning) ? 1 : 0
            MainActor.assumeIsolated { self?.memoryChanged(lv) }
        }
        s.resume()
        memorySource = s
    }

    private func memoryChanged(_ lv: Int) {
        guard var tr = memory else { return }
        let fire = tr.update(level: lv, threshold: Int(settings.settings.toasts.threshold("memory") ?? 2), now: .now)
        memory = tr
        if fire, on("memory") { show("memory", ToastText.memory(lv)) }
    }

    private func applyNetwork(_ t: ShellSettings.Toasts) {
        guard t.isOn("net") || t.isOn("vpn") else {
            path?.cancel()
            path = nil
            net = nil
            vpn = nil
            return
        }
        guard path == nil else { return }
        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] p in
            let online = p.status == .satisfied
            MainActor.assumeIsolated { self?.pathChanged(online: online) }
        }
        m.start(queue: .main)
        path = m
    }

    private func pathChanged(online: Bool) {
        let tunnel = VPNDetect.active(Self.interfaces())
        guard var n = net, var v = vpn else {
            net = SettledState(online, grace: 5)
            vpn = SettledState(tunnel, grace: 3)
            return
        }
        let now = Date.now
        let dn = n.update(online, now: now)
        let dv = v.update(tunnel, now: now)
        net = n
        vpn = v
        for d in [dn, dv].compactMap({ $0 }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, d.timeIntervalSinceNow) + 0.05) { [weak self] in
                MainActor.assumeIsolated { self?.settle() }
            }
        }
    }

    private func settle() {
        let now = Date.now
        if var n = net, let r = n.settle(now: now) {
            net = n
            if on("net") { show("net", ToastText.network(online: r)) }
        }
        if var v = vpn, let r = v.settle(now: now) {
            vpn = v
            if on("vpn") { show("vpn", ToastText.vpn(up: r)) }
        }
    }

    nonisolated static func interfaces() -> [NetInterface] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }
        var out: [NetInterface] = []
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = p.pointee
            guard let sa = i.ifa_addr else { continue }
            let fam = Int32(sa.pointee.sa_family)
            guard fam == AF_INET || fam == AF_INET6 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let len = socklen_t(fam == AF_INET ? MemoryLayout<sockaddr_in>.size : MemoryLayout<sockaddr_in6>.size)
            guard getnameinfo(sa, len, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let up = (i.ifa_flags & UInt32(IFF_UP)) != 0 && (i.ifa_flags & UInt32(IFF_RUNNING)) != 0
            let addr = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            out.append(NetInterface(name: String(cString: i.ifa_name), address: addr, up: up))
        }
        return out
    }

    private func applyBluetooth(_ t: ShellSettings.Toasts) {
        guard t.isOn("btbattery") else {
            btTimer?.invalidate()
            btTimer = nil
            bt = DeviceBatteryTracker()
            return
        }
        guard btTimer == nil else { return }
        btTimer = .repeating(every: Self.btEvery, tolerance: 60, owner: self) { $0.checkBluetooth() }
        checkBluetooth()
    }

    private func checkBluetooth() {
        queue.async { [weak self] in
            let data = Subprocess.runAndWait("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"])?.output
            guard let s = data.flatMap(StatusPopoutBluetoothParser.snapshot(fromSystemProfilerJSON:)) else { return }
            let list = DeviceBatteryTracker.readings(s)
            Task { @MainActor in self?.bluetoothRead(list) }
        }
    }

    private func bluetoothRead(_ list: [DeviceBatteryReading]) {
        guard on("btbattery") else { return }
        let low = bt.update(list, threshold: Int(settings.settings.toasts.threshold("btbattery") ?? 20))
        for name in low.keys.sorted() {
            if let r = low[name] { show("btbattery", ToastText.deviceBattery(r)) }
        }
    }

    private func applyHealth(_ t: ShellSettings.Toasts) {
        guard t.isOn("health") else {
            healthTimer?.invalidate()
            healthTimer = nil
            return
        }
        guard healthTimer == nil else { return }
        healthTimer = .repeating(every: Self.healthEvery, tolerance: 3600, owner: self) { $0.checkHealth() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            MainActor.assumeIsolated { self?.checkHealth() }
        }
    }

    private func checkHealth() {
        guard on("health"), let h = Self.readHealth() else { return }
        let th = Int(settings.settings.toasts.threshold("health") ?? 80)
        var warned = Set(UserDefaults.standard.stringArray(forKey: Self.warnedKey) ?? [])
        guard let key = h.warning(threshold: th, warned: warned) else { return }
        warned.insert(key)
        UserDefaults.standard.set(warned.sorted(), forKey: Self.warnedKey)
        show("health", ToastText.health(h))
    }

    static func readHealth() -> BatteryHealth? {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return nil }
        defer { IOObjectRelease(svc) }
        func int(_ k: String) -> Int? {
            IORegistryEntryCreateCFProperty(svc, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
        }
        return BatteryHealth(design: int("DesignCapacity"), nominal: int("NominalChargeCapacity"),
                             raw: int("AppleRawMaxCapacity"), condition: condition())
    }

    private static func condition() -> String? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(info, s)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            return d[kIOPSBatteryHealthConditionKey] as? String
        }
        return nil
    }
}
