import AppKit
import ApolloShellCore
import os
import SwiftUI

/// Wurzel des Leistenfensters: EIN Glas, darauf die Leiste und der Inhalt
/// des Statuspopouts.
///
/// Das Glas ist eine einzige Form (`SidebarGlassShape`): der Streifen der
/// Leiste plus die Beule des offenen Popouts. Zwei getrennte Glaeser
/// nebeneinander faerben sich verschieden ein und zeigen an der Naht eine
/// Kante; eine Form hat ueberall dieselbe Farbe und keinen Uebergang.
///
/// Beim Oeffnen waechst die Beule aus der Hoehe des angeklickten Symbols
/// heraus. Der Inhalt steht dabei still und wird von ihr aufgedeckt
/// (Caelestia: ClipWrapper + Wrapper + Content).
struct SidebarRoot: View {
    let settings: ShellSettingsStore
    let context: BarModuleContext
    let popout: StatusPopoutModel
    let edges: SidebarEdges
    /// Gemessene Groesse jedes Inhalts: so steht die Zielgroesse schon fest,
    /// bevor die Beule losgeht, und ein spaeter geladener Inhalt (Bluetooth
    /// liest erst nach dem Oeffnen) gleitet auf seine neue Hoehe.
    @State private var sizes: [StatusPopoutKind: CGSize] = [:]
    @Environment(\.shellStyle) private var style

    var body: some View {
        GeometryReader { geometry in
            let side = edges.side
            let flat = side.isHorizontal
            let map = BarStage(side: side, size: geometry.size)
            let full = sizes[popout.shown] ?? CGSize(width: StatusPopoutContent.width(popout.shown), height: 200)
            let open = popout.isOpen
            let lead = edges.left
            let thick = Sidebar.width
            // Laenge entlang der Leiste und Platz quer dazu fuer das Popout.
            let length = max(0, map.local.height - edges.bottom)
            let room = max(0, map.local.width - lead - thick - 24)
            let size = flat
                ? CGSize(width: min(full.width, length), height: min(full.height, max(0, room)))
                : CGSize(width: full.width, height: length > 0 ? min(full.height, length) : full.height)
            let alongSize = flat ? size.width : size.height
            let acrossSize = flat ? size.height : size.width
            let top = StatusPopoutPlacement.top(
                anchorY: popout.anchorY, height: alongSize, containerHeight: length
            )
            // Geschlossen: quer 0 an der Stelle des Symbols, also nur Leiste.
            let bulge = CGRect(
                x: lead + thick,
                y: open ? top : popout.anchorY - StatusPopoutLayout.seedHeight / 2,
                width: open ? acrossSize : 0,
                height: open ? alongSize : StatusPopoutLayout.seedHeight
            )
            let bar = map.view(CGRect(x: lead, y: 0, width: thick, height: length))
            let box = map.view(bulge)
            let br = style.barRadius(0)
            let ends = BarCorners.radii(edges.square, radius: br)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .modifier(SidebarGlass(shape: SidebarGlassShape(barWidth: lead + thick, bulge: bulge,
                                                                    side: side,
                                                                    radius: br, inset: edges.bottom,
                                                                    rs: ends.start, re: ends.end)))
                SidebarContent(settings: settings, context: context)
                    .frame(width: bar.width, height: bar.height)
                    .offset(x: bar.minX, y: bar.minY)
                popoutContent(size: size, box: box, open: open,
                              hover: map.view(CGRect(x: bulge.minX - 8, y: bulge.minY,
                                                     width: bulge.width + 8, height: bulge.height)))
            }
            .environment(\.barSide, side)
            .environment(\.barNotch, flat ? edges.notch.map { ($0.lowerBound - bar.minX)...($0.upperBound - bar.minX) } : nil)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .animation(StatusPopoutMotion.spatial, value: size)
            // Sichtbarer Teil der Beule ab der Innenkante der Leiste, quer
            // (x) und entlang (y), fuer den Klicktest "ausserhalb" in
            // `StatusPopout`.
            .onGeometryChange(for: CGRect.self) { _ in
                CGRect(x: 0, y: bulge.minY, width: bulge.width, height: bulge.height)
            } action: { popout.panelFrame = $0 }
        }
        // Das Popout-Modell kommt ueber die Umgebung zur Statuskapsel.
        .environment(popout)
    }

    /// Alle Inhalte sind immer aufgebaut (nur unsichtbar): so ist die
    /// Groesse des naechsten schon gemessen, bevor man wechselt. Sichtbar ist
    /// nur, was die Beule freigibt.
    /// `box`: Beule im Fenster, oben links = 0. Der Inhalt haengt an der
    /// Innenkante der Leiste: links oben an der Beule, rechts rechts, unten
    /// unten.
    private func popoutContent(size: CGSize, box: CGRect, open: Bool, hover: CGRect) -> some View {
        let side = edges.side
        let x = side == .right ? box.maxX - size.width : box.minX
        let y = side == .bottom ? box.maxY - size.height : box.minY
        return ZStack(alignment: .topLeading) {
            ForEach(StatusPopoutKind.allCases, id: \.self) { kind in
                let active = open && popout.shown == kind
                ScrollView(.vertical) {
                    StatusPopoutContent(model: popout, kind: kind)
                        .fixedSize()
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizes[kind] = $0 }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollDisabled((sizes[kind]?.height ?? 0) <= size.height)
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .offset(x: x, y: y)
                .opacity(active ? 1 : 0)
                .animation(active ? StatusPopoutMotion.fadeIn : StatusPopoutMotion.fadeOut, value: active)
                .allowsHitTesting(active)
                .accessibilityHidden(!active)
            }
        }
        .background(alignment: .topLeading) {
            if open {
                HoverTracker { popout.onPanelHover($0) }
                    .frame(width: hover.width, height: hover.height)
                    .offset(x: hover.minX, y: hover.minY)
            }
        }
        .mask(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: StatusPopoutLayout.cornerRadius)
                .frame(width: box.width, height: box.height)
                .offset(x: box.minX, y: box.minY)
        }
    }
}

/// Buehne der Leiste: gerechnet wird immer wie fuer eine Leiste links (x
/// quer zur Leiste ab der Bildschirmkante, y entlang ab oben), gezeichnet
/// an der echten Kante. Rechts gespiegelt, oben mit vertauschten Achsen,
/// unten vertauscht und gespiegelt.
struct BarStage {
    let side: BarSide
    let size: CGSize

    /// Groesse der Buehne in diesen Koordinaten.
    var local: CGSize {
        side.isHorizontal ? CGSize(width: size.height, height: size.width) : size
    }

    /// Von der Buehne ins Fenster (oben links = 0).
    var transform: CGAffineTransform {
        switch side {
        case .left: .identity
        case .right: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0)
        case .top: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case .bottom: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: size.height)
        }
    }

    func view(_ r: CGRect) -> CGRect {
        r.applying(transform).standardized
    }
}

/// Hintergrund der Leiste in ihrer Form, in Bildproben durch eine feste
/// Flaeche ersetzt (Glas zeichnet ausserhalb des Bildschirms nur weiss).
private struct SidebarGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.statusPopoutGlassStandIn) private var standIn
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.shellStyle) private var style

    func body(content: Content) -> some View {
        if standIn {
            content.background(colorScheme == .dark ? Color(white: 0.17) : Color(white: 0.95), in: shape)
        } else {
            let fill = style.paintsBar
                ? style.barFill
                : AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(GlassLook.fill))
            let blur = style.value(.barBlur) ?? 24
            let base = content
                .background(fill, in: shape)
                .background {
                    if style.paintsBar, !style.barIsOpaque, blur > 0 {
                        BackdropBlur(radius: blur).clipShape(shape)
                    }
                }
            if style.glass, !(style.paintsBar && style.barIsOpaque) {
                base.glassEffect(.clear, in: shape)
            } else {
                base
            }
        }
    }
}

/// Umriss der Leiste samt Beule: ein durchgehender Pfad, keine zwei
/// uebereinandergelegten Formen (die fuellt SwiftUI je nach Regel mit einem
/// Loch in der Ueberlappung).
///
/// Am Uebergang zur Beule zwei einwaertsgekruemmte Ecken, damit sie aus der
/// Leiste zu wachsen scheint statt angeklebt zu wirken.
struct SidebarGlassShape: Shape {
    var barWidth: CGFloat
    var bulge: CGRect
    /// Gerechnet wie links, dann an die echte Kante gebracht (`BarStage`).
    var side: BarSide = .left
    var radius: CGFloat = 0
    var inset: CGFloat = 0
    var rs: CGFloat = 0
    var re: CGFloat = 0

    /// Lage und Groesse der Beule animieren: so gleitet die Form beim
    /// Oeffnen, Wechseln und Schliessen.
    var animatableData: AnimatablePair<AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>,
                                       AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(AnimatablePair(AnimatablePair(bulge.origin.x, bulge.origin.y),
                                          AnimatablePair(bulge.size.width, bulge.size.height)),
                           AnimatablePair(rs, re))
        }
        set {
            let b = newValue.first
            bulge = CGRect(x: b.first.first, y: b.first.second, width: b.second.first, height: b.second.second)
            rs = newValue.second.first
            re = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let stage = BarStage(side: side, size: rect.size)
        let local = CGRect(origin: .zero, size: stage.local)
        let t = stage.transform.concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        return leftPath(in: local).applying(t)
    }

    private func leftPath(in rect: CGRect) -> Path {
        var path = Path()
        let rc = max(0, min(radius, barWidth / 2, rect.height / 2))
        let ct = max(0, min(rs, rc))
        let cb = max(0, min(re, rc))
        let yb = rc > 0 ? rect.maxY - inset : rect.maxY
        guard bulge.width > 0.5, bulge.height > 0.5 else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + barWidth - ct, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.minX + barWidth, y: rect.minY + ct),
                              control: CGPoint(x: rect.minX + barWidth, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + barWidth, y: yb - cb))
            path.addQuadCurve(to: CGPoint(x: rect.minX + barWidth - cb, y: yb),
                              control: CGPoint(x: rect.minX + barWidth, y: yb))
            path.addLine(to: CGPoint(x: rect.minX, y: yb))
            path.closeSubpath()
            return path
        }
        let r = min(StatusPopoutLayout.cornerRadius, bulge.width / 2, bulge.height / 2)
        let x = rect.minX
        let edge = x + barWidth
        let top = max(rect.minY, bulge.minY)
        let bottom = min(rect.maxY, bulge.maxY)
        let right = edge + bulge.width
        let j = StatusPopoutJoin.radii(top: top, bottom: bottom, minY: rect.minY, maxY: rect.maxY,
                                       width: bulge.width, join: StatusPopoutLayout.join)

        let rt = min(ct, max(0, top - j.top - rect.minY))
        let rb = min(cb, max(0, yb - bottom - j.bottom))
        path.move(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: edge - rt, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: edge, y: rect.minY + rt), control: CGPoint(x: edge, y: rect.minY))
        // Rechte Leistenkante hinunter bis zur Beule, dann einwaerts gekruemmt
        // hinein.
        path.addLine(to: CGPoint(x: edge, y: top - j.top))
        path.addQuadCurve(to: CGPoint(x: edge + j.top, y: top),
                          control: CGPoint(x: edge, y: top))
        path.addLine(to: CGPoint(x: right - r, y: top))
        path.addQuadCurve(to: CGPoint(x: right, y: top + r), control: CGPoint(x: right, y: top))
        path.addLine(to: CGPoint(x: right, y: bottom - r))
        path.addQuadCurve(to: CGPoint(x: right - r, y: bottom), control: CGPoint(x: right, y: bottom))
        path.addLine(to: CGPoint(x: edge + j.bottom, y: bottom))
        path.addQuadCurve(to: CGPoint(x: edge, y: bottom + j.bottom), control: CGPoint(x: edge, y: bottom))
        // Weiter die Leistenkante hinunter und um die Leiste herum zurueck.
        path.addLine(to: CGPoint(x: edge, y: yb - rb))
        path.addQuadCurve(to: CGPoint(x: edge - rb, y: yb), control: CGPoint(x: edge, y: yb))
        path.addLine(to: CGPoint(x: x, y: yb))
        path.closeSubpath()
        return path
    }
}
