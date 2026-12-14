import AppKit
import ApolloShellCore
import SwiftUI
import UniformTypeIdentifiers

struct NexusRestoreSection: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let action: () -> Void
    @State private var ask = false

    var body: some View {
        Section {
            Button(title, role: .destructive) { ask = true }
        }
        .alert(title, isPresented: $ask) {
            Button("Restore", role: .destructive, action: action)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(message)
        }
    }
}

struct NexusAdvancedPage: View {
    @Bindable var store: ShellSettingsStore

    var body: some View {
        NexusPageForm(page: .advanced) {
            NexusAdvancedSections(store: store)
        }
    }
}

struct NexusAdvancedSections: View {
    @Bindable var store: ShellSettingsStore
    @State private var lo = LauncherOnlyFlag.isOn { UserDefaults.standard.object(forKey: $0) }
    @State private var startLo = LauncherOnlyFlag.isOn { UserDefaults.standard.object(forKey: $0) }
    @State private var pendingImport: ShellSettings?

    private var cur: String { lo ? "launcher" : store.settings.mode.rawValue }

    private func set(_ v: String) {
        let l = v == "launcher"
        if l != lo {
            lo = l
            UserDefaults.standard.set(l, forKey: LauncherOnlyFlag.key)
            UserDefaults.standard.removeObject(forKey: LauncherOnlyFlag.legacyKey)
        }
        if !l { store.settings.mode = ShellMode(rawValue: v) ?? .full }
    }

    static func tip(_ m: String) -> LocalizedStringKey {
        switch m {
        case "bar": "Bar and Launcher. No Dashboard, Quick Actions or desktop widgets."
        case "launcher": "No bar, Dashboard, Quick Actions or toasts."
        default: "Everything that is turned on."
        }
    }
    @State private var importFailed = false
    @State private var askReset = false
    @State private var askRemove = false

    var body: some View {
        Section {
            HStack(spacing: 12) {
                NexusLabel(title: Text("Mode"), tip: Text(Self.tip(cur)))
                Spacer(minLength: 12)
                Picker("", selection: Binding(get: { cur }, set: set)) {
                    Text("Full Shell").tag("full")
                    Text("Bar Only").tag("bar")
                    Text("Launcher Only").tag("launcher")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            .id("adv.mode")
            if lo != startLo {
                HStack {
                    Text("Takes effect after a restart.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restart Now") { AppRestartModel().restart() }
                }
            }
        } header: {
            Text("Mode")
        }
        .nexusGroup("Mode")
        Section {
            Button("Export Settings…") { export() }
            Button("Import Settings…") { pick() }
        } header: {
            Text("Backup")
        }
        .nexusGroup("Backup")
        Section {
            Button("Reset All Settings…", role: .destructive) { askReset = true }
        } header: {
            Text("Reset")
        }
        .nexusGroup("Reset")
        .alert("Reset all settings?", isPresented: $askReset) {
            Button("Reset All", role: .destructive) { store.settings = store.settings.restored }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone. Export your settings first if you might want them back.")
        }
        Section {
            Button("Uninstall ApolloShell…", role: .destructive) { askRemove = true }
        }
        .alert("Uninstall ApolloShell?", isPresented: $askRemove) {
            Button("Uninstall", role: .destructive) { Uninstaller.run() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(Uninstaller.kind == .homebrew
                 ? "Removes all settings, themes, data and permissions, restores Apple's Dock and quits. Then run “\(Uninstall.brewCommand)” in Terminal."
                 : "Removes all settings, themes, data and permissions, restores Apple's Dock, moves the app to the Trash and quits.")
        }
        .alert("Import these settings?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } })) {
            Button("Import", role: .destructive) {
                if let s = pendingImport { store.settings = s }
                pendingImport = nil
            }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            Text("Your current settings are replaced.")
        }
        .alert("Not a settings file", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The file could not be read as ApolloShell settings.")
        }
    }

    private func export() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        p.nameFieldStringValue = "ApolloShell Settings.json"
        NSApp.activate()
        guard p.runModal() == .OK, let url = p.url else { return }
        try? store.settings.encoded().write(to: url, options: .atomic)
    }

    private func pick() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        NSApp.activate()
        guard p.runModal() == .OK, let url = p.url else { return }
        if let d = try? Data(contentsOf: url), let s = ShellSettings.importing(d) {
            pendingImport = s
        } else {
            importFailed = true
        }
    }
}
