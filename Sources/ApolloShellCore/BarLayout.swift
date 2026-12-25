import Foundation

// Die Leiste als Baukasten: eine geordnete Liste von Bausteinen, jeder mit
// eigener Kennung und eigenen Optionen. Nexus > Leiste bearbeitet sie
// (ziehen, +, Vorlagen), die Leiste zeichnet sie der Reihe nach.
//
// Caelestia fuehrt die Leiste ebenso als Liste (bar.entries mit id und
// enabled). Hier ohne `enabled`: ein ausgeschalteter Baustein ist einer, der
// nicht in der Liste steht - ein Zustand weniger, den man verstehen muss.
//
// Die eigentliche Listenarbeit (Kennungen vergeben, aufraeumen, verschieben,
// nachsichtig lesen) traegt `BlockList` (BlockList.swift); hier bleiben nur
// die Regeln, die eigens zur Leiste gehoeren.

// MARK: - Arten

/// Welche Bausteine es gibt. Der Rohwert steht in settings.json ("kind"),
/// deshalb nie umbenennen, hoechstens neue dazu. Eine unbekannte Art (Datei
/// aus einer neueren Fassung, von Hand verschrieben) wird beim Lesen
/// uebergangen, statt die ganze Leiste zu verwerfen.
public enum BarModuleKind: String, CaseIterable, Sendable, Identifiable {
    // Die sieben der bisherigen festen Leiste.
    case dashboardButton, workspaces, dock, clock, utilitiesButton, statusIcons, power
    // Neu dazu, fuer andere Geschmaecker.
    case spacer, gap, divider, appButton, battery, cpu, weather, mediaButton
    case temperature, fans, disk
    case custom

    public var id: Self { self }

    /// Teilt sich die freie Hoehe mit den anderen flexiblen (`BarFlex`).
    public var isFlexible: Bool { self == .dock || self == .spacer }

    /// Hoechstens einmal: das Dock (Ziehen und Ablegen schreibt Apples
    /// Dock-Liste - zwei Spalten mit demselben Inhalt ergaeben keinen Sinn)
    /// und die Statussymbole (das Popout haengt an der Lage ihrer Symbole;
    /// bei zwei Kapseln wuesste es nicht, an welcher).
    public var isUnique: Bool { self == .dock || self == .statusIcons }

    public var title: String {
        switch self {
        case .dashboardButton: String(localized: "Dashboard")
        case .workspaces: String(localized: "Spaces")
        case .dock: String(localized: "Dock")
        case .clock: String(localized: "Clock")
        case .utilitiesButton: String(localized: "Quick Actions")
        case .statusIcons: String(localized: "Status Icons")
        case .power: String(localized: "Power")
        case .spacer: String(localized: "Flexible Spacer")
        case .gap: String(localized: "Fixed Spacer")
        case .divider: String(localized: "Divider")
        case .appButton: String(localized: "App")
        case .battery: String(localized: "Battery")
        case .cpu: String(localized: "CPU")
        case .weather: String(localized: "Weather")
        case .mediaButton: String(localized: "Media")
        case .temperature: String(localized: "Temperature")
        case .fans: String(localized: "Fans")
        case .disk: String(localized: "Disk")
        case .custom: String(localized: "Custom Block")
        }
    }

    /// Eine Zeile fuer die Galerie hinter dem +.
    public var summary: String {
        switch self {
        case .dashboardButton: String(localized: "Opens the Dashboard with calendar, media and weather.")
        case .workspaces: String(localized: "A dot or a number per desktop.")
        case .dock: String(localized: "Pinned and running apps, like Apple's Dock.")
        case .clock: String(localized: "Hour and minute stacked, with an optional date.")
        case .utilitiesButton: String(localized: "Opens the Quick Actions panel.")
        case .statusIcons: String(localized: "Wi-Fi, Bluetooth and battery; a click shows details.")
        case .power: String(localized: "Opens the session menu.")
        case .spacer: String(localized: "Fills free space; shares it with the Dock and other spacers.")
        case .gap: String(localized: "Empty space with a fixed size.")
        case .divider: String(localized: "A short line between two groups.")
        case .appButton: String(localized: "Launches a chosen app with a click.")
        case .battery: String(localized: "Charge level in percent.")
        case .cpu: String(localized: "Load as a ring or number, every 2 seconds.")
        case .weather: String(localized: "Icon and temperature for the Dashboard's location.")
        case .mediaButton: String(localized: "Opens the Dashboard at the Media tab.")
        case .temperature: String(localized: "CPU, GPU, SSD or battery temperature, every 5 seconds.")
        case .fans: String(localized: "Fan speed, display only.")
        case .disk: String(localized: "Used space on the startup disk.")
        case .custom: String(localized: "Output of your own shell command, refreshed on an interval.")
        }
    }

    /// SF Symbol fuer Liste und Galerie.
    public var symbol: String {
        switch self {
        case .dashboardButton: "square.grid.2x2.fill"
        case .workspaces: "square.stack.fill"
        case .dock: "dock.rectangle"
        case .clock: "clock.fill"
        case .utilitiesButton: "slider.horizontal.3"
        case .statusIcons: "wifi"
        case .power: "power"
        case .spacer: "arrow.up.and.down"
        case .gap: "arrow.up.and.line.horizontal.and.arrow.down"
        case .divider: "minus"
        case .appButton: "app.fill"
        case .battery: "battery.75percent"
        case .cpu: "cpu.fill"
        case .weather: "cloud.sun.fill"
        case .mediaButton: "music.note"
        case .temperature: "thermometer.medium"
        case .fans: "fan.fill"
        case .disk: "internaldrive.fill"
        case .custom: "terminal.fill"
        }
    }
}

/// Fuer `BlockList`: der Rohwert ist schon `rawValue`, `isUnique` gibt es
/// schon oben.
extension BarModuleKind: BlockKind {}

// MARK: - Optionen je Art

// Alle Optionen lesen nachsichtig wie ShellSettings: fehlt ein Schluessel
// oder hat er den falschen Typ, gilt fuer genau diesen die Vorgabe.

public struct BarWorkspacesOptions: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case dots, numbers }
    public var style: Style

    public init(style: Style = .dots) { self.style = style }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.style, into: &style)
    }
}

public struct BarDockOptions: Codable, Equatable, Sendable {
    public enum IconSize: String, Codable, CaseIterable, Sendable {
        case small, medium, large

        /// Kantenlaenge des Symbols. Der Rahmen bleibt 32 wie bei allen
        /// Knoepfen der Leiste; "gross" fuellt ihn fast.
        public var points: Double {
            switch self {
            case .small: 22
            case .medium: 26
            case .large: 30
            }
        }
    }

    /// Auch Apps, die laufen, aber nicht angeheftet sind (unter dem Strich).
    public var showRunning: Bool
    public var iconSize: IconSize
    public var smartGroups: Bool
    public var windowPreviews: Bool
    public var badges = true

    public init(showRunning: Bool = true, iconSize: IconSize = .medium, smartGroups: Bool = true, windowPreviews: Bool = true,
                badges: Bool = true) {
        self.showRunning = showRunning
        self.iconSize = iconSize
        self.smartGroups = smartGroups
        self.windowPreviews = windowPreviews
        self.badges = badges
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.showRunning, into: &showRunning)
        c.lenient(.iconSize, into: &iconSize)
        c.lenient(.smartGroups, into: &smartGroups)
        c.lenient(.windowPreviews, into: &windowPreviews)
        c.lenient(.badges, into: &badges)
    }
}

/// Caelestia: bar.clock. Ohne `showSeconds`: dafuer muesste die Leiste jede
/// Sekunde neu zeichnen statt jede Minute. Gleiche Schluessel wie das alte
/// `bar.clock`, damit die Migration es unveraendert lesen kann.
public struct BarClockOptions: Codable, Equatable, Sendable {
    public var showIcon: Bool
    public var showDate: Bool
    public var twelveHour: Bool

    public init(showIcon: Bool = true, showDate: Bool = false, twelveHour: Bool = false) {
        self.showIcon = showIcon
        self.showDate = showDate
        self.twelveHour = twelveHour
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.showIcon, into: &showIcon)
        c.lenient(.showDate, into: &showDate)
        c.lenient(.twelveHour, into: &twelveHour)
    }
}

public struct BarStatusIconsOptions: Codable, Equatable, Sendable {
    public var showSound: Bool
    public var showWifi: Bool
    public var showBluetooth: Bool
    public var showBattery: Bool

    public init(showSound: Bool = true, showWifi: Bool = true, showBluetooth: Bool = true, showBattery: Bool = true) {
        self.showSound = showSound
        self.showWifi = showWifi
        self.showBluetooth = showBluetooth
        self.showBattery = showBattery
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.showSound, into: &showSound)
        c.lenient(.showWifi, into: &showWifi)
        c.lenient(.showBluetooth, into: &showBluetooth)
        c.lenient(.showBattery, into: &showBattery)
    }
}

public struct BarGapOptions: Codable, Equatable, Sendable {
    public static let range: ClosedRange<Double> = 4...96
    public static let standard: Double = 16

    /// Zusaetzlich zum ueblichen Abstand zwischen zwei Bausteinen. Immer im
    /// Bereich: eine von Hand verschriebene 10000 wuerde sonst die ganze
    /// Leiste sprengen, und NaN liesse sich nicht einmal speichern.
    public var height: Double {
        didSet {
            let clamped = Self.clamped(height)
            if clamped != height { height = clamped }
        }
    }

    public init(height: Double = BarGapOptions.standard) {
        self.height = Self.clamped(height)
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Nicht `into:`: das schreibt direkt in den Speicher des Feldes und
        // ueberspringt dabei `didSet`, die Klemmung muss also von Hand sein.
        if let raw: Double = c.lenient(.height) { height = Self.clamped(raw) }
    }

    public static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return standard }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

public struct BarAppButtonOptions: Codable, Equatable, Sendable {
    /// Leer, bis in Nexus eine App gewaehlt ist; die Leiste zeigt dann einen
    /// gestrichelten Platzhalter.
    public var bundleID: String

    public init(bundleID: String = "") { self.bundleID = bundleID }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.bundleID, into: &bundleID)
    }
}

public struct BarBatteryOptions: Codable, Equatable, Sendable {
    /// Akkusymbol ueber der Zahl.
    public var showIcon: Bool

    public init(showIcon: Bool = true) { self.showIcon = showIcon }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.showIcon, into: &showIcon)
    }
}

public struct BarCPUOptions: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case ring, percent }
    public var style: Style

    public init(style: Style = .ring) { self.style = style }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.style, into: &style)
    }
}

public struct BarTemperatureOptions: Codable, Equatable, Sendable {
    public var sensor: SensorGroup
    public var showIcon: Bool

    public init(sensor: SensorGroup = .cpu, showIcon: Bool = true) {
        self.sensor = sensor
        self.showIcon = showIcon
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.sensor, into: &sensor)
        c.lenient(.showIcon, into: &showIcon)
    }
}

public struct BarDiskOptions: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable { case ring, percent, free }
    public var style: Style

    public init(style: Style = .ring) { self.style = style }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.style, into: &style)
    }
}

public struct BarWeatherOptions: Codable, Equatable, Sendable {
    public var showTemperature: Bool

    public init(showTemperature: Bool = true) { self.showTemperature = showTemperature }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.showTemperature, into: &showTemperature)
    }
}

public struct BarCustomOptions: Codable, Equatable, Sendable {
    public var block: String

    public init(block: String = "") { self.block = block }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.block, into: &block)
    }
}

// MARK: - Baustein

/// Art und Optionen in einem: jede Art traegt genau ihren Optionstyp, eine
/// Uhr kann also keine Dock-Optionen haben.
public enum BarModule: BlockModule, Equatable, Sendable {
    case dashboardButton
    case workspaces(BarWorkspacesOptions)
    case dock(BarDockOptions)
    case clock(BarClockOptions)
    case utilitiesButton
    case statusIcons(BarStatusIconsOptions)
    case power
    case spacer
    case gap(BarGapOptions)
    case divider
    case appButton(BarAppButtonOptions)
    case battery(BarBatteryOptions)
    case cpu(BarCPUOptions)
    case weather(BarWeatherOptions)
    case mediaButton
    case temperature(BarTemperatureOptions)
    case fans
    case disk(BarDiskOptions)
    case custom(BarCustomOptions)

    /// Mit den Vorgaben der Art.
    public init(_ kind: BarModuleKind) {
        self.init(kind: kind, options: nil)
    }

    /// Art und (falls vorhanden) gelesene Optionen - der eine Switch fuer
    /// beides: ohne Container gelten fuer jede Art die Vorgaben, mit
    /// Container die gelesenen Optionen, kaputte wieder die Vorgaben.
    fileprivate init(kind: BarModuleKind, options c: KeyedDecodingContainer<BarEntry.CodingKeys>?) {
        self = switch kind {
        case .dashboardButton: .dashboardButton
        case .workspaces: .workspaces(Self.decoded(c, forKey: .options, default: .init()))
        case .dock: .dock(Self.decoded(c, forKey: .options, default: .init()))
        case .clock: .clock(Self.decoded(c, forKey: .options, default: .init()))
        case .utilitiesButton: .utilitiesButton
        case .statusIcons: .statusIcons(Self.decoded(c, forKey: .options, default: .init()))
        case .power: .power
        case .spacer: .spacer
        case .gap: .gap(Self.decoded(c, forKey: .options, default: .init()))
        case .divider: .divider
        case .appButton: .appButton(Self.decoded(c, forKey: .options, default: .init()))
        case .battery: .battery(Self.decoded(c, forKey: .options, default: .init()))
        case .cpu: .cpu(Self.decoded(c, forKey: .options, default: .init()))
        case .weather: .weather(Self.decoded(c, forKey: .options, default: .init()))
        case .mediaButton: .mediaButton
        case .temperature: .temperature(Self.decoded(c, forKey: .options, default: .init()))
        case .fans: .fans
        case .disk: .disk(Self.decoded(c, forKey: .options, default: .init()))
        case .custom: .custom(Self.decoded(c, forKey: .options, default: .init()))
        }
    }

    public var kind: BarModuleKind {
        switch self {
        case .dashboardButton: .dashboardButton
        case .workspaces: .workspaces
        case .dock: .dock
        case .clock: .clock
        case .utilitiesButton: .utilitiesButton
        case .statusIcons: .statusIcons
        case .power: .power
        case .spacer: .spacer
        case .gap: .gap
        case .divider: .divider
        case .appButton: .appButton
        case .battery: .battery
        case .cpu: .cpu
        case .weather: .weather
        case .mediaButton: .mediaButton
        case .temperature: .temperature
        case .fans: .fans
        case .disk: .disk
        case .custom: .custom
        }
    }

    /// Optionen dieses Bausteins, `nil` bei einer Art ohne welche. Traegt
    /// `hasOptions` (siehe `BlockModule`) und das Schreiben in `BarEntry`.
    public var options: (any Encodable)? {
        switch self {
        case .workspaces(let o): o
        case .dock(let o): o
        case .clock(let o): o
        case .statusIcons(let o): o
        case .gap(let o): o
        case .appButton(let o): o
        case .battery(let o): o
        case .cpu(let o): o
        case .weather(let o): o
        case .temperature(let o): o
        case .disk(let o): o
        case .custom(let o): o
        case .dashboardButton, .utilitiesButton, .power, .spacer, .divider, .mediaButton, .fans: nil
        }
    }

    // Lesezugriff auf die Optionen einer Art; `nil` bei jeder anderen.
    public var workspaces: BarWorkspacesOptions? { if case .workspaces(let o) = self { o } else { nil } }
    public var dock: BarDockOptions? { if case .dock(let o) = self { o } else { nil } }
    public var clock: BarClockOptions? { if case .clock(let o) = self { o } else { nil } }
    public var statusIcons: BarStatusIconsOptions? { if case .statusIcons(let o) = self { o } else { nil } }
    public var gap: BarGapOptions? { if case .gap(let o) = self { o } else { nil } }
    public var appButton: BarAppButtonOptions? { if case .appButton(let o) = self { o } else { nil } }
    public var battery: BarBatteryOptions? { if case .battery(let o) = self { o } else { nil } }
    public var cpu: BarCPUOptions? { if case .cpu(let o) = self { o } else { nil } }
    public var weather: BarWeatherOptions? { if case .weather(let o) = self { o } else { nil } }
    public var temperature: BarTemperatureOptions? { if case .temperature(let o) = self { o } else { nil } }
    public var disk: BarDiskOptions? { if case .disk(let o) = self { o } else { nil } }
    public var custom: BarCustomOptions? { if case .custom(let o) = self { o } else { nil } }
}

/// Ein Platz in der Leiste. Die Kennung bleibt beim Umsortieren und beim
/// Aendern der Optionen gleich - SwiftUI haelt daran Zustand und Animation
/// fest, und Nexus weiss, welche Zeile aufgeklappt ist.
///
/// In der Datei: `{"id": "clock", "kind": "clock", "options": {...}}`;
/// `options` fehlt bei Arten ohne Optionen.
public struct BarEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var module: BarModule

    public var kind: BarModuleKind { module.kind }

    public init(id: String, module: BarModule) {
        self.id = id
        self.module = module
    }

    /// Mit den Vorgaben; Kennung = Name der Art (in einer Leiste eindeutig
    /// gemacht von `BarLayout`).
    public init(_ kind: BarModuleKind, id: String? = nil) {
        self.init(id: id ?? kind.rawValue, module: BarModule(kind))
    }

    /// Mit Optionen. Eigene Beschriftung: `.power` gibt es als Art und als
    /// Baustein, ohne sie waere `BarEntry(.power)` mehrdeutig.
    public init(module: BarModule, id: String? = nil) {
        self.init(id: id ?? module.kind.rawValue, module: module)
    }

    // `fileprivate`, nicht `private`: `BarModule.init(kind:options:)` braucht
    // denselben Schluesseltyp, um die Optionen zu lesen.
    fileprivate enum CodingKeys: String, CodingKey { case id, kind, options }

    /// Unbekannte oder fehlende Art: Fehler - `BarLayout` uebergeht den
    /// Eintrag dann. Kaputte Optionen dagegen nur Vorgaben.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let raw: String = c.lenient(.kind), let kind = BarModuleKind(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "unbekannter Baustein")
        }
        // Fehlt die Kennung, vergibt `BarLayout` eine.
        id = c.lenient(.id) ?? ""
        module = BarModule(kind: kind, options: c)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind.rawValue, forKey: .kind)
        if let options = module.options {
            try c.encode(AnyEncodable(value: options), forKey: .options)
        }
    }
}

/// Fuer `BlockList<BarEntry>`.
extension BarEntry: Block {}

// MARK: - Leiste

/// Die Bausteine von oben nach unten. Immer gueltig: Kennungen eindeutig und
/// nie leer, Dock und Statussymbole hoechstens einmal - dafuer sorgt
/// `BlockList`, deshalb ist `entries` von aussen nur lesbar.
///
/// In der Datei eine schlichte Liste. Unlesbare Eintraege (unbekannte Art,
/// kein Objekt) fallen weg, der Rest bleibt.
public struct BarLayout: Codable, Equatable, Sendable {
    private var blocks: BlockList<BarEntry>

    public var entries: [BarEntry] { blocks.entries }

    public func visibleEntries(_ f: ShellSettings.Features) -> [BarEntry] {
        entries.filter { e in
            switch e.kind {
            case .dashboardButton: f.dashboard
            case .utilitiesButton: f.utilities
            default: true
            }
        }
    }

    public init(_ entries: [BarEntry] = []) {
        blocks = BlockList(entries)
    }

    public init(from decoder: any Decoder) throws {
        blocks = try BlockList<BarEntry>(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try blocks.encode(to: encoder)
    }

    // MARK: Lesen

    public subscript(id id: String) -> BarEntry? {
        blocks[id: id]
    }

    public func contains(_ kind: BarModuleKind) -> Bool {
        blocks.contains(kind)
    }

    /// Fuer die Galerie: ein zweites Dock gibt es nicht.
    public func canAdd(_ kind: BarModuleKind) -> Bool {
        blocks.canAdd(kind)
    }

    public var flexibleCount: Int {
        entries.filter { $0.kind.isFlexible }.count
    }

    /// Wo ein neuer Baustein hinkommt: direkt unter den letzten flexiblen
    /// (Dock, Abstand) - also oben in die untere Gruppe, bei der
    /// Caelestia-Leiste zwischen Dock und Uhr. Ohne flexiblen vor ein
    /// abschliessendes Ausschalten, sonst ans Ende.
    public var insertionIndex: Int {
        if let last = entries.lastIndex(where: { $0.kind.isFlexible }) { return last + 1 }
        if entries.last?.kind == .power { return entries.count - 1 }
        return entries.count
    }

    // MARK: Aendern

    /// Neuer Baustein mit Vorgaben, ohne `index` an der ueblichen Stelle.
    /// Gibt seine Kennung zurueck; `nil`, wenn die Art schon da ist und nur
    /// einmal vorkommen darf.
    @discardableResult
    public mutating func add(_ kind: BarModuleKind, at index: Int? = nil) -> String? {
        blocks.add(BarEntry(kind), at: index ?? insertionIndex)
    }

    public mutating func remove(id: String) {
        blocks.remove(id: id)
    }

    public mutating func removeCustom(_ block: String) {
        for e in entries where e.module.custom?.block == block { blocks.remove(id: e.id) }
    }

    @discardableResult
    public mutating func addCustom(_ block: String) -> String? {
        blocks.add(BarEntry(module: .custom(.init(block: block))), at: insertionIndex)
    }

    public var customBlocks: Set<String> {
        Set(entries.compactMap { $0.module.custom?.block }.filter { !$0.isEmpty })
    }

    /// Andere Optionen fuer einen Baustein. Die Art bleibt: aus einer Uhr
    /// wird so kein zweites Dock.
    public mutating func update(id: String, to module: BarModule) {
        blocks.update(id: id, to: BarEntry(id: id, module: module))
    }

    /// Wie SwiftUIs `onMove`: `destination` zaehlt in der Liste VOR dem
    /// Verschieben ("vor Zeile n einfuegen") - wie `PinnedList.move`.
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        blocks.move(fromOffsets: source, toOffset: destination)
    }

    /// Eine Stelle nach oben (-1) oder unten (+1); am Rand nichts. Fuer das
    /// Kontextmenue, damit es auch ohne Ziehen geht.
    public mutating func move(id: String, by step: Int) {
        blocks.move(id: id, by: step)
    }

    // MARK: Migration

    /// Aus den Schaltern vor dem Baukasten (bar.showWorkspaces usw.): genau
    /// die Leiste, die sie zeigten. Ohne Dock stand dort ein Abstand, der
    /// die untere Gruppe unten hielt - daher dann `spacer` an seiner Stelle.
    public static func migrated(showWorkspaces: Bool = true, showDock: Bool = true, showClock: Bool = true,
                                showStatusIcons: Bool = true, clock: BarClockOptions = .init()) -> BarLayout {
        var list: [BarEntry] = [BarEntry(.dashboardButton)]
        if showWorkspaces { list.append(BarEntry(.workspaces)) }
        list.append(BarEntry(showDock ? .dock : .spacer))
        if showClock { list.append(BarEntry(module: .clock(clock))) }
        list.append(BarEntry(.utilitiesButton))
        if showStatusIcons { list.append(BarEntry(.statusIcons)) }
        list.append(BarEntry(.power))
        return BarLayout(list)
    }
}

// MARK: - Vorlagen

/// Fertige Leisten zum Laden in Nexus. Reine Daten; "Caelestia" ist die
/// Vorgabe und genau die bisherige Leiste.
public enum BarPreset: String, CaseIterable, Identifiable, Sendable {
    case caelestia, minimal, dockOnly, everything

    public var id: Self { self }

    public var title: String {
        switch self {
        case .caelestia: "Caelestia"
        case .minimal: "Minimal"
        case .dockOnly: "Dock Only"
        case .everything: "Everything"
        }
    }

    public var summary: String {
        switch self {
        case .caelestia: "The default: Dashboard, Spaces, Dock, Clock, Control Centre, Status, Power off."
        case .minimal: "Spaces at the top, Clock and Power off at the bottom, nothing else."
        case .dockOnly: "Just the apps, spanning the full height."
        case .everything: "Every module once, to try out and sort through."
        }
    }

    public var layout: BarLayout {
        switch self {
        case .caelestia:
            BarLayout.migrated()
        case .minimal:
            BarLayout([
                BarEntry(.workspaces), BarEntry(.spacer),
                BarEntry(module: .clock(.init(showIcon: false))), BarEntry(.power),
            ])
        case .dockOnly:
            BarLayout([BarEntry(.dock)])
        case .everything:
            // Ohne flexiblen Abstand und festen Abstand: die teilten sich nur
            // den Platz mit dem Dock. Der Akku steht als eigener Baustein da,
            // deshalb nicht noch einmal in der Kapsel.
            BarLayout([
                BarEntry(.dashboardButton), BarEntry(.mediaButton), BarEntry(.workspaces), BarEntry(.divider),
                BarEntry(.dock), BarEntry(.divider),
                BarEntry(module: .appButton(.init(bundleID: "com.apple.systempreferences"))),
                BarEntry(.weather), BarEntry(.cpu), BarEntry(.temperature), BarEntry(.fans), BarEntry(.disk),
                BarEntry(.battery), BarEntry(.clock),
                BarEntry(.utilitiesButton), BarEntry(module: .statusIcons(.init(showBattery: false))), BarEntry(.power),
            ])
        }
    }
}

/// Fuer `LayoutPreset`: "Caelestia" ist die Vorgabe.
extension BarPreset: LayoutPreset {
    public static var `default`: BarPreset { .caelestia }
}

// MARK: - Hoehe verteilen

/// Lage eines Bausteins in der Leiste: Oberkante und Hoehe, ab der
/// Oberkante des Inhalts.
public struct BarSlot: Equatable, Sendable {
    public var y: Double
    public var height: Double

    public init(y: Double, height: Double) {
        self.y = y
        self.height = height
    }
}

/// Wie die Leiste ihre Hoehe verteilt:
///
/// - Feste Bausteine bekommen ihre eigene Hoehe, dazwischen `spacing`.
/// - Was uebrig bleibt, teilen sich die flexiblen (`nil` in `heights`:
///   Dock, Abstand) zu gleichen Teilen. So fuellt das Dock allein genau den
///   Platz zwischen oberer und unterer Gruppe - wie vor dem Baukasten.
/// - Ohne flexiblen stehen alle oben, der Rest bleibt unten frei.
/// - Reicht der Platz nicht, bekommen die flexiblen 0 (das Dock scrollt),
///   nie eine negative Hoehe.
public enum BarFlex {
    public static func slots(available: Double, heights: [Double?], spacing: Double) -> [BarSlot] {
        let fixed = heights.compactMap { $0 }
        let flexible = heights.count - fixed.count
        let gaps = Double(max(heights.count - 1, 0)) * spacing
        let free = available - fixed.reduce(0, +) - gaps
        let share = flexible > 0 ? max(free, 0) / Double(flexible) : 0
        var y = 0.0
        return heights.map { height in
            let slot = BarSlot(y: y, height: height ?? share)
            y += slot.height + spacing
            return slot
        }
    }
}
