import Foundation
import Testing
@testable import ApolloShellCore

@Suite struct FeatureSwitchTests {
    @Test func defaultsAreOn() {
        let f = ShellSettings.Features()
        #expect(f.bar && f.dashboard && f.utilities && f.menuBarIcon && f.hideBarInFullscreen)
        #expect(f.popoutHover && f.windowPreviews && f.dockBadges && f.timerSound)
        #expect(f.clipboardHistory && f.fileSearch && f.inlineCalc)
    }

    @Test func oldFileKeepsNewSwitchesOn() {
        let s = ShellSettings.load(from: Data(#"{"features":{"osd":false}}"#.utf8))
        #expect(!s.features.osd)
        #expect(s.features.bar && s.features.dashboard && s.features.clipboardHistory)
    }

    @Test func switchesRoundTrip() throws {
        var s = ShellSettings.firstLaunch
        s.features.bar = false
        s.features.fileSearch = false
        let back = ShellSettings.load(from: try JSONEncoder().encode(s))
        #expect(!back.features.bar && !back.features.fileSearch && back.features.dashboard)
    }

    @Test func junkValueFallsBackToDefault() {
        let s = ShellSettings.load(from: Data(#"{"features":{"bar":"nope","dashboard":false}}"#.utf8))
        #expect(s.features.bar && !s.features.dashboard)
    }

    @Test func barHidesButtonsOfSwitchedOffPanels() {
        let l = ShellSettings.firstLaunch.bar.layout
        var f = ShellSettings.Features()
        #expect(l.visibleEntries(f) == l.entries)
        f.dashboard = false
        f.utilities = false
        let v = l.visibleEntries(f).map(\.kind)
        #expect(!v.contains(.dashboardButton) && !v.contains(.utilitiesButton))
        #expect(v.count == l.entries.filter { $0.kind != .dashboardButton && $0.kind != .utilitiesButton }.count)
    }

    @Test func newSwitchesAreIndexed() {
        for id in ["shell.bar", "shell.dash", "shell.qa", "shell.menu", "timer.sound", "bar.fullscreen",
                   "bar.hover", "bar.previews", "bar.badges", "launcher.clip", "launcher.files", "launcher.calc"] {
            #expect(SettingsIndex.find(id)?.kind == .toggle, "\(id)")
        }
        #expect(SettingsIndex.find("hover.dash")?.parent == "shell.dash")
    }
}
