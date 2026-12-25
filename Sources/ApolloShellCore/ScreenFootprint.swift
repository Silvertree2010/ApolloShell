import CoreGraphics

public struct ScreenFootprint: Equatable, Sendable {
    public var display: UInt32
    public var frame: CGRect
    public var visibleFrame: CGRect
    public var info: ScreenInfo

    public init(display: UInt32, frame: CGRect, visibleFrame: CGRect, info: ScreenInfo) {
        self.display = display
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.info = info
    }

    public static func needsRebuild(built: [ScreenFootprint]?, now: [ScreenFootprint]) -> Bool {
        guard !now.isEmpty else { return false }
        return built != now
    }
}
