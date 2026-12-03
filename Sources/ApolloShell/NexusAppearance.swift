import AppKit
import ApolloShellCore
import SwiftUI

struct NexusAppearanceSections: View {
    @Bindable var store: ShellSettingsStore

    private var a: Binding<AppearanceSettings> { $store.settings.appearance }

    var body: some View {
        Section("Look") {
            NexusSettingRow("look.mode", store)
            LabeledContent {
                HStack(spacing: 8) {
                    ColorPicker("", selection: accent, supportsOpacity: false)
                        .labelsHidden()
                    if store.settings.appearance.accent != nil {
                        Button("Default") { store.settings.appearance.accent = nil }
                            .controlSize(.small)
                    }
                }
            } label: {
                Text("Accent Color")
            }
            .id("look.accent")
            NexusSettingRow("look.glass", store)
        }
        .nexusGroup("Look")
        Section("Size") {
            slider("Bar Thickness", id: "look.bar", value: a.barWidth, range: AppearanceSettings.barWidths,
                   std: base(.barWidth, 44), step: 2, unit: "pt")
            slider("Text Size", id: "look.text", value: a.textSize, range: AppearanceSettings.textSizes,
                   std: base(.fontSize, 13), step: 1, unit: "pt")
            slider("Card Corners", id: "look.corners", value: a.cardRadius, range: AppearanceSettings.cardRadii,
                   std: base(.cardRadius, 22), step: 2, unit: "pt")
        }
        .nexusGroup("Size")
        Section("Motion") {
            NexusSettingRow("look.animations", store)
            slider("Animation Speed", id: "look.speed", value: a.animationSpeed, range: AppearanceSettings.speeds,
                   std: base(.animationSpeed, 1), step: 0.25, unit: "×")
                .disabled(!store.settings.appearance.animations)
        }
        .nexusGroup("Motion")
        if !store.settings.appearance.isDefault {
            Section {
                Button("Restore Appearance Defaults") { store.settings.appearance = AppearanceSettings() }
            }
        }
    }

    private func base(_ t: ThemeNumberToken, _ d: Double) -> Double {
        ThemeStore.shared?.baseTheme.value(t) ?? d
    }

    private var accent: Binding<Color> {
        Binding(get: {
            if let h = store.settings.appearance.accent.flatMap(AppearanceSettings.hex) {
                return Color(nsColor: NSColor(ThemeColor(hex: h)))
            }
            let dk = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            if let c = ThemeStore.shared?.baseTheme.value(ThemeColorToken.accent, dark: dk) {
                return Color(nsColor: NSColor(c))
            }
            return Color.accentColor
        }, set: { c in
            guard let n = NSColor(c).usingColorSpace(.sRGB) else { return }
            let ch = { (x: CGFloat) in UInt32((min(max(x, 0), 1) * 255).rounded()) }
            let v = (ch(n.redComponent) << 16) | (ch(n.greenComponent) << 8) | ch(n.blueComponent)
            store.settings.appearance.accent = String(format: "#%06X", v)
        })
    }

    private func slider(_ title: LocalizedStringKey, id: String, value: Binding<Double?>, range: ClosedRange<Double>,
                        std: Double, step: Double, unit: String) -> some View {
        let v = value.wrappedValue ?? std
        return LabeledContent {
            HStack(spacing: 10) {
                Slider(value: Binding(get: { v }, set: { value.wrappedValue = abs($0 - std) < step / 2 ? nil : $0 }),
                       in: range, step: step)
                    .frame(width: 200)
                Text(unit == "×" ? String(format: "%g×", v) : "\(Int(v)) \(unit)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .trailing)
            }
        } label: {
            Text(title)
        }
        .id(id)
    }
}
