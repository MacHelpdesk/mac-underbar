import AppKit
import Testing

@testable import Underbar

struct ExclusiveRowsTests {
    private func make(_ i: Int, visible: Bool = false) -> StatusItem {
        StatusItem(
            id: UUID(), pid: pid_t(100 + i), systemIdentifier: nil, label: nil,
            isOverflow: !visible, rowKey: RowKey(source: "app.test.\(i)"))
    }

    @Test func allHiddenGoDownAndTheArrowHasNoDuplicates() {
        let list = (0..<42).map { make($0, visible: $0 >= 25) }
        let rows = RowArrangement().partition(list)
        #expect(rows.top.count == 17)
        #expect(rows.bottom.count == 25)
        #expect(rows.left.isEmpty)
        #expect(rows.bottom.map(\.id) == list.prefix(25).map(\.id))
    }

    @Test func eachScreenAssignsEveryItemExactlyOnceEvenAfterResizing() {
        let base = (0..<42).map { make($0) }
        var arrangement = RowArrangement()
        let order = [2, 9, 4, 17, 8, 26, 29, 30, 32, 37, 11, 40]
        arrangement.add(order.compactMap { base[$0].rowKey })
        for count in [0, 7, 14, 24, 25, 42] {
            let list = base.enumerated().map { n, item in
                var copy = item
                copy.isOverflow = n < count
                return copy
            }
            let result = arrangement.partition(list)
            let all = result.top + result.left + result.bottom
            #expect(Set(all.map(\.id)) == Set(list.map(\.id)))
            #expect(all.count == list.count)
            #expect(result.top.map(\.id) == list.dropFirst(count).map(\.id))
            #expect(result.bottom.map(\.id) == order.filter { $0 < count }.map { base[$0].id })
            #expect(result.left.map(\.id) == (0..<count).filter { !order.contains($0) }.map { base[$0].id })
        }
        #expect(arrangement.keys.count == order.count)
    }

    @Test func pendingSelectionReappearsOnlyWhenTheSystemCollapsesIt() {
        var chosen = make(0, visible: true)
        let other = make(1)
        var draft = RowArrangement()
        draft.add([chosen.rowKey!])
        let first = draft.partition([chosen, other])
        #expect(first.top.map(\.id) == [chosen.id])
        #expect(first.left.map(\.id) == [other.id])
        #expect(first.bottom.isEmpty)
        chosen.isOverflow = true
        let second = draft.partition([chosen, other])
        #expect(second.bottom.map(\.id) == [chosen.id])
        #expect(second.left.map(\.id) == [other.id])
        #expect(second.top.isEmpty)
    }

    @Test func unavailableKeyRemainsReachableOnTheLeft() {
        var unknown = make(1)
        unknown.rowKey = nil
        var custom = RowArrangement()
        custom.mode = .selection
        let result = custom.partition([unknown])
        #expect(result.left.map(\.id) == [unknown.id])
        #expect(result.bottom.isEmpty)
    }

    @Test func twoItemsOfOneAppCanUseDifferentDestinations() {
        let source = [make(1), make(1)]
        let numbered = StatusItem.numbered(source, sources: [101: "example.menu"])
        var custom = RowArrangement()
        custom.place(numbered[1].rowKey!)
        let groups = custom.partition(numbered)
        #expect(groups.left.map(\.id) == [numbered[0].id])
        #expect(groups.bottom.map(\.id) == [numbered[1].id])
    }

    @Test @MainActor func editorCountExcludesVisibleAndMissingItems() {
        var saved = RowArrangement()
        saved.add([RowKey(source: "app.test.0"), RowKey(source: "app.test.1"), RowKey(source: "app.test.2")])
        let editor = ArrangementEditorModel(original: saved)
        editor.populate(
            [make(0), make(1, visible: true), make(4), make(5, visible: true)].map(CatalogIcon.init(item:)))
        #expect(editor.liveCount == 1)
        #expect(editor.onTopCount == 1)
        #expect(editor.missingCount == 1)
        #expect(editor.left.count == 1 && editor.top.count == 1)
        #expect(editor.nativeTop.count + editor.liveCount + editor.left.count == editor.inventory.count)
    }
}
