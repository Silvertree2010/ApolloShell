import CoreGraphics

/// Kante, an der die Leiste steht (Nexus > Leiste > Position).
///
/// Rechts wird alles von links gespiegelt gerechnet: dieselbe Rechnung, nur
/// mit an der Mitte des Bildschirms gespiegelten Rechtecken (`mirrored`).
/// Oben und unten sind dieselbe Rechnung mit vertauschten Achsen
/// (`transposed`): oben entspricht links, unten entspricht rechts.
public enum BarSide: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom

    public var isHorizontal: Bool { self == .top || self == .bottom }

    /// Die senkrechte Kante, auf die diese Kante beim Vertauschen der Achsen faellt.
    public var vertical: BarSide {
        switch self {
        case .left, .top: .left
        case .right, .bottom: .right
        }
    }

    /// `rect` an der senkrechten Mittellinie von `bounds` gespiegelt. Ihre
    /// eigene Umkehrung.
    public static func mirrored(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.minX + bounds.maxX - rect.maxX, y: rect.minY, width: rect.width, height: rect.height)
    }

    /// x und y vertauscht. Ihre eigene Umkehrung.
    public static func transposed(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minY, y: rect.minX, width: rect.height, height: rect.width)
    }
}
