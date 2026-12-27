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

    private func mover(
        _ fake: FakeTable, _ bar: FakeBar, follows: Bool = true, allowed: Bool = true,
        store: MenuOrderStore? = nil
    ) -> TopRowMover {
        TopRowMover(
            store: store ?? MenuOrderStore(table: fake.table, file: scratchFile()), isAllowed: { allowed },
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
        #expect(outcome == .left(1, unlisted: []))
    }

    // spectra-scenario: top-row-order / a selection is applied / macOS does not follow
    @Test func reportsAMenuBarThatDoesNotFollow() async {
        let bar = bar()
        let fake = FakeTable(bar.table)
        let outcome = await mover(fake, bar, follows: false).apply(selection("A", "B"))
        #expect(outcome == .notFollowed(2))

        // 無關的圖示暫時不在清單中，結果一樣。
        var reads = 0
        let flickering = TopRowMover(
            store: MenuOrderStore(table: FakeTable(bar.table).table, file: scratchFile()), isAllowed: { true },
            read: {
                reads += 1
                return bar.items.filter { reads == 1 || $0.rowKey != FakeBar.key("F") }
            }, pause: {})
        #expect(await flickering.apply(selection("A", "B")) == .notFollowed(2))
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
        // 程式本來就讀得到，使用者沒有選過檔案也不讀寫。
        let readable = FakeTable(bar.table)
        #expect(await mover(readable, bar, allowed: false).apply(selection("A")) == .needsAccess)
        #expect(readable.writes == 0)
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

    // spectra-scenario: top-row-order / a restored order is confirmed / every icon is in its place
    @Test func restoresAfterAnIconWasMovedByHand() async {
        var bar = bar(wide: 50)
        let original = bar.table
        let fake = FakeTable(bar.table)
        let mover = mover(fake, bar)
        #expect(await mover.apply(selection("A", "B", "E")) == .moved)
        // 由右到左 C D F E A B。使用者把 D 移到最左邊，macOS 把所有圖示重新編號。
        bar.table = fake.values ?? [:]
        fake.values = bar.renumbered(moving: "D", behind: "B")
        #expect(FakeBar.order(["A", "B", "C", "D", "E", "F"], in: fake.values ?? [:]) == "C F E A B D")
        #expect(await mover.apply(RowArrangement()) == .restored)
        #expect(
            FakeBar.order(["A", "B", "C", "E", "F"], in: fake.values ?? [:])
                == FakeBar.order(["A", "B", "C", "E", "F"], in: original))
        #expect(await mover.apply(RowArrangement()) == .unchanged)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / an icon that was moved afterwards
    @Test func saysWhichIconsWereMovedAfterwards() async {
        var bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let mover = mover(fake, bar)
        #expect(await mover.apply(selection("A", "B", "E")) == .moved)
        bar.table = fake.values ?? [:]
        // 使用者把 A 移回最右邊：由右到左 A C D F E B。
        fake.values = bar.renumbered(moving: "A", behind: nil)
        let outcome = await mover.apply(RowArrangement())
        #expect(outcome == .kept(1))
        let editor = ArrangementEditorModel(original: selection("D"), order: mover.store)
        editor.populate([CatalogIcon(key: FakeBar.key("D"), name: "左", symbol: "star", overflow: true)])
        #expect(!editor.report(.unconfirmed) && editor.canApply)
        #expect(!editor.report(outcome) && editor.message?.contains("1") == true)
        #expect(!editor.canApply)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / kept icons are reported with a new selection
    @Test func aNewSelectionReportsKeptIcons() async {
        var bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let mover = mover(fake, bar)
        #expect(await mover.apply(selection("A", "B", "E")) == .moved)
        bar.table = fake.values ?? [:]
        fake.values = bar.renumbered(moving: "A", behind: nil)
        let moved = fake.values
        #expect(await mover.apply(selection("B", "E")) == .kept(1))
        #expect(FakeBar.order(["A", "C", "D", "F", "B"], in: fake.values ?? [:]) == "A C D F B")
        var now = bar
        now.table = fake.values ?? [:]
        #expect(now.items.first { $0.rowKey == FakeBar.key("B") }?.isOverflow == true)

        // A 仍在清單中時會再收起一次，不算放不回去。
        let again = FakeTable(bar.table)
        let second = self.mover(again, bar)
        again.values = self.bar(wide: 50).table
        #expect(await second.apply(selection("A", "B", "E")) == .moved)
        again.values = moved
        #expect(await second.apply(selection("A", "B", "E")) == .moved)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / macOS does not follow the restored order
    @Test func aRestoredOrderIsReadFromTheMenuBar() async {
        let bar = bar(wide: 50)
        for unreadable in [false, true] {
            let fake = FakeTable(bar.table)
            let store = MenuOrderStore(table: fake.table, file: scratchFile())
            #expect(await mover(fake, bar, store: store).apply(selection("A", "B", "E")) == .moved)
            var stuck = bar
            stuck.table = fake.values ?? [:]
            let expected: TopRowMover.Outcome = unreadable ? .unconfirmed : .outOfPlace(3)
            let frozen = TopRowMover(
                store: store, isAllowed: { true }, read: { unreadable ? nil : stuck.items }, pause: {})
            // 由右到左原本是 C D F E A B，要回到 A B C D E F，至少有 3 個要換位置。
            var pending: TopRowMover.Pending?
            #expect(await frozen.apply(RowArrangement(), pending: &pending) == expected)
            #expect(fake.values == bar.table)
            // 再套用一次仍要核對，選單列跟上之後才算完成。改成新的清單也一樣，不先寫入。
            #expect(await frozen.apply(RowArrangement(), pending: &pending) == expected)
            let writes = fake.writes
            #expect(await frozen.apply(selection("C"), pending: &pending) == (unreadable ? .unavailable : expected))
            #expect(fake.writes == writes && pending != nil)
            #expect(await mover(fake, bar, store: store).apply(RowArrangement(), pending: &pending) == .unchanged)
            #expect(pending == nil)
        }
    }

    // spectra-scenario: top-row-order / a selection is applied / another icon is out of place
    @Test func everyOtherIconIsComparedToo() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        var follows = false
        let mover = TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()), isAllowed: { true },
            read: {
                var current = bar
                current.table = fake.values ?? [:]
                // 指定的都收起了，但 C 和 D 的次序和表相反。
                if !follows, current.table != bar.table {
                    current.table[FakeBar.entry("C")] = current.table[FakeBar.entry("D")].map { $0 + 0.1 }
                }
                return current.items
            }, pause: {})
        var pending: TopRowMover.Pending?
        #expect(await mover.apply(selection("A", "B", "E"), pending: &pending) == .outOfPlace(1))
        #expect(await mover.apply(selection("A", "B", "E"), pending: &pending) == .outOfPlace(1))
        // 沒有要寫入的內容時也要核對。
        #expect(await mover.apply(selection("E", "B", "A")) == .outOfPlace(1))
        follows = true
        #expect(await mover.apply(selection("A", "B", "E"), pending: &pending) == .unchanged)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / kept icons are reported once the order is confirmed
    @Test func keptIconsAreReportedAfterALateConfirmation() async {
        var bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        #expect(await mover(fake, bar, store: store).apply(selection("A", "B", "E")) == .moved)
        bar.table = fake.values ?? [:]
        fake.values = bar.renumbered(moving: "A", behind: nil)
        var pending: TopRowMover.Pending?
        let blind = TopRowMover(store: store, isAllowed: { true }, read: { nil }, pause: {})
        #expect(await blind.apply(RowArrangement(), pending: &pending) == .unconfirmed)
        #expect(await mover(fake, bar, store: store).apply(RowArrangement(), pending: &pending) == .kept(1))
        #expect(pending == nil)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / an assigned icon disappears while it is confirmed
    @Test func theSameReadingHasToShowEveryAssignedIcon() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        var pending: TopRowMover.Pending?
        #expect(await mover(fake, bar, store: store).apply(selection("A", "B", "E"), pending: &pending) == .moved)
        // 第一次讀取還看得到 A，之後就不見了。
        pending = .init(expected: [FakeBar.key("A")])
        var reads = 0
        let fading = TopRowMover(
            store: store, isAllowed: { true },
            read: {
                reads += 1
                var current = bar
                current.table = fake.values ?? [:]
                return current.items.filter { reads == 1 || $0.rowKey != FakeBar.key("A") }
            }, pause: {})
        #expect(
            await fading.apply(selection("A", "B", "E"), pending: &pending)
                == .left(0, unlisted: [FakeBar.key("A")]))
        #expect(pending != nil)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / a restore that wrote only a part
    @Test func aPartialRestoreIsStillCompared() async throws {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        #expect(await mover(fake, bar, store: store).apply(selection("A", "B", "E")) == .moved)
        fake.acceptsOnly = [FakeBar.entry("A")]
        var pending: TopRowMover.Pending?
        #expect(
            await mover(fake, bar, store: store).apply(RowArrangement(), pending: &pending) == .needsAccess)
        #expect(pending != nil)
        fake.acceptsOnly = nil
        #expect(await mover(fake, bar, store: store).apply(RowArrangement(), pending: &pending) == .restored)
        #expect(fake.values == bar.table)
    }

    @Test func equalNumbersAreInPlaceInEitherOrder() {
        var bar = bar(room: 500)
        bar.table[FakeBar.entry("B")] = 10
        let items = bar.items
        #expect(MenuOrder.outOfPlace(items, in: bar.table) == 0)
        bar.table[FakeBar.entry("C")] = 5
        #expect(MenuOrder.outOfPlace(items, in: bar.table) == 1)
    }

    // spectra-scenario: top-row-order / a selection is applied / nothing was written before
    @Test func aFailureBeforeWritingDoesNotAskForTheFile() async {
        let bar = bar()
        let fake = FakeTable(bar.table)
        let store = MenuOrderStore(table: fake.table, file: scratchFile())
        var pending: TopRowMover.Pending?
        let blind = TopRowMover(store: store, isAllowed: { false }, read: { nil }, pause: {})
        #expect(await blind.apply(selection("D"), pending: &pending) == .unavailable)
        let mover = mover(fake, bar, allowed: false, store: store)
        #expect(await mover.apply(selection("D"), pending: &pending) == .unchanged)
        #expect(await mover.apply(RowArrangement(), pending: &pending) == .unchanged)
    }

    // spectra-scenario: top-row-order / a restored order is confirmed / a selection leaves another icon behind
    @Test func anIconTakenOutOfTheSelectionGoesBack() async {
        var bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let mover = mover(fake, bar)
        #expect(await mover.apply(selection("A", "B", "E")) == .moved)
        bar.table = fake.values ?? [:]
        fake.values = bar.renumbered()
        #expect(await mover.apply(selection("B", "E")) == .moved)
        #expect(FakeBar.order(["A", "C", "D", "F"], in: fake.values ?? [:]) == "A C D F")
    }

    @Test func reportsAMenuBarThatCannotBeRead() async {
        let fake = FakeTable(bar().table)
        let mover = TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()), isAllowed: { true }, read: { nil },
            pause: {})
        #expect(await mover.apply(selection("A")) == .unavailable)
        #expect(fake.writes == 0)
    }

    // spectra-scenario: top-row-order / a selection is applied / the menu bar cannot be read afterwards
    @Test func saysWhenTheResultCannotBeRead() async {
        let bar = bar()
        let fake = FakeTable(bar.table)
        var reads = 0
        let mover = TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()), isAllowed: { true },
            read: {
                reads += 1
                return reads == 1 ? bar.items : nil
            }, pause: {})
        #expect(await mover.apply(selection("A")) == .unconfirmed)
        #expect(mover.store.hasChanges)
    }

    // spectra-scenario: top-row-order / a selection is applied / an icon that is no longer listed
    @Test func anIconThatDisappearedIsNotCountedAsMoved() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        let mover = TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()), isAllowed: { true },
            read: {
                var current = bar
                current.table = fake.values ?? [:]
                let moved = current.table != bar.table
                return current.items.filter { !moved || $0.rowKey != FakeBar.key("A") }
            }, pause: {})
        let a: Set = [FakeBar.key("A")]
        var pending: TopRowMover.Pending?
        #expect(await mover.apply(selection("A", "B", "E"), pending: &pending) == .left(0, unlisted: a))
        // 仍然不在清單中，再套用一次也不算完成。
        #expect(await mover.apply(selection("A", "B", "E"), pending: &pending) == .left(0, unlisted: a))
    }

    // spectra-scenario: top-row-order / a selection is applied / a collapsed icon is no longer listed
    @Test func aCollapsedIconThatDisappearedIsReported() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        var isBack = false
        let mover = TopRowMover(
            store: MenuOrderStore(table: fake.table, file: scratchFile()), isAllowed: { true },
            read: {
                var current = bar
                current.table = fake.values ?? [:]
                let moved = current.table != bar.table
                return current.items.filter { isBack || !moved || $0.rowKey != FakeBar.key("E") }
            }, pause: {})
        let e: Set = [FakeBar.key("E")]
        var pending: TopRowMover.Pending?
        #expect(await mover.apply(selection("A", "E"), pending: &pending) == .left(0, unlisted: e))
        isBack = true
        #expect(await mover.apply(selection("A", "E"), pending: &pending) == .unchanged)
        #expect(pending == nil)
    }

    // spectra-scenario: top-row-order / a selection is applied / nothing is collapsed
    @Test func doesNotAskForTheFileWhenNothingIsCollapsed() async {
        let bar = bar(room: 500)
        let fake = FakeTable(bar.table)
        #expect(await mover(fake, bar, allowed: false).apply(selection("A")) == .left(1, unlisted: []))
        #expect(fake.writes == 0)
    }

    // spectra-scenario: top-row-order / a selection is applied / the previewed display is gone
    @Test func restoresWithoutThePreviewedDisplay() async throws {
        let fake = FakeTable(["A": 10])
        let file = scratchFile()
        let store = MenuOrderStore(table: fake.table, file: file)
        try store.apply(["A": 25], for: [FakeBar.key("A")], basis: ["A": 10])
        for (draft, restores) in [(selection("A"), false), (RowArrangement(), true)] {
            let editor = ArrangementEditorModel(original: RowArrangement(), order: store, isAllowed: { _ in true })
            editor.populate([])
            editor.draft = draft
            // 這個視窗沒有讀到任何螢幕。
            #expect(editor.displayID == nil)
            let saved = ArrangementStore(file: scratchFile())
            // 順序還原了，但讀不到選單列就無法核對，視窗要留著說明。
            #expect(await !editor.apply(to: saved, saved: { _ in }))
            #expect(fake.values == ["A": restores ? 10 : 25])
            #expect(editor.message?.contains(restores ? "無法確認" : "沒有調整") == true)
        }
    }

    @Test func computesAgainWhenTheTableChanges() async {
        let bar = bar(wide: 50)
        let fake = FakeTable(bar.table)
        // 第 1 次讀取用來計算，第 2 次是寫入前的核對。
        fake.intrusions[2] = { $0[FakeBar.entry("C")] = 35 }
        #expect(await mover(fake, bar).apply(selection("A", "B", "E")) == .moved)
        #expect(FakeBar.order(["A", "B", "C", "D", "E", "F"], in: fake.values ?? [:]) == "C D F E A B")

        // 其他程式把 A 移到收起區之後，A 已經不必再移。重算前要重讀圖示的位置。
        let moved = FakeTable(bar.table)
        moved.intrusions[2] = { $0[FakeBar.entry("A")] = 55 }
        let settled = self.mover(moved, bar)
        #expect(await settled.apply(selection("A", "E")) == .unchanged)
        #expect(moved.writes == 0 && !settled.store.hasChanges)

        let restless = FakeTable(bar.table)
        for index in 1...20 { restless.intrusions[index] = { $0["other", default: 500] += 1 } }
        let mover = mover(restless, bar)
        #expect(await mover.apply(selection("A", "B", "E")) == .busy)
        #expect(restless.writes == 0 && !mover.store.hasChanges)
    }

    // spectra-scenario: top-row-order / the order is restored / the record cannot be read
    @Test func anUnreadableRecordIsNotTakenForNoChange() async throws {
        let file = scratchFile()
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("damaged".utf8).write(to: file)
        let bar = bar()
        let store = MenuOrderStore(table: FakeTable(bar.table).table, file: file)
        let mover = TopRowMover(store: store, isAllowed: { true }, read: { bar.items }, pause: {})
        #expect(await mover.apply(RowArrangement()) == .unavailable)
        let editor = ArrangementEditorModel(original: RowArrangement(), order: store)
        editor.populate([])
        #expect(editor.canApply && editor.message != nil)
        // 使用自選圖示、上排也沒有要移的圖示時，一樣要說明。
        let custom = ArrangementEditorModel(original: selection("D"), order: store)
        custom.populate([CatalogIcon(key: FakeBar.key("D"), name: "左", symbol: "star", overflow: true)])
        #expect(custom.canApply && custom.message != nil)
    }

    // spectra-scenario: top-row-order / a selection is applied / the same arrangement can be applied again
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
        // 重新讀取後，只要上排還有指定的圖示，就能再試。
        editor.movesTop = true
        editor.populate([hidden, upper, clock])
        #expect(editor.canApply)
        try store.setEnabled(false)
        let off = ArrangementEditorModel(original: selection("A", "D"), order: store)
        off.populate([hidden, upper, clock])
        #expect(!off.canApply)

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

    // spectra-scenario: top-row-order / a selection is applied / an unfinished change can be applied again
    @Test func editorOffersApplyUntilTheChangeIsFinished() throws {
        let store = MenuOrderStore(table: FakeTable(["A": 1]).table, file: scratchFile())
        let hidden = CatalogIcon(key: FakeBar.key("D"), name: "左", symbol: "star", overflow: true)
        let editor = ArrangementEditorModel(original: selection("A", "D"), order: store)
        // A 不在清單中，無法確認它有沒有離開上排。
        editor.populate([hidden])
        #expect(!editor.canApply)
        #expect(!editor.report(.left(0, unlisted: [FakeBar.key("A")])))
        #expect(editor.canApply && editor.message?.contains("留在上排") == false)
        #expect(editor.report(.moved))
        #expect(!editor.canApply)

        // 略過還原之後重新開啟，上次的改寫屬於 A，現在的清單只有 D。
        try store.apply(["A": 2], for: [FakeBar.key("A")], basis: ["A": 1])
        let reopened = ArrangementEditorModel(original: selection("D"), order: store)
        reopened.populate([hidden])
        #expect(!reopened.changed && reopened.canApply)
    }

    @Test func editorOffersApplyWhileAnEarlierOrderIsNotRestored() throws {
        let store = MenuOrderStore(table: FakeTable(["A": 1]).table, file: scratchFile())
        try store.apply(["A": 2], for: [FakeBar.key("A")], basis: ["A": 1])
        let editor = ArrangementEditorModel(original: RowArrangement(), order: store)
        editor.populate([CatalogIcon(key: FakeBar.key("A"), name: "上", symbol: "star", overflow: true)])
        #expect(!editor.changed && editor.canApply)
    }
}
