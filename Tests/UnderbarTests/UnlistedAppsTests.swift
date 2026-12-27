import Foundation
import Testing

@testable import Underbar

private struct Bar {
    private(set) var items = [StatusItem]()
    private(set) var running = [UnlistedApps.App]()
    private var next: pid_t = 100

    @discardableResult
    mutating func run(_ id: String, executable: String? = nil) -> pid_t {
        next += 1
        running.append(UnlistedApps.App(pid: next, id: id, executable: executable))
        return next
    }

    /// 由左到右加入。`isListed` 是 false 時，只有其他螢幕看得到。
    mutating func add(_ pid: pid_t, collapsed: Bool, isListed: Bool = true, system: String? = nil) {
        items.append(
            StatusItem(
                id: UUID(), pid: pid, systemIdentifier: system, label: nil, isOverflow: collapsed || !isListed,
                nativeX: collapsed ? 500 : 600 + CGFloat(items.count) * 30, width: 24,
                place: isListed ? items.count : nil))
    }

    mutating func add(_ id: String, executable: String? = nil, collapsed: Bool, isListed: Bool = true) {
        add(run(id, executable: executable), collapsed: collapsed, isListed: isListed)
    }

    func look(_ table: [String: Double]) -> UnlistedApps.Result {
        UnlistedApps.look(for: items, isAllowed: { true }, table: { table }, running: { running })
    }

    /// 找到的 App 的名稱。無法確定時是 nil。
    func found(_ table: [String: Double]) -> [String]? {
        guard case .found(let apps) = look(table) else { return nil }
        return apps.map(\.id)
    }
}

private func entries(_ values: KeyValuePairs<String, Double>) -> [String: Double] {
    var table = [String: Double]()
    for (index, value) in values.enumerated() { table["status:\(value.key)::Item-\(index)"] = value.value }
    return table
}

private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct UnlistedAppsTests {
    // spectra-scenario: unlisted-icons / the list is full / entries at the left end
    @Test func entriesAtTheLeftEnd() {
        var bar = Bar()
        bar.add("b", collapsed: true)
        bar.add("a", collapsed: true)
        for name in ["c", "e", "d"] { bar.run(name) }
        #expect(bar.found(entries(["a": 100, "b": 200, "c": 150, "d": 200, "e": 250, "f": 300])) == ["d", "e"])
    }

    // spectra-scenario: unlisted-icons / the list is full / several entries of one app
    @Test func severalEntriesOfOneApp() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        bar.run("c")
        bar.run("c")
        #expect(bar.found(entries(["a": 100, "c": 150, "c": 250])) == ["c"])
    }

    // spectra-scenario: unlisted-icons / the list is full / an app with a listed icon
    @Test func appWithListedIcon() {
        var bar = Bar()
        bar.add("x", collapsed: false, isListed: false)
        bar.add("a", collapsed: true)
        bar.add("t", collapsed: false)
        #expect(bar.found(entries(["t": 10, "a": 100, "t": 150, "a": 160, "x": 170])) == [])
    }

    // spectra-scenario: unlisted-icons / the list is full / the name of the executable
    @Test func nameOfTheExecutable() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        bar.run("org.example.tool-app", executable: "tool")
        #expect(bar.found(entries(["a": 100, "tool": 150])) == ["org.example.tool-app"])
    }

    // spectra-scenario: unlisted-icons / the list is full / two apps with the same executable name
    @Test func sameExecutableName() {
        var bar = Bar()
        bar.add("a", executable: "helper", collapsed: true)
        bar.run("b", executable: "helper")
        bar.run("c", executable: "helper")
        #expect(bar.found(entries(["a": 100, "b": 200, "helper": 300])) == ["b"])
    }

    // spectra-scenario: unlisted-icons / the list is full / a listed icon without a known entry
    @Test func listedIconWithoutKnownEntry() {
        var bar = Bar()
        bar.add("b", executable: "b-tool", collapsed: true)
        bar.add("a", collapsed: true)
        bar.run("c")
        bar.run("d")
        #expect(bar.found(entries(["a": 100, "b": 300, "b": 400, "b-tool": 250, "c": 200, "d": 270])) == ["d"])
    }

    // spectra-scenario: unlisted-icons / the list is full / two listed icons of one app
    @Test func twoListedIconsOfOneApp() {
        var bar = Bar()
        let a = bar.run("a")
        bar.add(a, collapsed: true)
        bar.add(a, collapsed: false)
        bar.run("b")
        bar.run("c")
        #expect(bar.found(entries(["a": 50, "a": 100, "a": 300, "b": 80, "c": 120])) == ["c"])
    }

    // spectra-scenario: unlisted-icons / the list is full / damaged entries
    @Test func damagedEntries() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        bar.run("c")
        var table = entries(["a": 100, "c": 150])
        for key in ["status::Item-0", "status:", "status::", "::", ""] { table[key] = 500 }
        #expect(bar.found(table) == ["c"])
    }

    // spectra-scenario: unlisted-icons / the list is full / nothing is certain
    @Test func nothingIsCertain() {
        var bar = Bar()
        bar.add(bar.run("system"), collapsed: true, system: "com.apple.menuextra.battery")
        bar.add("a", collapsed: true)
        bar.run("c")
        #expect(bar.look(entries(["system": 50, "c": 200])) == .unknown)
    }

    // spectra-scenario: unlisted-icons / the list is full / nothing is collapsed
    @Test func nothingIsCollapsed() {
        var bar = Bar()
        bar.add("t", collapsed: false)
        bar.run("c")
        #expect(bar.found(entries(["t": 10, "c": 200])) == [])
    }

    /// 順序檔由 macOS 和其他程式寫入，鍵可能是任何文字。
    @Test func randomTables() {
        let parts = ["status:", "module:", "::", ":", "a", "b", "tool", "圖", " ", "Item-0"]
        for seed in UInt64(1)...2_000 {
            var random = Seeded(state: seed)
            var bar = Bar()
            for index in 0..<Int.random(in: 1...4, using: &random) {
                let pid = bar.run(["a", "b", "c", "圖"][index], executable: ["tool", "a", nil].randomElement(using: &random)!)
                for _ in 0..<Int.random(in: 0...2, using: &random) { bar.add(pid, collapsed: .random(using: &random)) }
            }
            var table = [String: Double]()
            for _ in 0..<Int.random(in: 0...12, using: &random) {
                let key = (0..<Int.random(in: 0...5, using: &random)).map { _ in parts.randomElement(using: &random)! }
                table[key.joined()] = Double(Int.random(in: 0...20, using: &random))
            }
            guard case .found(let apps) = bar.look(table) else { continue }
            let listed = Set(bar.items.map(\.pid))
            let isValid =
                Set(apps.map(\.id)).count == apps.count
                && apps.allSatisfy { app in
                    !listed.contains(app.pid)
                        && table.keys.contains { key in
                            [app.id, app.executable].contains { $0.map { key.hasPrefix("status:\($0)::") } ?? false }
                        }
                }
            #expect(isValid, "seed \(seed) table \(table) running \(bar.running)")
        }
    }

    private func look(_ bar: Bar, isAllowed: Bool, table: [String: Double]?) -> (UnlistedApps.Result, read: [String]) {
        var read = [String]()
        let result = UnlistedApps.look(
            for: bar.items, isAllowed: { isAllowed },
            table: {
                read.append("table")
                return table
            },
            running: {
                read.append("running")
                return bar.running
            })
        return (result, read)
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / the file was not selected
    @Test func fileWasNotSelected() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        let (result, read) = look(bar, isAllowed: false, table: entries(["a": 100]))
        #expect(result == .needsFile)
        #expect(read == [])
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / nothing to look for
    @Test func nothingToLookFor() {
        var bar = Bar()
        bar.add("t", collapsed: false)
        let (result, read) = look(bar, isAllowed: false, table: entries(["t": 10]))
        #expect(result == .found([]))
        #expect(read == [])
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / the table cannot be read
    @Test func tableCannotBeRead() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        let (result, read) = look(bar, isAllowed: true, table: nil)
        #expect(result == .unknown)
        #expect(read == ["table"])
    }

    // spectra-scenario: unlisted-icons / the file is selected / messages after the selection
    @Test func messagesAfterTheSelection() {
        func message(_ wasRead: Bool, _ result: UnlistedApps.Result, isStored: Bool) -> String? {
            UnlistedApps.messageAfterSelecting(wasRead: wasRead, result: result, isStored: isStored)
        }
        #expect(message(false, .needsFile, isStored: true) == nil)
        #expect(message(true, .needsFile, isStored: true)?.contains("還沒有開放") == true)
        #expect(message(true, .found([]), isStored: false)?.contains("再選一次") == true)
        #expect(message(true, .found([]), isStored: true) == nil)
    }

    // spectra-scenario: unlisted-icons / the window shows the result / the text of each result
    @Test func textOfEachResult() {
        let app = UnlistedApps.App(pid: 1, id: "a", executable: nil)
        #expect(UnlistedApps.Result.found([app, app]).text?.contains("2") == true)
        #expect(UnlistedApps.Result.found([]).text == nil)
        #expect(UnlistedApps.Result.needsFile.text?.isEmpty == false)
        #expect(UnlistedApps.Result.unknown.text?.contains("無法確定") == true)
        let results: [UnlistedApps.Result] = [.found([app, app]), .found([]), .needsFile, .unknown]
        #expect(results.map(\.offersFile) == [false, false, true, false])
    }
}
