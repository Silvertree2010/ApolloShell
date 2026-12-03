import Foundation
import Testing
@testable import ApolloShellCore

@Suite("Appearance overrides")
struct AppearanceSettingsTests {
    @Test("Defaults change nothing")
    func defaults() {
        let a = AppearanceSettings()
        #expect(a.values.isEmpty)
        #expect(Theme.standard.overlaid(a) == Theme.standard)
    }

    @Test("Values land in light and dark")
    func overlay() {
        var a = AppearanceSettings()
        a.accent = "#FF0000"
        a.barWidth = 52
        a.animations = false
        a.mode = .dark
        let t = Theme.standard.overlaid(a)
        for d in [false, true] {
            #expect(t.value(ThemeColorToken.accent, dark: d) == ThemeColor(hex: 0xFF0000))
            #expect(t.value(ThemeNumberToken.barWidth, dark: d) == 52)
            #expect(t.value(ThemeFlagToken.animations, dark: d) == false)
        }
        #expect(ThemeAppearance(theme: t) == .dark)
    }

    @Test("Decoding clamps and drops bad values")
    func decoding() throws {
        let j = #"{"mode":"nope","accent":"red","barWidth":200,"textSize":2,"animationSpeed":1.5,"glass":false}"#
        let a = try JSONDecoder().decode(AppearanceSettings.self, from: Data(j.utf8))
        #expect(a.mode == .theme)
        #expect(a.accent == nil)
        #expect(a.barWidth == 64)
        #expect(a.textSize == 11)
        #expect(a.animationSpeed == 1.5)
        #expect(a.glass == false)
    }

    @Test("Round trip through ShellSettings")
    func roundTrip() throws {
        var s = ShellSettings.firstLaunch
        s.appearance.accent = "#123456"
        s.appearance.cardRadius = 8
        let d = try JSONEncoder().encode(s)
        let r = try JSONDecoder().decode(ShellSettings.self, from: d)
        #expect(r.appearance == s.appearance)
    }
}

@Suite("New desktop and timing settings")
struct DesktopTimingSettingsTests {
    @Test("Clock and durations clamp on decode")
    func clamps() throws {
        let j = #"{"background":{"clockSize":9,"clockCorner":"topLeft","clockDate":false},"toasts":{"duration":99,"osdDuration":0}}"#
        let s = try JSONDecoder().decode(ShellSettings.self, from: Data(j.utf8))
        #expect(s.background.clockSize == 1.6)
        #expect(s.background.clockCorner == .topLeft)
        #expect(s.background.clockDate == false)
        #expect(s.toasts.duration == 15)
        #expect(s.toasts.osdDuration == 1)
    }

    @Test("Number choices snap to the nearest option")
    func snap() {
        var s = ShellSettings.firstLaunch
        s.dashboardScale = 1.27
        let d = SettingsIndex.find("dash.size")!
        #expect(d.value(in: s) == "1.2")
        d.write("1.4", to: &s)
        #expect(s.dashboardScale == 1.4)
        #expect(SettingsIndex.find("toast.duration")!.label(in: .firstLaunch) == "5 s")
    }

    @Test("Toast lifetime follows the queue setting")
    func lifetime() {
        var q = ToastQueue()
        q.lifetime = 12
        let now = Date()
        let e = q.push(title: "a", message: "", symbol: nil, kind: .info, now: now)
        #expect(e.deadline == now.addingTimeInterval(12))
    }
}

@Suite("Temperature unit setting")
struct TemperatureUnitSettingTests {
    @Test("Unknown values fall back to system")
    func decode() throws {
        let j = #"{"providers":{"temperature":"Kelvin"}}"#
        let s = try JSONDecoder().decode(ShellSettings.self, from: Data(j.utf8))
        #expect(s.providers.temperature == "system")
        let k = #"{"providers":{"temperature":"Fahrenheit"}}"#
        #expect(try JSONDecoder().decode(ShellSettings.self, from: Data(k.utf8)).providers.temperature == "Fahrenheit")
    }
}
