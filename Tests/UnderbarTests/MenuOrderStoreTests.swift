import Foundation
import Testing

@testable import Underbar

/// 可以在測試中途由「其他程式」修改的順序表。
final class FakeTable {
    var values: [String: Double]?
    var ignoresWrites = false
    private(set) var writes = 0
    init(_ values: [String: Double]?) { self.values = values }

    var table: MenuOrderTable {
        MenuOrderTable(
            read: { self.values },
            write: {
                self.writes += 1
                if !self.ignoresWrites { self.values = $0 }
            })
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
        #expect(store.keys == [RowKey(source: "app.A")])
        try store.restore()
        let reopened = MenuOrderStore(table: fake.table, file: file)
        #expect(!reopened.enabled)
        #expect(reopened.bookmark == Data([1, 2]))
        #expect(reopened.keys.isEmpty)
    }

    @Test func refusesToOverwriteASettingsFileItCannotRead() throws {
        let file = scratchFile()
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a plist".utf8).write(to: file)
        let fake = FakeTable(["A": 10])
        let store = MenuOrderStore(table: fake.table, file: file)
        #expect(throws: (any Error).self) { try store.apply(["A": 25], for: []) }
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
