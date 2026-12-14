import Foundation

public struct AudioProcess: Equatable, Sendable {
    public var object: UInt32
    public var pid: Int32
    public var bundleID: String
    public var playing: Bool

    public init(object: UInt32, pid: Int32, bundleID: String, playing: Bool) {
        self.object = object
        self.pid = pid
        self.bundleID = bundleID
        self.playing = playing
    }
}

public struct AudioApp: Equatable, Sendable, Identifiable {
    public var bundleID: String
    public var objects: [UInt32]
    public var pids: [Int32]
    public var playing: Bool

    public var id: String { bundleID }

    public init(bundleID: String, objects: [UInt32], pids: [Int32], playing: Bool) {
        self.bundleID = bundleID
        self.objects = objects
        self.pids = pids
        self.playing = playing
    }
}

public enum AudioApps {
    static let helperMarks: Set<String> = ["helper", "WebContent", "GPU", "Renderer", "plugin", "framework"]

    static let webKit = ["com.apple.WebKit.GPU", "com.apple.WebKit.WebContent", "com.apple.WebKit.Networking"]

    static let system: Set<String> = [
        "com.apple.audio.coreaudiod", "com.apple.audio.SandboxHelper", "com.apple.controlcenter",
        "com.apple.systemsoundserverd", "com.apple.CoreSpeech", "com.apple.corespeechd", "com.apple.siri",
        "com.apple.accessibility.heard", "com.apple.audio.AudioConverterService",
        "com.apple.audioanalyticsd", "com.apple.avconferenced", "com.apple.cmio.registerassistantservice",
    ]

    public static func owner(_ bundleID: String, webKitHost: String? = "com.apple.Safari") -> String? {
        if webKit.contains(where: { bundleID.hasPrefix($0) }) { return webKitHost }
        let parts = bundleID.split(separator: ".", omittingEmptySubsequences: false)
        let cut = parts.firstIndex { helperMarks.contains($0.lowercased() == "helper" ? "helper" : String($0)) } ?? parts.count
        let id = parts[..<cut].joined(separator: ".")
        return id.isEmpty ? nil : id
    }

    public static func group(_ list: [AudioProcess], ownBundleID: String? = nil,
                             webKitHost: String? = "com.apple.Safari", onlyPlaying: Bool = true) -> [AudioApp] {
        var order: [String] = []
        var by: [String: AudioApp] = [:]
        for p in list where !p.bundleID.isEmpty {
            guard !system.contains(p.bundleID), p.bundleID != ownBundleID,
                  let id = owner(p.bundleID, webKitHost: webKitHost), !system.contains(id), id != ownBundleID
            else { continue }
            if var a = by[id] {
                a.objects.append(p.object)
                if !a.pids.contains(p.pid) { a.pids.append(p.pid) }
                a.playing = a.playing || p.playing
                by[id] = a
            } else {
                order.append(id)
                by[id] = AudioApp(bundleID: id, objects: [p.object], pids: [p.pid], playing: p.playing)
            }
        }
        let all = order.compactMap { by[$0] }
        let shown = onlyPlaying ? all.filter(\.playing) : all
        return shown.sorted { a, b in
            if a.playing != b.playing { return a.playing }
            return a.bundleID.localizedStandardCompare(b.bundleID) == .orderedAscending
        }
    }
}

public enum AudioMixerState: Equatable, Sendable {
    case idle, needsPermission, denied, ready, unsupported
}

public struct AudioMuteSet: Equatable, Sendable {
    public private(set) var muted: Set<String> = []

    public init() {}

    public func isMuted(_ id: String) -> Bool { muted.contains(id) }

    public mutating func set(_ id: String, _ on: Bool) {
        if on { muted.insert(id) } else { muted.remove(id) }
    }

    public mutating func toggle(_ id: String) { set(id, !isMuted(id)) }

    public func stale(_ present: [String]) -> Set<String> {
        muted.subtracting(present)
    }

    public mutating func prune(_ present: [String]) {
        muted.formIntersection(present)
    }
}
