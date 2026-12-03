import ApolloShellCore
import SwiftUI

// MARK: - Seite

/// Nexus > Schnellaktionen: das Utilities-Panel als Baukasten, gebaut wie
/// Nexus > Leiste. Links die Karten (ein/aus, ziehen), das Raster der
/// Schnellschalter (ziehen, +, Optionen des gewaehlten Knopfs) und die
/// Vorlagen; rechts das echte Panel (`UtilitiesView`) mit Vorschau-Modell,
/// verkleinert. Jede Aenderung gilt sofort im Panel und landet in
/// settings.json.
struct UtilitiesEditorPage: View {
    @Bindable var store: ShellSettingsStore
    @State private var lidRuleInstalled = false
    @State private var removingLidRule = false
    private let edit = QAEdit.shared

    var body: some View {
        NexusPageForm(page: .utilities) {
            Section {
                NexusSettingRow("shell.qa", store)
                NexusSettingRow("hover.qa", store)
            }
            .nexusGroup("Quick Actions")
            Section {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Edit the panel itself")
                        Text("The panel opens with dashed frames. Drag cards and buttons to move them, press the red minus to remove one, use Add for new buttons and click a button for its options.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button(edit.isOn ? "Done" : "Edit Quick Actions…") {
                        if edit.isOn { edit.done() } else { edit.begin(store) }
                    }
                    .disabled(!store.settings.features.utilities)
                }
            } header: {
                Text("Cards and Buttons")
            }
            .nexusGroup("Cards")
            keepAwakeSection
            NexusSaveWarning(failed: store.saveFailed)
        }
    }

    /// Der Deckel-Teil braucht root (pmset disablesleep). Beim ersten
    /// Einschalten fragt macOS einmal nach einem Administrator und legt dabei
    /// die Regel ohne Passwort an - das soll man vorher lesen koennen, und
    /// man soll sie hier wieder loswerden.
    private var keepAwakeSection: some View {
        Section {
            NexusToggle(title: "Also With the Lid Closed",
                        tip: "Asks for your password once.",
                        isOn: $store.settings.keepAwake.lidClosed)
            if lidRuleInstalled {
                LabeledContent {
                    Button("Remove…") { removeLidRule() }
                        .disabled(removingLidRule)
                } label: {
                    Text("Password-Free Rule")
                    Text("Allows only switching this sleep setting without a password")
                }
            }
        } header: {
            Text("Keep Awake")
        }
        // Die Regel entsteht im Hintergrund, sobald die Frage beantwortet
        // ist; solange die Seite offen ist, alle 2 s nachsehen (ein stat).
        .task {
            while !Task.isCancelled {
                lidRuleInstalled = LidAwakeRule.isInstalled
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func removeLidRule() {
        removingLidRule = true
        LidAwakeRule.remove { _ in
            removingLidRule = false
            lidRuleInstalled = LidAwakeRule.isInstalled
        }
    }
}

// MARK: - Texte und Farben

@MainActor
enum UtilitiesEditorText {
    /// Titel der Vorlagen-Rueckfrage.
    static func replacementTitle(_ replacement: LayoutPresetReplacement<UtilitiesPreset>) -> String {
        switch replacement {
        case .preset(let preset): String(localized: "Load preset “\(preset.title)”?")
        case .reset: String(localized: "Reset Quick Actions?")
        }
    }

    /// Erklaerung der Vorlagen-Rueckfrage.
    static func replacementMessage(_ replacement: LayoutPresetReplacement<UtilitiesPreset>) -> String {
        switch replacement {
        case .preset(let preset): String(localized: "\(preset.summary) The current arrangement will be replaced.")
        case .reset: String(localized: "The panel looks like it did at the start again (Default preset). The current arrangement will be replaced.")
        }
    }

    /// Name im Raster: eigener Titel, sonst App-Name, Adresse oder Name des
    /// Kurzbefehls, sonst der Name der Art.
    static func title(_ entry: UtilitiesToggleEntry) -> String {
        let own: String? = switch entry.toggle {
        case .openApp(let o): nonEmpty(o.title) ?? BarApps.info(for: o.bundleID)?.name
        case .openLink(let o): nonEmpty(o.title) ?? UtilitiesLink.url(from: o.url).map(UtilitiesLink.displayText)
        case .runShortcut(let o): nonEmpty(o.title) ?? nonEmpty(o.name)
        default: nil
        }
        return own ?? entry.kind.title
    }

    /// Dasselbe Zeichen wie im Panel, ohne Zustand (WLAN immer "wifi").
    static func icon(_ entry: UtilitiesToggleEntry) -> UtilitiesToggleItem.Icon {
        let look: QuickToggleLook = switch entry.toggle {
        case .openApp(let o): QuickToggles.openApp(o, appName: BarApps.info(for: o.bundleID)?.name)
        case .openLink(let o): QuickToggles.openLink(o)
        case .runShortcut(let o): QuickToggles.runShortcut(o)
        default: QuickToggleLook(symbol: entry.kind.symbol, active: false, enabled: true, help: "")
        }
        return UtilitiesToggleItem.icon(for: entry.toggle, look: look)
    }

    /// "10 Knöpfe · 2 Reihen".
    static func count(_ layout: UtilitiesLayout) -> String {
        let buttons = layout.toggles.count
        let rows = layout.toggleRows.count
        return "\(buttons) \(buttons == 1 ? "button" : "buttons") · \(rows) \(rows == 1 ? "row" : "rows")"
    }

    private static func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension UtilitiesCardKind {
    /// Kachelfarbe in Nexus.
    var tint: Color {
        switch self {
        case .keepAwake: .brown
        case .audio: .pink
        case .quickToggles: .blue
        }
    }
}

extension UtilitiesToggleGroup {
    var tint: Color {
        switch self {
        case .switches: .blue
        case .actions: .indigo
        case .custom: .orange
        }
    }
}
