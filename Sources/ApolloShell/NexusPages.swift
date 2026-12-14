import AppKit
import ApolloShellCore
import SwiftUI
import SystemConfiguration

// Die Seite "Bar" (Baukasten) steht in NexusBarEditor.swift.

// MARK: - Schreibtisch

/// Caelestia: background.desktopClock (in Nexus unter "Wallpaper & style").
/// Das Hintergrundbild selbst regelt macOS.
struct NexusDesktopPage: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        NexusPageForm(page: .desktop) {
            Section("Clock") {
                NexusSettingRow("desk.clock", store)
                NexusSettingRow("desk.corner", store)
                NexusSettingRow("desk.size", store)
                NexusSettingRow("desk.format", store)
                if store.settings.background.clockFormat != nil, store.settings.background.desktopClock {
                    NexusClockFormatRow(store: store)
                }
            }
            Section("OSD") {
                NexusSettingRow("osd.mode", store)
                NexusSettingRow("osd.duration", store)
            }
            NexusRestoreSection(title: "Restore Desktop Defaults",
                                message: "The desktop clock and OSD go back to their defaults.") {
                for d in SettingsIndex.on(page: NexusPage.desktop.rawValue) { d.reset(in: &store.settings) }
            }
            NexusSaveWarning(failed: store.saveFailed)
        }
    }
}

struct NexusClockFormatRow: View {
    @Bindable var store: ShellSettingsStore
    @State private var text = ""

    var body: some View {
        HStack(spacing: 12) {
            NexusLabel(title: Text("Format"), tip: Text(DesktopClockView.custom(Date(), store.settings.background.clockFormat ?? "")))
            Spacer(minLength: 12)
            TextField("HH:mm", text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 160)
                .onSubmit(save)
                .onChange(of: text) { save() }
        }
        .onAppear { text = store.settings.background.clockFormat ?? ClockStyle.standardFormat }
    }

    private func save() {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        store.settings.background.clockFormat = t
    }
}

struct NexusLyricsPage: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        NexusPageForm(page: .lyrics) {
            Section {
                NexusSettingRow("lyrics.on", store)
            }
            Section("Desktop") {
                NexusSettingRow("lyrics.desktop", store)
                NexusSettingRow("lyrics.edge", store)
                NexusSettingRow("lyrics.size", store)
                NexusSettingRow("lyrics.above", store)
            }
            Section("Feel") {
                NexusSettingRow("lyrics.mood", store)
                NexusSettingRow("lyrics.audio", store)
            }
            NexusRestoreSection(title: "Restore Lyrics Defaults", message: "Lyrics go back to off, with every option at its default.") {
                store.settings.lyrics = .init()
            }
            NexusSaveWarning(failed: store.saveFailed)
        }
    }
}

// MARK: - Benachrichtigungen

struct NexusNotificationsPage: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        NexusPageForm(page: .notifications) {
            Section {
                ForEach(NotificationCatalog.all) { e in
                    NexusSettingRow(e.settingID, store)
                    if e.threshold != nil {
                        NexusSettingRow(e.settingID + ".at", store)
                    }
                }
            } header: {
                Text("Events")
            }
            .nexusGroup("Events")
            Section("Toasts") {
                NexusSettingRow("toast.duration", store)
                HStack {
                    Text("Sounds")
                    Spacer()
                    Button("Choose Sounds…") { st?.go(.sounds) }
                }
            }
            NexusRestoreSection(title: "Restore Notification Defaults",
                                message: "Every event and toast option goes back to its default.") {
                for d in SettingsIndex.on(page: NexusPage.notifications.rawValue) { d.reset(in: &store.settings) }
            }
            NexusSaveWarning(failed: store.saveFailed)
        }
    }

    @Environment(NexusState.self) private var st: NexusState?
}

// MARK: - Toene

struct NexusSoundsPage: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        NexusPageForm(page: .sounds) {
            Section {
                ForEach(SoundSettings.all) { e in
                    HStack(spacing: 8) {
                        NexusSettingRow("sound." + e.id, store)
                        Button {
                            if let n = store.settings.sounds.sound(e.id) { NSSound(named: NSSound.Name(n))?.play() }
                        } label: {
                            Image(systemName: "play.circle")
                        }
                        .buttonStyle(.borderless)
                        .disabled(store.settings.sounds.sound(e.id) == nil)
                        .help("Play")
                    }
                }
            } header: {
                Text("Events")
            }
            .nexusGroup("Events")
            NexusRestoreSection(title: "Restore Sound Defaults", message: "Every event goes back to its default sound.") {
                store.settings.sounds = SoundSettings()
            }
            NexusSaveWarning(failed: store.saveFailed)
        }
    }
}

// MARK: - Systemeinstellungen

/// Caelestias Seiten, die auf macOS das System uebernimmt, als Spruenge -
/// gruppiert wie dort (appearance, connectivity, system).
// MARK: - Ueber

/// Was Nexus ueber das System weiss. Einmal beim Oeffnen gelesen (sysctl,
/// Bruchteile einer Millisekunde); nur die Laufzeit tickt.
struct NexusSystemInfo: Sendable {
    var computerName: String
    var model: String
    var chip: String
    var macOS: String
    var kernel: String
    var bootDate: Date?
    var version: String
    /// Quelltext-Ordner, beim Bauen festgehalten (`#filePath`); `nil`, wenn
    /// es ihn auf diesem Mac nicht (mehr) gibt.
    var sourceFolder: URL?

    static func read() -> NexusSystemInfo {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var macOS = "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        if let build = sysctlString("kern.osversion") { macOS += " (\(build))" }
        return NexusSystemInfo(
            // Nicht ProcessInfo.hostName: das kann auf eine DNS-Antwort warten.
            computerName: (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? "–",
            model: sysctlString("hw.model") ?? "–",
            chip: sysctlString("machdep.cpu.brand_string") ?? "–",
            macOS: macOS,
            kernel: sysctlString("kern.osrelease").map { "Darwin \($0)" } ?? "–",
            bootDate: bootDate(),
            version: NexusText.version(short: info?["CFBundleShortVersionString"] as? String,
                                       build: info?["CFBundleVersion"] as? String),
            sourceFolder: sourceFolder()
        )
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let text = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return text.isEmpty ? nil : text
    }

    /// Wie `uptime`: seit dem Einschalten, Ruhezustand eingerechnet
    /// (`ProcessInfo.systemUptime` zaehlt den nicht mit).
    private static func bootDate() -> Date? {
        var time = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &time, &size, nil, 0) == 0, time.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000)
    }

    /// Sources/Launcher/NexusPages.swift -> drei Ebenen hoch.
    private static func sourceFolder(file: String = #filePath) -> URL? {
        let url = URL(fileURLWithPath: file)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return FileManager.default.fileExists(atPath: url.appendingPathComponent("Package.swift").path) ? url : nil
    }
}

/// Caelestia: AboutPage (Logo und Version, "System", "Software").
struct NexusAboutPage: View {
    let system: NexusSystemInfo
    var store: ShellSettingsStore?
    var updates: UpdateController?
    var showOnboarding: @MainActor () -> Void = {}

    var body: some View {
        NexusPageForm(page: .about, title: "ApolloShell", subtitle: system.version) {
            if let store, let updates { NexusUpdatesPage(store: store, updates: updates) }
            Section("System") {
                LabeledContent("Computer Name", value: system.computerName)
                LabeledContent("Device", value: system.model)
                LabeledContent("Chip", value: system.chip)
                LabeledContent("Operating System", value: system.macOS)
                LabeledContent("Kernel", value: system.kernel)
                if let boot = system.bootDate {
                    // Jede Minute neu; Sekunden zeigt die Laufzeit nicht.
                    TimelineView(.everyMinute) { context in
                        LabeledContent("Uptime", value: NexusText.uptime(context.date.timeIntervalSince(boot)))
                    }
                }
            }
            // Die Version steht schon in der Kopfkarte, deshalb hier nicht nochmal.
            Section("Software") {
                if let folder = system.sourceFolder {
                    LabeledContent("Source Code") {
                        HStack(spacing: 8) {
                            Text((folder.path as NSString).abbreviatingWithTildeInPath)
                                .textSelection(.enabled)
                            Button("Show in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([folder])
                            }
                            .controlSize(.small)
                        }
                    }
                }
                LabeledContent("Based On") {
                    Link("Caelestia Shell", destination: URL(string: "https://github.com/caelestia-dots/shell")!)
                }
            }
            Section {
                Button("Show Introduction…") { showOnboarding() }
            }
            .nexusGroup("Introduction")
        }
    }
}

/// Dezente Zeile, falls eine Datei nicht geschrieben werden konnte - sonst
/// saehe der Schalter aus, als haette er gewirkt, und nach dem Neustart
/// waere er wieder zurueck.
struct NexusSaveWarning: View {
    let failed: Bool
    var file = "settings.json"

    var body: some View {
        if failed {
            Section {
                Label("\(file) could not be saved. The change only applies until the next restart.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
    }
}
