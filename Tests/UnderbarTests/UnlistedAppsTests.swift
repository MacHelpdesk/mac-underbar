import Foundation
import Testing

@testable import Underbar

private struct Bar {
    private(set) var items = [StatusItem]()
    private(set) var running = [UnlistedApps.App]()
    private var next: pid_t = 100

    @discardableResult
    mutating func run(_ id: String?, executable: String? = nil) -> pid_t {
        next += 1
        running.append(UnlistedApps.App(pid: next, bundleID: id, executable: executable))
        return next
    }

    /// 由左到右加入。`isListed` 是 false 時，只有其他螢幕看得到。
    mutating func add(_ pid: pid_t, collapsed: Bool, isListed: Bool = true, isSystem: Bool = false) {
        items.append(
            StatusItem(
                id: UUID(), pid: pid, systemIdentifier: nil, label: nil, isSystem: isSystem, isOverflow: collapsed || !isListed,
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
        return apps.map { $0.bundleID ?? "-" }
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

    // spectra-scenario: unlisted-icons / the list is full / running copies of one app
    @Test func runningCopies() {
        var bar = Bar()
        bar.add("a", executable: "a-old", collapsed: true)
        bar.run("a", executable: "a-new")
        bar.run("c", executable: "c-old")
        bar.run("c", executable: "c-new")
        bar.run("d")
        #expect(bar.found(entries(["a-new": 100, "c-new": 150, "c": 250, "d": 90])) == ["c"])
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

    // spectra-scenario: unlisted-icons / the list is full / programs without a bundle ID
    @Test func noBundleID() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        bar.run(nil, executable: "helper")
        bar.run(nil, executable: "helper")
        bar.run(nil, executable: "tool")
        let table = entries(["a": 100, "helper": 200, "tool": 300])
        #expect(bar.look(table) == .found([bar.running[3]]))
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

    // spectra-scenario: unlisted-icons / the list is full / the icons of macOS
    @Test func iconsOfMacOS() {
        var bar = Bar()
        bar.add(bar.run("com.apple.MenuBarAgent"), collapsed: true, isSystem: true)
        bar.add("a", collapsed: true)
        bar.run("c")
        #expect(bar.found(entries(["com.apple.MenuBarAgent": 300, "a": 100, "c": 200])) == ["c"])
    }

    // spectra-scenario: unlisted-icons / the list is full / nothing is certain
    @Test func nothingIsCertain() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        bar.run("c")
        #expect(bar.look(entries(["c": 200])) == .unknown)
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
                let pid = bar.run(["a", "b", nil, "圖"][index], executable: ["tool", "a", nil].randomElement(using: &random)!)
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
                Set(apps.map(\.identity)).count == apps.count
                && apps.allSatisfy { app in
                    !listed.contains(app.pid)
                        && table.keys.contains { key in
                            [app.bundleID, app.executable].contains { $0.map { key.hasPrefix("status:\($0)::") } ?? false }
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

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / only icons of macOS are collapsed
    @Test func onlyIconsOfMacOS() {
        var bar = Bar()
        bar.add(bar.run("com.apple.MenuBarAgent"), collapsed: true, isSystem: true)
        bar.add("t", collapsed: false)
        for isAllowed in [false, true] {
            let (result, read) = look(bar, isAllowed: isAllowed, table: entries(["t": 10]))
            #expect(result == .found([]))
            #expect(read == [])
        }
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / the table cannot be read
    @Test func tableCannotBeRead() {
        var bar = Bar()
        bar.add("a", collapsed: true)
        let (result, read) = look(bar, isAllowed: true, table: nil)
        #expect(result == .unknown)
        #expect(read == ["table"])
    }

    // spectra-scenario: unlisted-icons / the arrangement window reads the icons / the saved file
    @Test func savedFile() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "order.plist")
        let table = MenuOrderTable.preferences(at: file)
        #expect(table.saved() == nil)

        let content: [String: Any] = ["status:a::Item-0": 100.0, "status:::Item-0": "x", "status:b::Item-0": "x"]
        try NSDictionary(dictionary: [MenuOrderTable.name: content]).write(to: file)
        let before = try Data(contentsOf: file)
        #expect(table.saved() == ["status:a::Item-0": 100])
        #expect(try Data(contentsOf: file) == before)

        try Data("damaged".utf8).write(to: file)
        #expect(table.saved() == nil)
    }

    private struct Selection {
        let choice: MenuOrderAccess.Choice
        /// 重新讀取之後的訊息。沒有讀成時是失敗的原因。
        var afterReading: String?
        var isRead = true
        let result: UnlistedApps.Result
        let reads: Int
        let message: String?
    }

    // spectra-scenario: unlisted-icons / the file is selected / messages after the selection
    @Test @MainActor
    func messagesAfterSelection() async {
        let notOpen = "macOS 還沒有開放這個檔案。請重新開啟 Underbar，再試一次。"
        let notStored = "授權沒有存下來，下次開啟 Underbar 後要再選一次檔案。"
        let selections = [
            Selection(choice: .cancelled, result: .needsFile, reads: 0, message: "先前的訊息"),
            Selection(
                choice: .otherFile, result: .needsFile, reads: 0,
                message: "選到的不是 com.apple.MenuBar.plist，無法找出排不下的圖示。"),
            Selection(
                choice: .granted, afterReading: "失敗的原因", isRead: false, result: .needsFile, reads: 1,
                message: "失敗的原因"),
            Selection(choice: .granted, result: .needsFile, reads: 1, message: notOpen),
            Selection(choice: .once, result: .found([]), reads: 1, message: notStored),
            Selection(
                choice: .once, afterReading: "讀不到還原紀錄。", result: .found([]), reads: 1,
                message: "讀不到還原紀錄。" + notStored),
            Selection(choice: .granted, result: .found([]), reads: 1, message: nil),
        ]
        for selection in selections {
            let editor = ArrangementEditorModel(original: RowArrangement())
            editor.message = "先前的訊息"
            editor.unlistedApps = .needsFile
            var reads = 0
            await editor.selectedOrderFile(selection.choice) {
                reads += 1
                editor.message = selection.afterReading
                editor.unlistedApps = selection.result
                return selection.isRead
            }
            #expect(editor.message == selection.message)
            #expect(reads == selection.reads)
        }
    }

    // spectra-scenario: unlisted-icons / the file is selected / a reading is already running
    @Test @MainActor
    func readingIsAlreadyRunning() async throws {
        let editor = ArrangementEditorModel(original: RowArrangement())
        editor.loading = true
        var reads = 0
        let selection = Task { @MainActor in
            await editor.selectedOrderFile(.granted) {
                reads += 1
                return true
            }
        }
        try await Task.sleep(for: .milliseconds(120))
        #expect(reads == 0)
        editor.loading = false
        await selection.value
        #expect(reads == 1)
    }

    // spectra-scenario: unlisted-icons / the window shows the result / the row for each result
    @Test func rowForEachResult() {
        let apps = [1, 2].map { UnlistedApps.App(pid: $0, bundleID: "app\($0)", executable: nil) }
        let found = UnlistedApps.Result.found(apps).row
        #expect(found?.text == "可能有 2 個 App 的圖示排不下")
        #expect(found?.action == .explain(apps))
        #expect(UnlistedApps.Result.found([]).row == nil)
        #expect(UnlistedApps.Result.needsFile.row?.text == "少了圖示？macOS 不會列出排不下的圖示。")
        #expect(UnlistedApps.Result.needsFile.row?.action == .selectFile)
        #expect(UnlistedApps.Result.unknown.row?.text == "無法確定有沒有排不下的圖示。")
        #expect(UnlistedApps.Result.unknown.row?.action == nil)
    }
}
