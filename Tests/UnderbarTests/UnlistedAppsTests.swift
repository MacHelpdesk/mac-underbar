import Foundation
import Testing

@testable import Underbar

private struct Bar {
    private(set) var items = [StatusItem]()
    private(set) var running = [UnlistedApps.App]()
    private var next: pid_t = 100

    mutating func run(_ name: String, executable: String? = nil) -> pid_t {
        next += 1
        running.append(UnlistedApps.App(pid: next, names: [name] + (executable.map { [$0] } ?? [])))
        return next
    }

    /// 由左到右加入。`isListed` 是 false 時，只有其他螢幕看得到。
    mutating func add(_ name: String, collapsed: Bool, isListed: Bool = true) {
        let pid = run(name)
        var item = StatusItem(
            id: UUID(), pid: pid, systemIdentifier: nil, label: nil, isOverflow: collapsed || !isListed,
            nativeX: collapsed ? 500 : 600 + CGFloat(items.count) * 30, width: 24,
            place: isListed ? items.count : nil)
        item.rowKey = RowKey(source: "app.\(name)")
        items.append(item)
    }

    func found(_ table: [String: Double]) -> [String]? {
        UnlistedApps.find(items, table: table, running: running)?.compactMap(\.names.first)
    }
}

private func entries(_ values: KeyValuePairs<String, Double>) -> [String: Double] {
    var table = [String: Double]()
    for (index, value) in values.enumerated() { table["status:\(value.key)::Item-\(index)"] = value.value }
    return table
}

struct UnlistedAppsTests {
    // spectra-scenario: unlisted-icons / the list is full / entries at the left end
    @Test func entriesAtTheLeftEnd() {
        var bar = Bar()
        bar.add("b", collapsed: true)
        bar.add("a", collapsed: true)
        for name in ["c", "e", "d"] { _ = bar.run(name) }
        #expect(bar.found(entries(["a": 100, "b": 200, "c": 150, "d": 200, "e": 250, "f": 300])) == ["d", "e"])
    }

    // spectra-scenario: unlisted-icons / the list is full / several entries of one app
    @Test func severalEntriesOfOneApp() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        _ = bar.run("c")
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
        _ = bar.run("org.example.tool-app", executable: "tool")
        #expect(bar.found(entries(["a": 100, "tool": 150])) == ["org.example.tool-app"])
    }

    // spectra-scenario: unlisted-icons / the list is full / a listed icon without a known entry
    @Test func listedIconWithoutKnownEntry() {
        var bar = Bar()
        bar.add("b", collapsed: true)
        bar.add("a", collapsed: true)
        _ = bar.run("c")
        #expect(bar.found(entries(["a": 100, "b": 300, "b": 400, "c": 200])) == [])
    }

    // spectra-scenario: unlisted-icons / the list is full / nothing is certain
    @Test func nothingIsCertain() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        _ = bar.run("c")
        #expect(bar.found(entries(["c": 200])) == nil)
    }

    // spectra-scenario: unlisted-icons / the list is full / nothing is collapsed
    @Test func nothingIsCollapsed() {
        var bar = Bar()
        bar.add("t", collapsed: false)
        _ = bar.run("c")
        #expect(bar.found(entries(["t": 10, "c": 200])) == [])
    }

    private func look(_ bar: Bar, isAllowed: Bool, table: [String: Double]?) -> (UnlistedApps.Result, reads: Int) {
        var reads = 0
        let result = UnlistedApps.look(
            for: bar.items, running: bar.running, isAllowed: { isAllowed },
            table: {
                reads += 1
                return table
            })
        return (result, reads)
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / the file was not selected
    @Test func fileWasNotSelected() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        let (result, reads) = look(bar, isAllowed: false, table: entries(["a": 100]))
        #expect(result == .needsFile)
        #expect(reads == 0)
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / nothing to look for
    @Test func nothingToLookFor() {
        var bar = Bar()
        bar.add("t", collapsed: false)
        let (result, reads) = look(bar, isAllowed: false, table: entries(["t": 10]))
        #expect(result == .found([]))
        #expect(reads == 0)
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / the table cannot be read
    @Test func tableCannotBeRead() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        #expect(look(bar, isAllowed: true, table: nil).0 == .unknown)
        #expect(look(bar, isAllowed: true, table: entries(["z": 1])).0 == .unknown)
        #expect(look(bar, isAllowed: true, table: entries(["a": 100])).0 == .found([]))
    }
}
