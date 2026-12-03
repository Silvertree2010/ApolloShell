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
