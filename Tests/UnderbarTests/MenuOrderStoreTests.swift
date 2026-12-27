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
    private var reads = 0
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
        try store.restore()
        #expect(fake.values == ["A": 10, "B": 30])
        #expect(!store.hasChanges)
    }

    // spectra-scenario: top-row-order / the order is restored / a later change by something else is kept
    @Test func restoringKeepsALaterChange() throws {
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25], for: [])
        fake.values?["A"] = 27
        try store.restore()
        #expect(fake.values == ["A": 27])
        #expect(!store.hasChanges)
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
        #expect(throws: MenuOrderStore.Failure.refused) { try store.restore() }
        fake.values = nil
        #expect(throws: MenuOrderStore.Failure.refused) { try store.restore() }
        #expect(store.hasChanges)
        fake.ignoresWrites = false
        fake.values = ["A": 25]
        try store.restore()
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
        try store.restore()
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
        try store.restore()
        #expect(fake.values == ["A": 10, "B": 20])

        // 只有一部分生效時，生效的那一筆仍可還原。
        fake.acceptsOnly = ["A"]
        #expect(throws: MenuOrderStore.Failure.refused) { try store.apply(["A": 25, "B": 35], for: []) }
        #expect(fake.values == ["A": 25, "B": 20])
        #expect(store.hasChanges)
        try store.restore()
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
        try other.restore()
        #expect(same.values == ["A": 35])
    }

    // spectra-scenario: top-row-order / the order is restored / a restore that takes only one number
    @Test func aPartialRestoreSettlesEachEntry() throws {
        let fake = FakeTable(["A": 10, "B": 20])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25, "B": 35], for: [])
        fake.acceptsOnly = ["A"]
        #expect(throws: MenuOrderStore.Failure.refused) { try store.restore() }
        #expect(fake.values == ["A": 10, "B": 35])
        // A 已經還原，之後其他程式寫的值就不是 Underbar 的，剛好同一個數字也一樣。
        fake.acceptsOnly = nil
        fake.values?["A"] = 25
        try store.restore()
        #expect(fake.values == ["A": 25, "B": 20])
        #expect(!store.hasChanges)
    }

    @Test func aRefusedWriteKeepsTheEarlierRecord() throws {
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        try store.apply(["A": 25], for: [])
        fake.ignoresWrites = true
        #expect(throws: MenuOrderStore.Failure.refused) { try store.apply(["A": 31], for: []) }
        fake.ignoresWrites = false
        try store.restore()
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
        try store.restore()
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
