import Darwin
import Foundation

public struct CustomBlock: Codable, Equatable, Identifiable, Sendable {
    public static let intervals: ClosedRange<Double> = 1...86_400
    public static let timeout: Double = 10
    public static let clickTimeout: Double = 30
    public static let cap = 16 * 1024

    public var id: String
    public var name: String
    public var command: String
    public var interval: Double {
        didSet {
            let c = Self.clamped(interval)
            if c != interval { interval = c }
        }
    }
    public var symbol: String
    public var click: String

    public init(id: String = UUID().uuidString, name: String = "", command: String = "", interval: Double = 10,
                symbol: String = "terminal", click: String = "") {
        self.id = id
        self.name = name
        self.command = command
        self.interval = Self.clamped(interval)
        self.symbol = symbol
        self.click = click
    }

    public init(from decoder: any Decoder) throws {
        self.init(id: "")
        let c = try decoder.container(keyedBy: CodingKeys.self)
        c.lenient(.id, into: &id)
        c.lenient(.name, into: &name)
        c.lenient(.command, into: &command)
        c.lenient(.symbol, into: &symbol)
        c.lenient(.click, into: &click)
        if let v: Double = c.lenient(.interval) { interval = Self.clamped(v) }
    }

    public static func clamped(_ v: Double) -> Double {
        guard v.isFinite else { return 10 }
        return min(max(v, intervals.lowerBound), intervals.upperBound)
    }

    public var title: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? String(localized: "Custom Block") : n
    }

    public var runnable: Bool { !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public var hasClick: Bool { !click.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func env(_ text: String? = nil) -> [String: String] {
        var e = ["APOLLO_BLOCK_ID": id, "APOLLO_BLOCK_NAME": name]
        if let text { e["APOLLO_BLOCK_TEXT"] = text }
        return e
    }
}

public enum CustomBlockList {
    public static func cleaned(_ list: [CustomBlock]) -> [CustomBlock] {
        var seen: Set<String> = []
        return list.map { b in
            var b = b
            if b.id.isEmpty || seen.contains(b.id) { b.id = UUID().uuidString }
            seen.insert(b.id)
            return b
        }
    }
}

public struct CustomBlockOutput: Equatable, Sendable {
    public static let maxText = 40

    public var text: String
    public var icon: String?
    public var failed: Bool

    public init(text: String = "", icon: String? = nil, failed: Bool = false) {
        self.text = text
        self.icon = icon
        self.failed = failed
    }

    public static func parse(_ raw: String) -> CustomBlockOutput {
        var o = CustomBlockOutput()
        var got = false
        for l in raw.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.lowercased().hasPrefix("icon:") {
                if o.icon == nil { o.icon = symbol(String(t.dropFirst(5))) }
            } else if !got, !t.isEmpty {
                o.text = String(t.prefix(maxText))
                got = true
            }
        }
        return o
    }

    public static func symbol(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard (1...64).contains(t.count),
              t.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "." })
        else { return nil }
        return t
    }

    public static func result(_ r: CustomRunResult) -> CustomBlockOutput {
        var o = parse(r.output)
        o.failed = r.timedOut || r.status != 0
        return o
    }
}

public struct CustomRunResult: Equatable, Sendable {
    public var output: String
    public var status: Int32?
    public var timedOut: Bool
    public var truncated: Bool
    public var cancelled: Bool
}

public final class CustomRun: @unchecked Sendable {
    public let pid: pid_t
    private let lock = NSLock()
    private var over = false
    private var stop = false

    init(pid: pid_t) { self.pid = pid }

    public func cancel() {
        lock.lock()
        defer { lock.unlock() }
        stop = true
        if !over { killpg(pid, SIGKILL) }
    }

    var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stop
    }

    func finish() {
        lock.lock()
        killpg(pid, SIGKILL)
        over = true
        lock.unlock()
    }
}

public enum CustomProcess {
    public static func environment(_ extra: [String: String],
                                   base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var e = base
        let p = (e["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":").map(String.init)
        let add = ["/opt/homebrew/bin", "/usr/local/bin"].filter { !p.contains($0) }
        e["PATH"] = (p + add).joined(separator: ":")
        for (k, v) in extra { e[k] = v }
        return e
    }

    @discardableResult
    public static func start(_ command: String, env: [String: String] = [:], timeout: Double = CustomBlock.timeout,
                             cap: Int = CustomBlock.cap,
                             done: @escaping @Sendable (CustomRunResult) -> Void) -> CustomRun? {
        var fds: [Int32] = [0, 0]
        guard pipe(&fds) == 0 else { return nil }
        let (r, w) = (fds[0], fds[1])
        _ = fcntl(r, F_SETFL, fcntl(r, F_GETFL) | O_NONBLOCK)
        _ = fcntl(r, F_SETFD, FD_CLOEXEC)

        var fa: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fa)
        defer { posix_spawn_file_actions_destroy(&fa) }
        posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&fa, w, 1)
        posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0)

        var at: posix_spawnattr_t?
        posix_spawnattr_init(&at)
        defer { posix_spawnattr_destroy(&at) }
        posix_spawnattr_setflags(&at, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT
                | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))
        posix_spawnattr_setpgroup(&at, 0)
        var all = sigset_t()
        sigfillset(&all)
        posix_spawnattr_setsigdefault(&at, &all)
        var none = sigset_t()
        sigemptyset(&none)
        posix_spawnattr_setsigmask(&at, &none)

        let args = ["/bin/sh", "-c", command]
        let envs = environment(env).map { "\($0.key)=\($0.value)" }
        var pid: pid_t = 0
        let rc = withCStrings(args) { a in
            withCStrings(envs) { e in
                posix_spawn(&pid, "/bin/sh", &fa, &at, a, e)
            }
        }
        close(w)
        guard rc == 0 else {
            close(r)
            return nil
        }
        let run = CustomRun(pid: pid)
        DispatchQueue.global(qos: .utility).async {
            done(collect(run, fd: r, timeout: timeout, cap: cap))
        }
        return run
    }

    private static func collect(_ run: CustomRun, fd: Int32, timeout: Double, cap: Int) -> CustomRunResult {
        let end = Date().addingTimeInterval(max(timeout, 0.05))
        var buf = [UInt8]()
        var chunk = [UInt8](repeating: 0, count: 4096)
        var eof = false
        var cut = false
        var late = false
        var exited = false
        func drain() {
            while !eof, !cut {
                let n = read(fd, &chunk, chunk.count)
                if n > 0 {
                    let room = cap - buf.count
                    buf.append(contentsOf: chunk.prefix(min(n, room)))
                    if n > room { cut = true }
                } else if n == 0 {
                    eof = true
                } else {
                    break
                }
            }
        }
        while true {
            if run.cancelled { break }
            let left = end.timeIntervalSinceNow
            if left <= 0 {
                late = true
                break
            }
            let ms = Int32(min(left, 0.05) * 1000) + 1
            if eof {
                usleep(UInt32(ms) * 1000)
            } else {
                var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                _ = poll(&p, 1, ms)
                drain()
            }
            if cut { break }
            var info = siginfo_t()
            if waitid(P_PID, id_t(run.pid), &info, WEXITED | WNOHANG | WNOWAIT) == 0, info.si_pid == run.pid {
                drain()
                exited = true
                break
            }
        }
        run.finish()
        var st: Int32 = 0
        while waitpid(run.pid, &st, 0) == -1, errno == EINTR {}
        close(fd)
        let code: Int32? = exited && (st & 0x7f) == 0 ? (st >> 8) & 0xff : nil
        return CustomRunResult(output: String(decoding: buf, as: UTF8.self), status: code, timedOut: late,
                               truncated: cut, cancelled: run.cancelled)
    }

    private static func withCStrings<R>(_ s: [String], _ body: ([UnsafeMutablePointer<CChar>?]) -> R) -> R {
        let p = s.map { strdup($0) } + [nil]
        defer { p.forEach { free($0) } }
        return body(p)
    }
}

public final class CustomBlockHost: @unchecked Sendable {
    public typealias Sink = @Sendable (String, CustomBlockOutput) -> Void

    private struct Item {
        var block: CustomBlock
        var run: CustomRun?
        var click: CustomRun?
        var last: Double?
        var text: String?
    }

    private let lock = NSLock()
    private var items: [String: Item] = [:]
    private let sink: Sink
    private let now: @Sendable () -> Double

    public init(now: @escaping @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }, sink: @escaping Sink) {
        self.now = now
        self.sink = sink
    }

    public var ids: Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return Set(items.keys)
    }

    public var running: Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return Set(items.filter { $0.value.run != nil }.keys)
    }

    public func sync(_ blocks: [CustomBlock]) {
        var stop: [CustomRun] = []
        lock.lock()
        let want = Dictionary(blocks.filter(\.runnable).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (id, it) in items where want[id] != it.block {
            stop += [it.run, it.click].compactMap { $0 }
            items[id] = nil
        }
        for (id, b) in want where items[id] == nil {
            items[id] = Item(block: b)
        }
        lock.unlock()
        stop.forEach { $0.cancel() }
    }

    public func stopAll() { sync([]) }

    @discardableResult
    public func tick() -> [String] {
        let t = now()
        lock.lock()
        let due = items.values.filter { it in
            it.run == nil && (it.last.map { t - $0 >= it.block.interval } ?? true)
        }.map(\.block)
        for b in due { items[b.id]?.last = t }
        lock.unlock()
        return due.compactMap { start($0) ? $0.id : nil }
    }

    private func start(_ b: CustomBlock) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard items[b.id]?.block == b, items[b.id]?.run == nil else { return false }
        let box = RunBox()
        let r = CustomProcess.start(b.command, env: b.env(), timeout: CustomBlock.timeout) { [weak self] res in
            self?.finished(b, box, res)
        }
        box.run = r
        items[b.id]?.run = r
        if r == nil { sink(b.id, CustomBlockOutput(failed: true)) }
        return r != nil
    }

    private func finished(_ b: CustomBlock, _ box: RunBox, _ res: CustomRunResult) {
        lock.lock()
        guard let r = box.run, items[b.id]?.run === r else {
            lock.unlock()
            return
        }
        items[b.id]?.run = nil
        let out = CustomBlockOutput.result(res)
        items[b.id]?.text = out.text
        lock.unlock()
        if !res.cancelled { sink(b.id, out) }
    }

    @discardableResult
    public func click(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let it = items[id], it.block.hasClick, it.click == nil else { return false }
        let b = it.block
        let box = RunBox()
        let r = CustomProcess.start(b.click, env: b.env(it.text ?? ""), timeout: CustomBlock.clickTimeout) { [weak self] _ in
            self?.clicked(b, box)
        }
        box.run = r
        items[id]?.click = r
        return r != nil
    }

    private func clicked(_ b: CustomBlock, _ box: RunBox) {
        lock.lock()
        defer { lock.unlock() }
        guard let r = box.run, items[b.id]?.click === r else { return }
        items[b.id]?.click = nil
        items[b.id]?.last = nil
    }
}

private final class RunBox: @unchecked Sendable {
    var run: CustomRun?
}

public extension ShellSettings {
    var liveCustomBlocks: [CustomBlock] {
        guard features.bar else { return [] }
        let used = bar.layout.customBlocks
        return customBlocks.filter { used.contains($0.id) && $0.runnable }
    }

    mutating func removeCustomBlock(_ id: String) {
        customBlocks.removeAll { $0.id == id }
        bar.layout.removeCustom(id)
    }

    mutating func saveCustomBlock(_ b: CustomBlock) {
        if let i = customBlocks.firstIndex(where: { $0.id == b.id }) {
            customBlocks[i] = b
        } else {
            customBlocks.append(b)
            bar.layout.addCustom(b.id)
        }
    }
}
