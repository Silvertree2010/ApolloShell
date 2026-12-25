import ApolloShellCore
import SwiftUI

struct NexusTWMPage: View {
    @Bindable var store: ShellSettingsStore

    private var twm: TWMSettings { store.settings.twm }

    var body: some View {
        NexusPageForm(page: .twm) {
            Section {
                toggle("Tile Windows", "Arranges windows side by side. Needs Accessibility.", $store.settings.twm.enabled)
                choice("Arrangement", "Dwindle splits every tile, Canvas is one endless strip of columns.",
                       $store.settings.twm.layout) {
                    Text("Dwindle").tag(TWMSettings.Layout.dwindle)
                    Text("Canvas").tag(TWMSettings.Layout.canvas)
                }
            } header: {
                Text("Tiling")
            }
            if twm.layout == .canvas {
                Section("Canvas") {
                    slider("Column Width", $store.settings.twm.columnWidth, TWMSettings.columnWidthRange,
                           "\(Int((twm.columnWidth * 100).rounded())) %")
                    toggle("Center the Focused Column", nil, $store.settings.twm.centerFocusedColumn)
                    toggle("Super + Scroll Pans", nil, $store.settings.twm.scrollPans)
                    if twm.scrollPans {
                        slider("Scroll Speed", $store.settings.twm.scrollSpeed, TWMSettings.scrollSpeedRange,
                               String(format: "%.1f×", twm.scrollSpeed))
                        toggle("Reverse Scroll Direction", nil, $store.settings.twm.invertScroll)
                    }
                }
            }
            Section("Focus") {
                toggle("Focus Follows Mouse", "The window under the mouse comes forward.",
                       $store.settings.twm.focusFollowsMouse)
                if twm.focusFollowsMouse {
                    slider("Delay", $store.settings.twm.focusDelay,
                           Double(TWMSettings.focusDelayRange.lowerBound)...Double(TWMSettings.focusDelayRange.upperBound),
                           "\(twm.focusDelayMilliseconds) ms")
                }
                slider("Border Width", $store.settings.twm.borderWidth, TWMSettings.borderWidthRange,
                       twm.borderWidth > 0 ? String(format: "%.1f pt", twm.borderWidth) : String(localized: "Off"))
                slider("Border Corners", $store.settings.twm.borderRadius, TWMSettings.borderRadiusRange,
                       "\(Int(twm.borderRadius)) pt")
            }
            Section("Layout") {
                slider("Gap Between Windows", $store.settings.twm.innerGap, TWMSettings.gapRange, "\(Int(twm.innerGap)) pt")
                slider("Gap Around Windows", $store.settings.twm.outerGap, TWMSettings.gapRange, "\(Int(twm.outerGap)) pt")
                slider("Tab Bar Height", $store.settings.twm.tabBarHeight, TWMSettings.tabBarRange,
                       "\(Int(twm.tabBarHeight)) pt")
                slider("Scratchpad Size", $store.settings.twm.scratchpadShare, TWMSettings.scratchpadRange,
                       "\(Int((twm.scratchpadShare * 100).rounded())) %")
            }
            Section("Motion") {
                choice("Resizing", resizeHint, $store.settings.twm.resize) {
                    Text("Smart").tag(TWMSettings.Resize.proxy)
                    Text("Smooth").tag(TWMSettings.Resize.smooth)
                    Text("Snap").tag(TWMSettings.Resize.snap)
                }
                slider("Duration", $store.settings.twm.glideDuration, TWMSettings.glideRange,
                       String(format: "%.2f s", twm.glideDuration))
            }
            Section("Displays") {
                if TWMStatus.shared.displays.isEmpty {
                    Text("Turn tiling on to see the displays.").foregroundStyle(.secondary)
                }
                ForEach(TWMStatus.shared.displays, id: \.self) { Text($0) }
                if TWMStatus.shared.sharedSpaces {
                    Label("Only the main display is arranged. Turn on \"Displays have separate Spaces\" in System Settings > Desktop & Dock, then log out once.",
                          systemImage: "exclamationmark.triangle")
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Keys") {
                toggle("Use Apple's Desktops", "Super + 1–9 switches macOS desktops. Off: the window manager's own workspaces.",
                       $store.settings.twm.appleDesktops)
                toggle("Quit With the Last Window", "Super + Q on an app's last window quits the app.",
                       $store.settings.twm.quitWithLastWindow)
                HStack(spacing: 12) {
                    NexusLabel(title: Text("Terminal"), tip: Text("Bundle ID for Super + T. Empty: kitty, Ghostty or Terminal."))
                    Spacer(minLength: 12)
                    TextField("Bundle ID", text: $store.settings.twm.terminal)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
                HStack(spacing: 12) {
                    NexusLabel(title: Text("Keys and App Rules"), tip: Text("Super is fn held. Edit twm.conf to change keys."))
                    Spacer(minLength: 12)
                    Button("Open") { TWMConfigFile.shared.open() }
                }
                ForEach(TWMConfigFile.shared.config.problems, id: \.self) { p in
                    Label(p, systemImage: "exclamationmark.triangle")
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Key List") {
                ForEach(Self.keys, id: \.0) { k, v in
                    LabeledContent(k) { Text(v) }
                }
            }
            NexusSaveWarning(failed: store.saveFailed)
        }
    }

    private var resizeHint: LocalizedStringKey {
        switch twm.resize {
        case .proxy: "Slow apps glide as a picture and redraw once."
        case .smooth: "Sizes glide for every app. Slow apps may stutter."
        case .snap: "Only the position glides, sizes jump."
        }
    }

    private func toggle(_ title: LocalizedStringKey, _ tip: LocalizedStringKey?, _ on: Binding<Bool>) -> some View {
        NexusSplit(wide: false) {
            NexusLabel(title: Text(title), tip: tip.map { Text($0) })
        } trailing: {
            Toggle("", isOn: on).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .accessibilityLabel(Text(title))
        }
    }

    private func choice<V: Hashable, C: View>(_ title: LocalizedStringKey, _ tip: LocalizedStringKey, _ v: Binding<V>,
                                              @ViewBuilder _ options: () -> C) -> some View {
        let o = options()
        return NexusSplit {
            NexusLabel(title: Text(title), tip: Text(tip))
        } trailing: {
            Picker("", selection: v) { o }.labelsHidden().pickerStyle(.segmented).fixedSize()
                .accessibilityLabel(Text(title))
        }
    }

    private func slider(_ title: LocalizedStringKey, _ v: Binding<Double>, _ range: ClosedRange<Double>,
                        _ label: String) -> some View {
        HStack(spacing: 12) {
            NexusLabel(title: Text(title))
            Spacer(minLength: 12)
            Slider(value: v, in: range).frame(width: 180).accessibilityLabel(Text(title))
            Text(label)
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
        }
    }

    private static let keys: [(String, String)] = [
        ("Super + arrows", "focus the neighbor"),
        ("Super + H J K L", "swap with the neighbor"),
        ("Super + Tab", "next window"),
        ("Super + T", "new terminal"),
        ("Super + V", "turn the split"),
        ("Super + - / =", "narrower / wider"),
        ("Super + E", "even out all splits"),
        ("Super + G", "join / leave a tab group"),
        ("Super + [ / ]", "previous / next tab"),
        ("Super + A", "group every window of this app"),
        ("Super + Space", "float / tile"),
        ("Super + F", "fill the area"),
        ("Super + Q", "close the window"),
        ("Super + 1–9", "desktop 1–9"),
        ("Super + S", "scratchpad: keep / show / hide"),
        ("Super + O / P", "focus the previous / next display"),
        ("Super + , / .", "send to the previous / next display"),
        ("Super + drag", "move from anywhere"),
        ("Super + right drag", "resize"),
    ]
}
