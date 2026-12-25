import AppKit
import ApolloShellCore
import os
import SwiftUI

/// Verwalter der Leisten: eine Leiste je Bildschirm.
///
/// Welche Bildschirme eine bekommen, sagt Nexus > Leiste (Alle, nur
/// Hauptbildschirm, ein einzelner); die Rechnung dazu steht in
/// ApolloShellCore/ScreenSelection und ist dort getestet.
///
/// Die Modelle (Dock, Uhr, Spaces, CPU, Wetter, Status) werden hier EINMAL
/// gebaut und an alle Leisten weitergereicht. Sie lesen systemweite Werte -
/// je Bildschirm eigene waeren dieselbe Messung mehrfach und damit mehrfache
/// Last. Eigen je Leiste ist nur, was zum Fenster gehoert: das Panel und sein
/// Statuspopout.
///
/// Platz halten wie der Dock macht die Fensterwache (WindowGuard.swift):
/// macOS hat dafuer keine Schnittstelle, sie schiebt Fenster per
/// Bedienungshilfen aus dem Streifen; ohne Freigabe laufen maximierte
/// Fenster darunter durch. Steht auf einem Bildschirm eine Vollbild-App
/// (`FullscreenMonitor`), tritt die Leiste dieses Bildschirms ab.
@MainActor
final class Sidebar {
    /// Breite der Leiste. Mit Theme entscheidet `--apollo-bar-width`.
    ///
    /// Die Breite steckt nicht nur in der Ansicht, sondern auch im Fenster
    /// und im Streifen, den die Fensterwache freihaelt - deshalb hier an
    /// einer Stelle. Aendert sie sich (anderes Theme, Hell/Dunkel), zieht
    /// `widthChanged()` Fenster und Fensterwache sofort nach.
    static var width: CGFloat {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return ThemeStore.shared?.style(dark: dark).barWidth(44) ?? 44
    }

    static var radius: CGFloat {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return ThemeStore.shared?.style(dark: dark).barRadius(0) ?? 0
    }

    struct Join: Equatable {
        var display: CGDirectDisplayID
        var rect: NSRect
        var margin: CGFloat
    }

    static private(set) var joins: [ObjectIdentifier: Join] = [:]
    private static var onJoins: (Animation?) -> Void = { _ in }

    static func join(_ id: ObjectIdentifier, _ j: Join?, animation: Animation?) {
        guard joins[id] != j else { return }
        joins[id] = j
        onJoins(animation)
    }

    /// Kante der Leisten, fuer Menues, die neben einem Symbol aufgehen.
    static private(set) var side: BarSide = .left
    /// Bildschirme mit einer Leiste am rechten Rand. Kantenfenster, die dort
    /// rechts saessen (Utilities, OSD, Sitzungsmenue, Kurzmeldungen), gehen
    /// auf die linke Seite.
    static private(set) var rightScreens: Set<CGDirectDisplayID> = []
    /// Streifen der Leiste je Bildschirm (Bildschirmkoordinaten, ohne Popout
    /// und ohne Glas ueber dem Rand). Kantenfenster an derselben Kante
    /// kommen dort aus der Leiste statt aus dem Bildschirmrand.
    static private(set) var strips: [CGDirectDisplayID: NSRect] = [:]

    /// Die Streifen haben sich geaendert: Desktop-Uhr und Lyrics, die einer
    /// Leiste unten oder oben ausweichen, neu legen.
    static let stripsChanged = Notification.Name("ApolloShell.barStripsChanged")

    /// Innere Kante der Leiste, wenn sie auf `screen` an `edge` steht.
    static func innerEdge(_ edge: BarSide, on screen: CGDirectDisplayID) -> CGFloat? {
        guard side == edge, let r = strips[screen] else { return nil }
        switch edge {
        case .left: return r.maxX
        case .right: return r.minX
        case .top: return r.minY
        case .bottom: return r.maxY
        }
    }

    private let settings: ShellSettingsStore
    private let log = Logger(category: "sidebar")

    /// Klick auf das Ausschalt-Symbol unten (oeffnet das Sitzungsmenue).
    var onPower: () -> Void = {}
    /// Klick auf das Dashboard-Symbol oben.
    var onDashboard: () -> Void = {}
    /// Klick auf das Utilities-Symbol ueber der Statuskapsel.
    var onUtilities: () -> Void = {}
    /// Klick auf Medien, Wetter, CPU oder Akku: Dashboard beim passenden Reiter.
    var onDashboardTab: (DashboardTab) -> Void = { _ in }
    /// Nach jedem Umbau: auf diesen Bildschirmen steht jetzt eine Leiste.
    /// Die Fensterwache haelt dort den Streifen frei.
    var onScreensChange: ([ScreenInfo]) -> Void = { _ in }

    /// Geteilte Modelle - einmal fuer alle Leisten.
    /// CPU und Wetter messen bzw. rufen nur ab, solange mindestens eine
    /// Leiste zu sehen ist.
    private let cpu = BarCPUModel()
    var perfRecorder: PerfRecorder { cpu.recorder }
    private let weather: BarWeatherFeed
    /// WLAN, Bluetooth, Akku fuer die Statuskapsel.
    private let status = StatusModel()
    /// Spaces, Dock und Uhr fuer die Mitte der Leiste.
    private let spaces = SpacesModel()
    private let dock: SidebarDockModel
    private let clock = SidebarClockModel()

    /// Eine Leiste je Bildschirm, nach Display-Kennung.
    private var slots = ScreenSlots<SidebarScreen>()
    private var bars: [CGDirectDisplayID: SidebarScreen] { slots.items }
    /// Bildschirme, auf denen gerade eine Vollbild-App steht.
    private var fullscreenScreens: Set<CGDirectDisplayID> = []
    private var context: BarModuleContext!
    private var choiceObservation: Task<Void, Never>?
    private var placementObservation: Task<Void, Never>?
    private var widthObservation: Task<Void, Never>?
    private var appearanceObservation: NSKeyValueObservation?
    private var featureObservation: Task<Void, Never>?
    /// Breite beim letzten Vermessen der Fenster.
    private var laidOutWidth: CGFloat = 0

    /// `settings`: welche Bausteine in welcher Reihenfolge und auf welchen
    /// Bildschirmen (Nexus > Leiste). SwiftUI beobachtet sie und baut die
    /// Leisten bei jeder Aenderung sofort um.
    init(settings: ShellSettingsStore) {
        self.settings = settings
        // Der Dateimanager oben kommt aus den Einstellungen (Nexus > Anbieter).
        dock = SidebarDockModel(settings: settings)
        // Wetteranbieter ebenfalls aus den Einstellungen, wie im Dashboard.
        weather = BarWeatherFeed(settings: settings)
        context = BarModuleContext(
            status: status, spaces: spaces, dock: dock, clock: clock, cpu: cpu, weather: weather,
            onDashboard: { [weak self] in self?.onDashboard() },
            onDashboardTab: { [weak self] in self?.onDashboardTab($0) },
            onUtilities: { [weak self] in self?.onUtilities() },
            onPower: { [weak self] in self?.onPower() },
            onSelectSpace: { [spaces] in spaces.switchTo($0) },
            onOpenApp: { BarApps.open($0) }
        )

        rebuild()
        observeSystemChanges()
        let bar = settings.settings.bar
        Sidebar.onJoins = { [weak self] a in
            guard let self else { return }
            for bar in self.bars.values { bar.refreshCorners(a) }
        }
        // Der Stand beim ersten Aufbau gilt als gesehen; danach jede
        // Aenderung der Bildschirm-Einstellung aus Nexus.
        choiceObservation = Task { [weak self, settings] in
            for await _ in Observations({ settings.settings.bar.screens }).distinct(after: bar.screens) {
                self?.rebuild()
            }
        }
        // Andere Kante oder Fensterwache an/aus: Popouts zu (ihre Buehne
        // haengt an der Kante), neu vermessen und die Wache benachrichtigen.
        placementObservation = Task { [weak self, settings] in
            for await _ in Observations({ (settings.settings.bar.side, settings.settings.bar.keepWindowsClear,
                                                   settings.settings.bar.overMenuBar) })
                .distinct(after: (bar.side, bar.keepWindowsClear, bar.overMenuBar), by: ==) {
                guard let self else { return }
                if Sidebar.side != settings.settings.bar.side {
                    for bar in self.bars.values { bar.closePopout() }
                }
                self.rebuild()
            }
        }
        featureObservation = Task { [weak self, settings] in
            for await f in Observations({ settings.settings.features }).distinct() {
                guard let self else { return }
                if f.bar != self.shown { self.rebuild() }
            }
        }
        // Die Breite haengt am Theme (beobachtbar) und an Hell/Dunkel (nicht
        // beobachtbar, deshalb per KVO).
        widthObservation = Task { [weak self] in
            for await _ in Observations({ Sidebar.width }) {
                self?.widthChanged()
            }
        }
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.widthChanged() }
        }
    }

    /// Neue Leistenbreite: Fenster neu vermessen und die Fensterwache den
    /// Streifen anpassen lassen. Ein offenes Popout geht zu - seine Buehne
    /// haengt an der alten Breite.
    private func widthChanged() {
        guard Sidebar.width != laidOutWidth else { return }
        for bar in bars.values { bar.closePopout() }
        rebuild()
    }

    /// Auf welchen Bildschirmen gerade eine Leiste steht.
    var screens: [ScreenInfo] {
        bars.values.map(\.info)
    }

    /// Von `FullscreenMonitor`: auf diesen Bildschirmen steht eine
    /// Vollbild-App. Nur deren Leiste tritt ab, die anderen bleiben stehen.
    /// Nach Display-Kennung, nicht nach Schluessel: zwei baugleiche
    /// Bildschirme haben denselben Schluessel.
    func setFullscreenScreens(_ ids: Set<CGDirectDisplayID>) {
        guard ids != fullscreenScreens else { return }
        fullscreenScreens = ids
        for (id, bar) in bars {
            bar.setHiddenForFullscreen(ids.contains(id))
        }
        refreshStrips()
        updateModelDemand()
    }

    var reserved: [CGDirectDisplayID: ReservedInsets] {
        let frames = Dictionary(ShellScreens.current().map { ($0.displayID, $0.frame) }) { a, _ in a }
        return bars.reduce(into: [:]) { r, b in
            guard let f = frames[b.key] else { return }
            r[b.key] = ReservedInsets(strip: b.value.strip, in: f, side: settings.settings.bar.side)
        }
    }

    private func refreshStrips() {
        let s = bars.filter { !$0.value.isHiddenForFullscreen }.mapValues(\.strip)
        guard s != Sidebar.strips else { return }
        Sidebar.strips = s
        NotificationCenter.default.post(name: Sidebar.stripsChanged, object: nil)
    }

    /// Unsichtbar braucht niemand CPU-Werte oder Wetter: die geteilten
    /// Modelle ruhen, sobald keine Leiste mehr zu sehen ist.
    private func updateModelDemand() {
        let anyVisible = bars.values.contains { !$0.isHiddenForFullscreen }
        cpu.paused = !anyVisible
        weather.paused = !anyVisible
        SensorModel.shared.paused = !anyVisible
        dock.badgesPaused = !anyVisible
    }

    // MARK: - Leisten verteilen

    /// Leisten anlegen, vermessen und wieder abraeumen, so wie es die
    /// Einstellung und die angeschlossenen Bildschirme gerade verlangen.
    ///
    /// Ohne Bildschirme (Kabel mitten im Umstecken, `NSScreen.screens` leer)
    /// bleibt alles stehen, statt alles abzureissen und gleich wieder
    /// aufzubauen. Kommen sie zurueck, meldet sich
    /// didChangeScreenParametersNotification und es geht hier weiter.
    func arrive() {
        guard shown else { return }
        for (i, b) in bars.values.enumerated() { b.arrive(after: 0.25 + Double(i) * 0.08) }
    }

    private var shown = true
    private var built: [ScreenFootprint]?

    private static func footprints() -> [ScreenFootprint] {
        ShellScreens.current().map {
            ScreenFootprint(display: $0.displayID, frame: $0.frame, visibleFrame: $0.visibleFrame, info: $0.info)
        }
    }

    private func systemChanged() {
        guard shown else { return }
        if ScreenFootprint.needsRebuild(built: built, now: Self.footprints()) {
            rebuild()
        } else {
            for bar in bars.values { bar.restore() }
        }
    }

    private func rebuild() {
        let settings = settings
        let context = context!
        shown = settings.settings.features.bar
        guard shown else {
            built = nil
            slots.removeAll { $0.tearDown() }
            updateModelDemand()
            Sidebar.rightScreens = []
            Sidebar.strips = [:]
            NotificationCenter.default.post(name: Sidebar.stripsChanged, object: nil)
            log.notice("Leiste aus")
            onScreensChange([])
            return
        }
        let placed = slots.distribute(
            on: settings.settings.bar.screens,
            make: { screen in
                let bar = SidebarScreen(screen: screen, settings: settings, context: context)
                bar.onPopoutOpen = { [weak self] id in self?.closePopouts(except: id) }
                return bar
            },
            update: { bar, screen in
                bar.update(screen: screen)
                bar.setHiddenForFullscreen(fullscreenScreens.contains(screen.displayID))
            },
            // Bildschirm weg oder abgewaehlt. Das schliesst auch ein Popout,
            // das dort noch offen stand.
            remove: { $0.tearDown() }
        )
        guard let placed else {
            log.notice("kein Bildschirm, die Leisten bleiben stehen")
            return
        }

        built = Self.footprints()
        updateModelDemand()
        laidOutWidth = Sidebar.width
        Sidebar.side = settings.settings.bar.side
        Sidebar.rightScreens = Sidebar.side == .right ? Set(bars.keys) : []
        refreshStrips()
        log.notice("Leisten auf \(placed.count, privacy: .public) Bildschirm(en)")
        onScreensChange(placed.map(\.info))
    }

    /// Es ist immer nur ein Statuspopout offen: geht eines auf, schliesst
    /// das einer anderen Leiste.
    private func closePopouts(except id: ObjectIdentifier) {
        for bar in bars.values where ObjectIdentifier(bar) != id {
            bar.closePopout()
        }
    }

    /// Aufloesung oder Bildschirme geaendert: neu verteilen und vermessen.
    /// Aufwachen (ganzer Rechner oder nur die Bildschirme), Space-Wechsel:
    /// nur dann neu verteilen, wenn sich die Bildschirme seit dem letzten
    /// Aufbau geaendert haben; sonst nur eine verschobene oder verlorene
    /// Leiste an ihren Platz und nach vorne holen.
    ///
    /// Das Einschlafen der Bildschirme braucht keinen eigenen Beobachter:
    /// solange sie dunkel sind, gibt es nichts zu tun, und das Aufwachen
    /// deckt `screensDidWakeNotification` ab.
    ///
    /// Die Beobachter werden nie entfernt: der Verwalter lebt so lange wie
    /// der Prozess (AppDelegate haelt ihn), und die Bloecke halten ihn nur
    /// schwach.
    private func observeSystemChanges() {
        ShellScreens.onChange { [weak self] in
            guard let self else { return }
            // Neue Aufloesung oder Anordnung: Lage und Hoehe eines offenen
            // Popouts stimmen nicht mehr.
            for bar in self.bars.values { bar.closePopout() }
            self.rebuild()
        }

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemChanged() }
            }
        }
    }
}
