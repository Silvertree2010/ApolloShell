import Foundation
import Testing
@testable import ApolloShellCore

@Suite struct SettingsMigrationTests {
    static let v1 = #"""
    {"version":1,
     "features":{"windowPreviews":false,"dockBadges":false,"timerSound":false,"fileSearch":false,"inlineCalc":false,"bar":false},
     "providers":{"temperature":"Fahrenheit","weather":"openMeteo"},
     "bar":{"layout":[{"id":"dock","kind":"dock"},{"id":"clock","kind":"clock","options":{"twelveHour":true}}]}}
    """#

    @Test func oldSwitchesMoveWithoutLosingValues() throws {
        let s = ShellSettings.load(from: Data(Self.v1.utf8))
        #expect(s.version == ShellSettings.currentVersion)
        let dock = try #require(s.bar.layout.entries.compactMap { $0.module.dock }.first)
        #expect(!dock.windowPreviews && !dock.badges)
        #expect(s.sounds.sound("timer") == nil)
        #expect(!s.launcher.sources.isOn(.files) && !s.launcher.sources.isOn(.calc))
        #expect(s.launcher.sources.isOn(.apps))
        #expect(s.region.temperature == "Fahrenheit")
        #expect(s.region.clock == .h12)
        #expect(!s.features.bar)
    }

    @Test func oldFileWithoutKeysKeepsBehavior() throws {
        let s = ShellSettings.load(from: Data(#"{"version":1,"features":{"osd":false}}"#.utf8))
        #expect(s.sounds.sound("timer") == "Glass")
        #expect(s.launcher.sources.isOn(.files) && s.launcher.sources.isOn(.calc))
        #expect(!s.launcher.sources.isOn(.settings) && !s.launcher.sources.isOn(.clipboard))
        #expect(s.region == .existingInstall)
        #expect(!s.region.twelveHour(Locale(identifier: "en_US")))
        #expect(s.toasts.isOn("battery") && s.toasts.threshold("battery") == 20)
        let dock = try #require(s.bar.layout.entries.compactMap { $0.module.dock }.first)
        #expect(dock.windowPreviews && dock.badges)
    }

    @Test func migratedFileRoundTrips() {
        let s = ShellSettings.load(from: Data(Self.v1.utf8))
        let back = ShellSettings.load(from: s.encoded())
        #expect(back == s)
        let json = String(decoding: s.encoded(), as: UTF8.self)
        for k in ["timerSound", "fileSearch", "inlineCalc", "dockBadges"] { #expect(!json.contains(k), "\(k)") }
    }

    @Test func legacyKeysDoNotOverrideNewFile() {
        let j = #"{"version":2,"features":{"fileSearch":false,"timerSound":false},"providers":{"temperature":"Celsius"}}"#
        let s = ShellSettings.load(from: Data(j.utf8))
        #expect(s.launcher.sources.isOn(.files))
        #expect(s.sounds.sound("timer") == "Glass")
        #expect(s.region.temperature == "system")
    }

    @Test func freshInstallFollowsMacOS() {
        let s = ShellSettings.firstLaunch
        #expect(s.region.clock == .system && s.region.weekStart == 0)
        #expect(ShellSettings.load(from: ShellSettings.firstLaunch.encoded()) == ShellSettings.firstLaunch)
    }
}

@Suite struct ShellPrefsTests {
    @Test func dwellWaitsForDelay() {
        var d = HoverDwell()
        let r1 = d.step(inArea: true, now: 10, delay: 0); #expect(r1)
        let r2 = d.step(inArea: true, now: 10, delay: 0.3); #expect(!r2)
        #expect(d.waiting)
        let r3 = d.step(inArea: true, now: 10.2, delay: 0.3); #expect(!r3)
        let r4 = d.step(inArea: true, now: 10.31, delay: 0.3); #expect(r4)
        let r5 = d.step(inArea: false, now: 10.4, delay: 0.3); #expect(!r5)
        #expect(!d.waiting)
        let r6 = d.step(inArea: true, now: 11, delay: 0.3); #expect(!r6)
    }

    @Test func hoverDelayFallsBackToStandard() {
        #expect(HoverSettings().delay(0.15) == 0.15)
        #expect(HoverSettings(delay: 0.6).delay(0.15) == 0.6)
        #expect(ShellSettings.load(from: Data(#"{"hover":{"delay":9}}"#.utf8)).hover.delay == 1.5)
        #expect(ShellSettings.load(from: Data(#"{"hover":{"delay":"x"}}"#.utf8)).hover.delay == nil)
    }

    @Test func regionClockAndWeek() {
        #expect(RegionSettings.systemTwelveHour(Locale(identifier: "en_US")))
        #expect(!RegionSettings.systemTwelveHour(Locale(identifier: "de_CH")))
        #expect(RegionSettings(clock: .h12).twelveHour(Locale(identifier: "de_CH")))
        #expect(!RegionSettings(clock: .h24).twelveHour(Locale(identifier: "en_US")))
        var g = Calendar(identifier: .gregorian)
        g.firstWeekday = 1
        #expect(RegionSettings(weekStart: 2).calendar(g).firstWeekday == 2)
        #expect(RegionSettings().calendar(g).firstWeekday == 1)
        #expect(ShellSettings.load(from: Data(#"{"region":{"weekStart":12,"temperature":"Kelvin"}}"#.utf8)).region.weekStart == 0)
    }

    @Test func calendarWidgetFollowsRegion() {
        var g = Calendar(identifier: .gregorian)
        g.firstWeekday = 1
        #expect(DashboardCalendarOptions().applied(to: g, region: RegionSettings(weekStart: 7)).firstWeekday == 7)
        #expect(DashboardCalendarOptions(firstWeekday: .monday).applied(to: g, region: RegionSettings(weekStart: 7)).firstWeekday == 2)
    }

    @Test func notificationEntries() {
        var t = ShellSettings.Toasts()
        #expect(t.isOn("charger") && t.isOn("out"))
        t.set("charger", false)
        #expect(!t.chargingChanged && !t.isOn("charger"))
        #expect(!t.isOn("unknown"))
        t.set("unknown", true)
        #expect(t.extra["unknown"] == true)
        #expect(t.threshold("out") == nil)
        t.setThreshold("battery", 15)
        #expect(t.threshold("battery") == 15)
        #expect(t.batteryLevels.map(\.level) == [15, 10, 5])
        t.setThreshold("battery", 20)
        #expect(t.thresholds.isEmpty)
        #expect(BatteryWarningLevel.levels(first: 10).map(\.level) == [10, 5])
        #expect(BatteryWarningLevel.levels(first: 30).map(\.level) == [30, 10, 5])
        #expect(BatteryWarningLevel.levels(first: 20) == BatteryWarningLevel.caelestiaDefaults)
    }

    @Test func notificationCatalogIsIndexed() {
        for e in NotificationCatalog.all {
            #expect(SettingsIndex.find(e.settingID)?.page == "notifications", "\(e.id)")
            #expect(SettingsIndex.find("sound." + e.id)?.page == "sounds", "\(e.id)")
            if e.threshold != nil { #expect(SettingsIndex.find(e.settingID + ".at")?.parent == e.settingID) }
        }
    }

    @Test func soundsKeepOnlySystemNames() {
        var s = SoundSettings()
        #expect(s.sound("timer") == "Glass" && s.sound("charger") == nil)
        s.set("charger", "Ping")
        s.set("timer", "/etc/passwd")
        #expect(s.sound("charger") == "Ping" && s.sound("timer") == "Glass")
        s.set("timer", "Glass")
        #expect(s.events["timer"] == nil)
        let d = ShellSettings.load(from: Data(#"{"sounds":{"events":{"timer":"../x","out":"Pop"}}}"#.utf8)).sounds
        #expect(d.sound("timer") == "Glass" && d.sound("out") == "Pop")
    }

    @Test func launcherSourcesNormalizeAndMove() {
        let j = #"{"launcher":{"sources":[{"id":"files","on":false},{"id":"nope","on":true},{"id":"files","on":true},{"id":"apps","on":true}]}}"#
        var l = ShellSettings.load(from: Data(j.utf8)).launcher.sources
        #expect(l.list.map(\.id) == [.files, .apps, .calc, .settings, .clipboard])
        #expect(!l.isOn(.files))
        l.move(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        #expect(l.list.map(\.id) == [.apps, .files, .calc, .settings, .clipboard])
        l.set(.settings, true)
        #expect(l.active == [.apps, .calc, .settings])
    }

    @Test func clipboardRule() {
        let pw = PasswordApps.standard
        #expect(ClipRule.keeps(types: ["public.utf8-plain-text"], text: "hi", app: "com.apple.TextEdit", ignore: pw))
        #expect(!ClipRule.keeps(types: ["public.utf8-plain-text"], text: "pw", app: "com.bitwarden.desktop", ignore: pw))
        #expect(!ClipRule.keeps(types: ["org.nspasteboard.ConcealedType"], text: "pw", app: nil, ignore: []))
        #expect(!ClipRule.keeps(types: [], text: "  \n", app: nil, ignore: []))
        #expect(ShellSettings.load(from: Data(#"{"launcher":{"clipLimit":99999}}"#.utf8)).launcher.clipLimit == 500)
    }

    @Test func mergedChoicesMapOntoOldSwitches() {
        var u = UpdateSettings()
        #expect(UpdateMode.of(u) == .auto)
        UpdateMode.notify.apply(to: &u)
        #expect(u.checkAutomatically && !u.installAutomatically)
        UpdateMode.off.apply(to: &u)
        #expect(!u.checkAutomatically && UpdateMode.of(u) == .off)

        var a = AppearanceSettings()
        a.animationSpeed = 1.25
        #expect(MotionLevel.of(a) == .fast)
        MotionLevel.slow.apply(to: &a)
        #expect(a.animationSpeed == 0.75 && a.animations)
        MotionLevel.off.apply(to: &a)
        #expect(!a.animations && MotionLevel.of(a) == .off)

        var f = ShellSettings.Features()
        #expect(OSDMode.of(f) == .apollo)
        f.replaceSystemOSD = false
        #expect(OSDMode.of(f) == .both)
        OSDMode.macos.apply(to: &f)
        #expect(!f.osd && OSDMode.of(f) == .macos)

        var d = AppleDockHidingSettings.firstLaunch
        DockMode.always.apply(to: &d)
        #expect(d.keepHidden && d.hides)
        let back = try? JSONDecoder().decode(AppleDockHidingSettings.self, from: JSONEncoder().encode(d))
        #expect(back == d)
        DockMode.show.apply(to: &d)
        #expect(!d.hides)

        var b = ShellSettings.Background()
        ClockStyle.custom.apply(to: &b)
        #expect(b.clockFormat == ClockStyle.standardFormat && ClockStyle.of(b) == .custom)
        ClockStyle.time.apply(to: &b)
        #expect(b.clockFormat == nil && !b.clockDate)
    }

    @Test func gatesFollowChoicesAndConditions() throws {
        var s = ShellSettings.firstLaunch
        let dur = try #require(SettingsIndex.find("osd.duration"))
        #expect(dur.enabled(in: s))
        s.features.osd = false
        #expect(!dur.enabled(in: s))
        let over = try #require(SettingsIndex.find("bar.overMenu"))
        #expect(!over.enabled(in: s))
        s.bar.side = .top
        #expect(over.enabled(in: s))
        #expect(!SettingsIndex.actions("over menu", in: ShellSettings.firstLaunch).contains { $0.id == "bar.overMenu" })
    }

    @Test func barModeHidesPanels() {
        var s = ShellSettings.firstLaunch
        s.mode = .bar
        #expect(!s.shown.dashboard && !s.shown.utilities && s.shown.bar)
        #expect(!s.showsDesktopClock)
        #expect(s.features.dashboard)
        #expect(ShellSettings.load(from: s.encoded()).mode == .bar)
    }
}

@Suite struct ProfileTests {
    @Test func saveApplyAndRemove() {
        var s = ShellSettings.firstLaunch
        let p = ProfileRules.save("Work", from: &s)
        s.bar.side = .top
        s.features.dashboard = false
        ProfileRules.apply(p.id, to: &s)
        #expect(s.bar.side == .left && s.features.dashboard)
        #expect(s.profiles.active == p.id)
        s.bar.side = .right
        ProfileRules.update(p.id, from: &s)
        #expect(s.profiles.list.first?.snap.bar.side == .right)
        ProfileRules.remove(p.id, from: &s)
        #expect(s.profiles.list.isEmpty && s.profiles.active == nil)
    }

    @Test func automaticSwitchRestoresAfterwards() {
        var s = ShellSettings.firstLaunch
        s.bar.side = .bottom
        var p = ProfileRules.save("Desk", from: &s)
        s.profiles.list[0].trigger = .display
        s.profiles.list[0].display = "Studio#1"
        p = s.profiles.list[0]
        s.bar.side = .left
        ProfileRules.step(&s, focus: false, displays: ["Built-in"])
        #expect(s.bar.side == .left && s.profiles.restore == nil)
        ProfileRules.step(&s, focus: false, displays: ["Built-in", "Studio#1"])
        #expect(s.bar.side == .bottom && s.profiles.active == p.id && s.profiles.restore != nil)
        ProfileRules.step(&s, focus: false, displays: ["Built-in", "Studio#1"])
        #expect(s.bar.side == .bottom)
        ProfileRules.step(&s, focus: false, displays: ["Built-in"])
        #expect(s.bar.side == .left && s.profiles.active == nil && s.profiles.restore == nil)
    }

    @Test func focusTriggerAndRoundTrip() {
        var s = ShellSettings.firstLaunch
        s.appearance.glass = false
        _ = ProfileRules.save("Quiet", from: &s)
        s.profiles.list[0].trigger = .focus
        s.appearance.glass = true
        #expect(s.profiles.usesFocus)
        ProfileRules.step(&s, focus: true, displays: [])
        #expect(!s.appearance.glass)
        let back = ShellSettings.load(from: s.encoded())
        #expect(back == s)
        ProfileRules.step(&s, focus: false, displays: [])
        #expect(s.appearance.glass)
        let junk = ShellSettings.load(from: Data(#"{"profiles":{"list":[{"name":"x"},{"id":"a","trigger":"zzz"}]}}"#.utf8))
        #expect(junk.profiles.list.map(\.id) == ["a"] && junk.profiles.list[0].trigger == .manual)
    }
}
