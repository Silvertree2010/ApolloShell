import AppKit
import ApolloShellCore

@MainActor
enum ShellFlags {
    static var features = ShellSettings.Features()

    static var settings: ShellSettings { LauncherActions.store?.settings ?? ShellSettings() }

    static func hoverDelay(_ standard: Double) -> Double { settings.hover.delay(standard) }
}

@MainActor
enum ShellSound {
    static func play(_ id: String) {
        guard let n = ShellFlags.settings.sounds.sound(id) else { return }
        NSSound(named: NSSound.Name(n))?.play()
    }
}
