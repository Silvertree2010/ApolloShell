import Foundation
import Testing
@testable import ApolloShellCore

@Suite struct SensorsTests {
    @Test func groupsByName() {
        #expect(SensorGroup.of("PMU tdie7") == .cpu)
        #expect(SensorGroup.of("pACC MTR Temp Sensor2") == .cpu)
        #expect(SensorGroup.of("eACC MTR Temp Sensor0") == .cpu)
        #expect(SensorGroup.of("GPU MTR Temp Sensor1") == .gpu)
        #expect(SensorGroup.of("SOC MTR Temp Sensor0") == .soc)
        #expect(SensorGroup.of("NAND CH0 temp") == .ssd)
        #expect(SensorGroup.of("gas gauge battery") == .battery)
        #expect(SensorGroup.of("PMU tcal") == nil)
    }

    @Test func summaryDropsInvalidAndAverages() {
        let s = ThermalSummary.make([
            SensorReading("PMU tdie1", 60), SensorReading("PMU tdie2", 70),
            SensorReading("PMU tdev3", -9201.1), SensorReading("NAND CH0 temp", 40),
            SensorReading("NAND CH1 temp", 46), SensorReading("gas gauge battery", 31),
            SensorReading("gas gauge battery", .nan),
        ])
        #expect(s.groups[.cpu] == 65)
        #expect(s.groups[.ssd] == 46)
        #expect(s.groups[.battery] == 31)
        #expect(s.groups[.soc] == nil)
        #expect(s.hottest == 65)
        #expect(s.ordered.map(\.0) == [.cpu, .ssd, .battery])
    }

    @Test func cpuPrefersCoreSensors() {
        let s = ThermalSummary.make([
            SensorReading("PMU tdie1", 90), SensorReading("pACC MTR Temp Sensor0", 50),
            SensorReading("eACC MTR Temp Sensor1", 40),
        ])
        #expect(s.groups[.cpu] == 45)
    }

    @Test func cpuFallsBackToSoC() {
        let s = ThermalSummary.make([SensorReading("SOC MTR Temp Sensor0", 55.4)]).rounded()
        #expect(s.value(.cpu) == 55)
        #expect(s.value(.gpu) == nil)
        #expect(ThermalSummary.make([]).isEmpty)
    }

    @Test func levels() {
        #expect(ThermalLevel.of(50) == .cool)
        #expect(ThermalLevel.of(70) == .warm)
        #expect(ThermalLevel.of(95) == .hot)
    }

    @Test func smcKeyCodes() {
        #expect(SMCKey.code("FNum") == 0x464E_756D)
        #expect(SMCKey.code("F0A") == nil)
        #expect(SMCKey.name(0x464E_756D) == "FNum")
        #expect(SMCKey.fan(1, "Ac") == "F1Ac")
    }

    @Test func smcDecode() {
        let flt = SMCKey.code("flt ")!
        let bits = Float(1543.5).bitPattern
        let le = [UInt8(bits & 0xff), UInt8(bits >> 8 & 0xff), UInt8(bits >> 16 & 0xff), UInt8(bits >> 24)]
        #expect(SMCKey.decode(type: flt, bytes: le) == 1543.5)
        #expect(SMCKey.decode(type: flt, bytes: [0, 0]) == nil)
        #expect(SMCKey.decode(type: SMCKey.code("fpe2")!, bytes: [0x17, 0x70]) == 1500)
        #expect(SMCKey.decode(type: SMCKey.code("sp78")!, bytes: [0x2a, 0x80]) == 42.5)
        #expect(SMCKey.decode(type: SMCKey.code("sp78")!, bytes: [0xff, 0x00]) == -1)
        #expect(SMCKey.decode(type: SMCKey.code("ui8 ")!, bytes: [2]) == 2)
        #expect(SMCKey.decode(type: SMCKey.code("ui16")!, bytes: [0x01, 0x02]) == 258)
        #expect(SMCKey.decode(type: SMCKey.code("ui32")!, bytes: [0, 0, 1, 0]) == 256)
        #expect(SMCKey.decode(type: SMCKey.code("ch8*")!, bytes: [1, 2]) == nil)
    }

    @Test func fanFraction() {
        #expect(FanReading(index: 0, rpm: 1350, min: 1350, max: 5750).fraction == 0)
        #expect(FanReading(index: 0, rpm: 3550, min: 1350, max: 5750).fraction == 0.5)
        #expect(FanReading(index: 0, rpm: 9000, min: 1350, max: 5750).fraction == 1)
        #expect(FanReading(index: 0, rpm: 0, min: 1350, max: 5750).fraction == 0)
        #expect(FanReading(index: 0, rpm: 2000).fraction == 1)
        #expect(!FanReading(index: 0, rpm: 0).isSpinning)
    }

    @Test func texts() {
        #expect(SensorText.temp(nil) == "–")
        #expect(SensorText.temp(64.6) == "65°")
        #expect(SensorText.temp(100, unit: .fahrenheit) == "212°")
        #expect(SensorText.rpmShort(0) == "0")
        #expect(SensorText.rpmShort(850) == "850")
        #expect(SensorText.rpmShort(1543) == "1.5k")
        #expect(SensorText.rpmShort(2000) == "2k")
        #expect(SensorText.rpm(1543.3) == "1543 rpm")
    }

    @Test func volumes() {
        let root = VolumeEntry(path: "/", name: "Macintosh HD", total: 1000, free: 250, ejectable: false, isRoot: true)
        let usb = VolumeEntry(path: "/Volumes/Stick", name: "Stick", total: 100, free: 100, ejectable: true)
        let data = VolumeEntry(path: "/Volumes/Archive", name: "Archive", total: 0, free: 0, ejectable: false)
        #expect(root.usedFraction == 0.75)
        #expect(root.percent == 75)
        #expect(root.used == 750)
        #expect(usb.usedFraction == 0)
        #expect(data.usedFraction == 0)
        #expect(VolumeList.sorted([usb, data, root]).map(\.name) == ["Macintosh HD", "Archive", "Stick"])
        #expect(VolumeList.ejectable([usb, data, root]).map(\.name) == ["Stick"])
        #expect(VolumeList.shown(path: "/", browsable: true, total: 10))
        #expect(!VolumeList.shown(path: "/System/Volumes/Data", browsable: true, total: 10))
        #expect(!VolumeList.shown(path: "/Volumes/X", browsable: false, total: 10))
        #expect(!VolumeList.shown(path: "/Volumes/X", browsable: nil, total: 0))
    }
}

@Suite struct AudioAppsTests {
    @Test func owners() {
        #expect(AudioApps.owner("com.google.Chrome.helper") == "com.google.Chrome")
        #expect(AudioApps.owner("com.example.App.helper.Renderer") == "com.example.App")
        #expect(AudioApps.owner("com.apple.WebKit.GPU") == "com.apple.Safari")
        #expect(AudioApps.owner("com.apple.WebKit.WebContent", webKitHost: nil) == nil)
        #expect(AudioApps.owner("com.example.audiotool") == "com.example.audiotool")
    }

    @Test func groupsHelpersAndFilters() {
        let list = [
            AudioProcess(object: 1, pid: 10, bundleID: "com.example.Browser", playing: false),
            AudioProcess(object: 2, pid: 11, bundleID: "com.example.Browser.helper", playing: true),
            AudioProcess(object: 3, pid: 12, bundleID: "com.example.Music", playing: true),
            AudioProcess(object: 4, pid: 13, bundleID: "com.apple.audio.coreaudiod", playing: true),
            AudioProcess(object: 5, pid: 14, bundleID: "com.example.Shell", playing: true),
            AudioProcess(object: 6, pid: 15, bundleID: "com.example.Idle", playing: false),
            AudioProcess(object: 7, pid: 16, bundleID: "", playing: true),
        ]
        let g = AudioApps.group(list, ownBundleID: "com.example.Shell")
        #expect(g.map(\.bundleID) == ["com.example.Browser", "com.example.Music"])
        #expect(g[0].objects == [1, 2])
        #expect(g[0].pids == [10, 11])
        let all = AudioApps.group(list, ownBundleID: "com.example.Shell", onlyPlaying: false)
        #expect(all.map(\.bundleID) == ["com.example.Browser", "com.example.Music", "com.example.Idle"])
    }

    @Test func muteSet() {
        var m = AudioMuteSet()
        m.toggle("a")
        m.set("b", true)
        #expect(m.isMuted("a") && m.isMuted("b"))
        #expect(m.stale(["a"]) == ["b"])
        m.prune(["a"])
        #expect(m.muted == ["a"])
        m.toggle("a")
        #expect(m.muted.isEmpty)
    }
}

@Suite struct SensorBlocksTests {
    @Test func barKindsRoundTrip() throws {
        let layout = BarLayout([
            BarEntry(module: .temperature(.init(sensor: .ssd, showIcon: false))),
            BarEntry(.fans),
            BarEntry(module: .disk(.init(style: .free))),
        ])
        let data = try JSONEncoder().encode(layout)
        let back = try JSONDecoder().decode(BarLayout.self, from: data)
        #expect(back == layout)
        #expect(back.entries.map(\.kind) == [.temperature, .fans, .disk])
        #expect(back.entries[0].module.temperature?.sensor == .ssd)
        #expect(back.entries[2].module.disk?.style == .free)
    }

    @Test func barOptionsLenient() throws {
        let json = #"[{"id":"t","kind":"temperature","options":{"sensor":"nope","showIcon":false}},{"id":"d","kind":"disk","options":7}]"#
        let l = try JSONDecoder().decode(BarLayout.self, from: Data(json.utf8))
        #expect(l.entries[0].module.temperature == BarTemperatureOptions(sensor: .cpu, showIcon: false))
        #expect(l.entries[1].module.disk == BarDiskOptions())
    }

    @Test func everythingPresetHasNewBlocks() {
        let kinds = BarPreset.everything.layout.entries.map(\.kind)
        #expect(kinds.contains(.temperature) && kinds.contains(.fans) && kinds.contains(.disk))
    }

    @Test func newCardsStayOffForOldFiles() throws {
        let json = #"{"cards":[{"kind":"audio","enabled":true},{"kind":"keepAwake","enabled":false}],"quickToggles":[]}"#
        let l = try JSONDecoder().decode(UtilitiesLayout.self, from: Data(json.utf8))
        #expect(l.cards.map(\.kind) == [.audio, .keepAwake, .quickToggles, .sensors, .drives, .mixer])
        #expect(l.isEnabled(.quickToggles))
        #expect(!l.isEnabled(.sensors) && !l.isEnabled(.drives) && !l.isEnabled(.mixer))
        #expect(UtilitiesLayout().visibleCards == [.keepAwake, .audio, .quickToggles])
    }

    @Test func newCardHeights() {
        var l = UtilitiesLayout()
        let before = l.panelHeight
        l.setCard(.sensors, enabled: true)
        #expect(l.panelHeight == before + UtilitiesMetrics.sensorsHeight + UtilitiesMetrics.spacing)
        l.setCard(.mixer, enabled: true)
        l.setCard(.drives, enabled: true)
        #expect(l.visibleCards.suffix(3) == [.sensors, .drives, .mixer])
        let mixer: Double = 193
        let drives: Double = 157
        #expect(UtilitiesMetrics.mixerHeight == mixer)
        #expect(UtilitiesMetrics.drivesHeight == drives)
    }

    @Test func newTogglesRoundTrip() throws {
        var l = UtilitiesLayout(toggles: [])
        for k in [UtilitiesToggleKind.muteOutput, .ejectAll, .sleepNow, .screenSaver] { #expect(l.add(k) != nil) }
        #expect(l.add(UtilitiesToggleKind.ejectAll) == nil)
        let back = try JSONDecoder().decode(UtilitiesLayout.self, from: JSONEncoder().encode(l))
        #expect(back.toggles.map(\.kind) == [.muteOutput, .ejectAll, .sleepNow, .screenSaver])
        #expect(UtilitiesToggleKind.muteOutput.group == .switches)
        #expect(UtilitiesToggleKind.ejectAll.group == .actions)
    }

    @Test func toggleLooks() {
        #expect(QuickToggles.ejectAll(count: 0).enabled == false)
        #expect(QuickToggles.ejectAll(count: 2).enabled)
        #expect(QuickToggles.muteOutput(muted: true).active)
        #expect(!QuickToggles.muteOutput(muted: false).active)
    }

    @Test func sensorsWidget() {
        #expect(!WidgetKind.sensors.sizes.isEmpty)
        #expect(WidgetKind.sensors.allows(width: 300, height: DashboardGeometry.topHeight))
        #expect(WidgetKind.sensors.displays == [.standard])
    }
}
