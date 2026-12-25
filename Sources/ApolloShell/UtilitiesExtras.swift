import AppKit
import ApolloShellCore
import OSLog

@MainActor
enum UtilitiesDrives {
    static let shared = DrivesModel()
}

@MainActor
enum UtilitiesExtras {
    private static let log = Logger(subsystem: "ApolloShell", category: "utilities")

    private static func ejectable() -> [URL] {
        let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsRootFileSystemKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return urls.filter { u in
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.volumeIsRootFileSystem != true else { return false }
            return v.volumeIsEjectable == true || v.volumeIsRemovable == true
        }
    }

    static func ejectableCount() -> Int { ejectable().count }

    static func ejectAll() {
        for u in ejectable() {
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: u)
            } catch {
                log.error("Eject failed: \((error as NSError).code, privacy: .public)")
            }
        }
    }

    static func sleepNow() {
        Subprocess.launch("/usr/bin/pmset", ["sleepnow"])
    }

    static func screenSaver() {
        let u = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
        NSWorkspace.shared.openApplication(at: u, configuration: NSWorkspace.OpenConfiguration())
    }
}
