import ApolloShellCore
import SwiftUI

/// Aktuelle Zeit fuer die Schreibtisch-Uhr.
@MainActor
@Observable
final class DesktopClockModel {
    var now = Date()
    var scale = 1.0
    var date = true
    var twelve = false
    var format: String?
}

/// Schreibtisch-Uhr wie Caelestia (modules/background/DesktopClock.qml):
/// links Stunde:Minute gross und fett, ein senkrechter Strich, rechts
/// untereinander MONAT / TT / Wochentag. Keine Sekunden. Groessen aus dem
/// Quellcode: Zeit 28 x 3 = 84 pt fett, Doppelpunkt duenner mit 80 %,
/// Monat 16 fett mit Laufweite 4, Tag 28 mittel (2), Wochentag 16 (2).
/// Schatten 70 %. Schrift SF Rounded statt Rubik.
struct DesktopClockView: View {
    let model: DesktopClockModel

    private static let locale = Locale.current
    private static let fmt = DateFormatter()

    static func custom(_ d: Date, _ f: String) -> String {
        fmt.locale = locale
        fmt.dateFormat = f
        return fmt.string(from: d)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            if let f = model.format {
                Text(Self.custom(model.now, f))
                    .font(.system(size: 64 * model.scale, weight: .bold, design: .rounded))
                    .monospacedDigit()
            } else {
            HStack(spacing: 0) {
                Text(BarClock.hour(model.now, calendar: .current, twelveHour: model.twelve))
                Text(":").fontWeight(.regular).opacity(0.8)
                Text(model.now, format: .dateTime.minute(.twoDigits).locale(Self.locale))
            }
            .font(.system(size: 84 * model.scale, weight: .bold, design: .rounded))
            .monospacedDigit()
            }

            if model.date && model.format == nil {
            Capsule()
                .fill(Color.white.opacity(0.55))
                .frame(width: 3, height: 86 * model.scale)

            VStack(alignment: .leading, spacing: 2) {
                Text(model.now.formatted(.dateTime.month(.wide).locale(Self.locale)).uppercased())
                    .font(.system(size: 16 * model.scale, weight: .bold))
                    .tracking(4)
                Text(model.now, format: .dateTime.day(.twoDigits).locale(Self.locale))
                    .font(.system(size: 28 * model.scale, weight: .medium, design: .rounded))
                    .tracking(2)
                Text(model.now.formatted(.dateTime.weekday(.wide).locale(Self.locale)))
                    .font(.system(size: 16 * model.scale))
                    .tracking(2)
                    .opacity(0.85)
            }
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.7), radius: 10)
        .fixedSize()
        .padding(24) // Platz fuer den Schatten, sonst wird er abgeschnitten
    }
}
