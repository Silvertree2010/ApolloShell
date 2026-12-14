import Foundation
import Testing
@testable import ApolloShellCore

@Suite("Kurzmeldungen: System")
struct SystemToastTests {
    let gb: Int64 = 1_000_000_000

    @Test func diskFiresOnceWithHysteresis() {
        var d = DiskToastTracker(thresholdGB: 10)
        let r = [50, 9, 8, 11, 9, 12, 5].map { d.update(free: Int64($0) * gb) }
        #expect(r == [false, true, false, false, false, false, true])
    }

    @Test func diskWarnsAtStartWhenAlreadyLow() {
        var d = DiskToastTracker(thresholdGB: 20)
        let r = d.update(free: 3 * gb)
        #expect(r)
        #expect(d.margin == 4 * gb)
        #expect(DiskToastTracker(thresholdGB: 5).margin == gb)
    }

    @Test func levelFiresOnRisingEdgeWithCooldown() {
        let t0 = Date(timeIntervalSince1970: 0)
        var l = LevelToastTracker(level: 0, cooldown: 600)
        let steps: [(Int, Double)] = [(1, 0), (2, 0), (3, 0), (1, 10), (2, 20), (0, 700), (3, 701)]
        let r = steps.map { l.update(level: $0.0, threshold: 2, now: t0.addingTimeInterval($0.1)) }
        #expect(r == [false, true, false, false, false, false, true])
    }

    @Test func levelBaselineAtStartIsNoEvent() {
        var l = LevelToastTracker(level: 2)
        let r = [2, 3].map { l.update(level: $0, threshold: 2, now: .now) }
        #expect(r == [false, false])
    }

    @Test func settledIgnoresShortBlips() {
        let t0 = Date(timeIntervalSince1970: 0)
        func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
        var s = SettledState(true, grace: 5)
        let a = s.update(true, now: t0)
        let b = s.update(false, now: t0)
        let c = s.update(true, now: at(2))
        let d = s.settle(now: at(5))
        #expect(a == nil && b == at(5) && c == nil && d == nil)
        let e = s.update(false, now: at(10))
        let f = s.update(false, now: at(12))
        let g = s.settle(now: at(13))
        let h = s.settle(now: at(15))
        let i = s.settle(now: at(30))
        #expect(e == at(15) && f == at(15) && g == nil && h == false && i == nil)
        #expect(s.reported == false)
    }

    @Test func vpnDetection() {
        let base = [NetInterface(name: "en0", address: "192.168.1.5"),
                    NetInterface(name: "utun0", address: "fe80::1"),
                    NetInterface(name: "utun1", address: "fe80::abcd%utun1"),
                    NetInterface(name: "lo0", address: "127.0.0.1")]
        #expect(!VPNDetect.active(base))
        #expect(VPNDetect.active(base + [NetInterface(name: "utun4", address: "100.64.0.2")]))
        #expect(VPNDetect.active(base + [NetInterface(name: "ipsec0", address: "10.0.0.2")]))
        #expect(!VPNDetect.active(base + [NetInterface(name: "utun4", address: "10.0.0.2", up: false)]))
        #expect(!VPNDetect.active(base + [NetInterface(name: "bridge0", address: "10.0.0.2")]))
    }

    @Test func deviceBatteryPerPartOnce() {
        let s = StatusPopoutBluetoothSnapshot(powerOn: true, devices: [
            StatusPopoutBluetoothDevice(name: "Buds", minorType: "Headphones", connected: true, batteries: [
                .init(part: .left, percent: 15), .init(part: .right, percent: 40), .init(part: .case, percent: 3)]),
            StatusPopoutBluetoothDevice(name: "Keys", minorType: "Keyboard", connected: false, batteries: [.init(part: .main, percent: 1)]),
        ])
        let r = DeviceBatteryTracker.readings(s)
        #expect(r.count == 2)
        var t = DeviceBatteryTracker()
        let first = t.update(r, threshold: 20)
        #expect(first["Buds"]?.map(\.part) == [.left])
        let again = t.update(r, threshold: 20)
        #expect(again.isEmpty)
        let seq = [25, 18, 30, 20].map { t.update([.init(device: "Buds", part: .left, percent: $0)], threshold: 20).count }
        #expect(seq == [0, 0, 0, 1])
        let c = ToastText.deviceBattery([.init(device: "Buds", part: .left, percent: 9), .init(device: "Buds", part: .right, percent: 12)])
        #expect(c.message.contains("9") && c.message.contains("12") && c.title.contains("Buds"))
    }

    @Test func batteryHealth() {
        #expect(BatteryHealth(design: 8000, nominal: 6000, raw: 7000, condition: nil)?.percent == 75)
        #expect(BatteryHealth(design: 8000, nominal: nil, raw: 7600, condition: nil)?.percent == 95)
        #expect(BatteryHealth(design: nil, nominal: nil, raw: nil, condition: nil) == nil)
        #expect(BatteryHealth(design: nil, nominal: nil, raw: nil, condition: "Good") == nil)
        let h = BatteryHealth(percent: 75, condition: nil)
        #expect(h.warning(threshold: 80, warned: []) == "p:80")
        #expect(h.warning(threshold: 80, warned: ["p:80"]) == nil)
        #expect(h.warning(threshold: 70, warned: []) == nil)
        let s = BatteryHealth(percent: 95, condition: "Service Recommended")
        #expect(s.warning(threshold: 80, warned: []) == "c:Service Recommended")
        #expect(s.warning(threshold: 80, warned: ["c:Service Recommended"]) == nil)
    }

    @Test func newEventsDefaultsAndSettings() {
        let t = ShellSettings.Toasts()
        #expect(t.isOn("disk") && t.isOn("health"))
        for id in ["thermal", "memory", "net", "vpn", "btbattery"] { #expect(!t.isOn(id), "\(id)") }
        #expect(t.threshold("disk") == 10 && t.threshold("memory") == 2 && t.threshold("net") == nil)
        for e in NotificationCatalog.all { #expect(SoundSettings().sound(e.id) == nil, "\(e.id)") }
        let old = ShellSettings.load(from: Data(#"{"toasts":{"chargingChanged":false,"extra":{"vpn":true},"thresholds":{"disk":50}}}"#.utf8)).toasts
        #expect(!old.chargingChanged && old.isOn("vpn") && old.isOn("disk") && old.threshold("disk") == 50)
        var m = ShellSettings.Toasts()
        m.set("disk", false)
        m.set("net", true)
        #expect(m.extra == ["disk": false, "net": true])
    }
}
