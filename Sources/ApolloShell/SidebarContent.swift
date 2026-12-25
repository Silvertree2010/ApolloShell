import AppKit
import ApolloShellCore
import SwiftUI

/// Inhalt der linken Leiste: die Bausteine aus Nexus > Leiste
/// (settings.bar.layout) von oben nach unten, jeder ueber `BarModuleView`.
///
/// Die Vorgabe (Vorlage "Caelestia") ist Caelestias Leiste (logo,
/// workspaces, spacer, activeWindow, spacer, tray, clock, statusIcons,
/// power): Dashboard, Spaces, Dock, Uhr, Utilities, Statuskapsel,
/// Ausschalten. Das Dock steht dort, wo bei Caelestia das aktive Fenster
/// steht; einen Tray gibt es nicht, an seiner Stelle sitzt Utilities.
///
/// Die Modelle der sieben alten Bausteine laufen immer (so ist ein wieder
/// hinzugefuegter sofort aktuell); CPU und Wetter messen nur, solange ihr
/// Baustein zu sehen ist.
struct SidebarContent: View {
    let settings: ShellSettingsStore
    let context: BarModuleContext

    @Environment(\.shellStyle) private var style
    @Environment(\.barSide) private var side
    @Environment(\.barNotch) private var notch
    private let edit = BarEdit.shared

    var body: some View {
        let entries = settings.settings.bar.layout.visibleEntries(settings.settings.shown)
        let pad = style.barPadding(10)
        // Mit Theme bestimmen `--apollo-bar-item-spacing` und
        // `--apollo-bar-padding` den Abstand der Bausteine und den Rand.
        BarStack(spacing: style.barItemSpacing(8), horizontal: side.isHorizontal,
                 notch: notch.map { ($0.lowerBound - pad)...($0.upperBound - pad) }) {
            ForEach(entries) { entry in
                BarModuleView(entry: entry, context: context)
                    .modifier(BarEditFrame(entry: entry, store: settings, edit: edit))
                    .layoutValue(key: BarFlexible.self, value: entry.flexible)
                    .zIndex(entry.kind == .gap ? 1 : 0)
            }
        }
        .overlay(alignment: .topLeading) {
            if let id = edit.dragging, let e = entries.first(where: { $0.id == id }) {
                BarModuleView(entry: e, context: context)
                    .modifier(EditGhost(at: CGPoint(x: edit.pointer.x - edit.grab.x, y: edit.pointer.y - edit.grab.y),
                                        size: edit.held, out: edit.outside))
            }
        }
        .coordinateSpace(.named(BarEdit.space))
        .contentShape(.rect)
        .contextMenu {
            if !edit.isOn {
                Button("Edit Bar…") { edit.begin(settings) }
                Button("Bar Settings…") { LauncherActions.openSetting("bar") }
            }
        }
        .onGeometryChange(for: CGFloat.self) { side.isHorizontal ? $0.size.height : $0.size.width } action: { edit.depth = $0 }
        // An beiden Enden 10: vor dem Baukasten sass dieser Rand am
        // Dashboard- und am Ausschalt-Symbol - als Rand der Leiste gilt er
        // fuer jede Anordnung.
        .padding(side.isHorizontal ? .horizontal : .vertical, pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Umsortieren in Nexus gleitet sichtbar, statt zu springen.
        .animation(SidebarMotion.spatial, value: entries.map(\.id))
    }
}

/// Die Bausteine untereinander, 8 auseinander. Feste bekommen ihre Hoehe,
/// den Rest teilen sich die flexiblen (Dock, Abstand) zu gleichen Teilen -
/// Regeln und Tests in `BarFlex`. Eigenes Layout statt VStack: dort haengt
/// die Verteilung unter mehreren flexiblen von deren Mindest- und
/// Idealgroessen ab (ein Dock mit Scrollliste gegen einen leeren Abstand);
/// hier ist sie festgelegt. Mit genau einem flexiblen ist es dasselbe wie
/// der VStack vor dem Baukasten (Bildprobe: pixelgleich).
struct BarStack: Layout {
    var spacing: CGFloat = 8
    /// Leiste oben oder unten: nebeneinander statt untereinander.
    var horizontal = false
    /// Waagrecht: Bereich der Notch, x ab Anfang des Stapels.
    var notch: ClosedRange<CGFloat>?

    private func length(_ s: CGSize) -> CGFloat { horizontal ? s.width : s.height }
    private func depth(_ s: CGSize) -> CGFloat { horizontal ? s.height : s.width }
    private func proposal(depth d: CGFloat?, length l: CGFloat?) -> ProposedViewSize {
        horizontal ? ProposedViewSize(width: l, height: d) : ProposedViewSize(width: d, height: l)
    }

    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let pd = horizontal ? p.height : p.width
        let pl = horizontal ? p.width : p.height
        let d = pd ?? subviews.map { depth($0.sizeThatFits(.unspecified)) }.max() ?? 0
        let l: CGFloat
        if let pl {
            l = pl
        } else {
            // Ideal: nur die festen, flexible zaehlen 0.
            let fixed = subviews.filter { !$0[BarFlexible.self] }
                .map { length($0.sizeThatFits(proposal(depth: d, length: nil))) }
            l = fixed.reduce(0, +) + CGFloat(max(subviews.count - 1, 0)) * spacing
        }
        return horizontal ? CGSize(width: l, height: d) : CGSize(width: d, height: l)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let d = horizontal ? bounds.height : bounds.width
        let lengths: [Double?] = subviews.map { subview in
            subview[BarFlexible.self]
                ? nil
                : Double(length(subview.sizeThatFits(proposal(depth: d, length: nil))))
        }
        let full = Double(horizontal ? bounds.width : bounds.height)
        var slots = BarFlex.slots(available: full, heights: lengths, spacing: Double(spacing))
        if horizontal, let notch, notch.lowerBound > 0, Double(notch.upperBound) < full {
            let gap = Double(notch.lowerBound)...Double(notch.upperBound)
            slots = NotchGap.spread(
                BarFlex.slots(available: full - (gap.upperBound - gap.lowerBound), heights: lengths,
                              spacing: Double(spacing)),
                flexible: lengths.map { $0 == nil }, gap: gap)
        }
        for (subview, slot) in zip(subviews, slots) {
            if horizontal {
                subview.place(at: CGPoint(x: bounds.minX + slot.y, y: bounds.midY), anchor: .leading,
                              proposal: ProposedViewSize(width: slot.height, height: d))
            } else {
                subview.place(at: CGPoint(x: bounds.midX, y: bounds.minY + slot.y), anchor: .top,
                              proposal: ProposedViewSize(width: d, height: slot.height))
            }
        }
    }
}

/// Markiert einen Baustein als flexibel fuer `BarStack`.
struct BarFlexible: LayoutValueKey {
    static let defaultValue = false
}

/// Ein Baustein nach seiner Art - die eine Stelle, an der jede Art ihre
/// Ansicht bekommt. Eine neue Art braucht hier einen Fall (der Compiler
/// verlangt ihn), in ApolloShellCore ihre Optionen und in Nexus deren Editor.
///
/// Bausteine, die nichts zeigen koennen (Spaces ohne Schreibtisch-Liste,
/// Akku am Desktop-Mac), zeichnen nichts und bekommen dann auch keinen
/// Abstand - wie im VStack vorher.
struct BarModuleView: View {
    let entry: BarEntry
    let context: BarModuleContext
    @Environment(\.barSide) private var side

    var body: some View {
        switch entry.module {
        case .dashboardButton:
            SidebarIcon(help: String(localized: "Dashboard (SUPER+D)"), action: context.onDashboard) {
                ThemedIcon("bar-dashboard", fallback: "square.grid.2x2")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
        case .workspaces(let options):
            SidebarSpaces(model: context.spaces, style: options.style, onSelect: context.onSelectSpace)
        case .dock(let options):
            // Fuellt die Hoehe zwischen oberer und unterer Gruppe und steht
            // dort mittig - die zwei Spacer von Caelestia.
            SidebarDock(model: context.dock, options: options)
                .layoutValue(key: BarFlexible.self, value: true)
        case .clock(let options):
            SidebarClock(model: context.clock, showIcon: options.showIcon, showDate: options.showDate,
                         twelveHour: ShellFlags.settings.region.twelveHour())
                // Klick oeffnet das Dashboard mit dem Kalender.
                .contentShape(.rect)
                .onTapGesture { context.onDashboard() }
        case .utilitiesButton:
            SidebarIcon(help: String(localized: "Quick Actions"), action: context.onUtilities) {
                // Mit `icons/bar-utilities.png` im Theme steht dort dieses Bild.
                ThemedIcon("bar-utilities")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
        case .statusIcons(let options):
            StatusCapsule(status: context.status, options: options)
        case .power:
            SidebarIcon(help: String(localized: "Session"), action: context.onPower) {
                ThemedIcon("bar-power")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
        case .spacer:
            Color.clear
                .layoutValue(key: BarFlexible.self, value: true)
                .accessibilityHidden(true)
        case .gap(let options):
            Color.clear
                .frame(width: side.isHorizontal ? options.height : 1, height: side.isHorizontal ? 1 : options.height)
                .accessibilityHidden(true)
        case .divider:
            // Wie der Strich im Dock zwischen angehefteten und laufenden.
            Capsule()
                .fill(Color.primary.opacity(0.18))
                .frame(width: side.isHorizontal ? 2 : 20, height: side.isHorizontal ? 20 : 2)
                .accessibilityHidden(true)
        case .appButton(let options):
            BarAppButton(bundleID: options.bundleID, onOpen: context.onOpenApp)
        case .battery(let options):
            BarBatteryModule(status: context.status, options: options) { context.onDashboardTab(.performance) }
        case .cpu(let options):
            BarCPUModule(model: context.cpu, options: options) { context.onDashboardTab(.performance) }
        case .weather(let options):
            BarWeatherModule(feed: context.weather, options: options) { context.onDashboardTab(.weather) }
        case .mediaButton:
            SidebarIcon(help: String(localized: "Media"), action: { context.onDashboardTab(.media) }) {
                Image(systemName: "music.note")
                    .font(.system(size: 15, weight: .semibold))
            }
        case .temperature(let options):
            BarTemperatureModule(model: .shared, options: options) { context.onDashboardTab(.performance) }
        case .fans:
            BarFanModule(model: .shared) { context.onDashboardTab(.performance) }
        case .disk(let options):
            BarDiskModule(model: .shared, options: options) { context.onDashboardTab(.performance) }
        case .custom(let options):
            BarCustomModule(options: options)
        }
    }
}

/// Die Statussymbole untereinander in einer Kapsel mit leicht abgesetztem
/// Hintergrund (Caelestia: StatusIcons, radius "full"). Welche, bestimmt
/// Nexus; ist keins uebrig, faellt die Kapsel ganz weg.
/// Ein Klick oeffnet das Detailfenster daneben (`StatusPopout`); das
/// Symbol des offenen bleibt hinterlegt. Das Modell kommt aus der Umgebung -
/// fehlt es (Vorschau, Bildproben), sind die Symbole nur Anzeige.
private struct StatusCapsule: View {
    let status: StatusModel
    var options = BarStatusIconsOptions()
    @Environment(StatusPopoutModel.self) private var popout: StatusPopoutModel?
    @Environment(\.barSide) private var side

    var body: some View {
        let battery = options.showBattery ? StatusGlyphs.batterySymbol(status.battery) : nil
        if options.showSound || options.showWifi || options.showBluetooth || battery != nil {
            BarAxisStack(spacing: 2) {
                if options.showSound {
                    popoutIcon(.sound, help: String(localized: "Sound")) {
                        ThemedIcon("status-sound", fallback: "speaker.wave.2.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 16, height: 16)
                    }
                }
                if options.showWifi {
                    let wifi = StatusGlyphs.wifi(powerOn: status.wifiOn, rssi: status.wifiRSSI)
                    popoutIcon(.wifi, help: wifiHelp) {
                        // Theme: icons/status-wifi.png bzw. status-wifi-off.png.
                        ThemedIcon(status.wifiOn == false ? "status-wifi-off" : "status-wifi",
                                   fallback: wifi.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 16, height: 16)
                    }
                }
                if options.showBluetooth {
                    popoutIcon(.bluetooth, help: bluetoothHelp) {
                        // Ohne Theme das gezeichnete Zeichen (SF Symbols hat
                        // keins fuer Bluetooth), mit Theme dessen Bild.
                        BluetoothGlyph(on: status.bluetoothOn != false)
                    }
                }
                if let battery {
                    popoutIcon(.battery, help: StatusGlyphs.batteryText(status.battery)) {
                        ThemedIcon(status.battery?.charging == true ? "status-battery-charging" : "status-battery",
                                   fallback: battery)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 15, height: 15)
                            .rotationEffect(.degrees(side.isHorizontal ? 0 : -90))
                    }
                }
            }
            .padding(side.isHorizontal ? .horizontal : .vertical, 4)
            .background(Color.primary.opacity(0.08), in: .capsule)
        }
    }

    /// Symbolknopf, der seinen Rahmen fuer die Lage des Popouts meldet.
    private func popoutIcon<Glyph: View>(
        _ kind: StatusPopoutKind, help: String, @ViewBuilder glyph: @escaping () -> Glyph
    ) -> some View {
        let active = popout?.isOpen == true && popout?.shown == kind
        var icon = SidebarIcon(help: help, action: { popout?.onIconClick(kind) }, round: true, content: glyph)
        icon.onHover = { popout?.onIconHover(kind, $0) }
        return icon
            .background(Color.primary.opacity(active ? 0.14 : 0), in: .circle)
            .animation(.easeOut(duration: 0.12), value: active)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { popout?.iconFrames[kind] = $0 }
    }

    private var wifiHelp: String {
        guard status.wifiOn else { return String(localized: "Wi-Fi Off") }
        guard let rssi = status.wifiRSSI, rssi != 0 else { return String(localized: "Wi-Fi On, Not Connected") }
        return String(localized: "Wi-Fi \(rssi) dBm")
    }

    private var bluetoothHelp: String {
        switch status.bluetoothOn {
        case true?: String(localized: "Bluetooth On")
        case false?: String(localized: "Bluetooth Off")
        case nil: "Bluetooth"
        }
    }
}

/// Symbolknopf der Leiste: 32 x 32, beim Ueberfahren leicht hinterlegt.
/// Ohne Aktion (Statussymbole) ist er nur Anzeige, schimmert aber trotzdem.
struct SidebarIcon<Content: View>: View {
    let help: String
    var action: (() -> Void)?
    var round = false
    var onHover: ((Bool) -> Void)?
    @ViewBuilder let content: () -> Content
    @State private var hovering = false
    @Environment(\.barPreview) private var preview
    @Environment(\.shellStyle) private var style

    init(help: String, action: (() -> Void)? = nil, round: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.round = round
        self.help = help
        self.action = action
        self.content = content
    }

    var body: some View {
        Button(action: { action?() }) {
            content()
                .frame(width: 32, height: 32)
                .background(Color.primary.opacity(hovering ? 0.14 : 0), in: round ? AnyShape(Circle()) : AnyShape(.rect(cornerRadius: 9)))
                .contentShape(round ? AnyShape(Circle()) : AnyShape(.rect(cornerRadius: 9)))
        }
        .buttonStyle(.plain)
        // Mit Theme faerbt `--apollo-bar-icon-color` die Zeichen der Leiste.
        .foregroundStyle(style.paint(.barIcon, or: .primary))
        // Nicht `onHover`: die Leiste gehoert einer nie aktiven App, dort blieb
        // der Hover-Effekt stehen, wenn die Maus wegging.
        .background {
            if !preview {
                HoverTracker { inside in
                    hovering = inside
                    onHover?(inside)
                }
            }
        }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Bluetooth-Rune, selbst gezeichnet: Apple bietet dafuer kein SF Symbol an
/// (das Logo ist markenrechtlich geschuetzt). Geometrie im 10 x 15-Rahmen.
/// Bluetooth in der Leiste: mit Theme dessen Bild, sonst das gezeichnete
/// Zeichen - SF Symbols hat keins dafuer.
struct BluetoothGlyph: View {
    let on: Bool

    @Environment(\.shellStyle) private var style

    var body: some View {
        let id = on ? "status-bluetooth" : "status-bluetooth-off"
        if style.iconFile(id) != nil {
            ThemedIcon(id, fallback: "")
                .frame(width: 15, height: 15)
                .opacity(on ? 1 : 0.4)
        } else {
            BluetoothRune()
                .stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                .frame(width: 10, height: 15)
                .opacity(on ? 1 : 0.4)
        }
    }
}

struct BluetoothRune: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + x * w, y: y0 + y * h) }
        var path = Path()
        // Links oben diagonal nach rechts unten, zur Spitze unten, senkrecht
        // hoch, zur Spitze rechts oben, diagonal nach links unten.
        path.move(to: p(0, 0.27))
        path.addLine(to: p(1, 0.73))
        path.addLine(to: p(0.5, 1))
        path.addLine(to: p(0.5, 0))
        path.addLine(to: p(1, 0.27))
        path.addLine(to: p(0, 0.73))
        return path
    }
}

/// Die Leiste gehoert zu einer App, die nie im Vordergrund ist. Normale
/// Ansichten verschlucken dann den ersten Klick (er holt nur das Fenster
/// nach vorne); diese nimmt ihn direkt an.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
