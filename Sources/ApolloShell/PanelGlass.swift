import AppKit
import SwiftUI

enum GlassLook {
    static let fill: Double = 0.85
}

@Observable @MainActor
final class PanelInset {
    var e = EdgeInsets()
    /// Das Kantenfenster sitzt gespiegelt am linken Rand.
    var m = false
    var ear: PanelEar?
}

struct PanelEar: Equatable {
    var top: Bool
    var left: Bool
    var right: Bool
}

struct PanelEarShape: Shape {
    let r: CGFloat
    let ins: EdgeInsets
    let ear: PanelEar

    func path(in rect: CGRect) -> Path {
        let j = StatusPopoutLayout.join
        let v = CGRect(x: rect.minX + ins.leading, y: rect.minY + ins.top,
                       width: rect.width - ins.leading - ins.trailing, height: rect.height - ins.top - ins.bottom)
        var b = ear.top ? v : CGRect(x: v.minX, y: rect.height - v.maxY, width: v.width, height: v.height)
        if !ear.left { b.size.width += b.minX - rect.minX; b.origin.x = rect.minX }
        if !ear.right { b.size.width = rect.maxX - b.minX }
        let jl = ear.left ? j : 0
        let jr = ear.right ? j : 0
        let rl = ear.left ? r : 0
        let rr = ear.right ? r : 0
        var p = Path()
        p.move(to: CGPoint(x: b.minX - jl, y: b.minY - 6))
        p.addLine(to: CGPoint(x: b.maxX + jr, y: b.minY - 6))
        p.addLine(to: CGPoint(x: b.maxX + jr, y: b.minY))
        p.addQuadCurve(to: CGPoint(x: b.maxX, y: b.minY + jr), control: CGPoint(x: b.maxX, y: b.minY))
        p.addLine(to: CGPoint(x: b.maxX, y: b.maxY - rr))
        p.addQuadCurve(to: CGPoint(x: b.maxX - rr, y: b.maxY), control: CGPoint(x: b.maxX, y: b.maxY))
        p.addLine(to: CGPoint(x: b.minX + rl, y: b.maxY))
        p.addQuadCurve(to: CGPoint(x: b.minX, y: b.maxY - rl), control: CGPoint(x: b.minX, y: b.maxY))
        p.addLine(to: CGPoint(x: b.minX, y: b.minY + jl))
        p.addQuadCurve(to: CGPoint(x: b.minX - jl, y: b.minY), control: CGPoint(x: b.minX, y: b.minY))
        p.closeSubpath()
        return ear.top ? p : p.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.minY * 2 + rect.height))
    }
}

struct PanelRoot<C: View>: View {
    let r: CGFloat
    let ins: PanelInset
    let c: C

    var body: some View {
        c.environment(\.drawerMirrored, ins.m)
            .padding(ins.e)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(PanelGlass(r: r, ins: ins))
    }
}

private struct PanelGlass: ViewModifier {
    let r: CGFloat
    let ins: PanelInset
    @Environment(\.statusPopoutGlassStandIn) private var standIn
    @Environment(\.colorScheme) private var cs
    @Environment(\.shellStyle) private var st

    func body(content: Content) -> some View {
        let sh: AnyShape = if let e = ins.ear {
            AnyShape(PanelEarShape(r: st.panelRadius(r), ins: ins.e, ear: e))
        } else {
            AnyShape(RoundedRectangle(cornerRadius: st.panelRadius(r)))
        }
        if standIn {
            content.background(cs == .dark ? Color(white: 0.17) : Color(white: 0.95), in: sh)
        } else if ins.ear != nil {
            let f = st.paintsBar
                ? st.barFill
                : AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(GlassLook.fill))
            let bl = st.value(.barBlur) ?? 24
            let b = content
                .background(f, in: sh)
                .background {
                    if st.paintsBar, !st.barIsOpaque, bl > 0 {
                        BackdropBlur(radius: bl).clipShape(sh)
                    }
                }
            if st.glass, !(st.paintsBar && st.barIsOpaque) {
                b.glassEffect(.clear, in: sh)
            } else {
                b
            }
        } else {
            let f = st.paintsPanel
                ? AnyShapeStyle(st.panelFill.opacity(st.panelOpacity))
                : AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(GlassLook.fill))
            let bl = st.value(.panelBlur) ?? 24
            let b = content
                .background(f, in: sh)
                .background {
                    if st.paintsPanel, st.panelOpacity < 1, bl > 0 {
                        BackdropBlur(radius: bl).clipShape(sh)
                    }
                }
            if st.glass {
                b.glassEffect(.regular, in: sh)
            } else {
                b
            }
        }
    }
}

private struct DrawerMirroredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Kantenfenster am linken statt am rechten Rand (Leiste rechts).
    var drawerMirrored: Bool {
        get { self[DrawerMirroredKey.self] }
        set { self[DrawerMirroredKey.self] = newValue }
    }
}

struct BackdropBlur: NSViewRepresentable {
    let radius: Double

    func makeNSView(context: Context) -> BlurView {
        let v = BlurView()
        v.blendingMode = .behindWindow
        v.state = .active
        v.material = .underWindowBackground
        return v
    }

    func updateNSView(_ v: BlurView, context: Context) {
        v.radius = radius
    }

    final class BlurView: NSVisualEffectView {
        var radius: Double = 24 {
            didSet { if radius != oldValue { apply() } }
        }

        override func layout() {
            super.layout()
            apply()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        private func apply() {
            guard let layer else { return }
            for l in BackdropBlur.layers(layer) where String(describing: type(of: l)).contains("Backdrop") {
                guard let fs = l.filters as? [NSObject] else { continue }
                for f in fs where (f.value(forKey: "name") as? String)?.hasPrefix("gaussianBlur") == true {
                    f.setValue(radius, forKey: "inputRadius")
                }
                l.filters = fs
            }
        }
    }

    fileprivate static func layers(_ l: CALayer) -> [CALayer] {
        [l] + (l.sublayers ?? []).flatMap(layers)
    }
}
