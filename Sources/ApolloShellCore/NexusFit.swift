/// Wie eine Nexus-Zeile (Beschriftung links, Bedienelement rechts) in die
/// Breite passt. Ersetzt `ViewThatFits`, das jede Variante samt Menue
/// einzeln aufbaut und misst.
public enum SplitFit: Equatable, Sendable {
    /// Nebeneinander, die Beschriftung bekommt `label` Punkte.
    case row(label: Double)
    /// Beschriftung oben, Bedienelement rechts darunter.
    case stack

    public static let slot = 250.0
    public static let gap = 12.0
    public static let stackGap = 9.0

    /// `width == nil`: ideale Breite, also nebeneinander mit voller Spalte.
    public static func pick(width: Double?, label: Double, trailing: Double) -> SplitFit {
        guard let width else { return .row(label: slot) }
        if slot + gap + trailing <= width { return .row(label: slot) }
        if label + gap + trailing <= width { return .row(label: label) }
        return .stack
    }
}
