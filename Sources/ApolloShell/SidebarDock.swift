import AppKit
import ApolloShellCore
import ApplicationServices
import CoreGraphics
import Observation
import os
import SwiftUI
import UniformTypeIdentifiers

/// Dock in der Leiste (alle laufenden und angehefteten Apps, an Stelle des
/// aktiven Fensters) - mit dem Inhalt von Apples Dock: Finder, die dort
/// angehefteten Apps, nach einem Strich die uebrigen laufenden in
/// Startreihenfolge. Noch nicht dabei: zuletzt benutzte Apps
/// (show-recents), Ordner und der Papierkorb.
@MainActor
@Observable
final class SidebarDockModel {
    struct Entry: Identifiable, Equatable {
        let bundleID: String
        let name: String
        let icon: NSImage
        let pinned: Bool
        let running: Bool
        /// Ausgeblendet (⌘H): halb durchsichtig wie in Apples Dock mit
        /// "ausgeblendete Apps anzeigen".
        var hidden = false
        var id: String { bundleID }
    }

    private(set) var entries: [Entry] = []
    /// Bundle-ID der App im Vordergrund (leicht hinterlegt).
    private(set) var frontmost: String?
    /// Gerade gestartet, noch nicht da: das Symbol huepft (Apple-Dock).
    private(set) var launching: Set<String> = []
    /// Zaehler je Bundle-ID aus Apples Dock (`DockBadges`).
    private(set) var badges: [String: String] = [:]
    private(set) var files: [DockFile] = []
    private(set) var trashFull = false
    @ObservationIgnored private(set) var usage = DockUsage()
    @ObservationIgnored private var cats: [String: String?] = [:]
    @ObservationIgnored private var usageSaved = Date.distantPast

    @ObservationIgnored private let live: Bool
    /// Welcher Dateimanager oben steht (Nexus > Anbieter); `nil` in Bildproben.
    @ObservationIgnored private let settings: ShellSettingsStore?
    @ObservationIgnored private var settingsObservation: Task<Void, Never>?
    /// Wer oben an Finders Platz steht (`ProviderFileManager.resolve`):
    /// laesst sich weder entfernen noch verschieben, wie Finder bei Apple.
    @ObservationIgnored private var fileManagerID = AppleDockPrefs.finder
    @ObservationIgnored private var badgeTimer: Timer?
    /// Ein Lesedurchgang laeuft noch; der naechste Takt faellt aus.
    @ObservationIgnored private var badgeReading = false
    /// Keine Leiste zu sehen (Vollbild): Zaehler nicht lesen. Setzt der
    /// Verwalter der Leisten wie bei CPU und Wetter.
    var badgesPaused = false {
        didSet {
            guard live, badgesPaused != oldValue else { return }
            if badgesPaused { stopBadgeTimer() } else { startBadgeTimer() }
        }
    }
    /// Alle 3 s: Apples Dock meldet Zaehler-Aenderungen nicht, und ein
    /// Lesedurchgang sind ein paar Bedienungshilfen-Aufrufe (~ms).
    private static let badgeInterval: TimeInterval = 3
    private static let dockDomain = "com.apple.dock" as CFString
    /// Symbole aus dem Dateisystem sind teuer; einmal geladen reicht.
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private let ownBundleID = Bundle.main.bundleIdentifier
    @ObservationIgnored private var urls = AppURLCache()
    @ObservationIgnored private var pinnedIDs: [String] = []
    @ObservationIgnored private var pendingRefresh: DispatchWorkItem?
    private static let refreshDelay: TimeInterval = 0.2
    @ObservationIgnored private let log = Logger(category: "dock")

    init(settings: ShellSettingsStore) {
        live = true
        self.settings = settings
        frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if let d = try? Data(contentsOf: ShellFiles.live.dockUsage), let u = try? JSONDecoder().decode(DockUsage.self, from: d) {
            usage = u
        }
        refresh()
        // Anderer Dateimanager in Nexus: gilt sofort. Der Stand von eben
        // gilt als gesehen; lebt so lange wie die Leiste.
        let fm = settings.settings.providers.fileManager
        settingsObservation = Task { [weak self, settings] in
            for await _ in Observations({ settings.settings.providers.fileManager }).distinct(after: fm) {
                self?.refresh()
            }
        }
        // Lebt so lange wie die Leiste und damit der Prozess.
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
            let launch = name == NSWorkspace.didLaunchApplicationNotification
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if launch { self?.urls.reset() }
                    self?.scheduleRefresh()
                }
            }
        }
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.activated(id) }
        }
        startBadgeTimer()
    }

    /// Fuer die Bildprobe: feste Eintraege, liest und startet nichts.
    init(preview entries: [Entry], frontmost: String?, badges: [String: String] = [:]) {
        live = false
        settings = nil
        self.entries = entries
        self.frontmost = frontmost
        self.badges = badges
    }

    private func startBadgeTimer() {
        guard badgeTimer == nil else { return }
        pollBadges()
        badgeTimer = .repeating(every: Self.badgeInterval, tolerance: 0.5, owner: self) { $0.pollBadges() }
    }

    private func stopBadgeTimer() {
        badgeTimer?.invalidate()
        badgeTimer = nil
    }

    /// Liest neben dem Hauptthread: haengt Apples Dock, warten die
    /// Bedienungshilfen-Aufrufe bis zum Timeout, und die Leiste soll dabei
    /// nicht stocken.
    private func pollBadges() {
        guard !badgeReading else { return }
        badgeReading = true
        Task { [weak self] in
            let next = await DockBadges.readOffMain()
            guard let self else { return }
            self.badgeReading = false
            if next != self.badges { self.badges = next }
            self.readTrash()
        }
    }

    /// Apples Dock-Einstellung frisch lesen (Synchronize holt Aenderungen,
    /// die der Dock-Prozess seit dem letzten Lesen geschrieben hat) und neu
    /// zusammensetzen.
    private func scheduleRefresh() {
        guard pendingRefresh == nil else { return }
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.pendingRefresh = nil
                self?.refresh()
            }
        }
        pendingRefresh = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.refreshDelay, execute: w)
    }

    private func appURL(_ id: String) -> URL? {
        urls.url(for: id, exists: { FileManager.default.fileExists(atPath: $0.path) }) {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
        }
    }

    func refresh() {
        guard live else { return }
        pendingRefresh?.cancel()
        pendingRefresh = nil
        CFPreferencesAppSynchronize("com.apple.dock" as CFString)
        let tiles = CFPreferencesCopyAppValue("persistent-apps" as CFString, "com.apple.dock" as CFString) as? [Any] ?? []
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != ownBundleID
        }
        var running: [String: NSRunningApplication] = [:]
        for app in apps {
            if let id = app.bundleIdentifier, running[id] == nil { running[id] = app }
        }
        // Oben der Dateimanager aus Nexus > Anbieter, solange installiert,
        // sonst ForkLift oder Finder. Finder verschwindet nur, wenn ein
        // anderer ihn ersetzt (er laeuft immer und kaeme sonst unter
        // "laufend" wieder).
        let fileManager = ProviderFileManager.resolve(setting: settings?.settings.providers.fileManager) {
            appURL($0) != nil
        }
        if fileManager != fileManagerID {
            // Das Ordner-Symbol haengt am Platz, nicht an der App: beide neu.
            icons[fileManagerID] = nil
            icons[fileManager] = nil
            fileManagerID = fileManager
        }
        let pinned = AppleDockPrefs.pinnedBundleIDs(tiles, fileManager: fileManager)
        if pinned != pinnedIDs {
            pinnedIDs = pinned
            urls.reset()
        }
        let slots = DockLayout.slots(
            pinned: pinned,
            running: apps.compactMap(\.bundleIdentifier),
            hidden: ProviderFileManager.hidden(for: fileManager),
            alwaysRunning: [fileManager]
        ) { id in
            running[id] != nil || appURL(id) != nil
        }
        let next = slots.compactMap { slot -> Entry? in
            let app = running[slot.bundleID]
            guard let url = app?.bundleURL ?? appURL(slot.bundleID)
            else { return nil }
            return Entry(
                bundleID: slot.bundleID,
                name: app?.localizedName ?? FileManager.default.displayName(atPath: url.path),
                icon: icon(for: slot.bundleID, app: app, url: url),
                pinned: slot.pinned,
                running: slot.running,
                hidden: app?.isHidden ?? false
            )
        }
        if next != entries { entries = next }
        let others = CFPreferencesCopyAppValue("persistent-others" as CFString, Self.dockDomain) as? [Any] ?? []
        let nf = AppleDockPrefs.otherURLs(others).compactMap(DockFile.make)
        if nf != files { files = nf }
        // Fertig gestartet: nicht mehr huepfen.
        let started = launching.intersection(running.keys)
        if !started.isEmpty { launching.subtract(started) }
    }

    func runningApp(_ bundleID: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }

    /// Klick auf ein Symbol, mit den Modifikatoren von Apples Dock
    /// (`DockClickAction`). Der Zustand (laeuft, vorne, Fenster) geht in die
    /// reine Entscheidung `DockClick.actions`, hier wird nur ausgefuehrt.
    func click(_ entry: Entry, modifiers: NSEvent.ModifierFlags) {
        guard live else { return }
        perform(entry, command: modifiers.contains(.command), option: modifiers.contains(.option))
    }

    /// Baut den Zustand fuer `entry`, laesst `DockClick` entscheiden und
    /// fuehrt die Aktionen der Reihe nach aus.
    private func perform(_ entry: Entry, command: Bool, option: Bool) {
        let app = runningApp(entry.bundleID)
        let windows = app.map { DockWindows.list(pid: $0.processIdentifier) } ?? []
        let visible = windows.filter { !$0.minimized }
        // Nur nicht minimierte Fenster koennen "hier" sein: welche davon
        // gerade auf dem Bildschirm liegen, sagt der aktuelle Space
        // (`onScreenWindowIDs`), nicht die Bedienungshilfen-Liste - die
        // kennt keine Spaces.
        let onScreen = app.map { DockWindows.onScreenWindowIDs(pid: $0.processIdentifier) } ?? []
        let onActiveSpace = visible.filter { $0.windowID.map(onScreen.contains) ?? false }
        // Fenster auf anderen Schreibtischen kennt die Bedienungshilfen-Liste
        // nicht (sie zeigt nur den aktuellen), deshalb aus der Fensterliste des
        // Systems: alle minus die hiesigen minus die abgelegten.
        let minimizedIDs = Set(windows.filter(\.minimized).compactMap(\.windowID))
        let elsewhere = app.map {
            DockWindows.allWindowIDs(pid: $0.processIdentifier, requireSpace: !$0.isHidden)
                .subtracting(onScreen)
                .subtracting(minimizedIDs)
                .count
        } ?? 0
        let previous = NSWorkspace.shared.frontmostApplication
        let frontmost = app != nil && app?.processIdentifier == previous?.processIdentifier
        // Nur nachsehen, wenn es ueberhaupt zur Frage kommt (eigener
        // Bildschirm-Aufruf): schon vorne, mit mindestens einem Fenster hier.
        // Beim Klick auf die schon vordere App nur blaettern, wenn wirklich
        // etwas im Weg liegt, nicht bei mehreren frei nebeneinander
        // liegenden Fenstern.
        let coveredWindowID: CGWindowID? = (frontmost && !onActiveSpace.isEmpty)
            ? app.flatMap { DockWindows.coveredWindowID(pid: $0.processIdentifier) }
            : nil
        let state = DockClickState(
            running: app != nil,
            launching: launching.contains(entry.bundleID),
            frontmost: frontmost,
            hidden: app?.isHidden ?? false,
            windowsOnActiveSpace: onActiveSpace.count,
            windowsElsewhere: elsewhere,
            minimizedWindows: windows.count(where: \.minimized),
            hasCoveredWindow: coveredWindowID != nil,
            command: command,
            option: option
        )
        let actions = DockClick.actions(for: state)
        for action in actions {
            switch action {
            case .launch:
                open(entry)
            case .unhide:
                _ = app?.unhide()
            case .activate:
                app?.activate()
            case .raiseWindowElsewhere:
                // Nur ueber das Fenster selbst wechselt macOS den
                // Schreibtisch (gemessen 20.09.: `activate()` holt keines).
                // Ohne Remote-Fenster bleibt der alte Weg, besser als nichts.
                if let app, let window = windowElsewhere(of: app, onScreen: onScreen) {
                    DockWindows.raise(window, of: app)
                } else {
                    app?.activate()
                }
            case .raiseWindowOnActiveSpace:
                // Das vorderste hiesige Fenster: es bringt die App gleich
                // mit nach vorne, kein zusaetzliches `.activate` noetig.
                if let app, let window = onActiveSpace.first {
                    DockWindows.raise(window, of: app)
                }
            case .raiseCoveredWindow:
                if let app, let coveredWindowID, let window = windows.first(where: { $0.windowID == coveredWindowID }) {
                    DockWindows.raise(window, of: app)
                }
            case .unminimizeLast:
                // Keine Zeitstempel ueber die Bedienungshilfen: das
                // vorderste minimierte Fenster in der Liste steht dem
                // "zuletzt abgelegten" am naechsten (war vor dem Minimieren
                // vorne). `raise` holt es aus dem Dock, hebt es und bringt
                // die App mit - auch wenn es auf einem anderen Schreibtisch
                // abgelegt wurde.
                if let app, let last = windows.first(where: \.minimized) {
                    DockWindows.raise(last, of: app)
                }
            case .newWindow:
                if let app,
                   let command = DockAppCommands.commands(pid: app.processIdentifier)
                       .first(where: { $0.kind == .newItem }) {
                    DockAppCommands.press(command, of: app)
                }
            case .hidePrevious:
                if let previous, previous.bundleIdentifier != entry.bundleID, previous.bundleIdentifier != ownBundleID {
                    previous.hide()
                }
            case .reveal:
                reveal(entry)
            }
        }
    }

    /// Ein Fenster der App auf einem anderen Schreibtisch.
    /// `kAXWindowsAttribute` kennt nur den aktuellen, deshalb die Liste ueber
    /// alle Spaces (Remote-Token); was gerade auf dem Bildschirm liegt,
    /// faellt weg. Erst hier geholt, nicht schon fuer den Zustand: der
    /// Aufruf kostet Millisekunden und wird nur fuer diesen Fall gebraucht.
    private func windowElsewhere(of app: NSRunningApplication, onScreen: Set<CGWindowID>) -> DockWindows.Window? {
        DockWindows.list(pid: app.processIdentifier, allSpaces: true).first { window in
            !window.minimized && !(window.windowID.map(onScreen.contains) ?? false)
        }
    }

    /// Ist die App schon vorne und hat mehrere Fenster: das naechste nach
    /// vorne (`DockWindowCycle`). `false` = nichts gewechselt.
    private func cycleWindows(of entry: Entry) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return false }
        let isFront = front.bundleIdentifier == entry.bundleID
        // Fensterliste nur, wenn es ueberhaupt in Frage kommt (AX-Aufruf).
        let windows = isFront ? DockWindows.list(pid: front.processIdentifier).filter { !$0.minimized } : []
        guard let index = DockWindowCycle.indexToRaise(isFrontmost: isFront, visibleWindows: windows.count) else {
            return false
        }
        DockWindows.raise(windows[index], of: front)
        return true
    }

    /// Dateien auf das Symbol gezogen: mit dieser App oeffnen, wie im
    /// Apple-Dock. Startet sie dafuer, wenn noetig.
    func openFiles(_ urls: [URL], with entry: Entry) {
        let files = urls.filter(\.isFileURL)
        guard live, !files.isEmpty,
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID)
        else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(files, withApplicationAt: app, configuration: configuration) { [log] _, error in
            if let error {
                log.error("Dock: Dateien nicht geoeffnet: \((error as NSError).code, privacy: .public)")
            }
        }
    }

    /// Scrollen auf dem Symbol: laeuft die App, nach vorne bzw. - ist sie
    /// schon vorne - ihr naechstes Fenster. Nicht laufende Apps startet
    /// Scrollen nicht (versehentlich beim Vorbeiwischen).
    func scroll(_ entry: Entry) {
        guard live, runningApp(entry.bundleID) != nil else { return }
        if !cycleWindows(of: entry) { perform(entry, command: false, option: false) }
    }

    // MARK: Anheften, Entfernen, Verschieben (schreibt Apples Dock-Liste)

    /// In Apples Dock angeheftet - nicht nur oben als Dateimanager.
    func isPinnedInDock(_ entry: Entry) -> Bool {
        entry.pinned && entry.bundleID != fileManagerID
    }

    /// Der Dateimanager oben steht fest, wie Finder bei Apple.
    func canPin(_ entry: Entry) -> Bool {
        entry.bundleID != fileManagerID
    }

    func togglePin(_ entry: Entry) {
        guard live, canPin(entry) else { return }
        if isPinnedInDock(entry) {
            writeTiles { AppleDockPrefs.removing(entry.bundleID, from: $0) }
        } else {
            place(entry.bundleID, onto: nil)
        }
    }

    /// Symbol `source` auf `target` gezogen: nimmt dessen Platz ein (nach
    /// unten gezogen dahinter, nach oben davor - wie beim Umsortieren im
    /// Apple-Dock). Eine nur laufende App wird dabei angeheftet. Auf den
    /// Dateimanager oben: an den Anfang; auf eine nur laufende App oder
    /// `nil`: ans Ende der angehefteten.
    func place(_ source: String, onto target: String?) {
        guard live, source != fileManagerID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source)
        else { return }
        let ids = entries.map(\.bundleID)
        let position: AppleDockPrefs.Position
        if let target, target == fileManagerID {
            position = .start
        } else if let target, let entry = entries.first(where: { $0.bundleID == target }), isPinnedInDock(entry) {
            let from = ids.firstIndex(of: source) ?? ids.count
            let to = ids.firstIndex(of: target) ?? ids.count
            position = from < to ? .after(target) : .before(target)
        } else {
            position = .end
        }
        let label = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        writeTiles {
            AppleDockPrefs.placing(source, at: position, in: $0) {
                AppleDockPrefs.tile(bundleID: source, url: url, label: label, guid: Int.random(in: 1...Int(Int32.max)))
            }
        }
    }

    /// Aendert "persistent-apps" in Apples Dock-Einstellung ueber
    /// cfprefsd (nicht an der Datei vorbei, sonst saehe die Leiste den alten
    /// Stand). Der ausgeblendete Dock selbst liest die Liste erst beim
    /// naechsten Start (Anmelden) neu; bis dahin zaehlt die Leiste.
    private func writeTiles(_ change: ([Any]) -> [Any]) {
        CFPreferencesAppSynchronize(Self.dockDomain)
        let tiles = CFPreferencesCopyAppValue("persistent-apps" as CFString, Self.dockDomain) as? [Any] ?? []
        let next = change(tiles)
        CFPreferencesSetAppValue("persistent-apps" as CFString, next as NSArray as CFArray, Self.dockDomain)
        CFPreferencesAppSynchronize(Self.dockDomain)
        refresh()
    }

    /// "In <Dateimanager> zeigen": markiert, wenn der gewaehlte Dateimanager
    /// auch der Dateiviewer des Systems ist (NSFileViewer, nur gelesen);
    /// sonst oeffnet er den enthaltenden Ordner (`ProviderFileManager.reveal`).
    func reveal(_ entry: Entry) {
        guard live, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID) else { return }
        let viewer = UserDefaults.standard.string(forKey: "NSFileViewer")
        switch ProviderFileManager.reveal(fileManager: fileManagerID, systemFileViewer: viewer) {
        case .selectInFileViewer:
            Self.offMain { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        case .openFolder(let id):
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
                // Eben deinstalliert: lieber im Systemviewer als gar nicht.
                Self.offMain { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                return
            }
            let log = log
            Self.offMain {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                NSWorkspace.shared.open([url.deletingLastPathComponent()], withApplicationAt: app,
                                        configuration: configuration) { _, error in
                    if let error {
                        log.error("Dock: Ordner nicht gezeigt: \((error as NSError).code, privacy: .public)")
                    }
                }
            }
        }
    }

    private nonisolated static func offMain(_ work: @escaping @Sendable () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async(execute: work)
    }

    /// Fuer "In … zeigen" im Dock-Menue: der Dateimanager oben.
    var fileManagerName: String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: fileManagerID) else { return "Finder" }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    /// Wie ein Klick im Apple-Dock: laeuft sie, nach vorne (ohne Fenster
    /// macht die App ein neues auf), sonst starten - dann huepft das Symbol,
    /// bis sie da ist (hoechstens 15 s, falls der Start scheitert).
    private func open(_ entry: Entry) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID) else { return }
        if runningApp(entry.bundleID) == nil {
            launching.insert(entry.bundleID)
            let id = entry.bundleID
            Timer.once(after: 15, owner: self) { _ = $0.launching.remove(id) }
        }
        let log = log
        Self.offMain {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
                if let error {
                    log.error("Dock: Start fehlgeschlagen: \((error as NSError).code, privacy: .public)")
                }
            }
        }
    }

    private func activated(_ id: String?) {
        // Nexus holt den Launcher selbst nach vorne; dann gilt weiter die App davor.
        guard let id, id != ownBundleID, id != frontmost else { return }
        frontmost = id
        usage.record(id)
        if Date().timeIntervalSince(usageSaved) > 60 { saveUsage() }
    }

    private func saveUsage() {
        usageSaved = Date()
        if let d = try? JSONEncoder().encode(usage) { try? ShellFiles.write(d, to: ShellFiles.live.dockUsage) }
    }

    func readTrash() {
        guard live else { return }
        let f = DockTrash.full()
        if f != trashFull { trashFull = f }
    }

    private func category(_ id: String) -> String? {
        if let c = cats[id] { return c }
        let c = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            .flatMap { Bundle(url: $0)?.infoDictionary?["LSApplicationCategoryType"] as? String }
        cats[id] = c
        return c
    }

    func items(_ list: [Entry], smart: Bool) -> [DockItem] {
        let slots = list.map { DockSlot(bundleID: $0.bundleID, pinned: $0.pinned, running: $0.running) }
        guard smart else { return slots.map(DockItem.app) }
        let ids = Set(list.map(\.bundleID))
        let now = Date()
        return DockClustering.items(
            slots, fixed: [fileManagerID],
            weight: { [usage] in usage.weight($0, at: now) },
            kind: { [unowned self] in DockCategory.kind(bundleID: $0, category: self.category($0)) },
            partner: { [usage] in usage.partner($0, among: ids) }
        )
    }

    func entry(_ id: String) -> Entry? { entries.first { $0.bundleID == id } }

    func stack(_ g: DockGroup) -> DockStack {
        DockStack(id: g.id, title: g.title, items: g.members.compactMap { m in
            entry(m.bundleID).map { DockStackItem(id: $0.bundleID, name: $0.name, icon: $0.icon, running: $0.running, kind: .app($0)) }
        })
    }

    func stack(_ f: DockFile) -> DockStack {
        DockStack(id: f.id, title: f.name, items: f.contents())
    }

    func open(_ url: URL) {
        guard live else { return }
        NSWorkspace.shared.open(url)
    }

    func pinFiles(_ urls: [URL]) {
        guard live else { return }
        CFPreferencesAppSynchronize(Self.dockDomain)
        var tiles = CFPreferencesCopyAppValue("persistent-others" as CFString, Self.dockDomain) as? [Any] ?? []
        let have = Set(AppleDockPrefs.otherURLs(tiles).map(\.standardizedFileURL.path))
        for u in urls where u.isFileURL && !have.contains(u.standardizedFileURL.path) {
            var dir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) else { continue }
            let folder = dir.boolValue && u.pathExtension != "app"
            if u.pathExtension == "app", let id = Bundle(url: u)?.bundleIdentifier {
                place(id, onto: nil)
                continue
            }
            tiles.append(AppleDockPrefs.otherTile(url: u, label: FileManager.default.displayName(atPath: u.path), folder: folder, guid: Int.random(in: 1...Int(Int32.max))))
        }
        CFPreferencesSetAppValue("persistent-others" as CFString, tiles as NSArray as CFArray, Self.dockDomain)
        CFPreferencesAppSynchronize(Self.dockDomain)
        refresh()
    }

    func unpin(_ f: DockFile) {
        guard live else { return }
        CFPreferencesAppSynchronize(Self.dockDomain)
        let tiles = CFPreferencesCopyAppValue("persistent-others" as CFString, Self.dockDomain) as? [Any] ?? []
        CFPreferencesSetAppValue("persistent-others" as CFString, AppleDockPrefs.removingOther(f.url, from: tiles) as NSArray as CFArray, Self.dockDomain)
        CFPreferencesAppSynchronize(Self.dockDomain)
        refresh()
    }

    func move(_ urls: [URL], into folder: URL) {
        guard live else { return }
        for u in urls where u.isFileURL {
            let dest = folder.appendingPathComponent(u.lastPathComponent)
            guard u.standardizedFileURL != dest.standardizedFileURL, !FileManager.default.fileExists(atPath: dest.path) else { continue }
            do { try FileManager.default.moveItem(at: u, to: dest) } catch { log.error("Dock: verschieben fehlgeschlagen") }
        }
    }

    func trash(_ urls: [URL]) {
        guard live else { return }
        DockTrash.recycle(urls.filter(\.isFileURL)) { [weak self] in self?.readTrash() }
    }

    func dropOnTrash(_ id: String) {
        guard live else { return }
        if id.hasPrefix("f:"), let f = files.first(where: { $0.id == id }) {
            unpin(f)
        } else if let e = entry(id), isPinnedInDock(e) {
            togglePin(e)
        }
    }

    private func icon(for id: String, app: NSRunningApplication?, url: URL) -> NSImage {
        if let cached = icons[id] { return cached }
        // Der Dateimanager oben steht fuer "den Dateimanager" und sieht
        // deshalb aus wie ein gewoehnlicher Ordner - welche App es auch ist,
        // ausser Finder mit seinem eigenen Gesicht. Nur hier in der Leiste,
        // die App selbst bleibt unangetastet (sonst bricht ihre Signatur und
        // das Selbst-Update).
        let icon = id == fileManagerID && id != AppleDockPrefs.finder
            ? DockIconArt.folder
            : app?.icon ?? NSWorkspace.shared.icon(forFile: url.path)
        icons[id] = icon
        return icon
    }
}

/// Eigenes Ordner-Symbol fuer den Dateimanager im Stil seiner App-Symbole.
///
/// Er hat den Symbolstil "Clear" (hell): macOS rendert App-Symbole dann als
/// graue Glas-Kachel mit hellem Motiv. Das allgemeine Ordner-Symbol
/// (`icon(for: .folder)`) bekommt diesen Stil nicht und war gelb - "passt 0 %
/// zu den restlichen" (14.09.). Deshalb nachgebaut: Werte aus der Bildprobe
/// der echten Symbole gemessen (Kachel Grau 0,62 oben bis 0,57 unten, Motiv
/// fast weiss), Kachel wie Apples App-Symbole 82 % der Flaeche mit 22,5 %
/// Eckenradius. Vektor, also in jeder Aufloesung scharf.
@MainActor
enum DockIconArt {
    static let folder: NSImage = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
        let side = rect.width * 0.82
        let tile = NSRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        let shape = NSBezierPath(roundedRect: tile, xRadius: side * 0.225, yRadius: side * 0.225)
        NSGradient(starting: NSColor(white: 0.62, alpha: 1), ending: NSColor(white: 0.55, alpha: 1))?
            .draw(in: shape, angle: -90)
        // Feine helle Kante wie das Glas der echten Kacheln.
        NSColor(white: 1, alpha: 0.18).setStroke()
        shape.lineWidth = rect.width * 0.012
        shape.stroke()

        let config = NSImage.SymbolConfiguration(pointSize: side * 0.46, weight: .medium)
            .applying(.init(paletteColors: [NSColor(white: 0.97, alpha: 1)]))
        if let glyph = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let size = glyph.size
            glyph.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                  width: size.width, height: size.height))
        }
        return true
    }
}

/// Die Symbole untereinander, mittig zwischen Spaces und Uhr. Passen nicht
/// alle, laesst sich die Spalte scrollen (ohne Balken, wie das Apple-Dock
/// stattdessen verkleinern wuerde - bei 44 pt Breite waere das zu klein).
///
/// Nexus > Leiste > Dock: nur angeheftete zeigen, Symbolgroesse. Das filtert
/// nur die Ansicht - das Modell liest weiter alles.
struct SidebarDock: View {
    let model: SidebarDockModel
    var options = BarDockOptions()
    /// Vorschau in Nexus: kein Hover, kein Klick, kein Menue, kein Ziehen -
    /// dort soll nichts eine echte App starten, beenden oder anheften.
    @Environment(\.barPreview) private var preview
    @Environment(\.shellStyle) private var dockStyle
    @Environment(\.barSide) private var side
    @Environment(\.barNotch) private var notch
    /// Linke Kante der Reihe in der Leiste, fuer die Lage der Notch darin.
    @State private var rowX: CGFloat = 0

    private var entries: [SidebarDockModel.Entry] {
        options.showRunning ? model.entries : model.entries.filter(\.pinned)
    }

    var body: some View {
        let flat = side.isHorizontal
        let axis: Axis.Set = flat ? .horizontal : .vertical
        ViewThatFits(in: axis) {
            column
            ScrollView(axis, showsIndicators: false) {
                column.padding(flat ? .horizontal : .vertical, 8)
            }
            // An beiden Enden weich ausblenden statt hart abschneiden
            // (Apple: Scroll-Kante statt Trennlinie).
            .mask {
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                            .init(color: .black, location: 0.96), .init(color: .clear, location: 1)],
                    startPoint: flat ? .leading : .top, endPoint: flat ? .trailing : .bottom
                )
            }
        }
        .frame(maxWidth: flat ? .infinity : nil, maxHeight: flat ? nil : .infinity)
        .animation(SidebarMotion.spatial, value: entries.map(\.id))
    }

    private var column: some View {
        let entries = entries
        let items = model.items(entries, smart: options.smartGroups)
        let split = items.firstIndex { item in
            switch item {
            case .app(let s): !s.pinned
            case .group(let g): !g.members.contains(where: \.pinned)
            }
        }
        let size = dockStyle.dockIconSize(CGFloat(options.iconSize.points))
        let gap = notch.map { ($0.lowerBound - rowX)...($0.upperBound - rowX) }
        let layout = gap != nil && side.isHorizontal
            ? AnyLayout(NotchRow(spacing: dockStyle.dockSpacing(4), gap: gap))
            : side.isHorizontal ? AnyLayout(HStackLayout(spacing: dockStyle.dockSpacing(4)))
            : AnyLayout(VStackLayout(spacing: dockStyle.dockSpacing(4)))
        return layout {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index == split, index > 0 { divider }
                switch item {
                case .app(let s):
                    if let entry = model.entry(s.bundleID) { appItem(entry, size: size) }
                case .group(let g):
                    groupItem(g, size: size)
                }
            }
            if !preview {
                divider
                ForEach(model.files) { f in DockFileItem(file: f, model: model, size: size) }
                DockTrashItem(model: model, size: size)
            }
        }
        .background { if !preview { DockDropZone { model.pinFiles($0) } } }
        .onAppear { if let popout { model.wire(popout) } }
        .frame(maxWidth: side.isHorizontal && notch == nil ? nil : .infinity,
               maxHeight: side.isHorizontal ? .infinity : nil)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { rowX = $0 }
    }

    @Environment(StatusPopoutModel.self) private var popout: StatusPopoutModel?

    private var divider: some View {
        Capsule()
            .fill(Color.primary.opacity(0.18))
            .frame(width: side.isHorizontal ? 2 : 20, height: side.isHorizontal ? 20 : 2)
            .padding(side.isHorizontal ? .horizontal : .vertical, 3)
    }

    private func appItem(_ entry: SidebarDockModel.Entry, size: CGFloat) -> some View {
        SidebarDockItem(
            entry: entry,
            iconSize: size,
            interactive: !preview,
            active: entry.bundleID == model.frontmost,
            launching: model.launching.contains(entry.bundleID),
            badge: options.badges ? model.badges[entry.bundleID] : nil,
            onClick: { model.click(entry, modifiers: $0) },
            onMenu: { DockMenu.show(for: entry, model: model, at: $0) },
            onScroll: { model.scroll(entry) },
            onDropFiles: { model.openFiles($0, with: entry) },
            onDropApp: { model.place($0, onto: entry.bundleID) },
            onHover: { inside, frame in
                guard options.windowPreviews, let popout else { return }
                if inside {
                    guard entry.running, let st = model.windowStack(entry) else { return }
                    popout.onStackHover(st, frame, true)
                    model.thumbnails(st) { s in
                        DockStack.shots = s
                        if popout.stack?.id == s.id { popout.setStack(s) }
                    }
                } else {
                    popout.onStackHover(DockStack(id: "w:" + entry.bundleID, title: "", items: [], windows: true), frame, false)
                }
            }
        )
    }

    private func groupItem(_ g: DockGroup, size: CGFloat) -> some View {
        let icons = g.members.prefix(4).compactMap { model.entry($0.bundleID)?.icon }
        let running = g.members.contains(where: \.running)
        return DockStackButton(id: g.id, help: "\(g.title) (\(g.members.count))", image: icons.first ?? NSImage(),
                               make: { model.stack(g) }) {
            DockGroupFace(icons: icons, size: size)
        }
        .overlay(alignment: side.outer) {
            if running {
                Circle().fill(dockStyle.paint(.dockIndicator, or: Color.primary.opacity(0.65))).frame(width: 4, height: 4)
                    .offset(side.outward(5))
            }
        }
        .allowsHitTesting(!preview)
    }
}

/// Ein App-Symbol: laufend mit Punkt am linken Rand (die Aussenseite, wie
/// beim Apple-Dock am Bildschirmrand), im Vordergrund leicht hinterlegt,
/// beim Ueberfahren wie die anderen Symbole der Leiste, gedrueckt dunkler.
/// Maus-Logik (Klick, Halten, Rechtsklick) in `DockMouseCatcher`.
private struct SidebarDockItem: View {
    let entry: SidebarDockModel.Entry
    /// Kantenlaenge des Symbols (Nexus); der Knopf bleibt 32 x 32.
    let iconSize: CGFloat
    /// Aus: nur Bild, ohne Maus-Ansichten (Vorschau in Nexus).
    let interactive: Bool
    let active: Bool
    let launching: Bool
    let badge: String?
    let onClick: (NSEvent.ModifierFlags) -> Void
    let onMenu: (NSView) -> Void
    let onScroll: () -> Void
    let onDropFiles: ([URL]) -> Void
    let onDropApp: (String) -> Void
    var onHover: (Bool, CGRect) -> Void = { _, _ in }
    @State private var hovering = false
    @State private var frame: CGRect = .zero
    @State private var pressed = false
    /// Dateien werden gerade darueber gezogen: wie im Apple-Dock hervorheben.
    @State private var dropTarget = false
    @Environment(\.shellStyle) private var style
    @Environment(\.barSide) private var side

    var body: some View {
        Image(nsImage: entry.icon)
            .resizable()
            .interpolation(.high)
            .frame(width: iconSize, height: iconSize)
            .brightness(pressed || dropTarget ? -0.25 : 0)
            .opacity(entry.hidden ? 0.5 : 1)
            .modifier(DockBounce(active: launching, side: side))
            .frame(width: 32, height: 32)
            .background(Color.primary.opacity(hovering || dropTarget ? 0.14 : active ? 0.10 : 0), in: .rect(cornerRadius: 9))
            // Zaehler wie in Apples Dock: rote Kapsel oben rechts.
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 9, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 15, minHeight: 15)
                        .background(style.danger, in: .capsule)
                        .fixedSize()
                        .offset(x: 5, y: -3)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.18), value: badge)
            .overlay(alignment: side.outer) {
                if entry.running {
                    Circle()
                        // Mit Theme: `--apollo-dock-indicator-color`.
                        .fill(style.paint(.dockIndicator, or: Color.primary.opacity(0.65)))
                        .frame(width: 4, height: 4)
                        .offset(side.outward(5))
                }
            }
            .overlay {
                if interactive {
                    DockMouseCatcher(
                        bundleID: entry.bundleID, dragImage: entry.icon,
                        onClick: onClick, onMenu: onMenu, onPress: { pressed = $0 },
                        onScroll: onScroll, onDropFiles: onDropFiles, onDropApp: onDropApp,
                        onDropTarget: { dropTarget = $0 }
                    )
                }
            }
            // Nicht `onHover`: die Leiste gehoert einer nie aktiven App.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .background {
                if interactive {
                    HoverTracker { inside in
                        hovering = inside
                        onHover(inside, frame)
                    }
                }
            }
            .animation(.easeOut(duration: 0.12), value: hovering)
            .animation(.easeOut(duration: 0.15), value: active)
            .help(entry.name)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.running ? String(localized: "\(entry.name), running") : entry.name)
            .accessibilityAddTraits(.isButton)
    }
}

/// Huepfen beim Start wie im Apple-Dock - dort weg vom Bildschirmrand, hier
/// also nach rechts. Nur solange gestartet wird: der Phasen-Animator laeuft
/// sonst dauernd und kostet Rechenzeit. Hoch abbremsend, runter wie fallend.
private struct DockBounce: ViewModifier {
    let active: Bool
    let side: BarSide

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([0.0, 10.0]) { view, offset in
                view.offset(side.outward(-offset))
            } animation: { offset in
                offset > 0 ? .easeOut(duration: 0.22) : .easeIn(duration: 0.22)
            }
        } else {
            content
        }
    }
}

extension BarSide {
    /// Kante einer Ansicht, die zum Bildschirmrand zeigt.
    var outer: Alignment {
        switch self {
        case .left: .leading
        case .right: .trailing
        case .top: .top
        case .bottom: .bottom
        }
    }

    /// Versatz um `d` zum Bildschirmrand hin (negativ: weg davon).
    func outward(_ d: CGFloat) -> CGSize {
        switch self {
        case .left: CGSize(width: -d, height: 0)
        case .right: CGSize(width: d, height: 0)
        case .top: CGSize(width: 0, height: -d)
        case .bottom: CGSize(width: 0, height: d)
        }
    }
}

/// Reihe des Docks bei Leiste oben ueber der Menueleiste: mittig, aber nie
/// unter der Notch (`gap`, x ab Anfang der Reihe). Rechnung in `NotchGap.row`.
struct NotchRow: Layout {
    var spacing: CGFloat
    var gap: ClosedRange<CGFloat>?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let total = sizes.map(\.width).reduce(0, +) + CGFloat(max(sizes.count - 1, 0)) * spacing
            + (gap.map { $0.upperBound - $0.lowerBound } ?? 0)
        return CGSize(width: proposal.width ?? total, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let xs = NotchGap.row(widths: sizes.map { Double($0.width) }, spacing: Double(spacing),
                              lo: Double(bounds.minX), hi: Double(bounds.maxX),
                              gap: gap.map { Double(bounds.minX + $0.lowerBound)...Double(bounds.minX + $0.upperBound) })
        for (i, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: CGFloat(xs[i]), y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(sizes[i]))
        }
    }
}
