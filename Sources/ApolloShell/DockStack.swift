import AppKit
import ApolloShellCore
import SwiftUI

struct DockStackItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case app(SidebarDockModel.Entry)
        case file(URL)
        case window(pid_t, CGWindowID?, Int)
    }

    let id: String
    let name: String
    let icon: NSImage
    let running: Bool
    let kind: Kind
}

struct DockStack: Equatable {
    let id: String
    let title: String
    let items: [DockStackItem]
    var windows = false

    static let cell: CGFloat = 40
    @MainActor static var shots: DockStack?

    var rows: Int { max(11, Int((Double(items.count) / 7).rounded(.up))) }
    var columns: Int { max(1, Int((Double(items.count) / Double(rows)).rounded(.up))) }
    var width: CGFloat { CGFloat(columns) * Self.cell + 16 }
}

struct DockFile: Identifiable, Equatable {
    let url: URL
    let name: String
    let icon: NSImage
    let folder: Bool
    var id: String { "f:" + url.path }

    static func make(_ url: URL) -> DockFile? {
        var dir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &dir) else { return nil }
        return DockFile(url: url, name: FileManager.default.displayName(atPath: url.path),
                        icon: NSWorkspace.shared.icon(forFile: url.path), folder: dir.boolValue)
    }

    func contents(limit: Int = 60) -> [DockStackItem] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isHiddenKey]
        let list = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        let sorted = list.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da > db
        }
        return sorted.prefix(limit).map { u in
            DockStackItem(id: "f:" + u.path, name: FileManager.default.displayName(atPath: u.path),
                          icon: NSWorkspace.shared.icon(forFile: u.path), running: false, kind: .file(u))
        }
    }
}

@MainActor
enum DockTrash {
    static var url: URL {
        (try? FileManager.default.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: nil, create: false))
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
    }

    static func full() -> Bool {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsSubdirectoryDescendants]) else { return false }
        while let u = e.nextObject() as? URL {
            if u.lastPathComponent != ".DS_Store" { return true }
        }
        return false
    }

    static func icon(full: Bool) -> NSImage {
        NSImage(named: full ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSWorkspace.shared.icon(forFile: url.path)
    }

    static func open() {
        NSWorkspace.shared.open(url)
    }

    static func recycle(_ urls: [URL], done: @escaping @MainActor () -> Void) {
        NSWorkspace.shared.recycle(urls) { _, _ in
            Task { @MainActor in done() }
        }
    }

    static func empty(done: @escaping @MainActor () -> Void) {
        let a = NSAlert()
        a.messageText = String(localized: "Empty the Trash?")
        a.informativeText = String(localized: "The items in the Trash are deleted immediately. This cannot be undone.")
        a.addButton(withTitle: String(localized: "Empty Trash"))
        a.addButton(withTitle: String(localized: "Cancel"))
        a.alertStyle = .warning
        NSApp.activate()
        guard a.runModal() == .alertFirstButtonReturn else { return }
        Task.detached {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&err)
            await MainActor.run { done() }
        }
    }
}

struct DockStackView: View {
    let model: StatusPopoutModel
    @Environment(\.barSide) private var side

    var body: some View {
        if model.stack?.windows == true {
            DockWindowList(model: model)
        } else {
            grid
        }
    }

    private var grid: some View {
        let stack = model.stack
        let items = stack?.items ?? []
        let cols = stack?.columns ?? 1
        let rows = stack?.rows ?? 11
        let flat = side.isHorizontal
        // Leiste oben oder unten: Zeilen statt Spalten, entlang der Leiste.
        let outer = flat ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        let inner = flat ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))
        return outer {
            ForEach(0..<cols, id: \.self) { c in
                inner {
                    ForEach(items.dropFirst(c * rows).prefix(rows)) { item in
                        DockStackCell(item: item, model: model)
                    }
                }
                .frame(width: flat ? nil : DockStack.cell, height: flat ? DockStack.cell : nil)
            }
        }
        .padding(8)
        .background { HoverTracker { model.onPanelHover($0) } }
    }
}

private struct DockStackCell: View {
    let item: DockStackItem
    let model: StatusPopoutModel
    @State private var hov = false
    @State private var down = false
    @State private var drop = false

    var body: some View {
        Image(nsImage: item.icon)
            .resizable()
            .interpolation(.high)
            .frame(width: 26, height: 26)
            .brightness(down || drop ? -0.25 : 0)
            .frame(width: 32, height: 32)
            .background(Color.primary.opacity(hov || drop ? 0.14 : 0), in: .rect(cornerRadius: 9))
            .overlay(alignment: .leading) {
                if item.running {
                    Circle().fill(Color.primary.opacity(0.65)).frame(width: 4, height: 4).offset(x: -5)
                }
            }
            .overlay {
                DockMouseCatcher(
                    bundleID: item.id, dragImage: item.icon,
                    onClick: { model.onStackClick(item, $0) },
                    onMenu: { model.onStackMenu(item, $0) },
                    onPress: { down = $0 },
                    onScroll: {},
                    onDropFiles: { model.onStackDrop(item, $0) },
                    onDropApp: { _ in },
                    onDropTarget: { drop = $0 }
                )
            }
            .background { HoverTracker { hov = $0 } }
            .animation(.easeOut(duration: 0.12), value: hov)
            .help(item.name)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name)
            .accessibilityAddTraits(.isButton)
    }
}

struct DockWindowList: View {
    let model: StatusPopoutModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.stack?.items ?? []) { item in
                DockWindowCell(item: item, model: model)
            }
        }
        .padding(8)
        .frame(width: 216)
        .background { HoverTracker { model.onPanelHover($0) } }
    }
}

private struct DockWindowCell: View {
    let item: DockStackItem
    let model: StatusPopoutModel
    @State private var hov = false

    var body: some View {
        let thumb = item.icon.size.width > 64
        VStack(alignment: .leading, spacing: 4) {
            if thumb {
                Image(nsImage: item.icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 200, maxHeight: 120)
                    .clipShape(.rect(cornerRadius: 6))
            }
            HStack(spacing: 6) {
                if !thumb {
                    Image(nsImage: item.icon).resizable().frame(width: 18, height: 18)
                }
                Text(item.name.isEmpty ? String(localized: "Untitled") : item.name)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(hov ? 0.14 : 0), in: .rect(cornerRadius: 9))
        .contentShape(.rect)
        .onTapGesture { model.onStackClick(item, []) }
        .background { HoverTracker { hov = $0 } }
        .animation(.easeOut(duration: 0.12), value: hov)
        .help(item.name)
    }
}
