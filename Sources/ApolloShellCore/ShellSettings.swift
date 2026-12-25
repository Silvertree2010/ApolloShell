import Foundation

/// Einstellungen der Shell, die Nexus (das Einstellungsfenster) aendert und
/// Leiste, Kurzmeldungen und Schreibtisch-Uhr live lesen. Liegen als
/// ~/Library/Application Support/ApolloShell/settings.json.
///
/// Die Namen folgen Caelestias Konfiguration (bar, utilities.toasts,
/// background), damit man beim Vergleich mit dem Original nicht raten muss.
///
/// Vorgaben = das Verhalten vor Nexus: alles an, Uhr mit Symbol, ohne Datum.
/// Ausnahme frische Installation (gar keine Datei): `firstLaunch` mit den
/// Kuerzeln, dem Deckel-Teil und der Einfuehrung fuer neue Nutzer.
///
/// Nachsichtig beim Lesen: fehlt ein Schluessel oder hat er den falschen Typ,
/// gilt fuer genau diesen die Vorgabe - nicht fuer die ganze Datei. So
/// bleiben die uebrigen Einstellungen erhalten, wenn eine spaetere Fassung
/// Schluessel dazu nimmt oder jemand die Datei von Hand verschreibt.
public struct ShellSettings: Codable, Equatable, Sendable {
    public var bar = Bar()
    public var toasts = Toasts()
    public var background = Background()
    public var providers = Providers()
    public var utilities = Utilities()
    /// Dashboard (Caelestia: dashboard): Reiter und Karten, siehe
    /// `DashboardLayout`. Fehlt der Abschnitt, gilt Caelestias Dashboard.
    public var dashboard = DashboardLayout()
    public var dashboardPages: DashboardPages?
    public var dashboardScale: Double = 1
    /// Globale Tastenkuerzel (Nexus > Tastenkürzel).
    public var hotKeys = HotKeySettings.existingInstall
    /// "Keep Awake" auch zugeklappt.
    public var keepAwake = KeepAwakeSettings.existingInstall
    /// Einfuehrung beim ersten Start schon durch?
    public var onboarding = OnboardingSettings.existingInstall
    /// Apples eigenes Dock ausblenden, solange ApolloShell laeuft.
    public var appleDockHiding = AppleDockHidingSettings.existingInstall
    /// Selbstaktualisierung (Nexus > Updates).
    public var updates = UpdateSettings()
    /// Gewaehltes Theme (Nexus > Themes).
    public var theme = ThemeSettings()
    /// Absturzberichte (Nexus > Updates).
    public var crashReports = CrashReportSettings()
    public var features = Features()
    public var twm = TWMSettings()
    public var lyrics = Lyrics()
    public var nexus = Nexus()
    public var appearance = AppearanceSettings()
    public var launcher = Launcher()
    public var hover = HoverSettings()
    public var region = RegionSettings.existingInstall
    public var sounds = SoundSettings()
    public var mode = ShellMode.full
    public var profiles = ProfileSettings()
    public var customBlocks: [CustomBlock] = []
    public var version = ShellSettings.currentVersion

    public static let currentVersion = 2

    /// Die Vorgaben der vier Abschnitte fuer die Veroeffentlichung
    /// (hotKeys, keepAwake, onboarding, appleDockHiding) sind hier die fuer
    /// eine VORHANDENE Installation: so liest sich jede Datei ohne diese
    /// Abschnitte, und `ShellSettings()` bleibt das Verhalten von vorher.
    /// Wer noch gar keine Datei hat, bekommt `firstLaunch`.
    public init(bar: Bar = Bar(), toasts: Toasts = Toasts(), background: Background = Background(),
                providers: Providers = Providers(), utilities: Utilities = Utilities(),
                dashboard: DashboardLayout = DashboardLayout(),
                hotKeys: HotKeySettings = .existingInstall,
                keepAwake: KeepAwakeSettings = .existingInstall,
                onboarding: OnboardingSettings = .existingInstall,
                appleDockHiding: AppleDockHidingSettings = .existingInstall,
                updates: UpdateSettings = UpdateSettings(),
                theme: ThemeSettings = ThemeSettings()) {
        self.bar = bar
        self.toasts = toasts
        self.background = background
        self.providers = providers
        self.utilities = utilities
        self.dashboard = dashboard
        self.hotKeys = hotKeys
        self.keepAwake = keepAwake
        self.onboarding = onboarding
        self.appleDockHiding = appleDockHiding
        self.updates = updates
        self.theme = theme
    }

    /// Frische Installation (keine settings.json): neue Kuerzel, Deckel-Teil
    /// aus, Einfuehrung offen, Apple-Dock nicht ausgeblendet. Alles andere
    /// wie `ShellSettings()`. Der erste Schreibvorgang legt alle Abschnitte
    /// ausdruecklich an - danach liest sich die Datei wieder als genau
    /// dieser Stand.
    public static var firstLaunch: ShellSettings {
        var s = ShellSettings(hotKeys: .firstLaunch, keepAwake: .firstLaunch, onboarding: .firstLaunch,
                              appleDockHiding: .firstLaunch)
        s.region = .firstLaunch
        return s
    }

    /// Utilities-Panel unten rechts (Caelestia: utilities.quickToggles):
    /// Karten und Schnellschalter, siehe `UtilitiesLayout`. Fehlt der
    /// Abschnitt (Datei von vor dem Baukasten) oder ist er unlesbar: das
    /// Panel, wie es vorher fest war (Vorlage "Standard").
    public struct Utilities: Codable, Equatable, Sendable {
        public var layout: UtilitiesLayout

        public init(layout: UtilitiesLayout = UtilitiesPreset.standard.layout) {
            self.layout = layout
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.layout, into: &layout)
        }
    }

    /// Leiste (Caelestia: bar.entries): die Bausteine als geordnete Liste,
    /// siehe `BarLayout`.
    ///
    /// Vor dem Baukasten standen hier feste Schalter (showWorkspaces,
    /// showDock, showClock, showStatusIcons, clock). Fehlt `layout` in der
    /// Datei, wird die Leiste aus diesen gebaut - wer schon eine Datei hat,
    /// sieht also dieselbe Leiste wie vorher. Geschrieben wird nur noch
    /// `layout`.
    public struct Bar: Codable, Equatable, Sendable {
        public var layout: BarLayout
        /// Auf welchen Bildschirmen die Leiste steht (Nexus > Leiste).
        /// Vorgabe fuer alle - auch fuer vorhandene Installationen: alle.
        public var screens: ScreenChoice
        /// An welcher Bildschirmkante die Leiste steht. Vorgabe links.
        public var side: BarSide
        /// Fremde Fenster aus dem Streifen der Leiste schieben (Fensterwache).
        /// Aus fuer Fenstermanager, die selbst kacheln oder scrollen.
        public var keepWindowsClear: Bool
        /// Nur oben: die Leiste liegt ueber der Menueleiste statt darunter.
        public var overMenuBar: Bool

        public init(layout: BarLayout = BarPreset.caelestia.layout, screens: ScreenChoice = .all,
                    side: BarSide = .left, keepWindowsClear: Bool = true, overMenuBar: Bool = false) {
            self.layout = layout
            self.screens = screens
            self.side = side
            self.keepWindowsClear = keepWindowsClear
            self.overMenuBar = overMenuBar
        }

        private enum CodingKeys: String, CodingKey {
            case layout, screens, side, keepWindowsClear, overMenuBar
            // Nur noch gelesen, fuer die Migration.
            case showWorkspaces, showDock, showClock, showStatusIcons, clock
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // Vor diesen Einstellungen gab es die Schluessel nicht; dann die
            // Vorgaben (alle Bildschirme).
            c.lenient(.screens, into: &screens)
            c.lenient(.side, into: &side)
            c.lenient(.keepWindowsClear, into: &keepWindowsClear)
            c.lenient(.overMenuBar, into: &overMenuBar)
            // Auch eine leere Liste ist eine Leiste (alles entfernt) - nur
            // eine fehlende oder unlesbare faellt auf die alten Schalter zurueck.
            if let layout: BarLayout = c.lenient(.layout) {
                self.layout = layout
                return
            }
            layout = .migrated(
                showWorkspaces: c.lenient(.showWorkspaces) ?? true,
                showDock: c.lenient(.showDock) ?? true,
                showClock: c.lenient(.showClock) ?? true,
                showStatusIcons: c.lenient(.showStatusIcons) ?? true,
                clock: c.lenient(.clock) ?? BarClockOptions()
            )
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(layout, forKey: .layout)
            try c.encode(screens, forKey: .screens)
            try c.encode(side, forKey: .side)
            try c.encode(keepWindowsClear, forKey: .keepWindowsClear)
            try c.encode(overMenuBar, forKey: .overMenuBar)
        }
    }

    /// Welche Ereignisse eine Kurzmeldung ausloesen (Caelestia:
    /// utilities.toasts). Caelestia kennt keine eigene Einstellung fuer die
    /// Akku-Warnungen (die haengen an general.battery.warnLevels); hier ein
    /// Schalter, weil unsere Stufen fest sind.
    public struct Toasts: Codable, Equatable, Sendable {
        public var chargingChanged = true
        public var batteryWarnings = true
        public var audioOutputChanged = true
        public var audioInputChanged = true
        public var duration = 5.0
        public var osdDuration = 2.0
        public var extra: [String: Bool] = [:]
        public var thresholds: [String: Double] = [:]

        public static let durations = 2.0...15.0
        public static let osdDurations = 1.0...6.0

        public init(chargingChanged: Bool = true, batteryWarnings: Bool = true,
                    audioOutputChanged: Bool = true, audioInputChanged: Bool = true) {
            self.chargingChanged = chargingChanged
            self.batteryWarnings = batteryWarnings
            self.audioOutputChanged = audioOutputChanged
            self.audioInputChanged = audioInputChanged
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.chargingChanged, into: &chargingChanged)
            c.lenient(.batteryWarnings, into: &batteryWarnings)
            c.lenient(.audioOutputChanged, into: &audioOutputChanged)
            c.lenient(.audioInputChanged, into: &audioInputChanged)
            c.lenient(.duration, into: &duration)
            duration = min(max(duration, Self.durations.lowerBound), Self.durations.upperBound)
            c.lenient(.osdDuration, into: &osdDuration)
            osdDuration = min(max(osdDuration, Self.osdDurations.lowerBound), Self.osdDurations.upperBound)
            c.lenient(.extra, into: &extra)
            c.lenient(.thresholds, into: &thresholds)
        }

        public func isOn(_ id: String) -> Bool {
            switch id {
            case "charger": chargingChanged
            case "battery": batteryWarnings
            case "out": audioOutputChanged
            case "in": audioInputChanged
            default: extra[id] ?? NotificationCatalog.find(id)?.standard ?? false
            }
        }

        public mutating func set(_ id: String, _ on: Bool) {
            switch id {
            case "charger": chargingChanged = on
            case "battery": batteryWarnings = on
            case "out": audioOutputChanged = on
            case "in": audioInputChanged = on
            default: extra[id] = on == (NotificationCatalog.find(id)?.standard ?? false) ? nil : on
            }
        }

        public func threshold(_ id: String) -> Double? {
            guard let t = NotificationCatalog.find(id)?.threshold else { return nil }
            return thresholds[id] ?? t.standard
        }

        public mutating func setThreshold(_ id: String, _ v: Double) {
            guard let t = NotificationCatalog.find(id)?.threshold else { return }
            thresholds[id] = v == t.standard ? nil : v
        }

        public var batteryLevels: [BatteryWarningLevel] {
            BatteryWarningLevel.levels(first: Int(threshold("battery") ?? 20))
        }

        /// Ob ein Akku-Ereignis gemeldet wird.
        public func allows(_ event: BatteryToastEvent) -> Bool {
            switch event {
            case .chargerConnected, .chargerDisconnected: chargingChanged
            case .warning: batteryWarnings
            }
        }
    }

    public struct Features: Codable, Equatable, Sendable {
        public var osd = true
        public var replaceSystemOSD = true
        public var dashboardHover = true
        public var utilitiesHover = true
        public var bar = true
        public var dashboard = true
        public var utilities = true
        public var menuBarIcon = true
        public var hideBarInFullscreen = true
        public var popoutHover = true
        public var clipboardHistory = true
        public var attachedHover = false

        public init(osd: Bool = true, replaceSystemOSD: Bool = true,
                    dashboardHover: Bool = true, utilitiesHover: Bool = true) {
            self.osd = osd
            self.replaceSystemOSD = replaceSystemOSD
            self.dashboardHover = dashboardHover
            self.utilitiesHover = utilitiesHover
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.osd, into: &osd)
            c.lenient(.replaceSystemOSD, into: &replaceSystemOSD)
            c.lenient(.dashboardHover, into: &dashboardHover)
            c.lenient(.utilitiesHover, into: &utilitiesHover)
            c.lenient(.bar, into: &bar)
            c.lenient(.dashboard, into: &dashboard)
            c.lenient(.utilities, into: &utilities)
            c.lenient(.menuBarIcon, into: &menuBarIcon)
            c.lenient(.hideBarInFullscreen, into: &hideBarInFullscreen)
            c.lenient(.popoutHover, into: &popoutHover)
            c.lenient(.clipboardHistory, into: &clipboardHistory)
            c.lenient(.attachedHover, into: &attachedHover)
        }
    }

    public struct Lyrics: Codable, Equatable, Sendable {
        public var enabled = false
        public var desktop = false
        public var livePulse = true
        public var moodStyles = true
        public var desktopEdge = LyricsEdge.bottom
        public var desktopAbove = false
        public var autoSync = true
        public var size = 1.0

        public static let sizes = 0.7...1.6

        public init(enabled: Bool = false, desktop: Bool = false, livePulse: Bool = true,
                    moodStyles: Bool = true, desktopEdge: LyricsEdge = .bottom) {
            self.enabled = enabled
            self.desktop = desktop
            self.livePulse = livePulse
            self.moodStyles = moodStyles
            self.desktopEdge = desktopEdge
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.enabled, into: &enabled)
            c.lenient(.desktop, into: &desktop)
            c.lenient(.livePulse, into: &livePulse)
            c.lenient(.moodStyles, into: &moodStyles)
            c.lenient(.desktopEdge, into: &desktopEdge)
            c.lenient(.desktopAbove, into: &desktopAbove)
            c.lenient(.autoSync, into: &autoSync)
            c.lenient(.size, into: &size)
            size = min(max(size, Self.sizes.lowerBound), Self.sizes.upperBound)
        }

        public var audio: Bool { livePulse || autoSync }

        public var showsDesktop: Bool { enabled && desktop }
    }

    public struct Launcher: Codable, Equatable, Sendable {
        public var size = 1.0
        public var sources = LauncherSources.standard
        public var clipLimit = 40
        public var clipIgnore = PasswordApps.standard

        public static let sizes = 0.85...1.3
        public static let clipLimits = 10...500

        public init() {}

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.size, into: &size)
            size = min(max(size, Self.sizes.lowerBound), Self.sizes.upperBound)
            c.lenient(.sources, into: &sources)
            c.lenient(.clipLimit, into: &clipLimit)
            clipLimit = min(max(clipLimit, Self.clipLimits.lowerBound), Self.clipLimits.upperBound)
            c.lenient(.clipIgnore, into: &clipIgnore)
        }
    }

    public struct Nexus: Codable, Equatable, Sendable {
        public var look = NexusLook.graphite

        public init(look: NexusLook = .graphite) {
            self.look = look
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.look, into: &look)
        }
    }

    public enum NexusLook: String, Codable, Sendable, CaseIterable {
        case graphite, glass, plain
    }

    public enum LyricsEdge: String, Codable, Sendable, CaseIterable {
        case bottom, top, center
    }

    /// Schreibtisch (Caelestia: background).
    public struct Background: Codable, Equatable, Sendable {
        public var desktopClock = true
        public var clockCorner = ClockCorner.auto
        public var clockSize = 1.0
        public var clockDate = true
        public var clockFormat: String?

        public static let clockSizes = 0.6...1.6

        public init(desktopClock: Bool = true) {
            self.desktopClock = desktopClock
        }

        public init(from decoder: any Decoder) throws {
            self.init()
            let c = try decoder.container(keyedBy: CodingKeys.self)
            c.lenient(.desktopClock, into: &desktopClock)
            c.lenient(.clockCorner, into: &clockCorner)
            c.lenient(.clockSize, into: &clockSize)
            clockSize = min(max(clockSize, Self.clockSizes.lowerBound), Self.clockSizes.upperBound)
            c.lenient(.clockDate, into: &clockDate)
            let f: String? = c.lenient(.clockFormat)
            clockFormat = f.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        }
    }

    public enum ClockCorner: String, Codable, Sendable, CaseIterable {
        case auto, bottomLeft, bottomRight, topLeft, topRight
    }

    /// Woher Daten kommen und welche App was uebernimmt (Nexus > Anbieter).
    /// Vorgaben = das Verhalten vor dieser Einstellung: Open-Meteo, und oben
    /// im Dock ForkLift, wenn installiert, sonst Finder.
    public struct Providers: Codable, Equatable, Sendable {
        public var weather = WeatherProviderID.standard
        /// Bundle-ID des Dateimanagers oben im Dock; `nil` = automatisch
        /// (`ProviderFileManager.automatic`).
        public var fileManager: String?

        /// Von Hand: mit eigenem `encode(to:)` legt Swift keine an, und ohne
        /// sie griffe der Name auf die Schluessel von ShellSettings.
        enum CodingKeys: String, CodingKey {
            case weather, fileManager
        }

        public init(weather: WeatherProviderID = .standard, fileManager: String? = nil) {
            self.weather = weather
            self.fileManager = fileManager
        }

        /// Unbekannter Anbieter (Tippfehler, spaetere Fassung): Vorgabe.
        /// Leere Bundle-ID: automatisch.
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            weather = c.lenient(.weather) ?? .standard
            let id: String? = c.lenient(.fileManager)
            let trimmed = id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            fileManager = trimmed.isEmpty ? nil : trimmed
        }

        /// `fileManager` auch ohne Wert als `null` schreiben: so steht der
        /// Schluessel in der Datei, und wer sie von Hand bearbeitet, findet ihn.
        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(weather, forKey: .weather)
            try c.encode(fileManager, forKey: .fileManager)
        }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bar = c.lenient(.bar) ?? Bar()
        toasts = c.lenient(.toasts) ?? Toasts()
        background = c.lenient(.background) ?? Background()
        providers = c.lenient(.providers) ?? Providers()
        utilities = c.lenient(.utilities) ?? Utilities()
        dashboard = c.lenient(.dashboard) ?? DashboardLayout()
        dashboardPages = c.lenient(.dashboardPages)
        dashboardScale = BentoGeometry.clampedUserScale(c.lenient(.dashboardScale) ?? 1)
        // Fehlt ein Abschnitt, stammt die Datei von vor der Veroeffentlichung:
        // wie bisher (alte Kuerzel, zugeklappt wach, keine Einfuehrung).
        hotKeys = c.lenient(.hotKeys) ?? .existingInstall
        keepAwake = c.lenient(.keepAwake) ?? .existingInstall
        onboarding = c.lenient(.onboarding) ?? .existingInstall
        appleDockHiding = c.lenient(.appleDockHiding) ?? .existingInstall
        // Beide Abschnitte gibt es erst ab 0.1.2. Fehlen sie, gelten die
        // Vorgaben: pruefen und einspielen an, kein eigenes Theme.
        updates = c.lenient(.updates) ?? UpdateSettings()
        theme = c.lenient(.theme) ?? ThemeSettings()
        // Erst ab 0.1.4.1; fehlt er, wird gefragt.
        crashReports = c.lenient(.crashReports) ?? CrashReportSettings()
        features = c.lenient(.features) ?? Features()
        twm = c.lenient(.twm) ?? TWMSettings()
        lyrics = c.lenient(.lyrics) ?? Lyrics()
        nexus = c.lenient(.nexus) ?? Nexus()
        appearance = c.lenient(.appearance) ?? AppearanceSettings()
        launcher = c.lenient(.launcher) ?? Launcher()
        hover = c.lenient(.hover) ?? HoverSettings()
        region = c.lenient(.region) ?? .existingInstall
        sounds = c.lenient(.sounds) ?? SoundSettings()
        mode = c.lenient(.mode) ?? .full
        profiles = c.lenient(.profiles) ?? ProfileSettings()
        customBlocks = CustomBlockList.cleaned((c.lenient(.customBlocks) as LenientList<CustomBlock>?)?.values ?? [])
        let v: Int = c.lenient(.version) ?? 0
        version = v
        Self.migrate(&self, from: v, legacy: (try? Legacy(from: decoder)) ?? Legacy())
    }

    struct Legacy: Decodable {
        struct F: Decodable {
            var windowPreviews: Bool?
            var dockBadges: Bool?
            var timerSound: Bool?
            var fileSearch: Bool?
            var inlineCalc: Bool?

            init() {}

            init(from decoder: any Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                windowPreviews = c.lenient(.windowPreviews)
                dockBadges = c.lenient(.dockBadges)
                timerSound = c.lenient(.timerSound)
                fileSearch = c.lenient(.fileSearch)
                inlineCalc = c.lenient(.inlineCalc)
            }

            enum CodingKeys: String, CodingKey { case windowPreviews, dockBadges, timerSound, fileSearch, inlineCalc }
        }

        struct P: Decodable {
            var temperature: String?

            init() {}

            init(from decoder: any Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                temperature = c.lenient(.temperature)
            }

            enum CodingKeys: String, CodingKey { case temperature }
        }

        var features = F()
        var providers = P()

        init() {}

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            features = c.lenient(.features) ?? F()
            providers = c.lenient(.providers) ?? P()
        }

        enum CodingKeys: String, CodingKey { case features, providers }
    }

    static func migrate(_ s: inout ShellSettings, from v: Int, legacy: Legacy) {
        guard v < currentVersion else { return }
        if v < 2 {
            let f = legacy.features
            for e in s.bar.layout.entries {
                guard var o = e.module.dock else { continue }
                if f.windowPreviews == false { o.windowPreviews = false }
                if let b = f.dockBadges { o.badges = b }
                s.bar.layout.update(id: e.id, to: .dock(o))
            }
            if f.timerSound == false { s.sounds.set("timer", "") }
            if let x = f.fileSearch { s.launcher.sources.set(.files, x) }
            if let x = f.inlineCalc { s.launcher.sources.set(.calc, x) }
            if let t = legacy.providers.temperature, RegionSettings.temperatures.contains(t) { s.region.temperature = t }
            if s.bar.layout.entries.contains(where: { $0.module.clock?.twelveHour == true }) { s.region.clock = .h12 }
        }
        s.version = currentVersion
    }

    public var shown: Features {
        var f = features
        if mode == .bar {
            f.dashboard = false
            f.utilities = false
        }
        return f
    }

    public var showsDesktopClock: Bool { background.desktopClock && mode != .bar }

    public var showsDesktopLyrics: Bool { lyrics.showsDesktop && mode != .bar }

    public static func importing(_ data: Data) -> ShellSettings? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], !o.isEmpty,
              let s = try? JSONDecoder().decode(ShellSettings.self, from: data) else { return nil }
        return s
    }

    public var restored: ShellSettings {
        var r = ShellSettings.firstLaunch
        r.onboarding = onboarding
        r.crashReports = crashReports
        r.profiles.list = profiles.list
        return r
    }

    /// Inhalt von settings.json.
    /// - Keine Datei (`nil`): frische Installation, `firstLaunch`.
    /// - Datei da, aber gar kein JSON-Objekt: die Vorgaben einer vorhandenen
    ///   Installation - wer eine Datei hat, hat die Shell schon benutzt, auch
    ///   wenn sie inzwischen kaputt ist.
    public static func load(from data: Data?) -> ShellSettings {
        guard let data else { return .firstLaunch }
        return (try? JSONDecoder().decode(ShellSettings.self, from: data)) ?? ShellSettings()
    }

    /// Sortierte Schluessel und eingerueckt: die Datei bleibt von Hand lesbar,
    /// und gleiche Einstellungen ergeben byte-gleiche Dateien.
    public func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Nur Bool, String und endliche Zahlen (BarGapOptions begrenzt die
        // Hoehe, NaN kommt nicht hinein): kann nicht scheitern.
        return (try? encoder.encode(self)) ?? Data()
    }
}
