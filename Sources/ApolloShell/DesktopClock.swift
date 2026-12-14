import AppKit
import ApolloShellCore
import SwiftUI

/// Schreibtisch-Uhr: liegt hinter allen Fenstern auf dem Schreibtisch, unten
/// rechts (Caelestias Standardposition) mit 32 pt Abstand, ueber dem Dock.
/// Klicks gehen durch sie hindurch.
///
/// Auf jedem Bildschirm, der auch eine Leiste hat (Nexus > Leiste,
/// "Screens") - eine Uhr auf einem Bildschirm ohne Leiste waere ein
/// einzelnes schwebendes Stueck Shell.
///
/// Nexus > Schreibtisch schaltet sie ein und aus, sofort: `Observations`
/// meldet jede Aenderung der Einstellung. Aus heisst Fenster weg UND Timer
/// aus - eine unsichtbare Uhr soll nicht jede Minute neu rechnen. Die Uhrzeit
/// selbst ist ein geteiltes Modell mit einem Timer fuer alle Bildschirme.
@MainActor
final class DesktopClock {
    /// Caelestia: Tokens.padding.extraLargeIncreased.
    private static let margin: CGFloat = 32

    private let model = DesktopClockModel()
    private let settings: ShellSettingsStore
    /// Ein Fenster je Bildschirm, nach Display-Kennung.
    private var slots = ScreenSlots<DesktopClockWindow>()
    private var timer: Timer?
    private var enabled = false
    private var observation: Task<Void, Never>?
    private var choiceObservation: Task<Void, Never>?
    private var styleObservation: Task<Void, Never>?

    init(settings: ShellSettingsStore) {
        self.settings = settings
        setEnabled(settings.settings.showsDesktopClock)
        observeSystemChanges()
        // Liefert zuerst den aktuellen Wert, danach jede Aenderung. Die
        // Schleifen leben so lange wie die App (AppDelegate haelt die Uhr).
        observation = Task { [weak self, settings] in
            for await on in Observations({ settings.settings.showsDesktopClock }).distinct() {
                self?.setEnabled(on)
            }
        }
        // Die Uhr folgt der Bildschirm-Einstellung der Leiste und weicht ihr
        // auf die andere Seite aus.
        choiceObservation = Task { [weak self, settings] in
            for await _ in Observations({ (settings.settings.bar.screens, settings.settings.bar.side) }).distinct(by: ==) {
                self?.rebuild()
            }
        }
        styleObservation = Task { [weak self, settings] in
            for await (b, r) in Observations({ (settings.settings.background, settings.settings.region) }).distinct(by: ==) {
                guard let self else { return }
                self.model.scale = b.clockSize
                self.model.date = b.clockDate
                self.model.twelve = r.twelveHour()
                self.model.format = b.clockFormat
                self.relayout()
            }
        }
        NotificationCenter.default.addObserver(forName: Sidebar.stripsChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    private func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on {
            rebuild()
            scheduleTick()
        } else {
            timer?.invalidate()
            timer = nil
            slots.removeAll { $0.tearDown() }
        }
    }

    /// Uhren anlegen, vermessen und abraeumen, so wie es die Einstellung und
    /// die angeschlossenen Bildschirme verlangen. Ohne Bildschirme bleibt
    /// alles stehen (Kabel mitten im Umstecken).
    private func rebuild() {
        guard enabled else { return }
        let model = model
        slots.distribute(
            on: settings.settings.bar.screens,
            make: { _ in DesktopClockWindow(model: model) },
            update: { window, screen in
                window.layout(on: screen, margin: Self.margin, side: settings.settings.bar.side,
                              corner: settings.settings.background.clockCorner, model: model)
                window.show()
            },
            remove: { $0.tearDown() }
        )
    }

    /// Nur die Rahmen neu setzen (die Breite aendert sich mit dem Text), ohne
    /// die Fenster neu zu verteilen.
    private func relayout() {
        guard enabled else { return }
        let all = ShellScreens.current()
        guard !all.isEmpty else { return }
        for screen in ShellScreens.targets(for: settings.settings.bar.screens, among: all) {
            slots.items[screen.displayID]?.layout(on: screen, margin: Self.margin, side: settings.settings.bar.side,
                                                  corner: settings.settings.background.clockCorner, model: model)
        }
    }

    /// Zur naechsten vollen Minute weiterschalten, dann jede Minute. Ein
    /// Timer fuer alle Bildschirme.
    private func scheduleTick() {
        model.now = Date()
        let seconds = Calendar.current.component(.second, from: model.now)
        let untilNextMinute = TimeInterval(60 - seconds) + 0.05
        timer?.invalidate()
        timer = .once(after: untilNextMinute, owner: self) { clock in
            clock.model.now = Date()
            clock.relayout() // Breite kann sich aendern (z. B. "Monday" -> "Donnerstag")
            clock.timer = .repeating(every: 60, owner: clock) { clock in
                clock.model.now = Date()
                clock.relayout()
            }
        }
    }

    /// Nach Aufwachen stimmt die Minute nicht mehr; nach Bildschirmwechsel
    /// die Verteilung und die Position nicht.
    private func observeSystemChanges() {
        ShellScreens.onChange { [weak self] in self?.rebuild() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // Ausgeschaltet: keinen Timer wieder anwerfen.
                guard let self, self.enabled else { return }
                self.scheduleTick()
            }
        }
    }
}

/// Das Uhr-Fenster EINES Bildschirms.
@MainActor
private final class DesktopClockWindow {
    private let window: ShellPanel
    private let hosting: NSHostingView<ModifiedContent<DesktopClockView, ShellThemeRoot>>

    init(model: DesktopClockModel) {
        hosting = NSHostingView(rootView: DesktopClockView(model: model).shellTheme())
        hosting.sizingOptions = []
        // Knapp ueber den Schreibtisch-Symbolen, weit unter normalen Fenstern.
        window = ShellPanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1),
                            behavior: [.canJoinAllSpaces, .stationary, .ignoresCycle], deferred: false)
        window.ignoresMouseEvents = true
        window.contentView = hosting
    }

    /// Unten in der Ecke gegenueber der Leiste.
    func layout(on screen: ShellScreen, margin: CGFloat, side: BarSide, corner: ShellSettings.ClockCorner,
                model: DesktopClockModel) {
        // An einer frischen Ansicht messen: `hosting` hat sizingOptions = []
        // und meldet deshalb keine eigene Groesse (fittingSize war 0 x 0,
        // die Uhr unsichtbar - gemessen 14.09.).
        let size = NSHostingView(rootView: DesktopClockView(model: model).shellTheme()).fittingSize
        let visible = screen.visibleFrame
        // Der View bringt 24 pt Schatten-Rand mit; die 32 pt gelten fuer die Schrift.
        let inset = margin - 24
        let left: Bool
        let top: Bool
        switch corner {
        case .auto: left = side == .right; top = false
        case .bottomLeft: left = true; top = false
        case .bottomRight: left = false; top = false
        case .topLeft: left = true; top = true
        case .topRight: left = false; top = true
        }
        let lo = (Sidebar.innerEdge(.left, on: screen.displayID) ?? visible.minX) + inset
        let hi = (Sidebar.innerEdge(.right, on: screen.displayID) ?? visible.maxX) - size.width - inset
        let bottom = (Sidebar.innerEdge(.bottom, on: screen.displayID) ?? visible.minY) + inset
        let up = (Sidebar.innerEdge(.top, on: screen.displayID) ?? visible.maxY) - size.height - inset
        window.setFrame(NSRect(x: left ? lo : hi, y: top ? up : bottom, width: size.width, height: size.height),
                        display: true)
    }

    func show() {
        guard !window.isVisible else { return }
        window.orderFrontRegardless()
    }

    func tearDown() {
        window.orderOut(nil)
    }
}
