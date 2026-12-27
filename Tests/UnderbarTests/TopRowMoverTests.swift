import CoreGraphics
import Foundation
import Testing

@testable import Underbar

@MainActor
struct TopRowMoverTests {
    /// 由右到左 A B C 在上排（60 點），D E F 收起。
    private func bar(room: CGFloat = 65, wide: CGFloat = 20) -> FakeBar {
        let names = ["A", "B", "C", "D", "E", "F"]
        var table = [String: Double]()
        for (index, name) in names.enumerated() { table[FakeBar.entry(name)] = Double(index + 1) * 10 }
        return FakeBar(
            icons: names.map { .init(name: $0, width: $0 == "E" ? wide : 20) }, table: table, room: room)
    }

    private func selection(_ names: String...) -> RowArrangement {
        var value = RowArrangement()
        value.add(names.map(FakeBar.key))
        return value
    }

    private func mover(_ fake: FakeTable, _ bar: FakeBar, follows: Bool = true) -> TopRowMover {
        TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()),
            read: {
                var current = bar
                if follows, let values = fake.values { current.table = values }
                return current.items
            }, pause: {})
    }

    // spectra-scenario: top-row-order / a selection is applied / every assigned icon left
    @Test func movesEveryAssignedIcon() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let outcome = await mover(fake, bar).apply(selection("A", "B", "E"))
        #expect(outcome == .moved)
        #expect(FakeBar.order(["A", "B", "C", "D", "E", "F"], in: fake.values ?? [:]) == "C D F E A B")
    }

    // spectra-scenario: top-row-order / a selection is applied / there is room for one
    @Test func reportsIconsThatStillFit() async {
        let bar = bar()
        let fake = FakeTable(bar.table)
        // 未指定的只剩 C 與 D，共 40 點，還放得下一個 20 點的圖示。
        let outcome = await mover(fake, bar).apply(selection("A", "B", "E", "F"))
        #expect(outcome == .left(1))
    }

    // spectra-scenario: top-row-order / a selection is applied / macOS does not follow
    @Test func reportsAMenuBarThatDoesNotFollow() async {
        let bar = bar()
        let fake = FakeTable(bar.table)
        let outcome = await mover(fake, bar, follows: false).apply(selection("A", "B"))
        #expect(outcome == .notFollowed)
    }

    // spectra-scenario: top-row-order / a selection is applied / the file was not selected
    @Test func asksForAccessWithoutWriting() async {
        let bar = bar()
        let unreadable = FakeTable(nil)
        #expect(await mover(unreadable, bar).apply(selection("A")) == .needsAccess)
        #expect(unreadable.writes == 0)
        let refused = FakeTable(bar.table)
        refused.ignoresWrites = true
        #expect(await mover(refused, bar).apply(selection("A")) == .needsAccess)
        // 沒有東西要移時不打擾使用者。
        #expect(await mover(unreadable, bar).apply(selection("D")) == .unchanged)
    }

    // spectra-scenario: top-row-order / a selection is applied / an earlier change is undone first
    @Test func undoesAnEarlierChangeFirst() async {
        let bar = bar()
        let fake = FakeTable(bar.table)
        let mover = mover(fake, bar)
        _ = await mover.apply(selection("A"))
        #expect(fake.values?[FakeBar.entry("A")] != 10)
        _ = await mover.apply(selection("B"))
        #expect(fake.values?[FakeBar.entry("A")] == 10)
        #expect(FakeBar.order(["A", "B", "C", "D", "E", "F"], in: fake.values ?? [:]) == "A C D E F B")
    }

    @Test func reorderingTheBottomRowLeavesTheTopRowAlone() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let mover = mover(fake, bar)
        #expect(await mover.apply(selection("A", "B", "E")) == .moved)
        let writes = fake.writes
        #expect(await mover.apply(selection("E", "B", "A")) == .unchanged)
        #expect(fake.writes == writes)
    }

    @Test func defaultAndSwitchedOffRestoreTheOrder() async throws {
        for off in [false, true] {
            let bar = bar(wide: 50)
            let fake = FakeTable(bar.table)
            let mover = mover(fake, bar)
            _ = await mover.apply(selection("A", "E"))
            #expect(fake.values != bar.table)
            if off { try mover.store.setEnabled(false) }
            #expect(await mover.apply(off ? selection("A", "E") : RowArrangement()) == .restored)
            #expect(fake.values == bar.table)
            #expect(await mover.apply(RowArrangement()) == .unchanged)
        }
    }

    @Test func reportsAMenuBarThatCannotBeRead() async {
        let fake = FakeTable(bar().table)
        let mover = TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()), read: { nil }, pause: {})
        #expect(await mover.apply(selection("A")) == .unavailable)
        #expect(fake.writes == 0)
    }

    @Test func editorOffersApplyWhileAssignedIconsAreInTheTopRow() throws {
        let store = MenuOrderStore(table: FakeTable(["A": 1]).table, file: scratchFile())
        let upper = CatalogIcon(key: FakeBar.key("A"), name: "上", symbol: "star", overflow: false)
        let hidden = CatalogIcon(key: FakeBar.key("D"), name: "左", symbol: "star", overflow: true)
        let clockKey = RowKey(source: "system.com.apple.menuextra.clock")
        let clock = CatalogIcon(key: clockKey, name: "時鐘", symbol: "clock", overflow: false)

        let editor = ArrangementEditorModel(original: selection("A", "D"), order: store)
        #expect(!editor.canApply)
        editor.populate([hidden, upper, clock])
        #expect(!editor.changed && editor.canApply)
        editor.movesTop = false
        #expect(editor.canApply)
        #expect(editor.declineAccess())
        #expect(!store.enabled)
        #expect(!editor.canApply)

        try store.setEnabled(true)
        var fixed = RowArrangement()
        fixed.add([clockKey, FakeBar.key("D")])
        let settled = ArrangementEditorModel(original: fixed, order: store)
        settled.populate([hidden, upper, clock])
        #expect(!settled.canApply)
        let unaware = ArrangementEditorModel(original: selection("A"))
        unaware.populate([hidden, upper, clock])
        #expect(!unaware.canApply)
    }

    @Test func editorOffersApplyWhileAnEarlierOrderIsNotRestored() throws {
        let store = MenuOrderStore(table: FakeTable(["A": 1]).table, file: scratchFile())
        try store.apply(["A": 2], for: [FakeBar.key("A")])
        let editor = ArrangementEditorModel(original: RowArrangement(), order: store)
        editor.populate([CatalogIcon(key: FakeBar.key("A"), name: "上", symbol: "star", overflow: true)])
        #expect(!editor.changed && editor.canApply)
    }
}
