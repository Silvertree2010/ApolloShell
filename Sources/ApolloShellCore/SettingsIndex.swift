import Foundation

public struct SettingDef: Sendable, Identifiable {
    public enum Kind: Sendable, Equatable {
        case toggle
        case choice([Opt])
        case link
    }

    public struct Opt: Sendable, Equatable, Identifiable {
        public let id: String
        public let title: String
    }

    public let id: String
    public let page: String
    public let group: String
    public let title: String
    public let help: String
    public let keys: [String]
    public let kind: Kind
    public let parent: String?
    var off: String? = nil
    var when: (@Sendable (ShellSettings) -> Bool)? = nil
    let rd: @Sendable (ShellSettings) -> String
    let wr: @Sendable (inout ShellSettings, String) -> Void

    public func value(in s: ShellSettings) -> String { rd(s) }

    public func isOn(in s: ShellSettings) -> Bool { rd(s) == "1" }

    public func write(_ v: String, to s: inout ShellSettings) {
        guard kind != .link else { return }
        if case .choice(let o) = kind, !o.contains(where: { $0.id == v }) { return }
        wr(&s, v)
    }

    public func toggle(in s: inout ShellSettings) {
        guard kind == .toggle else { return }
        wr(&s, isOn(in: s) ? "0" : "1")
    }

    public var standard: String { rd(.firstLaunch) }

    public func modified(in s: ShellSettings) -> Bool {
        kind != .link && rd(s) != standard
    }

    public func reset(in s: inout ShellSettings) {
        guard kind != .link else { return }
        wr(&s, standard)
    }

    public func active(in s: ShellSettings) -> Bool {
        switch kind {
        case .toggle: isOn(in: s)
        case .choice: off.map { rd(s) != $0 } ?? true
        case .link: true
        }
    }

    public func applies(in s: ShellSettings) -> Bool {
        when?(s) ?? true
    }

    public func enabled(in s: ShellSettings) -> Bool {
        guard applies(in: s) else { return false }
        guard let p = parent, let d = SettingsIndex.find(p) else { return true }
        return d.active(in: s) && d.enabled(in: s)
    }

    public func action(in s: ShellSettings) -> String {
        switch kind {
        case .toggle: (isOn(in: s) ? "Turn Off " : "Turn On ") + title
        case .choice: title + ": " + label(in: s)
        case .link: title
        }
    }

    public func label(in s: ShellSettings) -> String {
        switch kind {
        case .toggle: isOn(in: s) ? "On" : "Off"
        case .choice(let o): o.first { $0.id == rd(s) }?.title ?? rd(s)
        case .link: ""
        }
    }
}

public struct SettingsQuery: Sendable, Equatable {
    public var words: [String]
    public var modified: Bool

    public init(_ raw: String) {
        var m = false
        var w: [String] = []
        for t in raw.split(whereSeparator: { $0 == " " || $0 == "\t" }) {
            let l = SettingsIndex.fold(String(t))
            if l.hasPrefix("@") {
                if "@modified".hasPrefix(l), l.count >= 2 { m = true }
                continue
            }
            if !l.isEmpty { w.append(l) }
        }
        words = w
        modified = m
    }

    public var isEmpty: Bool { words.isEmpty && !modified }
}

public struct SettingsPage: Sendable, Equatable {
    public let id: String
    public let title: String
    public let keys: [String]

    public init(id: String, title: String, keys: [String] = []) {
        self.id = id
        self.title = title
        self.keys = keys
    }
}

public enum SettingsHit: Sendable, Identifiable {
    case page(SettingsPage, Int)
    case setting(SettingDef, Int)

    public var id: String {
        switch self {
        case .page(let p, _): "page:" + p.id
        case .setting(let d, _): d.id
        }
    }

    public var score: Int {
        switch self {
        case .page(_, let s), .setting(_, let s): s
        }
    }

    public var page: String {
        switch self {
        case .page(let p, _): p.id
        case .setting(let d, _): d.page
        }
    }
}

public enum SettingsIndex {
    public static func find(_ id: String) -> SettingDef? { byID[id] }

    static let byID: [String: SettingDef] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    public static func on(page: String, group: String? = nil) -> [SettingDef] {
        all.filter { $0.page == page && (group == nil || $0.group == group) }
    }

    public static func modified(in s: ShellSettings) -> [SettingDef] {
        all.filter { $0.modified(in: s) }
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func tier(_ w: String, title: String, group: String, keys: [String], help: String) -> Int {
        let t = fold(title)
        if t == w { return 100 }
        if t.hasPrefix(w) { return 90 }
        let tw = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if tw.contains(where: { $0.hasPrefix(w) }) { return 80 }
        let deep = w.count >= 3
        if deep, t.contains(w) { return 60 }
        let g = fold(group)
        if g.hasPrefix(w) { return 50 }
        if deep, g.contains(w) { return 45 }
        let k = keys.map(fold)
        if k.contains(where: { $0.hasPrefix(w) }) { return 40 }
        if deep, k.contains(where: { $0.contains(w) }) { return 35 }
        if w.count >= 4, fold(help).contains(w) { return 20 }
        return 0
    }

    static func score(_ q: SettingsQuery, title: String, group: String, keys: [String], help: String) -> Int? {
        guard !q.words.isEmpty else { return 1 }
        var lo = Int.max
        for w in q.words {
            let t = tier(w, title: title, group: group, keys: keys, help: help)
            if t == 0 { return nil }
            lo = min(lo, t)
        }
        return lo
    }

    public static func search(_ raw: String, in s: ShellSettings, pages: [SettingsPage]) -> [SettingsHit] {
        let q = SettingsQuery(raw)
        guard !q.isEmpty else { return [] }
        var out: [(SettingsHit, Int)] = []
        var n = 0
        if !q.modified {
            for p in pages {
                if let sc = score(q, title: p.title, group: "", keys: p.keys, help: "") {
                    out.append((.page(p, sc + 5), n))
                }
                n += 1
            }
        }
        let names = Dictionary(pages.map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
        for d in all {
            n += 1
            if q.modified && !d.modified(in: s) { continue }
            guard let sc = score(q, title: d.title, group: d.group + " " + (names[d.page] ?? ""), keys: d.keys, help: d.help)
            else { continue }
            out.append((.setting(d, sc), n))
        }
        return out.sorted { a, b in a.0.score == b.0.score ? a.1 < b.1 : a.0.score > b.0.score }.map(\.0)
    }

    public static func actions(_ raw: String, in s: ShellSettings, limit: Int = 8) -> [SettingDef] {
        var out: [SettingDef] = []
        for h in search(raw, in: s, pages: []) {
            guard case .setting(let d, let sc) = h, sc >= 35, d.enabled(in: s) else { continue }
            out.append(d)
            if out.count == limit { break }
        }
        return out
    }

    public static func counts(_ hits: [SettingsHit]) -> [String: Int] {
        var c: [String: Int] = [:]
        for h in hits { c[h.page, default: 0] += 1 }
        return c
    }

    static func tg(_ id: String, _ page: String, _ group: String, _ title: String, _ help: String = "",
                   _ keys: [String] = [], parent: String? = nil, when: (@Sendable (ShellSettings) -> Bool)? = nil,
                   _ get: @escaping @Sendable (ShellSettings) -> Bool,
                   _ set: @escaping @Sendable (inout ShellSettings, Bool) -> Void) -> SettingDef {
        SettingDef(id: id, page: page, group: group, title: title, help: help, keys: keys, kind: .toggle, parent: parent,
                   when: when, rd: { get($0) ? "1" : "0" }, wr: { set(&$0, $1 == "1") })
    }

    static func ch(_ id: String, _ page: String, _ group: String, _ title: String, _ help: String = "",
                   _ keys: [String] = [], parent: String? = nil, off: String? = nil, _ opts: [(String, String)],
                   _ get: @escaping @Sendable (ShellSettings) -> String,
                   _ set: @escaping @Sendable (inout ShellSettings, String) -> Void) -> SettingDef {
        SettingDef(id: id, page: page, group: group, title: title, help: help, keys: keys,
                   kind: .choice(opts.map { SettingDef.Opt(id: $0.0, title: $0.1) }), parent: parent, off: off,
                   rd: get, wr: set)
    }

    static func ln(_ id: String, _ page: String, _ group: String, _ title: String, _ help: String = "",
                   _ keys: [String] = []) -> SettingDef {
        SettingDef(id: id, page: page, group: group, title: title, help: help, keys: keys, kind: .link, parent: nil,
                   rd: { _ in "" }, wr: { _, _ in })
    }

    static func near(_ v: Double, _ o: [Double]) -> String {
        let n = o.min { abs($0 - v) < abs($1 - v) } ?? v
        return String(n)
    }

    static func num(_ id: String, _ page: String, _ group: String, _ title: String, _ help: String = "",
                    _ keys: [String] = [], parent: String? = nil, _ opts: [(Double, String)],
                    _ get: @escaping @Sendable (ShellSettings) -> Double,
                    _ set: @escaping @Sendable (inout ShellSettings, Double) -> Void) -> SettingDef {
        let vals = opts.map(\.0)
        return ch(id, page, group, title, help, keys, parent: parent, opts.map { (String($0.0), $0.1) },
                  { near(get($0), vals) }, { s, v in if let d = Double(v) { set(&s, d) } })
    }

    static func soundOpts() -> [(String, String)] {
        [("", "None")] + SoundSettings.system.map { ($0, $0) }
    }

    static var notifications: [SettingDef] {
        NotificationCatalog.all.flatMap { e -> [SettingDef] in
            let id = e.id
            var out = [tg(e.settingID, "notifications", "Events", e.title, "", e.keys,
                          { $0.toasts.isOn(id) }, { $0.toasts.set(id, $1) })]
            if let t = e.threshold {
                out.append(num(e.settingID + ".at", "notifications", "Events", e.title + ": " + t.title, "",
                               e.keys + ["threshold", "level", "percent"], parent: e.settingID, t.options,
                               { $0.toasts.threshold(id) ?? t.standard }, { $0.toasts.setThreshold(id, $1) }))
            }
            return out
        }
    }

    static var soundDefs: [SettingDef] {
        SoundSettings.all.map { e in
            let id = e.id
            return ch("sound." + id, "sounds", "Events", e.title, "", ["sound", "chime", "alert", "tone"] + (id == "timer" ? ["pomodoro", "alarm", "timer sound"] : []),
                      soundOpts(), { $0.sounds.sound(id) ?? "" }, { $0.sounds.set(id, $1) })
        }
    }

    public static let all: [SettingDef] = base + notifications + soundDefs + tail

    static let base: [SettingDef] = [
        ln("start.login", "general", "Start", "Start at Login", "", ["autostart", "login item", "boot"]),
        ch("dock.mode", "general", "Dock", "Apple's Dock",
           "If ApolloShell is force-quit, the Dock stays hidden until it starts again.",
           ["apple dock", "autohide", "hide"], off: "show",
           [("show", "Show"), ("running", "Hide While Running"), ("always", "Always Hide")],
           { DockMode.of($0.appleDockHiding).rawValue },
           { s, v in DockMode(rawValue: v)?.apply(to: &s.appleDockHiding) }),
        ln("perm.ax", "general", "Permissions", "Accessibility", "", ["permission", "privacy", "access"]),
        ln("perm.events", "general", "Permissions", "System Events", "", ["permission", "automation", "apple events"]),
        ln("perm.screen", "general", "Permissions", "Screen Recording", "", ["permission", "privacy", "capture", "thumbnails"]),
        ln("files.manager", "general", "Default Apps", "File Manager", "", ["finder", "forklift", "files", "default apps"]),
        ch("region.unit", "general", "Region", "Temperature", "", ["celsius", "fahrenheit", "degrees", "temperature unit", "weather"],
           [("system", "Like macOS"), ("Celsius", "Celsius"), ("Fahrenheit", "Fahrenheit")],
           { $0.region.temperature }, { $0.region.temperature = $1 }),
        ch("region.clock", "general", "Region", "Time Format", "", ["24-hour", "12-hour", "am", "pm", "clock"],
           [("system", "Like macOS"), ("h24", "24-Hour"), ("h12", "12-Hour")],
           { $0.region.clock.rawValue }, { $0.region.clock = RegionSettings.Clock(rawValue: $1) ?? .system }),
        ch("region.week", "general", "Region", "First Day of Week", "", ["monday", "sunday", "calendar", "weekday"],
           [("0", "Like macOS"), ("2", "Monday"), ("1", "Sunday"), ("7", "Saturday")],
           { String($0.region.weekStart) }, { $0.region.weekStart = Int($1) ?? 0 }),
        tg("bar.hover", "general", "Hover", "Bar Popouts", "",
           ["status", "wifi", "sound", "battery", "pointer", "popouts on hover"], { $0.features.popoutHover }, { $0.features.popoutHover = $1 }),
        tg("hover.dash", "general", "Hover", "Dashboard", "",
           ["edge", "pointer", "mouse", "dashboard on hover"], parent: "shell.dash", { $0.features.dashboardHover }, { $0.features.dashboardHover = $1 }),
        tg("hover.qa", "general", "Hover", "Quick Actions", "",
           ["hot corner", "utilities", "pointer", "quick actions on hover"], parent: "shell.qa", { $0.features.utilitiesHover }, { $0.features.utilitiesHover = $1 }),
        tg("hover.attached", "general", "Hover", "Panels at the Bar",
           "When the bar sits at the same edge, resting the pointer on the bar opens the Dashboard or Quick Actions. Hot corners stay free.",
           ["attached", "bar", "dashboard", "quick actions", "pointer", "open from bar on hover"],
           { $0.features.attachedHover }, { $0.features.attachedHover = $1 }),
        num("hover.delay", "general", "Hover", "Delay", "", ["wait", "dwell", "slow", "fast", "pointer"],
            HoverSettings.choices, { $0.hover.delay ?? -1 }, { $0.hover.delay = $1 < 0 ? nil : $1 }),

        ln("keys.global", "hotKeys", "Global", "Global Shortcuts", "", ["hotkey", "keyboard", "shortcut", "launcher", "dashboard", "nexus"]),
        ln("keys.presets", "hotKeys", "Presets", "Shortcut Presets", "", ["hyper", "karabiner", "f20"]),

        ln("bar.blocks", "bar", "Building Blocks", "Building Blocks", "",
           ["dock", "spaces", "clock", "status", "wifi", "bluetooth", "battery", "sound", "weather", "media", "gap", "app button", "power", "icon size", "smart groups", "window previews", "app badges", "badges",
            "temperature", "fan", "fans", "sensors", "disk", "storage", "cpu"]),
        ln("bar.custom", "bar", "Custom Blocks", "Custom Blocks", "",
           ["custom", "shell", "command", "script", "sketchybar", "plugin", "output", "interval", "terminal"]),
        ln("bar.screens", "bar", "Screens", "Screens", "", ["display", "monitor", "external"]),
        ch("bar.side", "bar", "Placement", "Position", "", ["left", "right", "top", "bottom", "edge", "side", "horizontal"],
           [("left", "Left"), ("right", "Right"), ("top", "Top"), ("bottom", "Bottom")],
           { $0.bar.side.rawValue }, { $0.bar.side = BarSide(rawValue: $1) ?? .left }),
        tg("bar.overMenu", "bar", "Placement", "Over Menu Bar",
           "Cover the menu bar instead of sitting below it.",
           ["menu bar", "menubar", "top", "overlay", "cover"], when: { $0.bar.side == .top },
           { $0.bar.overMenuBar }, { $0.bar.overMenuBar = $1 }),
        tg("bar.clear", "bar", "Placement", "Keep Windows Clear",
           "Turn off if a third-party tool like yabai arranges your windows.",
           ["tiling", "window manager", "overlap", "stage manager", "tiles"], { $0.bar.keepWindowsClear }, { $0.bar.keepWindowsClear = $1 }),

        ln("qa.cards", "utilities", "Cards", "Quick Actions Cards", "",
           ["utilities", "keep awake", "focus", "shortcut", "toggle", "sound", "control center", "temperature", "fan",
            "drives", "eject", "volume mixer", "app volume", "mute app", "sleep", "screen saver"]),

        ch("bar.fullscreen", "bar", "Behavior", "Visibility", "",
           ["fullscreen", "full screen", "games", "video", "hide"],
           [("always", "Always"), ("fullscreen", "Hide in Full Screen")],
           { $0.features.hideBarInFullscreen ? "fullscreen" : "always" }, { $0.features.hideBarInFullscreen = $1 == "fullscreen" }),

        num("launcher.size", "launcher", "Window", "Size", "", ["bigger", "smaller", "width", "height"],
            [(0.85, "Compact"), (1.0, "Standard"), (1.15, "Large"), (1.3, "Extra Large")],
            { $0.launcher.size }, { $0.launcher.size = $1 }),
        ln("launcher.pinned", "launcher", "Pinned Apps", "Pinned Apps", "", ["favorites", "pin", "order"]),

        ln("launcher.sources", "launcher", "Search Sources", "Search Sources", "",
           ["order", "sort", "results", "apps", "emoji", "units"]),
        tg("launcher.calc", "launcher", "Search Sources", "Calculator", "",
           ["calculator", "math", "numbers", "math in search"], { $0.launcher.sources.isOn(.calc) }, { $0.launcher.sources.set(.calc, $1) }),
        tg("launcher.files", "launcher", "Search Sources", "Files", "",
           ["files", "documents", "spotlight", "file search"], { $0.launcher.sources.isOn(.files) }, { $0.launcher.sources.set(.files, $1) }),
        tg("launcher.settings", "launcher", "Search Sources", "Settings", "",
           ["nexus", "preferences", "options"], { $0.launcher.sources.isOn(.settings) }, { $0.launcher.sources.set(.settings, $1) }),
        tg("launcher.clipsrc", "launcher", "Search Sources", "Clipboard", "",
           ["clipboard", "copied", "paste"], parent: "launcher.clip",
           { $0.launcher.sources.isOn(.clipboard) }, { $0.launcher.sources.set(.clipboard, $1) }),
        tg("launcher.clip", "launcher", "Clipboard", "Clipboard History",
           "Off clears the history.", ["clipboard", "copy", "paste", "privacy"], { $0.features.clipboardHistory }, { $0.features.clipboardHistory = $1 }),
        ch("launcher.cliplimit", "launcher", "Clipboard", "Keep", "", ["clipboard", "length", "entries", "items", "history size"],
           parent: "launcher.clip", [("20", "20 Items"), ("40", "40 Items"), ("100", "100 Items"), ("200", "200 Items")],
           { s in ["20", "40", "100", "200"].min { abs(Int($0)! - s.launcher.clipLimit) < abs(Int($1)! - s.launcher.clipLimit) }! },
           { $0.launcher.clipLimit = Int($1) ?? 40 }),
        ln("launcher.clipignore", "launcher", "Clipboard", "Ignored Apps", "",
           ["password", "1password", "bitwarden", "keychain", "privacy", "exclude"]),

        ln("dash.edit", "dashboard", "Pages", "Edit Dashboard", "", ["widgets", "bento", "pages", "layout", "sensors", "temperature", "fans", "drives"]),
        ln("dash.weather", "dashboard", "Weather Source", "Weather Source", "", ["open-meteo", "met norway", "yr", "wttr", "forecast"]),

        tg("lyrics.on", "lyrics", "Lyrics", "Lyrics",
           "Asks lrclib.net once per new song.",
           ["songtext", "karaoke", "lrclib", "music", "spotify"], { $0.lyrics.enabled }, { $0.lyrics.enabled = $1 }),
        tg("lyrics.desktop", "lyrics", "Desktop", "Desktop Lyrics", "",
           ["wallpaper", "floating", "overlay"], parent: "lyrics.on", { $0.lyrics.desktop }, { $0.lyrics.desktop = $1 }),
        ch("lyrics.edge", "lyrics", "Desktop", "Position", "", ["bottom", "center", "top"],
           parent: "lyrics.desktop", [("bottom", "Bottom"), ("center", "Center"), ("top", "Top")],
           { $0.lyrics.desktopEdge.rawValue }, { $0.lyrics.desktopEdge = ShellSettings.LyricsEdge(rawValue: $1) ?? .bottom }),
        num("lyrics.size", "lyrics", "Desktop", "Text Size", "", ["font", "bigger", "smaller", "font size"],
            parent: "lyrics.desktop", [(0.8, "Small"), (1.0, "Medium"), (1.25, "Large"), (1.5, "Huge")],
            { $0.lyrics.size }, { $0.lyrics.size = $1 }),
        tg("lyrics.above", "lyrics", "Desktop", "Above Windows", "",
           ["always on top", "front"], parent: "lyrics.desktop", { $0.lyrics.desktopAbove }, { $0.lyrics.desktopAbove = $1 }),
        tg("lyrics.mood", "lyrics", "Feel", "Style by Mood",
           "",
           ["genre", "font", "animation", "rap", "metal"], parent: "lyrics.on", { $0.lyrics.moodStyles }, { $0.lyrics.moodStyles = $1 }),
        tg("lyrics.audio", "lyrics", "Feel", "Analyze Audio",
           "Live pulse and auto sync. Needs Screen Recording, nothing is recorded.",
           ["beat", "audio", "visualizer", "screen recording", "live pulse", "auto sync", "offset", "delay", "timing"],
           parent: "lyrics.on", { $0.lyrics.audio }, { $0.lyrics.livePulse = $1; $0.lyrics.autoSync = $1 }),

        tg("shell.bar", "bar", "Bar", "Bar",
           "Shortcuts and the menu bar icon still work.", ["sidebar", "hide", "dock", "panel"], { $0.features.bar }, { $0.features.bar = $1 }),
        tg("shell.dash", "dashboard", "Dashboard", "Dashboard", "",
           ["widgets", "hide", "panel"], { $0.features.dashboard }, { $0.features.dashboard = $1 }),
        tg("shell.qa", "utilities", "Quick Actions", "Quick Actions", "",
           ["utilities", "hide", "panel"], { $0.features.utilities }, { $0.features.utilities = $1 }),
        tg("shell.menu", "general", "Menu Bar", "Menu Bar Icon",
           "Without it, open ApolloShell again to reach Nexus.", ["status item", "menu bar", "tray"], { $0.features.menuBarIcon }, { $0.features.menuBarIcon = $1 }),

        tg("desk.clock", "desktop", "Clock", "Desktop Clock", "",
           ["time", "date", "wallpaper"], { $0.background.desktopClock }, { $0.background.desktopClock = $1 }),
        ch("desk.corner", "desktop", "Clock", "Position", "", ["corner", "place", "clock"], parent: "desk.clock",
           [("auto", "Opposite the Bar"), ("bottomRight", "Bottom Right"), ("bottomLeft", "Bottom Left"),
            ("topRight", "Top Right"), ("topLeft", "Top Left")],
           { $0.background.clockCorner.rawValue },
           { $0.background.clockCorner = ShellSettings.ClockCorner(rawValue: $1) ?? .auto }),
        num("desk.size", "desktop", "Clock", "Size", "", ["big", "small", "clock size"], parent: "desk.clock",
            [(0.7, "Small"), (1.0, "Medium"), (1.3, "Large"), (1.6, "Huge")],
            { $0.background.clockSize }, { $0.background.clockSize = $1 }),
        ch("desk.format", "desktop", "Clock", "Shows", "", ["month", "weekday", "day", "date", "format", "custom"], parent: "desk.clock",
           [("time", "Time"), ("date", "Time and Date"), ("custom", "Custom")],
           { ClockStyle.of($0.background).rawValue }, { s, v in ClockStyle(rawValue: v)?.apply(to: &s.background) }),
        ch("osd.mode", "desktop", "OSD", "Volume and Brightness", "ApolloShell needs Accessibility.",
           ["osd", "volume", "brightness", "caps lock", "hud", "media keys", "system hud", "replace macos osd"], off: "macos",
           [("macos", "macOS"), ("apollo", "ApolloShell"), ("both", "Both")],
           { OSDMode.of($0.features).rawValue }, { s, v in OSDMode(rawValue: v)?.apply(to: &s.features) }),
        num("osd.duration", "desktop", "OSD", "OSD Stays For", "", ["duration", "hide", "seconds"], parent: "osd.mode",
            [(1, "1 s"), (2, "2 s"), (3, "3 s"), (5, "5 s")],
            { $0.toasts.osdDuration }, { $0.toasts.osdDuration = $1 }),
        num("dash.size", "dashboard", "Dashboard", "Size", "", ["scale", "zoom", "bigger", "smaller"], parent: "shell.dash",
            [(0.8, "Small"), (1.0, "Medium"), (1.2, "Large"), (1.4, "Extra Large")],
            { $0.dashboardScale }, { $0.dashboardScale = BentoGeometry.clampedUserScale($1) }),
        num("toast.duration", "notifications", "Toasts", "Toasts Stay For", "", ["duration", "notification", "seconds"],
            [(3, "3 s"), (5, "5 s"), (8, "8 s"), (12, "12 s")],
            { $0.toasts.duration }, { $0.toasts.duration = $1 }),
    ]

    static let tail: [SettingDef] = [
        ch("look.mode", "themes", "Look", "Light or Dark", "", ["appearance", "dark mode", "light mode", "theme"],
           [("theme", "From Theme"), ("system", "System"), ("light", "Light"), ("dark", "Dark")],
           { $0.appearance.mode.rawValue }, { $0.appearance.mode = AppearanceSettings.Mode(rawValue: $1) ?? .theme }),
        ln("look.accent", "themes", "Look", "Accent Color", "", ["color", "tint", "highlight"]),
        tg("look.glass", "themes", "Look", "Liquid Glass", "Off, or Reduce Transparency in macOS, draws plain surfaces.",
           ["glass", "blur", "transparency", "material"], { $0.appearance.glass }, { $0.appearance.glass = $1 }),
        ln("look.bar", "themes", "Size", "Bar Thickness", "", ["bar width", "bar height", "size", "thin", "thick"]),
        ln("look.text", "themes", "Size", "Text Size", "", ["font", "bigger", "smaller", "zoom"]),
        ln("look.corners", "themes", "Size", "Card Corners", "", ["radius", "rounded", "square"]),
        ch("look.motion", "themes", "Motion", "Animations", "Reduce Motion in macOS turns them off.",
           ["motion", "reduce motion", "speed", "fast", "slow", "duration", "animation speed"],
           [("off", "Off"), ("slow", "Slow"), ("normal", "Normal"), ("fast", "Fast")],
           { MotionLevel.of($0.appearance).rawValue }, { s, v in MotionLevel(rawValue: v)?.apply(to: &s.appearance) }),
        ln("theme.list", "themes", "Theme", "Theme", "", ["css", "color", "font", "dark", "light", "appearance"]),
        ln("theme.market", "themes", "Marketplace", "Marketplace", "", ["download", "community"]),
        ch("nexus.look", "themes", "Nexus", "Nexus Look", "", ["settings window", "style", "glass"],
           [("graphite", "Graphite"), ("glass", "Glass"), ("plain", "Plain")],
           { $0.nexus.look.rawValue }, { $0.nexus.look = ShellSettings.NexusLook(rawValue: $1) ?? .graphite }),

        ln("upd.status", "about", "Updates", "Check for Updates", "", ["version", "release", "sparkle", "homebrew", "upgrade"]),
        ch("upd.mode", "about", "Updates", "Updates", "",
           ["update", "upgrade", "check automatically", "install automatically"],
           [("off", "Off"), ("notify", "Notify Only"), ("auto", "Install Automatically")],
           { UpdateMode.of($0.updates).rawValue }, { s, v in UpdateMode(rawValue: v)?.apply(to: &s.updates) }),
        ch("crash.mode", "about", "Crash Reports", "Send Crash Reports",
           "No files, names or device IDs.",
           ["privacy", "telemetry", "diagnostics"], [("ask", "Ask Each Time"), ("always", "Always"), ("never", "Never")],
           { $0.crashReports.mode.rawValue }, { $0.crashReports.mode = CrashReportSettings.Mode(rawValue: $1) ?? .ask }),
        ln("about.system", "about", "System", "System", "", ["macos", "chip", "uptime", "kernel"]),
        ln("about.intro", "about", "Introduction", "Show Introduction", "", ["onboarding", "welcome", "tour"]),
        ln("adv.mode", "advanced", "Mode", "Mode", "", ["launcher only", "bar only", "full shell", "minimal", "spotlight"]),
        ln("adv.profiles", "advanced", "Profiles", "Profiles", "", ["profile", "focus", "work", "presentation", "situation", "display"]),
        ln("adv.backup", "advanced", "Backup", "Export and Import Settings", "", ["backup", "json", "restore", "transfer"]),
        ln("adv.reset", "advanced", "Reset", "Reset All Settings", "", ["defaults", "factory"]),
        ln("adv.remove", "advanced", "Reset", "Uninstall ApolloShell", "", ["remove", "delete"]),
    ]
}
