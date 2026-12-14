import Foundation

public struct HoverSettings: Codable, Equatable, Sendable {
    public var delay: Double?

    public static let delays = 0.0...1.5
    public static let choices: [(Double, String)] = [(-1, "Standard"), (0, "None"), (0.15, "Short"), (0.3, "Medium"), (0.6, "Long")]

    public init(delay: Double? = nil) {
        self.delay = delay
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        delay = (c.lenient(.delay) as Double?).map { min(max($0, Self.delays.lowerBound), Self.delays.upperBound) }
    }

    public func delay(_ standard: Double) -> Double {
        delay ?? standard
    }
}

public struct HoverDwell: Equatable, Sendable {
    public private(set) var since: Double?

    public init() {}

    public mutating func step(inArea: Bool, now: Double, delay: Double) -> Bool {
        guard inArea else {
            since = nil
            return false
        }
        if delay <= 0 { return true }
        let s = since ?? now
        since = s
        return now - s >= delay
    }

    public var waiting: Bool { since != nil }

    public mutating func reset() { since = nil }
}

public struct RegionSettings: Codable, Equatable, Sendable {
    public enum Clock: String, Codable, Sendable, CaseIterable {
        case system, h24, h12
    }

    public var temperature = "system"
    public var clock = Clock.system
    public var weekStart = 0

    public static let temperatures = ["system", "Celsius", "Fahrenheit"]
    public static let firstLaunch = RegionSettings()
    public static let existingInstall = RegionSettings(clock: .h24, weekStart: 2)

    public init(temperature: String = "system", clock: Clock = .system, weekStart: Int = 0) {
        self.temperature = temperature
        self.clock = clock
        self.weekStart = weekStart
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let t: String = c.lenient(.temperature) ?? "system"
        temperature = Self.temperatures.contains(t) ? t : "system"
        c.lenient(.clock, into: &clock)
        let w: Int = c.lenient(.weekStart) ?? 0
        weekStart = (0...7).contains(w) ? w : 0
    }

    public static func systemTwelveHour(_ locale: Locale) -> Bool {
        let f = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "H"
        let bare = f.split(separator: "'", omittingEmptySubsequences: false).enumerated().filter { $0.offset % 2 == 0 }.map(\.element).joined()
        return bare.contains("a") || bare.contains("h") || bare.contains("K")
    }

    public func twelveHour(_ locale: Locale = .current) -> Bool {
        switch clock {
        case .system: Self.systemTwelveHour(locale)
        case .h24: false
        case .h12: true
        }
    }

    public func calendar(_ base: Calendar = .current) -> Calendar {
        var c = base
        if (1...7).contains(weekStart) { c.firstWeekday = weekStart }
        return c
    }
}

public struct SoundEvent: Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let standard: String

    public init(id: String, title: String, standard: String = "") {
        self.id = id
        self.title = title
        self.standard = standard
    }
}

public struct SoundSettings: Codable, Equatable, Sendable {
    public var events: [String: String] = [:]

    public static let system = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse",
                                "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]

    public static var all: [SoundEvent] {
        [SoundEvent(id: "timer", title: "Timer Done", standard: "Glass")]
            + NotificationCatalog.all.map { SoundEvent(id: $0.id, title: $0.title) }
    }

    public init(events: [String: String] = [:]) {
        self.events = events
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let e: [String: String] = c.lenient(.events) ?? [:]
        events = e.filter { $0.value.isEmpty || Self.system.contains($0.value) }
    }

    public func sound(_ id: String) -> String? {
        let v = events[id] ?? Self.all.first { $0.id == id }?.standard ?? ""
        return v.isEmpty ? nil : v
    }

    public mutating func set(_ id: String, _ name: String) {
        guard name.isEmpty || Self.system.contains(name) else { return }
        let std = Self.all.first { $0.id == id }?.standard ?? ""
        events[id] = name == std ? nil : name
    }
}

public struct NotificationEvent: Sendable, Identifiable {
    public struct Threshold: Sendable {
        public let title: String
        public let options: [(Double, String)]
        public let standard: Double

        public init(title: String, options: [(Double, String)], standard: Double) {
            self.title = title
            self.options = options
            self.standard = standard
        }
    }

    public let id: String
    public let title: String
    public let keys: [String]
    public let standard: Bool
    public let threshold: Threshold?

    public init(id: String, title: String, keys: [String] = [], standard: Bool = false, threshold: Threshold? = nil) {
        self.id = id
        self.title = title
        self.keys = keys
        self.standard = standard
        self.threshold = threshold
    }

    public var settingID: String { "toast." + id }
}

public enum NotificationCatalog {
    public static let all: [NotificationEvent] = [
        NotificationEvent(id: "charger", title: "Charger", keys: ["notification", "power", "charging"], standard: true),
        NotificationEvent(id: "battery", title: "Battery Warnings", keys: ["notification", "low battery"], standard: true,
                          threshold: .init(title: "Warn Below", options: [(30, "30 %"), (20, "20 %"), (15, "15 %"), (10, "10 %")],
                                           standard: 20)),
        NotificationEvent(id: "out", title: "Audio Output", keys: ["notification", "headphones", "speakers", "airpods"], standard: true),
        NotificationEvent(id: "in", title: "Audio Input", keys: ["notification", "microphone"], standard: true),
        NotificationEvent(id: "disk", title: "Disk Almost Full", keys: ["notification", "storage", "space", "ssd", "free"], standard: true,
                          threshold: .init(title: "Warn Below", options: [(5, "5 GB"), (10, "10 GB"), (20, "20 GB"), (50, "50 GB"), (100, "100 GB")],
                                           standard: 10)),
        NotificationEvent(id: "health", title: "Battery Health", keys: ["notification", "capacity", "service", "cycle"], standard: true,
                          threshold: .init(title: "Warn Below", options: [(90, "90 %"), (85, "85 %"), (80, "80 %"), (70, "70 %")],
                                           standard: 80)),
        NotificationEvent(id: "thermal", title: "Overheating", keys: ["notification", "temperature", "thermal", "throttling", "hot"],
                          threshold: .init(title: "Warn At", options: [(2, "Serious"), (3, "Critical")], standard: 2)),
        NotificationEvent(id: "memory", title: "Memory Pressure", keys: ["notification", "ram", "memory", "swap"],
                          threshold: .init(title: "Warn At", options: [(1, "Warning"), (2, "Critical")], standard: 2)),
        NotificationEvent(id: "net", title: "Network Lost", keys: ["notification", "wifi", "internet", "offline", "online"]),
        NotificationEvent(id: "vpn", title: "VPN", keys: ["notification", "tunnel", "wireguard", "tailscale"]),
        NotificationEvent(id: "btbattery", title: "Bluetooth Battery", keys: ["notification", "airpods", "keyboard", "mouse", "headphones"],
                          threshold: .init(title: "Warn Below", options: [(30, "30 %"), (20, "20 %"), (10, "10 %"), (5, "5 %")],
                                           standard: 20)),
    ]

    public static func find(_ id: String) -> NotificationEvent? { all.first { $0.id == id } }
}

public enum LauncherSource: String, Codable, Sendable, CaseIterable, Identifiable {
    case calc, apps, files, settings, clipboard

    public var id: Self { self }

    public var title: String {
        switch self {
        case .calc: "Calculator"
        case .apps: "Apps"
        case .files: "Files"
        case .settings: "Settings"
        case .clipboard: "Clipboard"
        }
    }

    public var symbol: String {
        switch self {
        case .calc: "equal.circle"
        case .apps: "square.grid.2x2"
        case .files: "doc"
        case .settings: "gearshape"
        case .clipboard: "doc.on.clipboard"
        }
    }

    public var standard: Bool { self != .settings && self != .clipboard }
}

public struct LauncherSourceEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: LauncherSource
    public var on: Bool

    public init(_ id: LauncherSource, on: Bool) {
        self.id = id
        self.on = on
    }
}

public struct LauncherSources: Codable, Equatable, Sendable {
    public var list: [LauncherSourceEntry]

    public static let standard = LauncherSources(list: LauncherSource.allCases.map { LauncherSourceEntry($0, on: $0.standard) })

    public init(list: [LauncherSourceEntry]) {
        self.list = Self.normalized(list)
    }

    public init(from decoder: any Decoder) throws {
        let l = (try? LenientList<LauncherSourceEntry>(from: decoder))?.values ?? Self.standard.list
        list = Self.normalized(l)
    }

    public func encode(to encoder: any Encoder) throws {
        try list.encode(to: encoder)
    }

    static func normalized(_ l: [LauncherSourceEntry]) -> [LauncherSourceEntry] {
        var seen = Set<LauncherSource>()
        var out = l.filter { seen.insert($0.id).inserted }
        for s in LauncherSource.allCases where !seen.contains(s) {
            out.append(LauncherSourceEntry(s, on: s.standard))
        }
        return out
    }

    public func isOn(_ s: LauncherSource) -> Bool {
        list.first { $0.id == s }?.on ?? s.standard
    }

    public mutating func set(_ s: LauncherSource, _ on: Bool) {
        guard let i = list.firstIndex(where: { $0.id == s }) else { return }
        list[i].on = on
    }

    public mutating func move(fromOffsets o: IndexSet, toOffset t: Int) {
        var l = list
        let moved = o.sorted().map { l[$0] }
        for i in o.sorted(by: >) { l.remove(at: i) }
        let dst = t - o.filter { $0 < t }.count
        l.insert(contentsOf: moved, at: max(0, min(dst, l.count)))
        list = l
    }

    public var active: [LauncherSource] { list.filter(\.on).map(\.id) }
}

public enum ShellMode: String, Codable, Sendable, CaseIterable {
    case full, bar
}

public enum UpdateMode: String, Sendable, CaseIterable {
    case off, notify, auto

    public static func of(_ u: UpdateSettings) -> UpdateMode {
        !u.checkAutomatically ? .off : (u.installAutomatically ? .auto : .notify)
    }

    public func apply(to u: inout UpdateSettings) {
        u.checkAutomatically = self != .off
        if self != .off { u.installAutomatically = self == .auto }
    }
}

public enum MotionLevel: String, Sendable, CaseIterable {
    case off, slow, normal, fast

    public static let speeds: [MotionLevel: Double] = [.slow: 0.75, .fast: 1.5]

    public static func of(_ a: AppearanceSettings) -> MotionLevel {
        guard a.animations else { return .off }
        guard let s = a.animationSpeed, abs(s - 1) > 0.01 else { return .normal }
        return s < 1 ? .slow : .fast
    }

    public func apply(to a: inout AppearanceSettings) {
        a.animations = self != .off
        switch self {
        case .off: break
        case .normal: a.animationSpeed = nil
        case .slow, .fast: a.animationSpeed = Self.speeds[self]
        }
    }
}

public enum OSDMode: String, Sendable, CaseIterable {
    case macos, apollo, both

    public static func of(_ f: ShellSettings.Features) -> OSDMode {
        !f.osd ? .macos : (f.replaceSystemOSD ? .apollo : .both)
    }

    public func apply(to f: inout ShellSettings.Features) {
        f.osd = self != .macos
        if self != .macos { f.replaceSystemOSD = self == .apollo }
    }
}

public enum DockMode: String, Sendable, CaseIterable {
    case show, running, always

    public static func of(_ d: AppleDockHidingSettings) -> DockMode {
        d.keepHidden ? .always : (d.hideWhileRunning ? .running : .show)
    }

    public func apply(to d: inout AppleDockHidingSettings) {
        d.hideWhileRunning = self != .show
        d.keepHidden = self == .always
    }
}

public enum ClockStyle: String, Sendable, CaseIterable {
    case time, date, custom

    public static let standardFormat = "HH:mm"

    public static func of(_ b: ShellSettings.Background) -> ClockStyle {
        b.clockFormat != nil ? .custom : (b.clockDate ? .date : .time)
    }

    public func apply(to b: inout ShellSettings.Background) {
        switch self {
        case .time: b.clockDate = false; b.clockFormat = nil
        case .date: b.clockDate = true; b.clockFormat = nil
        case .custom: b.clockFormat = b.clockFormat ?? Self.standardFormat
        }
    }
}

public enum PasswordApps {
    public static let standard = [
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
        "org.keepassxc.keepassxc", "com.apple.Passwords", "me.proton.pass.electron",
        "com.dashlane.dashlanephonefinal", "com.lastpass.lastpassmacdesktop", "in.sinew.Enpass-Desktop",
    ]
}

public enum ClipRule {
    public static let secretTypes: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"]

    public static func keeps(types: [String], text: String?, app: String?, ignore: [String]) -> Bool {
        guard !types.contains(where: secretTypes.contains), let s = text else { return false }
        if let a = app, ignore.contains(a) { return false }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && t.count < 20_000
    }
}
