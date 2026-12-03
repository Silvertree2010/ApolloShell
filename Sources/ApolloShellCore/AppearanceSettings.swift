import Foundation

public struct AppearanceSettings: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable, CaseIterable {
        case theme, light, dark, system
    }

    public var mode = Mode.theme
    public var accent: String?
    public var barWidth: Double?
    public var textSize: Double?
    public var cardRadius: Double?
    public var animationSpeed: Double?
    public var animations = true
    public var glass = true

    public static let barWidths = 32.0...64.0
    public static let textSizes = 11.0...17.0
    public static let cardRadii = 0.0...32.0
    public static let speeds = 0.5...2.0

    public init() {}

    public init(from decoder: any Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.mode, into: &mode)
        let a: String? = c.lenient(.accent)
        accent = a.flatMap { Self.hex($0) == nil ? nil : $0 }
        barWidth = (c.lenient(.barWidth) as Double?).map { Self.clamp($0, Self.barWidths) }
        textSize = (c.lenient(.textSize) as Double?).map { Self.clamp($0, Self.textSizes) }
        cardRadius = (c.lenient(.cardRadius) as Double?).map { Self.clamp($0, Self.cardRadii) }
        animationSpeed = (c.lenient(.animationSpeed) as Double?).map { Self.clamp($0, Self.speeds) }
        c.lenient(.animations, into: &animations)
        c.lenient(.glass, into: &glass)
    }

    static func clamp(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }

    public static func hex(_ s: String) -> UInt32? {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("#") { t.removeFirst() }
        guard t.count == 6, t.allSatisfy(\.isHexDigit), let v = UInt32(t, radix: 16) else { return nil }
        return v
    }

    public var values: [String: ThemeValue] {
        var v: [String: ThemeValue] = [:]
        if let a = accent.flatMap(Self.hex) { v[ThemeColorToken.accent.name] = .color(ThemeColor(hex: a)) }
        if let b = barWidth { v[ThemeNumberToken.barWidth.name] = .number(b) }
        if let t = textSize { v[ThemeNumberToken.fontSize.name] = .number(t) }
        if let r = cardRadius { v[ThemeNumberToken.cardRadius.name] = .number(r) }
        if let s = animationSpeed { v[ThemeNumberToken.animationSpeed.name] = .number(s) }
        if !animations { v[ThemeFlagToken.animations.name] = .flag(false) }
        if !glass { v[ThemeFlagToken.glass.name] = .flag(false) }
        switch mode {
        case .theme: break
        case .light: v[ThemeOptionToken.appearance.name] = .option("light")
        case .dark: v[ThemeOptionToken.appearance.name] = .option("dark")
        case .system: v[ThemeOptionToken.appearance.name] = .option("auto")
        }
        return v
    }

    public var isDefault: Bool { self == AppearanceSettings() }
}

extension Theme {
    public func overlaid(_ a: AppearanceSettings) -> Theme {
        let v = a.values
        guard !v.isEmpty else { return self }
        return Theme(identifier: identifier, formatVersion: formatVersion, issues: issues,
                     lightValues: lightValues.merging(v) { _, n in n },
                     darkValues: darkValues.merging(v) { _, n in n }, icons: icons)
    }
}
