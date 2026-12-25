import AppKit
import ApolloShellCore
import Observation

@MainActor
@Observable
final class MacFeatureWatch {
    static let shared = MacFeatureWatch()

    private(set) var hotCorners = HotCorners.none
    private(set) var windowManager = WindowManagerPrefs()

    @ObservationIgnored private var probes: [PrefProbe] = []

    private init() {
        reload()
        probes = [
            PrefProbe(domain: HotCorners.domain, keys: HotCorners.keys) { [weak self] in self?.reload() },
            PrefProbe(domain: WindowManagerPrefs.domain, keys: WindowManagerPrefs.keys) { [weak self] in self?.reload() },
        ]
    }

    func reload() {
        let h = HotCorners(prefs: Self.read(HotCorners.domain, HotCorners.keys))
        let w = WindowManagerPrefs(prefs: Self.read(WindowManagerPrefs.domain, WindowManagerPrefs.keys))
        if h != hotCorners { hotCorners = h }
        if w != windowManager { windowManager = w }
    }

    func cornerReserved(at p: NSPoint) -> Bool {
        guard !hotCorners.reserved.isEmpty,
              let s = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) })
        else { return false }
        return hotCorners.isReserved(p, in: s.frame)
    }

    private static func read(_ domain: String, _ keys: [String]) -> [String: Any] {
        guard let d = UserDefaults(suiteName: domain) else { return [:] }
        var r: [String: Any] = [:]
        for k in keys { r[k] = d.object(forKey: k) }
        return r
    }
}

private final class PrefProbe: NSObject, @unchecked Sendable {
    private let defaults: UserDefaults?
    private let keys: [String]
    private let changed: @MainActor () -> Void
    private var queued = false

    init(domain: String, keys: [String], changed: @escaping @MainActor () -> Void) {
        defaults = UserDefaults(suiteName: domain)
        self.keys = keys
        self.changed = changed
        super.init()
        for k in keys { defaults?.addObserver(self, forKeyPath: k, options: [], context: nil) }
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard !queued else { return }
                queued = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
                    MainActor.assumeIsolated {
                        queued = false
                        changed()
                    }
                }
            }
        }
    }
}
