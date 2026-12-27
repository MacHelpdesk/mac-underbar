import Foundation
import Testing

@testable import Underbar

/// 可以在測試中途由「其他程式」修改的順序表。
final class FakeTable {
    var values: [String: Double]?
    var ignoresWrites = false
    /// 寫入會生效，但接下來讀不到。
    var hidesAfterWrite = false
    /// 只接受名稱在這裡的項目。
    var acceptsOnly: Set<String>?
    /// 第幾次讀取時由其他程式改表。
    var intrusions = [Int: (inout [String: Double]) -> Void]()
    private(set) var reads = 0
    fileprivate var hidden = false
    private(set) var writes = 0
    init(_ values: [String: Double]?) { self.values = values }

    var table: MenuOrderTable {
        MenuOrderTable(
            read: {
                self.reads += 1
                if let change = self.intrusions[self.reads], var values = self.values {
                    change(&values)
                    self.values = values
                }
                return self.hidden ? nil : self.values
            },
            write: { new in
                self.writes += 1
                if self.ignoresWrites { return true }
                self.values = new.filter { self.acceptsOnly?.contains($0.key) ?? true }
                    .merging(self.values ?? [:]) { new, _ in new }
                self.hidden = self.hidesAfterWrite
                return true
            })
    }
}

extension FakeTable {
    func reveal() {
        hidden = false
        hidesAfterWrite = false
    }
}

extension MenuOrderStore {
    var hasChanges: Bool { (try? changedKeys()) != nil }
    fileprivate func apply(_ values: [String: Double], for keys: [RowKey]) throws {
        try apply(values, for: keys, basis: table.read() ?? [:])
    }
}

func scratchFile(_ name: String = "menu-order.plist") -> URL {
    FileManager.default.temporaryDirectory.appending(path: "underbar-tests-\(UUID().uuidString)/\(name)")
}

struct MenuOrderStoreTests {
    // spectra-scenario: top-row-order / the order is restored / other entries survive
    @Test func restoringKeepsOtherEntries() throws {
        let fake = FakeTable(["A": 10, "B": 20])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25], for: [])
        #expect(fake.values == ["A": 25, "B": 20])
        #expect(store.hasChanges)
        fake.values?["B"] = 30
        _ = try store.restore()
        #expect(fake.values == ["A": 10, "B": 30])
        #expect(!store.hasChanges)
    }

    // spectra-scenario: top-row-order / the order is restored / a later change by something else is kept
    @Test func restoringKeepsALaterChange() throws {
        let fake = FakeTable(["A": 10, "B": 20, "C": 30])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25], for: [])
        fake.values?["A"] = 35
        #expect(try store.restore().count == 1)
        #expect(fake.values == ["A": 35, "B": 20, "C": 30])
        #expect(!store.hasChanges)

        // 只有數字不同、次序沒變，圖示就沒有被移走。
        try store.apply(["A": 45], for: [])
        fake.values?["A"] = 47
        #expect(try store.restore().isEmpty)
        #expect(fake.values == ["A": 35, "B": 20, "C": 30])
    }

    // spectra-scenario: top-row-order / the order is restored / macOS numbered the icons again
    @Test func restoresTheOrderAfterMacOSNumbersTheIconsAgain() throws {
        // X 沒有在執行，它的數字不會更新。
        let fake = FakeTable(["A": 10, "B": 20, "X": 25, "C": 30, "D": 40, "E": 50])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 43, "C": 46], for: [])
        // 使用者把 D 移到最右邊，其餘的次序不變。
        fake.values = ["D": 150.5, "B": 170.5, "X": 25, "A": 190.5, "C": 210.5, "E": 230.5]
        #expect(try store.restore().isEmpty)
        let order = ["A", "B", "C", "E"].sorted { (fake.values?[$0] ?? 0) < (fake.values?[$1] ?? 0) }
        #expect(order == ["A", "B", "C", "E"])
        #expect(fake.values?["B"] == 170.5 && fake.values?["D"] == 150.5)
        #expect(fake.values?["X"] == 25 && fake.values?["E"] == 230.5)
        #expect(!store.hasChanges)
    }

    // spectra-scenario: top-row-order / the order is restored / one of the icons was moved afterwards
    @Test func leavesAnIconThatWasMovedAfterwards() throws {
        let fake = FakeTable(["A": 10, "B": 20, "C": 30, "D": 40, "E": 50])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 43, "B": 46], for: [])
        // 使用者把 A 移到 C 的右邊：由右到左 A C D B E。
        fake.values = ["A": 150.5, "C": 170.5, "D": 190.5, "B": 210.5, "E": 230.5]
        #expect(try store.restore().count == 1)
        #expect(fake.values?["A"] == 150.5)
        #expect((fake.values?["B"] ?? 0) < 170.5)
    }

    // spectra-scenario: top-row-order / the order is restored / a record of an earlier version
    @Test func restoresARecordWithoutTheEarlierTable() throws {
        let file = scratchFile()
        let fake = FakeTable(["A": 10, "B": 20])
        let store = MenuOrderStore(table: fake.table, file: file)
        try store.apply(["A": 25, "B": 35], for: [])
        var content = try #require(NSDictionary(contentsOf: file) as? [String: Any])
        content["before"] = nil
        content["after"] = nil
        try (content as NSDictionary).write(to: file)
        fake.values?["B"] = 99
        #expect(try store.restore().count == 1)
        #expect(fake.values == ["A": 10, "B": 99])
    }

    // spectra-scenario: top-row-order / the order is restored / random changes
    @Test func randomRestoresPutEveryIconBack() throws {
        var random = SeededGenerator(state: 45)
        for _ in 0..<500 {
            // 前兩個一定在執行，一個改寫、一個不改寫。
            let names = (0..<Int.random(in: 4...12, using: &random)).map { "I\($0)" }
            let live = names.indices.filter { $0 < 2 || Int.random(in: 0..<5, using: &random) > 0 }.map {
                names[$0]
            }
            let changed = Set(live.filter { $0 == "I0" || ($0 != "I1" && Bool.random(using: &random)) })
            var before = [String: Double]()
            for (index, name) in names.shuffled(using: &random).enumerated() {
                before[name] = Double(index * 20) + Double.random(in: 0..<20, using: &random)
            }
            let fake = FakeTable(before)
            let store = MenuOrderStore(table: fake.table, file: scratchFile())
            try store.apply(
                Dictionary(
                    uniqueKeysWithValues: changed.sorted().map {
                        ($0, 1000 + Double.random(in: 0..<100, using: &random))
                    }),
                for: [])
            // 執行中的圖示依目前的次序重新編號，沒有在執行的不變。
            var number = 150.5
            for name in live.sorted(by: { fake.values![$0]! < fake.values![$1]! }) {
                fake.values?[name] = number
                number += Double(Int.random(in: 15...90, using: &random))
            }
            let renumbered = try #require(fake.values)
            #expect(try store.restore().isEmpty)
            #expect(
                live.sorted { fake.values![$0]! < fake.values![$1]! } == live.sorted { before[$0]! < before[$1]! })
            #expect(names.allSatisfy { changed.contains($0) || fake.values?[$0] == renumbered[$0] })
        }
    }

    // spectra-scenario: top-row-order / the order is restored / no number fits between the neighbours
    @Test func keepsAnIconThatFitsNowhere() throws {
        let fake = FakeTable(["A": 10, "X": 20, "B": 30])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["X": 40], for: [])
        fake.values = ["A": 20, "B": 20, "X": 50]
        let writes = fake.writes
        #expect(try store.restore() == ["X"])
        #expect(fake.writes == writes)
        #expect(fake.values == ["A": 20, "B": 20, "X": 50])
        #expect(!store.hasChanges)
    }

    // spectra-scenario: top-row-order / the order is restored / something else writes during a refused restore
    @Test func doesNotTakeOverNumbersOfAFailedRestore() throws {
        let fake = FakeTable(["A": 10, "B": 20, "C": 30, "D": 40])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 35, "B": 45], for: [])
        // 還原只寫入 A，同時其他程式把 B 移到最右邊。
        fake.acceptsOnly = ["A"]
        fake.intrusions[fake.reads + 3] = { $0["B"] = 5 }
        #expect(throws: MenuOrderStore.Failure.refused) { _ = try store.restore() }
        fake.acceptsOnly = nil
        #expect(try store.restore().isEmpty)
        #expect(fake.values == ["A": 10, "B": 5, "C": 30, "D": 40])

        // 計算之後表又變了，就用新的內容重算。
        let busy = FakeTable(["A": 10, "B": 20])
        let other = MenuOrderStore(table: busy.table, file: scratchFile())
        try other.apply(["A": 25], for: [])
        busy.intrusions[busy.reads + 2] = { $0["B"] = 30 }
        #expect(try other.restore().isEmpty)
        #expect(busy.values == ["A": 10, "B": 30])
    }

    @Test func theRecordIsPrivate() throws {
        let file = scratchFile()
        let store = MenuOrderStore(table: FakeTable(["A": 10]).table, file: file)
        try store.apply(["A": 25], for: [])
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        _ = try store.restore()
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path).count == 1)
        let content = try #require(NSDictionary(contentsOf: file))
        #expect(content["before"] == nil && content["after"] == nil)
    }

    // spectra-scenario: top-row-order / the order is restored / a refused write is reported
    @Test func reportsARefusedWrite() throws {
        let fake = FakeTable(["A": 10])
        fake.ignoresWrites = true
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        #expect(throws: MenuOrderStore.Failure.refused) { try store.apply(["A": 25], for: []) }
        #expect(!store.hasChanges)
    }

    @Test func keepsTheStoredNumbersWhenRestoringIsRefused() throws {
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25], for: [])
        fake.ignoresWrites = true
        #expect(throws: MenuOrderStore.Failure.refused) { _ = try store.restore() }
        fake.values = nil
        #expect(throws: MenuOrderStore.Failure.refused) { _ = try store.restore() }
        #expect(store.hasChanges)
        fake.ignoresWrites = false
        fake.values = ["A": 25]
        _ = try store.restore()
        #expect(fake.values == ["A": 10])
    }

    @Test func remembersTheSwitchAndTheGrantAcrossARestore() throws {
        let file = scratchFile()
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: file)
        #expect(store.enabled)
        try store.setEnabled(false)
        try store.setBookmark(Data([1, 2]))
        try store.apply(["A": 25], for: [RowKey(source: "app.A")])
        #expect(try store.changedKeys() == [RowKey(source: "app.A")])
        _ = try store.restore()
        let reopened = MenuOrderStore(table: fake.table, file: file)
        #expect(!reopened.enabled)
        #expect(reopened.bookmark == Data([1, 2]))
        #expect(try reopened.changedKeys() == nil)
    }

    // spectra-scenario: top-row-order / the order is restored / a write that cannot be confirmed keeps the record
    @Test func keepsTheRecordOfAWriteItCannotConfirm() throws {
        let fake = FakeTable(["A": 10, "B": 20])
        fake.hidesAfterWrite = true
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        #expect(throws: MenuOrderStore.Failure.refused) { try store.apply(["A": 25], for: []) }
        #expect(store.hasChanges)
        fake.reveal()
        _ = try store.restore()
        #expect(fake.values == ["A": 10, "B": 20])

        // 只有一部分生效時，生效的那一筆仍可還原。
        fake.acceptsOnly = ["A"]
        #expect(throws: MenuOrderStore.Failure.refused) { try store.apply(["A": 25, "B": 35], for: []) }
        #expect(fake.values == ["A": 25, "B": 20])
        #expect(store.hasChanges)
        _ = try store.restore()
        #expect(fake.values == ["A": 10, "B": 20])
        #expect(!store.hasChanges)
    }

    // spectra-scenario: top-row-order / the order is restored / the table changed after the numbers were computed
    @Test func doesNotWriteNumbersOfAnOlderTable() throws {
        let fake = FakeTable(["A": 10, "X": 32])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        #expect(throws: MenuOrderStore.Failure.changedElsewhere) {
            try store.apply(["A": 35], for: [], basis: ["A": 10, "X": 40])
        }
        #expect(throws: MenuOrderStore.Failure.changedElsewhere) {
            try store.apply(["Gone": 35], for: [], basis: ["A": 10, "X": 32])
        }
        #expect(fake.writes == 0)
        #expect(!store.hasChanges)
        // 其他程式剛好寫了同一個數字，那也不是 Underbar 改的。
        let same = FakeTable(["A": 35])
        let other = MenuOrderStore(table: same.table, file: scratchFile())
        #expect(throws: MenuOrderStore.Failure.changedElsewhere) {
            try other.apply(["A": 35], for: [], basis: ["A": 10])
        }
        #expect(!other.hasChanges)
        _ = try other.restore()
        #expect(same.values == ["A": 35])
    }

    // spectra-scenario: top-row-order / the order is restored / a restore that takes only one number
    @Test func aPartialRestoreSettlesEachEntry() throws {
        let fake = FakeTable(["A": 10, "B": 20])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25, "B": 35], for: [])
        fake.acceptsOnly = ["A"]
        #expect(throws: MenuOrderStore.Failure.refused) { _ = try store.restore() }
        #expect(fake.values == ["A": 10, "B": 35])
        // A 已經還原，之後其他程式寫的值就不是 Underbar 的。
        fake.acceptsOnly = nil
        fake.values?["A"] = 15
        _ = try store.restore()
        #expect(fake.values == ["A": 15, "B": 20])
        #expect(!store.hasChanges)
    }

    @Test func aRefusedWriteKeepsTheEarlierRecord() throws {
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25], for: [])
        fake.ignoresWrites = true
        #expect(throws: MenuOrderStore.Failure.refused) { try store.apply(["A": 31], for: []) }
        fake.ignoresWrites = false
        _ = try store.restore()
        #expect(fake.values == ["A": 10])
    }

    // spectra-scenario: top-row-order / the order is restored / the folder of the record cannot be read
    @MainActor @Test func aRecordThatCannotBeReachedIsNotTakenForNone() throws {
        // 路徑中間是一個檔案，不是資料夾，所以讀不到也不能說沒有紀錄。
        let blocked = scratchFile()
        try FileManager.default.createDirectory(
            at: blocked.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: blocked)
        let store = MenuOrderStore(
            table: FakeTable([:]).table, file: blocked.appending(path: "menu-order.plist"))
        #expect(throws: (any Error).self) { try store.changedKeys() }
        #expect(!MenuOrderAccess.remember(blocked, in: store))
        #expect(try MenuOrderStore(table: FakeTable([:]).table, file: scratchFile()).changedKeys() == nil)
    }

    @Test func refusesToOverwriteASettingsFileItCannotRead() throws {
        let file = scratchFile()
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a plist".utf8).write(to: file)
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: file)
        #expect(throws: (any Error).self) { try store.apply(["A": 25], for: []) }
        #expect(throws: (any Error).self) { try store.changedKeys() }
        #expect(fake.writes == 0)
        #expect(try Data(contentsOf: file) == Data("not a plist".utf8))
    }

    @Test func writesAScratchPreferencesFile() throws {
        let plist = scratchFile("scratch.MenuBar.plist")
        try FileManager.default.createDirectory(
            at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        let content: [String: Any] = [MenuOrderTable.name: ["A": 10.5, "B": 20], "Other": "kept"]
        try PropertyListSerialization.data(fromPropertyList: content, format: .binary, options: 0).write(to: plist)
        let store = MenuOrderStore(table: .preferences(at: plist), file: scratchFile())
        #expect(store.table.read() == ["A": 10.5, "B": 20])
        try store.apply(["A": 25.25], for: [])
        #expect(store.table.read() == ["A": 25.25, "B": 20])
        _ = try store.restore()
        let saved = try #require(NSDictionary(contentsOf: plist))
        #expect(saved["Other"] as? String == "kept")
        #expect(saved[MenuOrderTable.name] as? [String: Double] == ["A": 10.5, "B": 20])
    }

    @Test func doesNotReadATableOfAnotherShape() throws {
        let plist = scratchFile("scratch.Shape.plist")
        try FileManager.default.createDirectory(
            at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        let table = MenuOrderTable.preferences(at: plist)
        #expect(table.read() == nil)
        try PropertyListSerialization.data(
            fromPropertyList: [MenuOrderTable.name: ["A": "first"]], format: .binary, options: 0
        ).write(to: plist)
        #expect(MenuOrderTable.preferences(at: plist).read() == nil)
    }
}
