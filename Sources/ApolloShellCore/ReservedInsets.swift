import CoreGraphics

public struct ReservedInsets: Equatable, Sendable {
    public var top: CGFloat = 0
    public var left: CGFloat = 0
    public var bottom: CGFloat = 0
    public var right: CGFloat = 0

    public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    public init(strip: CGRect, in screen: CGRect, side: BarSide) {
        guard strip.width > 0, strip.height > 0 else { return }
        switch side {
        case .left: left = max(strip.maxX - screen.minX, 0)
        case .right: right = max(screen.maxX - strip.minX, 0)
        case .top: top = max(screen.maxY - strip.minY, 0)
        case .bottom: bottom = max(strip.maxY - screen.minY, 0)
        }
    }
}
