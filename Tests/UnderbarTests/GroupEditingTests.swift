import AppKit
import Testing

@testable import Underbar

@MainActor
struct GroupEditingTests {
    private func fixture(mode: RowArrangement.Mode = .selection) -> (
        ArrangementEditorModel, [CatalogIcon], [RowKey]
    ) {
        var preference = RowArrangement()
        preference.mode = mode
        let editor = ArrangementEditorModel(original: preference)
        let keys = (0..<9).map { RowKey(source: "app.example.\($0)") }
        let icons = keys.enumerated().map { i, key in
            CatalogIcon(key: key, name: "圖示 \(i)", symbol: "app", overflow: i < 6)
        }
        editor.populate(icons)
        editor.sourceBounds = CGRect(x: 0, y: 0, width: 460, height: 156)
        editor.bottomBounds = CGRect(x: 0, y: 200, width: 460, height: 58)
        editor.stripBounds = CGRect(x: 8, y: 207, width: 437, height: 44)
        return (editor, icons, keys)
    }

    @Test func selectionIsTransientAndAddingPreservesDisplayOrder() {
        let (e, icons, keys) = fixture()
        e.select(icons[7], in: .top)
        e.select(icons[1], in: .left, flags: .command)
        e.select(icons[3], in: .left, flags: .command)
        #expect(e.selectedKeys == [keys[1], keys[3], keys[7]])
        #expect(!e.changed)
        e.addSelection()
        #expect(e.draft.keys == [keys[1], keys[3], keys[7]])
        #expect(e.selection.keys.isEmpty)
        e.select(icons[3], in: .left)
        e.select(icons[8], in: .top, flags: .command)
        e.addSelection()
        #expect(e.draft.keys == [keys[1], keys[3], keys[7], keys[8]])
    }

    @Test func dragGroupFromTwoAreasAndBringItBackWithoutDuplicates() {
        let (e, icons, keys) = fixture()
        e.select(icons[2], in: .left)
        e.select(icons[4], in: .left, flags: .shift)
        e.select(icons[7], in: .top, flags: .command)
        let drag = DragLocation(token: IconDrag(id: icons[3].id), point: CGPoint(x: 80, y: 216), fromBottom: false)
        e.drag = drag
        #expect(e.dragCount == 4)
        e.finishDrag(drag)
        #expect(e.draft.keys == [keys[2], keys[3], keys[4], keys[7]])
        #expect(e.selection.area == .bottom)
        e.finishDrag(
            DragLocation(token: IconDrag(id: icons[4].id), point: CGPoint(x: 70, y: 233), fromBottom: true))
        #expect(e.draft.keys == [keys[2], keys[3], keys[4], keys[7]])
        e.finishDrag(DragLocation(token: IconDrag(id: icons[4].id), point: CGPoint(x: 40, y: 60), fromBottom: true))
        #expect(e.draft.usesSelection && e.draft.keys.isEmpty && e.selection.keys.isEmpty)
    }

    @Test func removeFromOverflowKeepsEveryUnselectedIcon() {
        let (e, icons, keys) = fixture(mode: .overflow)
        e.select(icons[1], in: .bottom)
        e.select(icons[3], in: .bottom, flags: .shift)
        e.removeSelection()
        #expect(e.draft.keys == [keys[0], keys[4], keys[5]])
        e.pickMode(.overflow)
        #expect(e.bottom.count == 6)
        e.pickMode(.selection)
        #expect(e.bottom.count == 3)
    }

    @Test func selectAllUsesLastAreaAndRefreshClearsOnlySelection() {
        let (e, icons, keys) = fixture()
        e.select(icons[7], in: .top)
        e.selectAll()
        #expect(e.selectedKeys == Array(keys[6...8]))
        e.addSelection()
        e.select(icons[0], in: .left)
        e.selectAll()
        #expect(e.selectedKeys == Array(keys[0...5]))
        e.populate(icons)
        #expect(e.selection.keys.isEmpty && e.draft.keys == Array(keys[6...8]))
        e.select(icons[6], in: .bottom)
        e.selectAll()
        #expect(e.selectedKeys == Array(keys[6...8]))
    }

    @Test func saveAndReloadPersistsOnlyTheArrangement() throws {
        let (e, icons, keys) = fixture(mode: .overflow)
        e.pickMode(.selection)
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ArrangementStore(file: folder.appending(path: "arrangement.plist"))
        e.select(icons[1], in: .left)
        e.select(icons[4], in: .left, flags: .shift)
        e.addSelection()
        e.select(icons[2], in: .bottom)
        e.select(icons[3], in: .bottom, flags: .command)
        e.adjustGroup(containing: icons[3], by: 1)
        #expect(try store.load() == RowArrangement())
        #expect(e.save(to: store))
        let reload = ArrangementEditorModel(original: try store.load())
        reload.populate(icons)
        #expect(reload.draft.keys == [keys[1], keys[4], keys[2], keys[3]])
        #expect(reload.selection.keys.isEmpty)
    }

    @Test func allLeftOnlyAppearsAtTheBottom() {
        let (editor, icons, keys) = fixture(mode: .overflow)
        #expect(editor.left.isEmpty)
        #expect(editor.top.map(\.id) == Array(icons.suffix(3)).map(\.id))
        #expect(editor.bottom.compactMap(\.key) == Array(keys.prefix(6)))
        editor.select(icons[6], in: .top)
        editor.selectAll()
        editor.addSelection()
        #expect(editor.left.isEmpty && editor.top.isEmpty)
        #expect(editor.bottom.compactMap(\.key) == keys)
        editor.emptyBottom()
        #expect(editor.top.count == 3 && editor.left.count == 6 && editor.bottom.isEmpty)
    }

    @Test func noDuplicateAcrossRegionsAfterSwitchingModesOrMovingBack() {
        let (editor, icons, keys) = fixture(mode: .overflow)
        func check() {
            let mapped = (editor.top + editor.left + editor.bottom).compactMap(\.key)
            #expect(mapped.count == keys.count)
            #expect(Set(mapped) == Set(keys))
        }
        check()
        editor.pickMode(.selection)
        check()
        editor.select(icons[0], in: .left)
        editor.select(icons[7], in: .top, flags: .command)
        editor.addSelection()
        check()
        #expect(editor.bottom.compactMap(\.key) == [keys[0], keys[7]])
        editor.returnToSystem(IconDrag(id: icons[7].id))
        check()
        #expect(editor.top.contains { $0.id == icons[7].id })
        editor.pickMode(.overflow)
        check()
        editor.pickMode(.selection)
        check()
        #expect(editor.bottom.compactMap(\.key) == [keys[0]])
    }
    @Test func sourceDragIntoOverflowPreservesOthersAndRespectsDropIndex() {
        let (e, icons, keys) = fixture(mode: .overflow)
        e.finishDrag(
            DragLocation(token: IconDrag(id: icons[6].id), point: CGPoint(x: 56, y: 230), fromBottom: false))
        #expect(e.draft.keys == [keys[0], keys[6]] + keys[1...5])
        #expect(e.top.count == 2 && e.left.isEmpty && e.bottom.count == 7)
    }
}
