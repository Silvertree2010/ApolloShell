import Foundation

/// Findet alle Apps in den ueblichen Ordnern.
///
/// Sucht zwei Ebenen tief, weil manche Hersteller ihre App in einen
/// eigenen Ordner legen (z.B. "/Applications/Adobe Illustrator 2026/...").
/// In ein .app-Bundle selbst wird nie hineingesucht: darin liegen oft
/// Hilfs-Apps, die man nicht direkt starten soll.
public struct AppCatalog: Sendable {
    public static let defaultRoots: [URL] = [
        URL(fileURLWithPath: "/Applications"),
        URL(fileURLWithPath: "/System/Applications"),
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications"),
    ]

    public var roots: [URL]
    public var maxDepth: Int

    public init(roots: [URL] = AppCatalog.defaultRoots, maxDepth: Int = 2) {
        self.roots = roots
        self.maxDepth = maxDepth
    }

    /// Alphabetisch sortiert, jede App nur einmal (nach Bundle-ID).
    public func scan() -> [AppEntry] {
        var found: [AppEntry] = []
        for root in roots {
            collect(in: root, depth: 1, into: &found)
        }
        var seen = Set<String>()
        let unique = found.filter { entry in
            guard let id = entry.bundleID else { return true }
            return seen.insert(id).inserted
        }
        return unique.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func scanOffMain() async -> [AppEntry] {
        await Task.detached(priority: .userInitiated) { self.scan() }.value
    }

    private func collect(in directory: URL, depth: Int, into found: inout [AppEntry]) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for item in items {
            if item.pathExtension == "app" {
                found.append(Self.entry(for: item))
            } else if depth < maxDepth,
                      (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                collect(in: item, depth: depth + 1, into: &found)
            }
        }
    }

    private static func entry(for app: URL) -> AppEntry {
        let info = infoPlist(of: app)
        return AppEntry(name: name(of: app, info: info), url: app, bundleID: info?["CFBundleIdentifier"] as? String)
    }

    static func name(of app: URL, info: [String: Any]?) -> String {
        var file = app.lastPathComponent
        if file.hasSuffix(".app") { file.removeLast(4) }
        guard let info else { return file }
        let key = info["CFBundleDisplayName"] is String ? "CFBundleDisplayName" : "CFBundleName"
        guard let base = info[key] as? String, base == file else { return file }
        let loc = localizedInfo(of: app)
        return (loc?[key + "-macos"] ?? loc?[key]) as? String ?? base
    }

    private static func localizedInfo(of app: URL) -> [String: Any]? {
        let res = app.appendingPathComponent("Contents/Resources")
        if let d = plist(res.appendingPathComponent("InfoPlist.loctable")),
           let lang = Bundle.preferredLocalizations(from: Array(d.keys)).first {
            return d[lang] as? [String: Any]
        }
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: res.path) else { return nil }
        let langs = items.filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(6)) }
        guard let lang = Bundle.preferredLocalizations(from: langs).first else { return nil }
        return plist(res.appendingPathComponent("\(lang).lproj/InfoPlist.strings"))
    }

    private static func infoPlist(of app: URL) -> [String: Any]? {
        plist(app.appendingPathComponent("Contents/Info.plist"))
    }

    private static func plist(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }
}
