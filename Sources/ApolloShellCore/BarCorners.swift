import CoreGraphics

public struct BarEnds: Equatable, Sendable {
    public var start: Bool
    public var end: Bool

    public static let none = BarEnds(start: false, end: false)

    public init(start: Bool, end: Bool) {
        self.start = start
        self.end = end
    }

    public func union(_ o: BarEnds) -> BarEnds {
        BarEnds(start: start || o.start, end: end || o.end)
    }
}

public enum BarCorners {
    public static func square(side: BarSide, strip: CGRect, panel: CGRect, radius: CGFloat,
                              margin: CGFloat = 0, slack: CGFloat = 1) -> BarEnds {
        guard radius > 0, !strip.isEmpty, panel.width > 0, panel.height > 0 else { return .none }
        let touch: Bool = switch side {
        case .left: abs(panel.minX - strip.maxX) <= slack
        case .right: abs(panel.maxX - strip.minX) <= slack
        case .top: abs(panel.maxY - strip.minY) <= slack
        case .bottom: abs(panel.minY - strip.maxY) <= slack
        }
        guard touch else { return .none }
        let reach = radius + max(0, margin)
        if side.isHorizontal {
            guard panel.maxX > strip.minX, panel.minX < strip.maxX else { return .none }
            return BarEnds(start: panel.minX <= strip.minX + reach, end: panel.maxX >= strip.maxX - reach)
        }
        guard panel.maxY > strip.minY, panel.minY < strip.maxY else { return .none }
        return BarEnds(start: panel.maxY >= strip.maxY - reach, end: panel.minY <= strip.minY + reach)
    }

    public static func square(side: BarSide, strip: CGRect, panels: [(rect: CGRect, margin: CGFloat)],
                              radius: CGFloat) -> BarEnds {
        panels.reduce(.none) { $0.union(square(side: side, strip: strip, panel: $1.rect, radius: radius, margin: $1.margin)) }
    }

    public static func radii(_ ends: BarEnds, radius: CGFloat) -> (start: CGFloat, end: CGFloat) {
        (ends.start ? 0 : radius, ends.end ? 0 : radius)
    }
}
