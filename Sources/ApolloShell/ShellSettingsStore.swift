import AppKit
import Foundation
import ApolloShellCore
import Observation
import os

/// Wo Nexus liest und schreibt. Einspritzbar, damit Bildproben und
/// Entwicklung nie die echten Dateien anfassen: `nil` heisst "nur im Speicher".
struct NexusPaths: Sendable {
    var settings: URL?
    var pinned: URL?
    var weather: URL?

    /// Die Dateien in `files`, mit denselben Namen wie die echten.
    init(_ files: ShellFiles) {
        self.init(settings: files.settings, pinned: files.pinned, weather: files.weather)
    }

    init(settings: URL?, pinned: URL?, weather: URL?) {
        self.settings = settings
        self.pinned = pinned
        self.weather = weather
    }

    /// Die echten Dateien - dieselben, die Launcher und Wetter lesen.
    static var live: NexusPaths { NexusPaths(.live) }

    /// Alles in einem eigenen Ordner (Bildproben, Versuche).
    static func directory(_ url: URL) -> NexusPaths {
        NexusPaths(ShellFiles(directory: url))
    }

    static let inMemory = NexusPaths(settings: nil, pinned: nil, weather: nil)
}

/// Die Einstellungen der Shell, einmal fuer die ganze App (AppDelegate haelt
/// sie). Leiste und Nexus lesen `settings` in SwiftUI - die Beobachtung
/// zeichnet sie bei jeder Aenderung neu; Kurzmeldungen fragen im Moment des
/// Ereignisses; die Schreibtisch-Uhr beobachtet mit `Observations`. So gilt
/// jeder Schalter sofort, ohne Neustart und ohne eigenen Benachrichtigungsweg.
///
/// Gelesen wird einmal beim Start. Wer settings.json von Hand aendert,
/// braucht einen Neustart - bearbeitet wird sie ueber Nexus.
@MainActor
@Observable
final class ShellSettingsStore {
    /// Gleicher Wert: weder speichern noch Beobachter wecken. Ein
    /// gespeichertes `@Observable`-Feld meldet jede Zuweisung, auch gleiche -
    /// das baute bei jedem Klick in Nexus alle Leisten neu.
    var settings: ShellSettings {
        get {
            access(keyPath: \.settings)
            return stored
        }
        set {
            guard newValue != stored else { return }
            withMutation(keyPath: \.settings) { stored = newValue }
            schedule()
        }
    }

    @ObservationIgnored private var stored: ShellSettings

    /// Letzter Schreibversuch gescheitert - Nexus zeigt es an.
    private(set) var saveFailed = false

    @ObservationIgnored private let url: URL?
    @ObservationIgnored private let log = Logger(category: "settings")
    @ObservationIgnored private var pending: DispatchWorkItem?
    @ObservationIgnored private var quit: (any NSObjectProtocol)?

    /// `url == nil`: nur im Speicher, schreibt nie.
    init(url: URL?) {
        self.url = url
        let data = ShellFiles.read(url)
        if let url, let data, !ShellFiles.isJSONObject(data) {
            ShellFiles.preserveUnreadable(url)
            log.error("settings.json unlesbar, Kopie als settings.json.unreadable")
        }
        stored = ShellSettings.load(from: data)
        quit = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
    }

    private func schedule() {
        guard url != nil else { return }
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.flush() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w)
    }

    func flush() {
        guard let w = pending else { return }
        w.cancel()
        pending = nil
        save()
    }

    /// Fuer Bildproben: fester Stand, keine Datei.
    static func preview(_ settings: ShellSettings = ShellSettings()) -> ShellSettingsStore {
        let store = ShellSettingsStore(url: nil)
        store.settings = settings
        return store
    }

    private func save() {
        guard let url else { return }
        do {
            try ShellFiles.write(settings.encoded(), to: url)
            if saveFailed { saveFailed = false }
        } catch {
            saveFailed = true
            log.error("settings.json nicht gespeichert: \(error.localizedDescription, privacy: .public)")
        }
    }
}
