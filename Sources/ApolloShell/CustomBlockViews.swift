import AppKit
import ApolloShellCore
import SwiftUI

@MainActor
@Observable
final class CustomBlockModel {
    static let shared = CustomBlockModel()

    private(set) var out: [String: CustomBlockOutput] = [:]
    @ObservationIgnored private var refs: [String: Int] = [:]
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let host: CustomBlockHost

    private init() {
        host = CustomBlockHost { id, o in
            Task { @MainActor in
                let m = CustomBlockModel.shared
                if m.out[id] != o { m.out[id] = o }
            }
        }
    }

    func acquire(_ id: String) {
        refs[id, default: 0] += 1
        refresh()
    }

    func release(_ id: String) {
        guard let n = refs[id] else { return }
        refs[id] = n > 1 ? n - 1 : nil
        refresh()
    }

    func refresh() {
        let live = ShellFlags.settings.liveCustomBlocks.filter { refs[$0.id] != nil }
        host.sync(live)
        let kept = out.filter { k, _ in live.contains { $0.id == k } }
        if kept.count != out.count { out = kept }
        if live.isEmpty {
            timer?.invalidate()
            timer = nil
            return
        }
        host.tick()
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { CustomBlockModel.shared.refresh() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func click(_ id: String) {
        host.click(id)
    }

    func stop() {
        refs = [:]
        timer?.invalidate()
        timer = nil
        host.stopAll()
    }
}

struct BarCustomModule: View {
    let options: BarCustomOptions
    @Environment(\.barPreview) private var preview

    var body: some View {
        let m = CustomBlockModel.shared
        let b = ShellFlags.settings.customBlocks.first { $0.id == options.block }
        let o = b.flatMap { m.out[$0.id] }
        let text = o?.text ?? ""
        let icon = CustomBlockGlyph.name(o?.icon ?? b?.symbol ?? "")
        BarTile(help: b.map { $0.title + (text.isEmpty ? "" : " – " + text) } ?? String(localized: "Choose a custom block in Nexus"),
                action: b?.hasClick == true && !preview ? { m.click(options.block) } : nil) {
            BarAxisStack(spacing: 3) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(o?.failed == true ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                }
                if !text.isEmpty {
                    Text(text)
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else if icon == nil {
                    Image(systemName: "terminal")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task(id: preview ? "" : options.block) {
            guard !preview, !options.block.isEmpty else { return }
            m.acquire(options.block)
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            m.release(options.block)
        }
    }
}

enum CustomBlockGlyph {
    static func name(_ s: String) -> String? {
        guard let n = CustomBlockOutput.symbol(s), NSImage(systemSymbolName: n, accessibilityDescription: nil) != nil else { return nil }
        return n
    }
}

struct NexusCustomBlocksSection: View {
    @Bindable var store: ShellSettingsStore
    @State private var draft: CustomBlock?

    var body: some View {
        Section {
            ForEach(store.settings.customBlocks) { b in
                HStack(spacing: 10) {
                    Image(systemName: CustomBlockGlyph.name(b.symbol) ?? "terminal")
                        .frame(width: 18)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.title)
                        Text(b.command)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 8)
                    Text(Self.every(b.interval))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Button("Edit…") { draft = b }
                    Button(role: .destructive) { store.settings.removeCustomBlock(b.id) } label: {
                        Image(systemName: "trash")
                    }
                    .help("Remove")
                }
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your own blocks")
                    Text("A shell command whose output shows in the bar. Nothing runs until you add one.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button("Add Block…") { draft = CustomBlock() }
            }
        } header: {
            Text("Custom Blocks")
        }
        .nexusGroup("Custom Blocks")
        .sheet(item: $draft) { b in
            NexusCustomBlockEditor(block: b, isNew: !store.settings.customBlocks.contains { $0.id == b.id }) { saved in
                if let saved { store.settings.saveCustomBlock(saved) }
                draft = nil
            }
        }
    }

    static func every(_ s: Double) -> String {
        s >= 60 && s.truncatingRemainder(dividingBy: 60) == 0
            ? String(localized: "every \(Int(s / 60)) min") : String(localized: "every \(Int(s)) s")
    }
}

private struct NexusCustomBlockEditor: View {
    @State var block: CustomBlock
    let isNew: Bool
    let done: (CustomBlock?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "New Custom Block" : "Edit Custom Block")
                .font(.headline)
            Form {
                TextField("Name", text: $block.name, prompt: Text("Uptime"))
                TextField("Command", text: $block.command, prompt: Text("uptime | awk '{print $3}'"), axis: .vertical)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(2...5)
                HStack {
                    TextField("Interval", value: $block.interval, format: .number.precision(.fractionLength(0...1)))
                        .frame(width: 180)
                    Text("seconds").foregroundStyle(.secondary)
                }
                TextField("Symbol", text: $block.symbol, prompt: Text("terminal"))
                TextField("Click Action", text: $block.click, prompt: Text("open -a Terminal"), axis: .vertical)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(1...3)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            Text(Self.help)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") { done(block) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!block.runnable)
            }
        }
        .padding(20)
        .frame(width: 500)
    }

    static let help = String(localized: """
        The command runs with /bin/sh as you, at most once at a time, and is stopped after \(Int(CustomBlock.timeout)) seconds. \
        The first line of its output becomes the text. A line icon:name (for example icon:cpu.fill) sets the SF Symbol; \
        otherwise Symbol is used. The interval is at least 1 second. The click action runs with $APOLLO_BLOCK_TEXT set to \
        the current text; $APOLLO_BLOCK_ID and $APOLLO_BLOCK_NAME are set for both. Use them as variables, \
        quoted ("$APOLLO_BLOCK_TEXT"). All processes stop when the block is removed, hidden or ApolloShell quits.
        """)
}
