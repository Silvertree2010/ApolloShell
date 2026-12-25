import AppKit
import ApolloShellCore
import SwiftUI

// MARK: - Seite

/// Nexus > Leiste (Caelestia: Panels > Taskbar): die Leiste als Baukasten.
/// Links die Bausteine von oben nach unten - ziehen zum Umsortieren,
/// Optionen zum Aufklappen, "Hinzufuegen" mit Galerie, Vorlagen -, rechts die
/// echte Leiste (`SidebarContent`) mit Vorschau-Modellen, verkleinert. Jede
/// Aenderung gilt sofort in der Leiste und landet in settings.json.
struct NexusBarPage: View {
    @Bindable var store: ShellSettingsStore
    private let edit = BarEdit.shared

    var body: some View {
        NexusPageForm(page: .bar) {
            Section {
                NexusSettingRow("shell.bar", store)
            }
            .nexusGroup("Bar")
            NexusBarPlacementSection(store: store)
            Section {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Edit the bar itself")
                        Text("Move, add, resize and remove blocks right in the bar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button(edit.isOn ? "Done" : "Edit Bar…") {
                        if edit.isOn { edit.done() } else { edit.begin(store) }
                    }
                    .disabled(!store.settings.features.bar)
                }
            } header: {
                Text("Building Blocks")
            }
            .nexusGroup("Building Blocks")
            NexusCustomBlocksSection(store: store)
            NexusBarBehaviorSection(store: store)
            NexusBarScreensSection(store: store)
            NexusSaveWarning(failed: store.saveFailed)
        }
    }
}

// MARK: - Lage

/// Nexus > Leiste > Lage: linke oder rechte Kante, und ob die Fensterwache
/// fremde Fenster aus dem Streifen schiebt.
private struct NexusBarPlacementSection: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        Section("Placement") {
            NexusSettingRow("bar.side", store)
            if store.settings.bar.side == .top {
                NexusSettingRow("bar.overMenu", store)
            }
            NexusSettingRow("bar.clear", store)
            if MacFeatureWatch.shared.windowManager.stripCovered(by: store.settings.bar.side) {
                HStack {
                    Label("Stage Manager shows recent apps on the left edge, under the bar.",
                          systemImage: "rectangle.leadinghalf.inset.filled")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Move Bar Right") { store.settings.bar.side = .right }
                }
            }
        }
    }
}

private struct NexusBarBehaviorSection: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        Section("Behavior") {
            NexusSettingRow("bar.fullscreen", store)
        }
    }
}

// MARK: - Bildschirme

/// Nexus > Leiste > Bildschirme: auf welchen Bildschirmen die Leiste steht.
///
/// Ein einzelner Bildschirm wird ueber einen stabilen Schluessel gemerkt
/// (Name plus Aufloesung, siehe `ScreenInfo.key`) - eine Display-Kennung
/// vergibt macOS beim Anstecken neu und waere nach dem naechsten Mal ein
/// anderer Bildschirm. Ist der gemerkte nicht angeschlossen, steht die Leiste
/// auf dem Hauptbildschirm; in der Liste bleibt er trotzdem stehen, sonst
/// zeigte die Auswahl auf nichts und sie waere beim naechsten Anstecken weg.
private struct NexusBarScreensSection: View {
    @Bindable var store: ShellSettingsStore
    /// Angeschlossene Bildschirme, beim Erscheinen der Seite gelesen.
    @State private var screens: [ScreenInfo] = []

    var body: some View {
        Section {
            NexusPick(title: "Screens") { Picker("Screens", selection: $store.settings.bar.screens) {
                Text("All").tag(ScreenChoice.all)
                Text("Main Display Only").tag(ScreenChoice.primary)
                if !screens.isEmpty {
                    Divider()
                    ForEach(screens) { screen in
                        Text(screen.name).tag(ScreenChoice.single(screen.key))
                    }
                }
                if let missing {
                    Divider()
                    Text("\(missing) (not connected)").tag(ScreenChoice.single(missing))
                }
            } }
        } header: {
            Text("Screens")
        }
        .nexusGroup("Screens")
        .task { reload() }
    }

    /// Gleiche Schluessel zusammenfassen: zwei baugleiche Bildschirme sind
    /// fuer die Einstellung nicht zu unterscheiden (dann gilt der erste), und
    /// zwei Zeilen mit derselben Kennung braechten die Liste durcheinander.
    private func reload() {
        var seen: Set<String> = []
        screens = ShellScreens.current().map(\.info).filter { seen.insert($0.key).inserted }
    }

    /// Der gemerkte Bildschirm, wenn er gerade nicht angeschlossen ist.
    private var missing: String? {
        guard case .single(let key) = store.settings.bar.screens,
              !screens.contains(where: { $0.key == key })
        else { return nil }
        return key
    }
}

// MARK: - Hintergrund

struct NexusBarOptions: View {
    @Bindable var store: ShellSettingsStore
    let entry: BarEntry

    var body: some View {
        switch entry.module {
        case .workspaces:
            let options = binding(\.workspaces, BarModule.workspaces, fallback: BarWorkspacesOptions())
            NexusPick(title: "Style") {
                Picker("Style", selection: options.style) {
                    Text("Dots").tag(BarWorkspacesOptions.Style.dots)
                    Text("Numbers").tag(BarWorkspacesOptions.Style.numbers)
                }
                .pickerStyle(.segmented)
            }
        case .dock:
            let options = binding(\.dock, BarModule.dock, fallback: BarDockOptions())
            NexusToggle(title: "Show Running Apps",
                        isOn: options.showRunning)
            NexusToggle(title: "Smart Groups",
                        isOn: options.smartGroups)
            NexusToggle(title: "Window Previews", tip: "Thumbnails need Screen Recording.",
                        isOn: options.windowPreviews)
            NexusToggle(title: "App Badges", isOn: options.badges)
            NexusPick(title: "Icon Size") {
                Picker("Icon Size", selection: options.iconSize) {
                    ForEach(BarDockOptions.IconSize.allCases, id: \.self) { size in
                        Text(NexusBarText.size(size)).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }
        case .clock:
            let options = binding(\.clock, BarModule.clock, fallback: BarClockOptions())
            NexusToggle(title: "Show Icon", isOn: options.showIcon)
            NexusToggle(title: "Show Date", isOn: options.showDate)
        case .statusIcons:
            let options = binding(\.statusIcons, BarModule.statusIcons, fallback: BarStatusIconsOptions())
            NexusToggle(title: "Wi-Fi", isOn: options.showWifi)
            NexusToggle(title: "Bluetooth", isOn: options.showBluetooth)
            NexusToggle(title: "Battery", isOn: options.showBattery)
            NexusToggle(title: "Sound", isOn: options.showSound)
        case .gap:
            let options = binding(\.gap, BarModule.gap, fallback: BarGapOptions())
            let flat = store.settings.bar.side.isHorizontal
            HStack(spacing: 12) {
                NexusLabel(title: Text(flat ? "Length" : "Height"))
                Spacer(minLength: 12)
                Slider(value: options.height, in: BarGapOptions.range, step: 4)
                    .frame(width: 160)
                Text("\(Int(options.wrappedValue.height)) pt")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }
        case .appButton(let app):
            NexusAppChoiceRow(bundleID: app.bundleID) { id in
                store.settings.bar.layout.update(id: entry.id, to: .appButton(.init(bundleID: id)))
            }
        case .battery:
            let options = binding(\.battery, BarModule.battery, fallback: BarBatteryOptions())
            NexusToggle(title: "Show Icon", isOn: options.showIcon)
        case .cpu:
            let options = binding(\.cpu, BarModule.cpu, fallback: BarCPUOptions())
            NexusPick(title: "Style") {
                Picker("Style", selection: options.style) {
                    Text("Ring").tag(BarCPUOptions.Style.ring)
                    Text("Percent").tag(BarCPUOptions.Style.percent)
                }
                .pickerStyle(.segmented)
            }
        case .weather:
            let options = binding(\.weather, BarModule.weather, fallback: BarWeatherOptions())
            NexusToggle(title: "Show Temperature",
                        isOn: options.showTemperature)
        case .temperature:
            let options = binding(\.temperature, BarModule.temperature, fallback: BarTemperatureOptions())
            NexusPick(title: "Sensor") {
                Picker("Sensor", selection: options.sensor) {
                    ForEach(SensorGroup.allCases) { Text($0.title).tag($0) }
                }
                .frame(width: 160)
            }
            NexusToggle(title: "Show Icon", isOn: options.showIcon)
        case .disk:
            let options = binding(\.disk, BarModule.disk, fallback: BarDiskOptions())
            NexusPick(title: "Style") {
                Picker("Style", selection: options.style) {
                    Text("Ring").tag(BarDiskOptions.Style.ring)
                    Text("Percent").tag(BarDiskOptions.Style.percent)
                    Text("Free").tag(BarDiskOptions.Style.free)
                }
                .pickerStyle(.segmented)
            }
        case .custom:
            let options = binding(\.custom, BarModule.custom, fallback: BarCustomOptions())
            NexusPick(title: "Block", tip: "Add and edit blocks in Nexus › Bar › Custom Blocks.") {
                Picker("Block", selection: options.block) {
                    Text("None").tag("")
                    ForEach(store.settings.customBlocks) { Text($0.title).tag($0.id) }
                }
                .frame(width: 180)
            }
        case .dashboardButton, .utilitiesButton, .power, .spacer, .divider, .mediaButton, .fans:
            EmptyView()
        }
    }

    /// Bindung an die Optionen dieses Eintrags: lesen ueber den Zugriff der
    /// Art (`\.clock`), schreiben als neuer Baustein derselben Art.
    private func binding<T: Sendable>(
        _ read: @escaping @Sendable (BarModule) -> T?,
        _ make: @escaping @Sendable (T) -> BarModule,
        fallback: T
    ) -> Binding<T> {
        let id = entry.id
        let store = store
        return nexusOptionsBinding(
            get: { store.settings.bar.layout[id: id]?.module },
            set: { store.settings.bar.layout.update(id: id, to: $0) },
            read: read, make: make, fallback: fallback
        )
    }
}

/// Unterzeilen der Liste: was der Baustein gerade zeigt.
@MainActor
enum NexusBarText {
    /// Titel der Vorlagen-Rueckfrage.
    static func replacementTitle(_ replacement: LayoutPresetReplacement<BarPreset>) -> String {
        switch replacement {
        case .preset(let preset): String(localized: "Load preset “\(preset.title)”?")
        case .reset: String(localized: "Reset the bar?")
        }
    }

    /// Erklaerung der Vorlagen-Rueckfrage.
    static func replacementMessage(_ replacement: LayoutPresetReplacement<BarPreset>) -> String {
        switch replacement {
        case .preset(let preset): String(localized: "\(preset.summary) The current arrangement will be replaced.")
        case .reset: String(localized: "The bar looks like it did at the start again (Caelestia preset). The current arrangement will be replaced.")
        }
    }

    static func detail(_ module: BarModule) -> String {
        switch module {
        case .workspaces(let o):
            o.style == .dots ? String(localized: "Dots") : String(localized: "Numbers")
        case .dock(let o):
            (o.showRunning ? String(localized: "Pinned and Running Apps") : String(localized: "Pinned Apps Only"))
                + " · " + size(o.iconSize)
        case .clock(let o):
            ([String(localized: "Time")] + (o.showIcon ? [String(localized: "Icon")] : [])
                + (o.showDate ? [String(localized: "Date")] : [])).joined(separator: " · ")
        case .statusIcons(let o):
            statusDetail(o)
        case .gap(let o):
            "\(Int(o.height)) pt"
        case .appButton(let o):
            BarApps.info(for: o.bundleID)?.name
                ?? (o.bundleID.isEmpty ? String(localized: "No App Chosen Yet") : String(localized: "Not Installed"))
        case .battery(let o):
            o.showIcon ? String(localized: "Icon and Percent") : String(localized: "Percent Only")
        case .cpu(let o):
            o.style == .ring ? String(localized: "Ring with Number") : String(localized: "Icon and Percent")
        case .weather(let o):
            o.showTemperature ? String(localized: "Icon and Temperature") : String(localized: "Icon Only")
        case .temperature(let o):
            o.sensor.title + (o.showIcon ? " · " + String(localized: "Icon") : "")
        case .disk(let o):
            switch o.style {
            case .ring: String(localized: "Ring")
            case .percent: String(localized: "Percent Used")
            case .free: String(localized: "Free Space")
            }
        case .fans:
            String(localized: "Display Only")
        case .custom(let o):
            ShellFlags.settings.customBlocks.first { $0.id == o.block }?.title ?? String(localized: "No Block Chosen Yet")
        case .dashboardButton, .utilitiesButton, .power, .spacer, .divider, .mediaButton:
            ""
        }
    }

    static func size(_ size: BarDockOptions.IconSize) -> String {
        switch size {
        case .small: String(localized: "Small")
        case .medium: String(localized: "Medium")
        case .large: String(localized: "Large")
        }
    }

    private static func statusDetail(_ o: BarStatusIconsOptions) -> String {
        let parts = [o.showSound ? String(localized: "Sound") : nil, o.showWifi ? String(localized: "Wi-Fi") : nil, o.showBluetooth ? String(localized: "Bluetooth") : nil,
                     o.showBattery ? String(localized: "Battery") : nil]
            .compactMap { $0 }
        return parts.isEmpty ? String(localized: "None chosen – invisible") : parts.joined(separator: " · ")
    }
}
