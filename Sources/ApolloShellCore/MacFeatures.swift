import CoreGraphics
import Foundation

public enum ScreenCorner: String, CaseIterable, Sendable {
    case topLeft = "tl"
    case topRight = "tr"
    case bottomLeft = "bl"
    case bottomRight = "br"

    public var isTop: Bool { self == .topLeft || self == .topRight }
    public var isLeft: Bool { self == .topLeft || self == .bottomLeft }

    public var mirrored: ScreenCorner {
        switch self {
        case .topLeft: .topRight
        case .topRight: .topLeft
        case .bottomLeft: .bottomRight
        case .bottomRight: .bottomLeft
        }
    }

    public func point(in s: CGRect) -> CGPoint {
        CGPoint(x: isLeft ? s.minX : s.maxX, y: isTop ? s.maxY : s.minY)
    }
}

public struct HotCorners: Equatable, Sendable {
    public static let domain = "com.apple.dock"
    public static let reach: CGFloat = 32
    public static var keys: [String] { ScreenCorner.allCases.map(key) }

    public static func key(_ c: ScreenCorner) -> String { "wvous-\(c.rawValue)-corner" }

    public var actions: [ScreenCorner: Int]

    public init(_ actions: [ScreenCorner: Int] = [:]) {
        self.actions = actions
    }

    public init(prefs: [String: Any]) {
        var a: [ScreenCorner: Int] = [:]
        for c in ScreenCorner.allCases {
            if let v = MacPrefValue.int(prefs[Self.key(c)]) { a[c] = v }
        }
        self.init(a)
    }

    public static let none = HotCorners()

    public func action(_ c: ScreenCorner) -> Int { actions[c] ?? 0 }

    public func isReserved(_ c: ScreenCorner) -> Bool { action(c) > 1 }

    public var mirrored: HotCorners {
        HotCorners(Dictionary(uniqueKeysWithValues: actions.map { ($0.key.mirrored, $0.value) }))
    }

    public var reserved: [ScreenCorner] { ScreenCorner.allCases.filter(isReserved) }

    public static func corner(near p: CGPoint, in s: CGRect, reach: CGFloat = reach) -> ScreenCorner? {
        ScreenCorner.allCases.first { c in
            let q = c.point(in: s)
            return abs(p.x - q.x) <= reach && abs(p.y - q.y) <= reach
        }
    }

    public func isReserved(_ p: CGPoint, in s: CGRect, reach: CGFloat = reach) -> Bool {
        reserved.contains { c in
            let q = c.point(in: s)
            return abs(p.x - q.x) <= reach && abs(p.y - q.y) <= reach
        }
    }

    public func trimmed(_ r: CGRect, in s: CGRect, reach: CGFloat = reach) -> CGRect {
        var r = r
        for c in reserved {
            let q = c.point(in: s)
            let box = CGRect(x: c.isLeft ? q.x - 1 : q.x - reach, y: c.isTop ? q.y - reach : q.y - 1,
                             width: reach + 1, height: reach + 1)
            guard r.intersects(box) else { continue }
            if r.width >= r.height {
                if c.isLeft { r = cut(r, minX: q.x + reach) } else { r = cut(r, maxX: q.x - reach) }
            } else {
                if c.isTop { r = cut(r, maxY: q.y - reach) } else { r = cut(r, minY: q.y + reach) }
            }
        }
        return r
    }

    private func cut(_ r: CGRect, minX: CGFloat? = nil, maxX: CGFloat? = nil,
                     minY: CGFloat? = nil, maxY: CGFloat? = nil) -> CGRect {
        let x0 = max(r.minX, minX ?? r.minX), x1 = min(r.maxX, maxX ?? r.maxX)
        let y0 = max(r.minY, minY ?? r.minY), y1 = min(r.maxY, maxY ?? r.maxY)
        return CGRect(x: x0, y: y0, width: max(x1 - x0, 0), height: max(y1 - y0, 0))
    }
}

public struct WindowManagerPrefs: Equatable, Sendable {
    public static let domain = "com.apple.WindowManager"
    public static let keys = ["GloballyEnabled", "AutoHide", "EnableTilingByEdgeDrag", "EnableTopTilingByEdgeDrag",
                              "EnableTilingOptionAccelerator", "EnableTiledWindowMargins"]
    public static let tileMargin: CGFloat = 16

    public var stageManager = false
    public var stripHidden = false
    public var edgeTiling = true
    public var topTiling = true
    public var optionTiling = true
    public var tileMargins = true

    public init() {}

    public init(prefs: [String: Any]) {
        let b = { (k: String, d: Bool) in MacPrefValue.bool(prefs[k]) ?? d }
        stageManager = b("GloballyEnabled", false)
        stripHidden = b("AutoHide", false)
        edgeTiling = b("EnableTilingByEdgeDrag", true)
        topTiling = b("EnableTopTilingByEdgeDrag", true)
        optionTiling = b("EnableTilingOptionAccelerator", true)
        tileMargins = b("EnableTiledWindowMargins", true)
    }

    public var stripShown: Bool { stageManager && !stripHidden }

    public var edgeGap: CGFloat { tileMargins ? Self.tileMargin : 0 }

    public func stripCovered(by side: BarSide) -> Bool { stripShown && side == .left }
}

public enum MacPrefValue {
    public static func int(_ v: Any?) -> Int? {
        switch v {
        case let n as NSNumber: n.intValue
        case let s as String: Int(s)
        default: nil
        }
    }

    public static func bool(_ v: Any?) -> Bool? {
        switch v {
        case let n as NSNumber: n.boolValue
        case let s as String: ["1", "true", "yes"].contains(s.lowercased()) ? true
            : ["0", "false", "no"].contains(s.lowercased()) ? false : nil
        default: nil
        }
    }
}
