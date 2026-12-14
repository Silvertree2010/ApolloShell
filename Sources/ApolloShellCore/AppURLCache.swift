import Foundation

public struct AppURLCache {
    private var known: [String: URL?] = [:]

    public init() {}

    public mutating func url(for id: String, exists: (URL) -> Bool, resolve: (String) -> URL?) -> URL? {
        if let hit = known[id] {
            guard let u = hit else { return nil }
            if exists(u) { return u }
        }
        let u = resolve(id)
        known[id] = u
        return u
    }

    public mutating func reset() {
        known = [:]
    }
}
