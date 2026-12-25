/// Leiste oben ueber der Menueleiste auf einem Bildschirm mit Kamera-Notch:
/// nichts soll unter der Notch liegen. `gap` ist der Bereich der Notch in
/// denselben Koordinaten wie die Plaetze.
public enum NotchGap {
    /// Plaetze aus `BarFlex.slots`, gerechnet mit der um die Notch
    /// gekuerzten Laenge, auf die volle Laenge verteilt: was hinter der
    /// Notch beginnt, rueckt um ihre Breite weiter. Ein flexibler Platz, der
    /// sie ueberspannt, wird um ihre Breite laenger (das Dock laesst die
    /// Luecke selbst frei, `row`). Ein fester, der in sie hineinragte,
    /// beginnt hinter ihr, und alles danach rueckt mit.
    public static func spread(_ slots: [BarSlot], flexible: [Bool], gap: ClosedRange<Double>) -> [BarSlot] {
        let w = gap.upperBound - gap.lowerBound
        let a = gap.lowerBound
        var push = 0.0
        var passed = false
        return zip(slots, flexible).map { slot, flex in
            var s = slot
            s.y += push
            if passed {
                s.y += w
                return s
            }
            let end = s.y + s.height
            if end <= a { return s }
            passed = true
            if s.y >= a {
                s.y += w
            } else if flex {
                s.height += w
            } else {
                push += a - s.y
                s.y = a + w
            }
            return s
        }
    }

    /// Anfaenge einer Reihe von Teilen mit `widths`, mittig in `lo...hi`,
    /// die nie in `gap` liegen: ein Teil, das hineinragen wuerde, beginnt
    /// hinter der Luecke. Liegt die Luecke in der Reihe, zaehlt ihre Breite
    /// beim Mitteln mit.
    public static func row(widths: [Double], spacing: Double, lo: Double, hi: Double,
                           gap: ClosedRange<Double>?) -> [Double] {
        let total = widths.reduce(0, +) + Double(max(widths.count - 1, 0)) * spacing
        func place(_ start: Double) -> [Double] {
            var x = start
            return widths.map { w in
                if let gap, x < gap.upperBound, x + w > gap.lowerBound { x = gap.upperBound }
                defer { x += w + spacing }
                return x
            }
        }
        let plain = place((lo + hi - total) / 2)
        guard let gap, let first = plain.first, let lastX = plain.last, let lastW = widths.last else { return plain }
        let span = lastX + lastW - first
        guard span > total + 0.5 || (first < gap.upperBound && lastX + lastW > gap.lowerBound) else { return plain }
        return place((lo + hi - span) / 2)
    }
}
