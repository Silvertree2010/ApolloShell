import Darwin
import Foundation
import Testing
@testable import ApolloShellCore

private func run(_ cmd: String, env: [String: String] = [:], timeout: Double = 5, cap: Int = CustomBlock.cap) async -> CustomRunResult? {
    await withCheckedContinuation { k in
        let r = CustomProcess.start(cmd, env: env, timeout: timeout, cap: cap) { k.resume(returning: $0) }
        if r == nil { k.resume(returning: nil) }
    }
}

private func alive(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 }

private func gone(_ pid: pid_t) async -> Bool {
    for _ in 0..<40 {
        if !alive(pid) { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return false
}

private final class Box: @unchecked Sendable {
    let lock = NSLock()
    var out: [String: [CustomBlockOutput]] = [:]
    var t: Double = 0

    func add(_ id: String, _ o: CustomBlockOutput) {
        lock.lock()
        out[id, default: []].append(o)
        lock.unlock()
    }

    func count(_ id: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return out[id]?.count ?? 0
    }

    func last(_ id: String) -> CustomBlockOutput? {
        lock.lock()
        defer { lock.unlock() }
        return out[id]?.last
    }
}

private func wait(_ f: () -> Bool) async {
    for _ in 0..<100 where !f() { try? await Task.sleep(for: .milliseconds(50)) }
}

@Suite struct CustomBlockOutputTests {
    @Test func firstLineIsText() {
        let o = CustomBlockOutput.parse("42%\nsecond\n")
        #expect(o.text == "42%")
        #expect(o.icon == nil)
    }

    @Test func iconLineAnywhere() {
        let o = CustomBlockOutput.parse("\nicon: cpu.fill\n  load 3  \n")
        #expect(o.text == "load 3")
        #expect(o.icon == "cpu.fill")
    }

    @Test func badIconIgnored() {
        #expect(CustomBlockOutput.parse("icon:../../x\nhi").icon == nil)
        #expect(CustomBlockOutput.parse("icon:Wifi Off").icon == nil)
        #expect(CustomBlockOutput.parse("icon:").icon == nil)
    }

    @Test func textCapped() {
        let o = CustomBlockOutput.parse(String(repeating: "x", count: 500))
        #expect(o.text.count == CustomBlockOutput.maxText)
    }

    @Test func emptyOutput() {
        #expect(CustomBlockOutput.parse("") == CustomBlockOutput())
    }
}

@Suite struct CustomBlockSettingsTests {
    @Test func noBlocksByDefault() {
        #expect(ShellSettings.firstLaunch.customBlocks.isEmpty)
        #expect(ShellSettings().customBlocks.isEmpty)
        #expect(ShellSettings.firstLaunch.liveCustomBlocks.isEmpty)
        for p in BarPreset.allCases { #expect(!p.layout.contains(.custom)) }
    }

    @Test func oldFileReadsWithoutBlocks() {
        let s = ShellSettings.load(from: Data(#"{"version":2,"bar":{"side":"right"}}"#.utf8))
        #expect(s.customBlocks.isEmpty)
        #expect(s.bar.side == .right)
    }

    @Test func intervalClamped() {
        #expect(CustomBlock(interval: 0).interval == 1)
        #expect(CustomBlock(interval: .nan).interval == 10)
        var b = CustomBlock(interval: 5)
        b.interval = 0.01
        #expect(b.interval == 1)
        #expect(CustomBlock(interval: 1e9).interval == CustomBlock.intervals.upperBound)
    }

    @Test func roundTripAndLenient() throws {
        var s = ShellSettings.firstLaunch
        s.saveCustomBlock(CustomBlock(id: "a", name: "Up", command: "uptime", interval: 30, symbol: "clock", click: "open -a Terminal"))
        let back = ShellSettings.load(from: s.encoded())
        #expect(back.customBlocks == s.customBlocks)
        #expect(back.bar.layout.customBlocks == ["a"])

        let json = #"{"customBlocks":[{"id":"x","command":"date","interval":0.2},42,{"id":"x","command":"id"},{}]}"#
        let l = ShellSettings.load(from: Data(json.utf8)).customBlocks
        #expect(l.count == 3)
        #expect(l[0].id == "x" && l[0].interval == 1)
        #expect(Set(l.map(\.id)).count == 3)
        #expect(l.allSatisfy { !$0.id.isEmpty })
    }

    @Test func liveNeedsBarEntryAndCommand() {
        var s = ShellSettings.firstLaunch
        s.customBlocks = [CustomBlock(id: "a", command: "date"), CustomBlock(id: "b", command: "  ")]
        #expect(s.liveCustomBlocks.isEmpty)
        s.bar.layout.addCustom("a")
        s.bar.layout.addCustom("b")
        #expect(s.liveCustomBlocks.map(\.id) == ["a"])
        s.features.bar = false
        #expect(s.liveCustomBlocks.isEmpty)
    }

    @Test func removeDropsBarEntries() {
        var s = ShellSettings.firstLaunch
        s.saveCustomBlock(CustomBlock(id: "a", command: "date"))
        s.bar.layout.addCustom("a")
        #expect(s.bar.layout.entries.filter { $0.kind == .custom }.count == 2)
        s.removeCustomBlock("a")
        #expect(s.customBlocks.isEmpty)
        #expect(!s.bar.layout.contains(.custom))
    }

    @Test func editKeepsBarEntry() {
        var s = ShellSettings.firstLaunch
        var b = CustomBlock(id: "a", command: "date")
        s.saveCustomBlock(b)
        b.command = "uptime"
        s.saveCustomBlock(b)
        #expect(s.customBlocks == [b])
        #expect(s.bar.layout.entries.filter { $0.kind == .custom }.count == 1)
    }

    @Test func barEntryRoundTrip() throws {
        let l = BarLayout([BarEntry(module: .custom(.init(block: "q")))])
        let d = try JSONEncoder().encode(l)
        #expect(try JSONDecoder().decode(BarLayout.self, from: d) == l)
    }

    @Test func indexed() {
        #expect(SettingsIndex.find("bar.custom") != nil)
    }
}

@Suite(.serialized) struct CustomProcessTests {
    @Test func output() async throws {
        let r = try #require(await run("printf 'hi\\nicon:star\\n'"))
        #expect(r.output == "hi\nicon:star\n")
        #expect(r.status == 0)
        #expect(!r.timedOut && !r.truncated)
        #expect(CustomBlockOutput.result(r) == CustomBlockOutput(text: "hi", icon: "star"))
    }

    @Test func exitCode() async throws {
        let r = try #require(await run("echo x; exit 3"))
        #expect(r.status == 3)
        #expect(CustomBlockOutput.result(r).failed)
    }

    @Test func contextOnlyViaEnvironment() async throws {
        let evil = "$(touch /tmp/apollo-never-$$); `id`; ' \" ;"
        let r = try #require(await run("printf %s \"$APOLLO_BLOCK_TEXT\"", env: ["APOLLO_BLOCK_TEXT": evil]))
        #expect(r.output == evil)
    }

    @Test func timeoutKillsGroup() async throws {
        let t = Date()
        let r = try #require(await run("sleep 30 & echo $!; wait", timeout: 0.5))
        #expect(r.timedOut)
        #expect(r.status == nil)
        #expect(Date().timeIntervalSince(t) < 5)
        let pid = try #require(pid_t(r.output.trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(await gone(pid))
    }

    @Test func leftoverChildrenKilled() async throws {
        let r = try #require(await run("sleep 30 >/dev/null & echo $!"))
        #expect(r.status == 0)
        #expect(!r.timedOut)
        let pid = try #require(pid_t(r.output.trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(await gone(pid))
    }

    @Test func childHoldingPipeDoesNotBlock() async throws {
        let t = Date()
        let r = try #require(await run("sleep 30 & echo done", timeout: 8))
        #expect(r.output == "done\n")
        #expect(!r.timedOut)
        #expect(Date().timeIntervalSince(t) < 4)
    }

    @Test func outputCapped() async throws {
        let r = try #require(await run("yes", timeout: 5, cap: 1000))
        #expect(r.truncated)
        #expect(r.output.utf8.count == 1000)
        #expect(!r.timedOut)
    }

    @Test func cancelKills() async throws {
        let k = Box()
        let started = Date()
        let r = try #require(CustomProcess.start("sleep 30", timeout: 20) { res in
            k.add("c", CustomBlockOutput(text: res.cancelled ? "c" : "n"))
        })
        try await Task.sleep(for: .milliseconds(100))
        r.cancel()
        await wait { k.count("c") == 1 }
        #expect(k.last("c")?.text == "c")
        #expect(Date().timeIntervalSince(started) < 5)
        #expect(await gone(r.pid))
    }

    @Test func pathHasHomebrew() {
        let e = CustomProcess.environment(["A": "1"], base: ["PATH": "/usr/bin"])
        #expect(e["PATH"] == "/usr/bin:/opt/homebrew/bin:/usr/local/bin")
        #expect(e["A"] == "1")
    }
}

@Suite(.serialized) struct CustomBlockHostTests {
    final class Clock: @unchecked Sendable {
        var t: Double = 0
    }

    @Test func runsOnlyWhenDueAndOneAtATime() async throws {
        let k = Box()
        let c = Clock()
        let h = CustomBlockHost(now: { c.t }) { k.add($0, $1) }
        h.sync([CustomBlock(id: "s", command: "sleep 1; echo ok", interval: 1)])
        #expect(h.tick() == ["s"])
        c.t = 5
        #expect(h.tick().isEmpty)
        #expect(h.running == ["s"])
        await wait { k.count("s") == 1 }
        #expect(k.last("s")?.text == "ok")
        #expect(h.running.isEmpty)
        #expect(h.tick() == ["s"])
        await wait { k.count("s") == 2 }
        c.t = 5.5
        #expect(h.tick().isEmpty)
        c.t = 6
        #expect(h.tick() == ["s"])
        h.stopAll()
    }

    @Test func removeStopsProcess() async throws {
        let k = Box()
        let c = Clock()
        let h = CustomBlockHost(now: { c.t }) { k.add($0, $1) }
        h.sync([CustomBlock(id: "s", command: "sleep 30", interval: 1)])
        h.tick()
        #expect(h.running == ["s"])
        h.sync([])
        #expect(h.running.isEmpty)
        #expect(h.ids.isEmpty)
        try await Task.sleep(for: .milliseconds(300))
        #expect(k.count("s") == 0)
    }

    @Test func editRestarts() async throws {
        let k = Box()
        let c = Clock()
        let h = CustomBlockHost(now: { c.t }) { k.add($0, $1) }
        var b = CustomBlock(id: "s", command: "echo a", interval: 100)
        h.sync([b])
        h.tick()
        await wait { k.count("s") == 1 }
        b.command = "echo b"
        h.sync([b])
        #expect(h.tick() == ["s"])
        await wait { k.count("s") == 2 }
        #expect(k.last("s")?.text == "b")
        h.stopAll()
    }

    @Test func emptyCommandsNeverRun() {
        let h = CustomBlockHost(now: { 0 }) { _, _ in }
        h.sync([CustomBlock(id: "e", command: " \n")])
        #expect(h.tick().isEmpty)
        #expect(!h.click("e"))
    }

    @Test func clickGetsTextViaEnvAndOnlyOnce() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let f = dir.appendingPathComponent("o").path
        let k = Box()
        let c = Clock()
        let h = CustomBlockHost(now: { c.t }) { k.add($0, $1) }
        h.sync([CustomBlock(id: "s", command: "echo '$(id)'", interval: 100,
                            click: "sleep 0.3; printf %s \"$APOLLO_BLOCK_TEXT\" > '\(f)'")])
        h.tick()
        await wait { k.count("s") == 1 }
        #expect(k.last("s")?.text == "$(id)")
        #expect(h.click("s"))
        #expect(!h.click("s"))
        await wait { (try? String(contentsOfFile: f, encoding: .utf8)) == "$(id)" }
        #expect((try? String(contentsOfFile: f, encoding: .utf8)) == "$(id)")
        h.stopAll()
    }
}
