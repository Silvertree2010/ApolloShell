import AppKit
import ApolloShellCore
import Darwin
import os

@main
@MainActor
enum LauncherApp {
    // Statisch gehalten: NSApplication.delegate ist weak.
    private static let delegate = AppDelegate()

    static func main() {
        // Nur eine Instanz: eine zweite zeigt die laufende und endet, bevor
        // sie Fenster, Kuerzel oder Apples Dock anfasst (SingleInstance).
        if SingleInstanceGuard.otherInstanceKeepsRunning() {
            SingleInstanceGuard.showRunningInstance()
            exit(0)
        }
        let app = NSApplication.shared
        app.delegate = delegate
        // Kein Dock-Icon, keine eigene Menueleiste.
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = Logger(category: "app")
    private var controller: LauncherController?
    private var unitObservation: Task<Void, Never>?
    private var sidebar: Sidebar?
    private var windowGuard: WindowGuard?
    private var fullscreenMonitor: FullscreenMonitor?
    private var sessionMenu: SessionMenu?
    private var dashboard: Dashboard?
    private var utilities: UtilitiesPanel?
    /// Lautstaerke-Anzeige; lebt fuer sich (reagiert auf Aenderungen).
    private var osd: OSD?
    private var osdExtras: OSDExtras?
    private var desktopClock: DesktopClock?
    private var media: MediaModel?
    private var lyrics: LyricsModel?
    private var desktopLyrics: DesktopLyrics?
    /// Kurzmeldungen unten rechts und wer sie ausloest.
    private var toaster: Toaster?
    private var toastWindow: ToastWindow?
    private var powerToasts: ToastPowerMonitor?
    private var audioToasts: ToastAudioMonitor?
    private var systemToasts: SystemToastMonitor?
    /// Einstellungen der Shell (settings.json) - eine Instanz fuer alle, damit
    /// ein Schalter in Nexus ueberall sofort gilt.
    private var settings: ShellSettingsStore?
    /// Globale Tastenkuerzel aus settings.json (Nexus > Tastenkürzel).
    private var hotKeys: HotKeyCenter?
    /// Einstellungsfenster (Caelestia: Nexus).
    private var nexus: Nexus?
    private var commandCenter: CommandCenter?
    private var featureObservation: Task<Void, Never>?
    private var fullscreenScreens: Set<CGDirectDisplayID> = []
    private var updates: UpdateController?
    private var shellEditor: ShellEditor?
    private var editModeWindows: EditModeWindows?
    private var crashReporter: CrashReporter?
    private var themes: ThemeStore?
    /// Einfuehrung beim ersten Start.
    private var onboarding: Onboarding?
    /// Apples eigenes Dock ausblenden, solange ApolloShell laeuft.
    private var appleDockHiding: AppleDockHidingController?
    private var twm: TWMController?
    private var profiles: ProfileController?
    /// Faengt SIGTERM ab (z. B. `launchctl stop`), damit `terminate()` das
    /// Dock wiederherstellt statt es versteckt zurueckzulassen - der
    /// Standard-Handler von SIGTERM raeumt nicht auf.
    private var sigterm: DispatchSourceSignal?
    /// Zweiter Start (Finder, Launchpad): Die neue Instanz endet sofort und
    /// meldet sich hier, siehe `SingleInstanceGuard`.
    private var secondLaunchObserver: (any NSObjectProtocol)?
    private var settingsObserver: (any NSObjectProtocol)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installSigtermHandling()
        secondLaunchObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(SingleInstance.showNotification), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.showAfterSecondLaunch() }
        }
        // Auch im Nur-Launcher-Modus gelesen: das Launcher-Kuerzel steht
        // dort. Geschrieben wird erst, wenn sich etwas aendert.
        let settings = ShellSettingsStore(url: NexusPaths.live.settings)
        self.settings = settings
        featureObservation = Task { [weak self, settings] in
            for await f in Observations({ settings.settings.features }).distinct() {
                ShellFlags.features = f
                self?.featuresChanged(f)
            }
        }
        // Themes: auch im Nur-Launcher-Modus, damit der Launcher mitfaerbt.
        themes = ThemeStore(settings: settings)
        let hotKeys = HotKeyCenter(store: settings)
        self.hotKeys = hotKeys

        let controller = LauncherController()
        self.controller = controller
        hotKeys.setHandler(.launcher) { [weak controller] in controller?.toggle() }

        // Nur-Launcher-Modus: Leiste, Fensterwache, Dashboard, Utilities,
        // OSD, Uhr, Toasts und Einfuehrung entstehen gar nicht - fuer den
        // Fall, dass jemand nur den Launcher will oder ein Teil der Shell
        // stoert. Ein: `defaults write <Bundle-ID> launcherOnly -bool true`,
        // dann neu starten. Der fruehere Schluessel `nurLauncher` gilt weiter.
        if LauncherOnlyFlag.isOn({ UserDefaults.standard.object(forKey: $0) }) {
            log.notice("Nur-Launcher-Modus: Shell-Teile aus")
            hotKeys.start()
            return
        }

        let autostart = OnboardingAutostartModel()
        let permissions = OnboardingPermissions()
        let fresh = OnboardingRule.shouldShow(settings.settings, launcherOnly: false)
        let onboarding = Onboarding(settings: settings, hotKeys: hotKeys, autostart: autostart, permissions: permissions)
        self.onboarding = onboarding
        if fresh {
            onboarding.onComplete = { [weak self] in
                self?.startShell(autostart: autostart, permissions: permissions, fresh: true)
            }
            onboarding.show()
        } else {
            startShell(autostart: autostart, permissions: permissions, fresh: false)
        }
    }

    private func startShell(autostart: OnboardingAutostartModel, permissions: OnboardingPermissions, fresh: Bool) {
        guard sidebar == nil, let settings, let hotKeys, let onboarding else { return }
        appleDockHiding = AppleDockHidingController(settings: settings)
        profiles = ProfileController(store: settings)
        // Selbstaktualisierung: startet Sparkle nur, wenn diese Installation
        // sich selbst erneuern darf (DMG, nicht Homebrew).
        let updates = UpdateController(settings: settings)
        self.updates = updates
        // Die Homebrew-Fassung sucht selbst; Sparkle hat seinen eigenen
        // Zeitplan. Ohne das hier erfuehre man von einer neuen Fassung erst
        // beim Oeffnen von Nexus > Updates.
        updates.checkInBackgroundIfDue()
        let nexus = Nexus(settings: settings, hotKeys: hotKeys, autostart: autostart, permissions: permissions,
                          updates: updates, themes: themes)
        self.nexus = nexus
        hotKeys.setHandler(.nexus) { [weak nexus] in nexus?.show() }
        settingsObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(SingleInstance.settingsNotification), object: nil, queue: .main
        ) { [weak nexus] n in
            let t = n.object as? String
            MainActor.assumeIsolated { nexus?.show(target: t) }
        }
        if case .some(let t) = SingleInstance.settingsTarget(arguments: CommandLine.arguments) { nexus.show(target: t) }
        LauncherActions.openSettings = { [weak nexus] in nexus?.show() }
        LauncherActions.store = settings
        unitObservation = Task { [settings] in
            for await t in Observations({ settings.settings.region.temperature }).distinct() {
                if t == "system" {
                    UserDefaults.standard.removeObject(forKey: TemperatureUnit.overrideKey)
                } else {
                    UserDefaults.standard.set(t, forKey: TemperatureUnit.overrideKey)
                }
                UnitTick.shared.n += 1
            }
        }
        LauncherActions.openSetting = { [weak nexus] i in nexus?.show(target: i) }
        commandCenter = CommandCenter(nexus: nexus, updates: updates, autostart: autostart, themes: themes)
        commandCenter?.setVisible(settings.settings.features.menuBarIcon)
        let sidebar = Sidebar(settings: settings)
        self.sidebar = sidebar
        let sessionMenu = SessionMenu()
        self.sessionMenu = sessionMenu
        sidebar.onPower = { [weak sessionMenu] in sessionMenu?.toggle() }
        LauncherActions.openSession = { [weak sessionMenu] in sessionMenu?.open() }
        if settings.settings.features.clipboardHistory { ClipboardHistory.shared.start() }
        let osd = OSD(settings: settings)
        self.osd = osd
        osdExtras = OSDExtras(osd: osd)
        desktopClock = DesktopClock(settings: settings)
        let dashboardEditor = DashboardEditor(store: settings)
        let shellEditor = ShellEditor(store: settings, dashboard: dashboardEditor)
        self.shellEditor = shellEditor
        BarEdit.endDashboard = { [weak shellEditor] in shellEditor?.done() }
        let media = MediaModel()
        self.media = media
        let lyrics = LyricsModel(media: media, settings: settings)
        media.lyrics = lyrics
        self.lyrics = lyrics
        desktopLyrics = DesktopLyrics(model: lyrics, settings: settings)
        let dashboard = Dashboard(settings: settings, editor: dashboardEditor, media: media, recorder: sidebar.perfRecorder)
        self.dashboard = dashboard
        shellEditor.dashboardStartPageID = { [weak dashboard] in dashboard?.currentPageID }
        let editModeWindows = EditModeWindows(editor: shellEditor)
        self.editModeWindows = editModeWindows
        editModeWindows.dashboardFrame = { [weak dashboard] in dashboard?.openFrame }
        LauncherActions.editDashboard = { [weak self] in self?.beginEditing() }
        sidebar.onDashboard = { [weak dashboard] in dashboard?.toggle() }
        sidebar.onDashboardTab = { [weak dashboard] tab in dashboard?.show(tab: tab) }
        hotKeys.setHandler(.dashboard) { [weak dashboard] in dashboard?.toggle() }
        // Wetter ohne Ort: der Hinweis im Dashboard oeffnet Nexus direkt bei
        // Wetter (Nexus > Dashboard).
        dashboard.onSetLocation { [weak self] in self?.beginEditing() }
        let utilities = UtilitiesPanel(settings: settings)
        self.utilities = utilities
        QAEdit.shared.setPanel = { [weak utilities] on in utilities?.setEditing(on) }
        sidebar.onUtilities = { [weak utilities] in utilities?.toggle() }
        StatusPopoutSound.model = utilities.model
        // Caelestia: der Einstellungs-Knopf der Utilities oeffnet Nexus.
        utilities.onOpenSettings = { [weak nexus] in nexus?.show() }
        hotKeys.setHandler(.utilities) { [weak utilities] in utilities?.toggle() }
        // Alle Handler gesetzt: jetzt registrieren (und bei Aenderungen in
        // Nexus neu abgleichen).
        hotKeys.start()
        // Kurzmeldungen: Ladegeraet, Akku-Warnstufen, Audiogeraete. Beim
        // Start keine - erst Aenderungen danach.
        let toaster = Toaster()
        self.toaster = toaster
        // Farbpipette der Utilities meldet "Color Copied".
        utilities.onToast = { [weak toaster] content in toaster?.toast(content) }
        ShellTimer.shared.onFinish = { [weak toaster] finished in
            let title: String = switch (finished.mode, finished.phase) {
            case (.pomodoro, .focus): String(localized: "Time for a Break")
            case (.pomodoro, _): String(localized: "Break Is Over")
            default: String(localized: "Timer Done")
            }
            toaster?.toast(title: title, message: ShellTimerState.text(finished.target ?? 0, countingDown: false), symbol: "timer")
            ShellSound.play("timer")
        }
        let toastWindow = ToastWindow(toaster: toaster, utilitiesHeight: utilities.height)
        self.toastWindow = toastWindow
        utilities.onVisibilityChange = { [weak toastWindow] open in toastWindow?.utilitiesChanged(open: open) }
        // Karten oder Reihen in Nexus geaendert: der Stapel sitzt weiter
        // genau ueber dem Panel.
        utilities.onHeightChange = { [weak toastWindow] height in toastWindow?.utilitiesHeight = height }
        powerToasts = ToastPowerMonitor(toaster: toaster, settings: settings)
        audioToasts = ToastAudioMonitor(toaster: toaster, settings: settings)
        systemToasts = SystemToastMonitor(toaster: toaster, settings: settings)

        // Haelt Fenster aus dem Streifen der Leiste. Ohne
        // Bedienungshilfen-Freigabe tut sie nichts.
        let windowGuard = WindowGuard(askForAccess: !fresh)
        // Blendet die Leiste auf Bildschirmen mit Vollbild-App aus.
        fullscreenMonitor = FullscreenMonitor {
            [weak self, weak sidebar, weak toaster, weak dashboard, weak utilities] fullscreenScreens in
            // Nur die Leiste des Bildschirms tritt ab, auf dem Vollbild ist.
            self?.fullscreenScreens = fullscreenScreens
            sidebar?.setFullscreenScreens(ShellFlags.features.hideBarInFullscreen ? fullscreenScreens : [])
            // Kantenfenster klappen auf dem Vollbild-Bildschirm nicht mehr
            // auf, auf den anderen schon. Die Kurzmeldungen kennen keinen
            // Bildschirm: sie bleiben aus, sobald irgendwo Vollbild ist.
            dashboard?.setFullscreen(fullscreenScreens)
            utilities?.setFullscreen(fullscreenScreens)
            toaster?.setHiddenForFullscreen(!fullscreenScreens.isEmpty)
        }
        self.windowGuard = windowGuard
        // Die Wache haelt den Streifen auf jedem Bildschirm frei, der eine
        // Leiste hat - und erfaehrt jede Aenderung daran (Bildschirm dazu,
        // weg, die Einstellung in Nexus geaendert oder eine neue Breite aus
        // dem Theme).
        let bar = { [settings] in settings.settings.bar }
        windowGuard.setBarScreens(Set(sidebar.screens.map(\.key)), barWidth: Sidebar.width,
                                  side: bar().side, overMenuBar: bar().overMenuBar,
                                  enabled: bar().keepWindowsClear)
        let twm = TWMController(settings: settings)
        self.twm = twm
        twm.setReserved(sidebar.reserved)
        twm.onRunningChange = { [weak windowGuard] on in windowGuard?.setSuspended(on) }
        sidebar.onScreensChange = { [weak windowGuard, weak sidebar, weak twm] screens in
            if let sidebar { twm?.setReserved(sidebar.reserved) }
            windowGuard?.setBarScreens(Set(screens.map(\.key)), barWidth: Sidebar.width,
                                       side: bar().side, overMenuBar: bar().overMenuBar,
                                  enabled: bar().keepWindowsClear)
        }

        nexus.onShowOnboarding = { [weak onboarding] in onboarding?.show() }
        if fresh { sidebar.arrive() }

        // Abgestuerzt seit dem letzten Mal? Nicht zusammen mit der
        // Einfuehrung - zwei Fenster auf einmal waeren zu viel.
        let crashReporter = CrashReporter(settings: settings)
        self.crashReporter = crashReporter
        if !fresh { crashReporter.checkAfterLaunch() }
    }

    private func featuresChanged(_ f: ShellSettings.Features) {
        commandCenter?.setVisible(f.menuBarIcon)
        sidebar?.setFullscreenScreens(f.hideBarInFullscreen ? fullscreenScreens : [])
        guard sidebar != nil else { return }
        if f.clipboardHistory {
            ClipboardHistory.shared.start()
        } else {
            ClipboardHistory.shared.stop()
            WidgetClipboard.shared.clear()
        }
    }

    /// ApolloShell ein zweites Mal geoeffnet: Nexus zeigen, im
    /// Nur-Launcher-Modus (kein Nexus) den Launcher.
    private func showAfterSecondLaunch() {
        if let commandCenter {
            commandCenter.popUpUnderPointer()
        } else if let nexus {
            nexus.show()
        } else {
            controller?.toggle()
        }
    }

    func prepareUninstall() {
        SystemInputIndicator.setHidden(false)
        appleDockHiding?.terminate()
        appleDockHiding = nil
        twm?.terminate()
        twm = nil
        CustomBlockModel.shared.stop()
        controller?.close()
        dashboard?.shutdown()
        media?.shutdown()
        utilities?.shutdown()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Das Dock zuerst: geht schnell, und `utilities.shutdown()` wartet
        // womoeglich auf eine Administrator-Frage. Bricht launchd das Ende
        // dabei hart ab, ist das Dock schon wieder da.
        appleDockHiding?.terminate()
        twm?.terminate()
        CustomBlockModel.shared.stop()
        controller?.close()
        dashboard?.shutdown()
        utilities?.shutdown()
    }

    /// Ignoriert das Standard-SIGTERM (sonst beendet es den Prozess sofort,
    /// ohne `applicationWillTerminate`) und leitet stattdessen auf dem
    /// Hauptthread an `NSApp.terminate(nil)` weiter - der normale, saubere
    /// Weg, ueber den auch ein Quit aus dem Menue laeuft.
    private func installSigtermHandling() {
        signal(SIGTERM, SIG_IGN)
        // Nicht auf `.main`: waehrend eines modalen Dialogs (z. B. der
        // Absturzbericht-Frage) arbeitet AppKit den Main-Queue nicht ab, das
        // Signal bliebe liegen. Deshalb eigener Queue und von dort ausdruecklich
        // auch im Modal-Modus auf den Main-Runloop (gemessen 22.09. in der VM).
        let source = DispatchSource.makeSignalSource(signal: SIGTERM,
                                                     queue: DispatchQueue(label: AppIdentity.scoped("sigterm")))
        // `@Sendable`: in dieser Main-Actor-Methode gebildet, erbte die
        // Closure sonst den Main-Actor, und Swift 6 prueft das zur Laufzeit -
        // auf dem Signal-Queue stuerzte jedes SIGTERM an dieser Pruefung ab.
        source.setEventHandler { @Sendable in
            RunLoop.main.perform(inModes: [.common, .modalPanel]) {
                MainActor.assumeIsolated {
                    // Ein offener modaler Dialog laesst `terminate` sonst ins
                    // Leere laufen: erst abbrechen, dann beenden.
                    if NSApp.modalWindow != nil {
                        NSApp.abortModal()
                        DispatchQueue.main.async { NSApp.terminate(nil) }
                    } else {
                        NSApp.terminate(nil)
                    }
                }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        source.resume()
        sigterm = source
    }

    func beginEditing() {
        guard let shellEditor, let screen = ShellScreens.underPointer()?.screen ?? NSScreen.main else { return }
        nexus?.close()
        shellEditor.begin(screen: screen)
    }
}
