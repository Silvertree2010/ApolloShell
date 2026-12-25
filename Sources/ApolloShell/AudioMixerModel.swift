import AppKit
import ApolloShellCore
import CoreAudio
import Observation
import OSLog

enum AudioProcessList {
    static func read() -> [AudioProcess] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let sys = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sys, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(sys, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            guard let pid: pid_t = get(id, kAudioProcessPropertyPID) else { return nil }
            let running: UInt32 = get(id, kAudioProcessPropertyIsRunningOutput) ?? 0
            return AudioProcess(object: id, pid: pid, bundleID: bundle(id) ?? "", playing: running != 0)
        }
    }

    private static func get<T>(_ id: AudioObjectID, _ sel: AudioObjectPropertySelector) -> T? {
        var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        let p = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { p.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, p) == noErr else { return nil }
        return p.pointee
    }

    private static func bundle(_ id: AudioObjectID) -> String? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var s: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &s) == noErr, let s else { return nil }
        return s.takeRetainedValue() as String
    }
}

final class AudioMuteTap {
    private(set) var tap = AudioObjectID(kAudioObjectUnknown)

    init?(objects: [AudioObjectID]) {
        let d = CATapDescription(stereoMixdownOfProcesses: objects)
        d.muteBehavior = .muted
        d.isPrivate = true
        d.name = "ApolloShell"
        var id = AudioObjectID(kAudioObjectUnknown)
        let st = AudioHardwareCreateProcessTap(d, &id)
        guard st == noErr, id != kAudioObjectUnknown else { return nil }
        tap = id
    }

    deinit {
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
    }
}

@MainActor
@Observable
final class AudioMixerModel {
    static let shared = AudioMixerModel()

    private(set) var apps: [AudioApp] = []
    private(set) var mutes = AudioMuteSet()
    private(set) var state = AudioMixerState.idle

    @ObservationIgnored private let live: Bool
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var taps: [String: AudioMuteTap] = [:]
    @ObservationIgnored private let log = Logger(subsystem: "ApolloShell", category: "mixer")

    init() { live = true }

    init(preview apps: [AudioApp], muted: [String] = []) {
        live = false
        self.apps = apps
        for m in muted { mutes.set(m, true) }
        state = .ready
    }

    func acquire() { users += 1; sync() }
    func release() { users = max(users - 1, 0); sync() }

    private func sync() {
        guard live else { return }
        if users > 0, timer == nil {
            refresh()
            let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if users == 0, let t = timer {
            t.invalidate()
            timer = nil
        }
    }

    func refresh() {
        let all = AudioApps.group(AudioProcessList.read(), ownBundleID: Bundle.main.bundleIdentifier, onlyPlaying: false)
            .filter { Self.isApp($0.bundleID) }
        let ids = all.map(\.id)
        let stale = mutes.stale(ids)
        if !stale.isEmpty {
            for id in stale { taps[id] = nil }
            mutes.prune(ids)
        }
        let next = all.filter { $0.playing || mutes.isMuted($0.id) }
        if next != apps { apps = next }
    }

    func isMuted(_ app: AudioApp) -> Bool { mutes.isMuted(app.id) }

    func toggleMute(_ app: AudioApp) {
        guard live else { mutes.toggle(app.id); return }
        if mutes.isMuted(app.id) {
            taps[app.id] = nil
            mutes.set(app.id, false)
            return
        }
        guard let tap = AudioMuteTap(objects: app.objects) else {
            log.error("Tap failed for \(app.id, privacy: .public)")
            state = .denied
            return
        }
        taps[app.id] = tap
        mutes.set(app.id, true)
        state = .ready
    }

    func unmuteAll() {
        taps.removeAll()
        mutes = AudioMuteSet()
    }

    private static var names: [String: String] = [:]
    private static var icons: [String: NSImage] = [:]

    private static var apps: [String: Bool] = [:]

    static func isApp(_ id: String) -> Bool {
        if let a = apps[id] { return a }
        let a = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { $0.pathExtension == "app" } ?? false
        apps[id] = a
        return a
    }

    static func name(_ id: String) -> String {
        if let n = names[id] { return n }
        let n = lookup(id)
        names[id] = n
        return n
    }

    private static func lookup(_ id: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return id.split(separator: ".").last.map(String.init) ?? id
    }

    static func icon(_ id: String) -> NSImage? {
        if let i = icons[id] { return i }
        let i = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
        icons[id] = i
        return i
    }

    static func openPrivacy() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") {
            NSWorkspace.shared.open(u)
        }
    }
}
