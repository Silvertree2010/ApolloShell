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
                Picker("", selection: Binding(get: { cur }, set: { set($0) })) {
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
        NexusProfilesSection(store: store)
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

struct NexusProfilesSection: View {
    @Bindable var store: ShellSettingsStore

    private var ctl: ProfileController? { ProfileController.shared }

    var body: some View {
        let p = store.settings.profiles
        Section {
            ForEach(p.list) { pr in
                row(pr, active: p.active == pr.id)
            }
            HStack {
                Text(p.list.isEmpty ? "Save the bar, look and panels as a profile." : "")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Button("Save Current as Profile") {
                    _ = ProfileRules.save(String(localized: "Profile \(p.list.count + 1)"), from: &store.settings)
                }
            }
        } header: {
            Text("Profiles")
        } footer: {
            if p.usesFocus, let c = ctl, c.focusState != .authorized {
                Text(c.focusState == .notDetermined ? "Focus needs your permission." : "macOS does not share the Focus status with this build.")
            } else if p.usesFocus {
                Text("macOS only tells apps whether a Focus is on, not which one.")
            }
        }
        .nexusGroup("Profiles")
    }

    private func row(_ pr: ShellProfile, active: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(active ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
            TextField("", text: Binding(get: { pr.name }, set: { v in
                if let i = store.settings.profiles.list.firstIndex(where: { $0.id == pr.id }) { store.settings.profiles.list[i].name = v }
            }))
            .textFieldStyle(.plain)
            .frame(minWidth: 90)
            Spacer(minLength: 8)
            Picker("", selection: trigger(pr)) {
                Text("Manual").tag("manual")
                Text("Focus On").tag("focus")
                ForEach(ctl?.displays ?? [], id: \.key) { d in
                    Text("With \(d.name)").tag("display:" + d.key)
                }
                if pr.trigger == .display, let k = pr.display, !(ctl?.displays ?? []).contains(where: { $0.key == k }) {
                    Text("With Other Display").tag("display:" + k)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            Menu {
                Button("Apply") { ProfileRules.apply(pr.id, to: &store.settings) }
                Button("Update from Current") { ProfileRules.update(pr.id, from: &store.settings) }
                Divider()
                Button("Delete", role: .destructive) { ProfileRules.remove(pr.id, from: &store.settings) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private func trigger(_ pr: ShellProfile) -> Binding<String> {
        Binding(get: {
            pr.trigger == .display ? "display:" + (pr.display ?? "") : pr.trigger.rawValue
        }, set: { v in
            guard let i = store.settings.profiles.list.firstIndex(where: { $0.id == pr.id }) else { return }
            if v.hasPrefix("display:") {
                store.settings.profiles.list[i].trigger = .display
                store.settings.profiles.list[i].display = String(v.dropFirst(8))
            } else {
                store.settings.profiles.list[i].trigger = ShellProfile.Trigger(rawValue: v) ?? .manual
                store.settings.profiles.list[i].display = nil
                if v == "focus", ctl?.focusState == .notDetermined { ctl?.requestFocus() }
            }
        })
    }
}
