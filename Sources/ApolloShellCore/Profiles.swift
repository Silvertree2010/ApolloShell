import Foundation

public struct ProfileSnapshot: Codable, Equatable, Sendable {
    public var bar: ShellSettings.Bar
    public var features: ShellSettings.Features
    public var appearance: AppearanceSettings
    public var background: ShellSettings.Background
    public var theme: ThemeSettings
    public var mode: ShellMode
    public var hover: HoverSettings
    public var dashboardScale: Double

    public init(_ s: ShellSettings) {
        bar = s.bar
        features = s.features
        appearance = s.appearance
        background = s.background
        theme = s.theme
        mode = s.mode
        hover = s.hover
        dashboardScale = s.dashboardScale
    }

    public init(from decoder: any Decoder) throws {
        self.init(ShellSettings())
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.bar, into: &bar)
        c.lenient(.features, into: &features)
        c.lenient(.appearance, into: &appearance)
        c.lenient(.background, into: &background)
        c.lenient(.theme, into: &theme)
        c.lenient(.mode, into: &mode)
        c.lenient(.hover, into: &hover)
        dashboardScale = BentoGeometry.clampedUserScale(c.lenient(.dashboardScale) ?? 1)
    }

    public func apply(to s: inout ShellSettings) {
        s.bar = bar
        s.features = features
        s.appearance = appearance
        s.background = background
        s.theme = theme
        s.mode = mode
        s.hover = hover
        s.dashboardScale = dashboardScale
    }
}

public struct ShellProfile: Codable, Equatable, Sendable, Identifiable {
    public enum Trigger: String, Codable, Sendable, CaseIterable {
        case manual, focus, display
    }

    public var id: String
    public var name: String
    public var snap: ProfileSnapshot
    public var trigger = Trigger.manual
    public var display: String?

    public init(id: String = UUID().uuidString, name: String, snap: ProfileSnapshot, trigger: Trigger = .manual, display: String? = nil) {
        self.id = id
        self.name = name
        self.snap = snap
        self.trigger = trigger
        self.display = display
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = c.lenient(.name) ?? "Profile"
        snap = c.lenient(.snap) ?? ProfileSnapshot(ShellSettings())
        trigger = c.lenient(.trigger) ?? .manual
        display = c.lenient(.display)
    }

    public func matches(focus: Bool, displays: Set<String>) -> Bool {
        switch trigger {
        case .manual: false
        case .focus: focus
        case .display: display.map(displays.contains) ?? false
        }
    }
}

public struct ProfileSettings: Codable, Equatable, Sendable {
    public var list: [ShellProfile] = []
    public var active: String?
    public var restore: ProfileSnapshot?

    public init() {}

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        list = (c.lenient(.list) as LenientList<ShellProfile>?)?.values ?? []
        active = c.lenient(.active)
        restore = c.lenient(.restore)
    }

    public var usesFocus: Bool { list.contains { $0.trigger == .focus } }
}

public enum ProfileRules {
    public static func save(_ name: String, from s: inout ShellSettings) -> ShellProfile {
        let p = ShellProfile(name: name, snap: ProfileSnapshot(s))
        s.profiles.list.append(p)
        return p
    }

    public static func update(_ id: String, from s: inout ShellSettings) {
        guard let i = s.profiles.list.firstIndex(where: { $0.id == id }) else { return }
        s.profiles.list[i].snap = ProfileSnapshot(s)
    }

    public static func apply(_ id: String, to s: inout ShellSettings) {
        guard let p = s.profiles.list.first(where: { $0.id == id }) else { return }
        p.snap.apply(to: &s)
        s.profiles.active = id
        s.profiles.restore = nil
    }

    public static func remove(_ id: String, from s: inout ShellSettings) {
        s.profiles.list.removeAll { $0.id == id }
        if s.profiles.active == id {
            s.profiles.active = nil
            if let r = s.profiles.restore { r.apply(to: &s) }
            s.profiles.restore = nil
        }
    }

    public static func step(_ s: inout ShellSettings, focus: Bool, displays: Set<String>) {
        let want = s.profiles.list.first { $0.matches(focus: focus, displays: displays) }
        if let want {
            guard s.profiles.active != want.id || s.profiles.restore == nil else { return }
            if s.profiles.restore == nil { s.profiles.restore = ProfileSnapshot(s) }
            want.snap.apply(to: &s)
            s.profiles.active = want.id
        } else if let r = s.profiles.restore {
            r.apply(to: &s)
            s.profiles.restore = nil
            s.profiles.active = nil
        }
    }
}
