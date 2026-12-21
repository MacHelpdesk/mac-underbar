import AppKit
import Testing

@testable import Underbar

struct RowArrangementTests {
    let cloud = RowKey(source: "app.test.cloud")
    let sound = RowKey(source: "system.com.apple.menuextra.sound")
    let notes = RowKey(source: "app.test.notes")

    private func item(_ key: RowKey?, left: Bool = true, pid: pid_t = 101) -> StatusItem {
        StatusItem(id: UUID(), pid: pid, systemIdentifier: nil, label: "測試", isOverflow: left, rowKey: key)
    }

    @Test func initialModeMatchesLeftAndIncludesUnknownItems() {
        let list = [item(cloud), item(sound, left: false), item(nil), item(notes)]
        #expect(RowArrangement().resolve(list).map(\.id) == [list[0].id, list[2].id, list[3].id])
    }

    @Test func retainsUpperPreferenceWithoutRepeatingTheVisibleItem() {
        let list = [item(cloud), item(sound, left: false), item(notes)]
        var value = RowArrangement()
        value.place(sound)
        value.place(cloud)
        #expect(value.usesSelection)
        #expect(value.resolve(list).map(\.id) == [list[0].id])
        #expect(value.partition(list).top.map(\.id) == [list[1].id])
        var collapsed = list
        collapsed[1].isOverflow = true
        #expect(value.resolve(collapsed).map(\.id) == [list[1].id, list[0].id])
        value.mode = .overflow
        #expect(value.resolve(list).map(\.id) == [list[0].id, list[2].id])
        value.mode = .selection
        #expect(value.keys == [sound, cloud])
        value.remove(sound)
        value.remove(cloud)
        #expect(value.resolve(list).isEmpty)
    }

    @Test func dragAndKeyboardNeverDuplicateEntries() {
        var row = RowArrangement()
        row.place(notes)
        row.place(cloud, before: notes)
        row.place(sound, before: notes)
        #expect(row.keys == [cloud, sound, notes])
        row.place(notes, before: cloud)
        row.place(notes, before: notes)
        row.place(sound)
        #expect(row.keys == [notes, cloud, sound])
        row.step(notes, by: -1)
        row.step(sound, by: 1)
        #expect(row.keys == [notes, cloud, sound])
        row.step(cloud, by: 1)
        #expect(row.keys == [notes, sound, cloud])
        row.step(sound, by: -1)
        #expect(row.keys == [sound, notes, cloud])
    }

    @Test func appQuitAndRelaunchUsesFreshTargets() {
        var value = RowArrangement()
        value.place(notes)
        value.place(cloud)
        let first = item(notes)
        let other = item(cloud)
        let reopened = item(notes, pid: 901)
        #expect(value.resolve([first, other]).map(\.id) == [first.id, other.id])
        #expect(value.resolve([other]).map(\.id) == [other.id])
        #expect(value.resolve([other, reopened]).map(\.id) == [reopened.id, other.id])
        #expect(value.resolve([first, reopened, other]).map(\.id) == [other.id])
    }

    @Test func multipleIconsIncludeVisibleSiblingsAndSkipChangedCounts() throws {
        let list = [item(nil, left: false), item(nil)]
        let numbered = StatusItem.numbered(list, sources: [101: "test.cloud"])
        let key = try #require(numbered[1].rowKey)
        #expect(key.number == 2 && key.total == 2)
        #expect(numbered[0].rowKey?.number == 1)
        var row = RowArrangement()
        row.place(key)
        #expect(row.resolve(numbered).map(\.id) == [list[1].id])
        #expect(row.resolve(StatusItem.numbered([list[0]], sources: [101: "test.cloud"])).isEmpty)
        let later = [item(nil, pid: 404), item(nil, pid: 404)]
        #expect(row.resolve(StatusItem.numbered(later, sources: [404: "test.cloud"])).map(\.id) == [later[1].id])
    }

    @Test func systemItemsHaveIndependentIdentifiersAndUnknownOwnersRemainUnassigned() {
        let a = StatusItem(id: UUID(), pid: 44, systemIdentifier: "com.apple.menuextra.sound", label: "音量")
        let b = StatusItem(id: UUID(), pid: 44, systemIdentifier: "com.apple.menuextra.wifi", label: "Wi-Fi")
        let result = StatusItem.numbered([a, b, item(nil)], sources: [:])
        #expect(result[0].rowKey == sound)
        #expect(result[1].rowKey?.ordinal == nil)
        #expect(result[2].rowKey == nil)
    }

    @Test func withoutArrowOnlyTheCorrectScreenAndStatusAreaCanTrigger() throws {
        let frame = CGRect(x: 0, y: 0, width: 1440, height: 32)
        let right = CGRect(x: 1160, y: 0, width: 272, height: 32)
        let bar = try #require(MenuBar(frame: frame, statusArea: right))
        #expect(!bar.expanded)
        #expect(!bar.isOverflowItem(right))
        #expect(!bar.isOverIndicator(.zero))
        #expect(!bar.isOverStatusItems(CGPoint(x: 560, y: 18)))
        #expect(bar.isOverStatusItems(CGPoint(x: 1370, y: 18)))
        #expect(MenuBar(frame: frame, statusArea: right.offsetBy(dx: 0, dy: 900)) == nil)
        #expect(MenuBar(frame: frame, statusArea: .zero) == nil)
        #expect(MenuBar(frame: frame.offsetBy(dx: -1440, dy: 0), statusArea: right) == nil)
    }

    @Test func selectingItemsHasNoSideEffectUntilSavedAndResetRemovesOnlyThisFile() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "arrangement.plist")
        let store = ArrangementStore(file: file)
        let initial = try store.load()
        var changed = initial
        changed.place(notes)
        changed.place(sound)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        try store.save(changed, replacing: initial)
        #expect(try store.load() == changed)
        let spacing = folder.appending(path: "spacing.plist")
        let untouched = Data("preserve".utf8)
        try untouched.write(to: spacing)
        #expect(throws: ArrangementStore.Failure.changedElsewhere) {
            try store.save(initial, replacing: initial)
        }
        #expect(try store.load() == changed)
        try store.save(initial, replacing: changed)
        #expect(try store.load() == initial)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try Data(contentsOf: spacing) == untouched)
    }

    @Test func corruptSettingsAreNeverOverwritten() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = Data("invalid".utf8)
        try bytes.write(to: file)
        let store = ArrangementStore(file: file)
        var changed = RowArrangement()
        changed.place(cloud)
        #expect(throws: (any Error).self) { try store.save(changed, replacing: RowArrangement()) }
        #expect(try Data(contentsOf: file) == bytes)
        #expect(!RowKey(source: "").valid)
        #expect(!RowKey(source: "app.some/path").valid)
        #expect(!RowKey(source: "test", number: 3, total: 2).valid)
    }

    @Test @MainActor func editorAcceptsOnlyLocalDragIDsAndKeepsInactiveEntries() throws {
        let editor = ArrangementEditorModel(original: RowArrangement())
        let left = CatalogIcon(key: cloud, name: "雲端", symbol: "icloud", overflow: true)
        let upper = CatalogIcon(key: sound, name: "音量", symbol: "speaker", overflow: false)
        editor.populate([upper, left])
        #expect(editor.nativeLeft.map(\.key) == [cloud])
        #expect(editor.top.map(\.key) == [sound])
        editor.drop(IconDrag(id: UUID()), before: nil)
        #expect(!editor.changed)
        editor.toggle(upper)
        editor.drop(IconDrag(id: left.id), before: sound)
        #expect(editor.bottom.map(\.key) == [cloud, sound])
        editor.returnToSystem(IconDrag(id: upper.id))
        #expect(editor.bottom.map(\.key) == [cloud])
        editor.populate([upper])
        #expect(editor.missingCount == 1)
        editor.populate([upper, left])
        #expect(editor.missingCount == 0)
        #expect(editor.bottom.map(\.key) == [cloud])
        editor.toggle(left)
        #expect(editor.bottom.isEmpty)
    }

    @Test @MainActor func editingTheEntireLeftRowStartsWithEveryOtherIconIntact() {
        let editor = ArrangementEditorModel(original: RowArrangement())
        let first = CatalogIcon(key: cloud, name: "雲端", symbol: "icloud", overflow: true)
        let second = CatalogIcon(key: sound, name: "音量", symbol: "speaker", overflow: true)
        let third = CatalogIcon(key: notes, name: "筆記", symbol: "note.text", overflow: true)
        editor.populate([first, second, third])
        editor.returnToSystem(IconDrag(id: second.id))
        #expect(editor.draft.usesSelection)
        #expect(editor.draft.keys == [cloud, notes])
        editor.draft.mode = .overflow
        editor.bottomBounds = CGRect(x: 0, y: 120, width: 300, height: 58)
        editor.stripBounds = CGRect(x: 8, y: 127, width: 180, height: 44)
        editor.finishDrag(
            DragLocation(token: IconDrag(id: third.id), point: CGPoint(x: 9, y: 130), fromBottom: true))
        #expect(editor.draft.keys == [notes, cloud, sound])
    }

    @Test @MainActor func draggingAcrossScrolledContentOrOutsideTheBoard() {
        let editor = ArrangementEditorModel(original: RowArrangement())
        let a = CatalogIcon(key: cloud, name: "雲端", symbol: "icloud", overflow: true)
        let b = CatalogIcon(key: sound, name: "音量", symbol: "speaker", overflow: true)
        let c = CatalogIcon(key: notes, name: "筆記", symbol: "note.text", overflow: false)
        editor.populate([a, b, c])
        editor.emptyBottom()
        editor.toggle(a)
        editor.toggle(b)
        editor.sourceBounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        editor.bottomBounds = CGRect(x: 0, y: 120, width: 100, height: 58)
        editor.stripBounds = CGRect(x: -40, y: 127, width: 130, height: 44)
        let drag = DragLocation(token: IconDrag(id: c.id), point: CGPoint(x: 7, y: 141), fromBottom: false)
        editor.drag = drag
        #expect(editor.marker?.x == 6)
        editor.finishDrag(drag)
        #expect(editor.draft.keys == [cloud, notes, sound])
        #expect(editor.drag == nil)
        editor.finishDrag(DragLocation(token: IconDrag(id: b.id), point: CGPoint(x: 460, y: 141), fromBottom: true))
        #expect(editor.draft.keys == [cloud, notes, sound])
        editor.finishDrag(DragLocation(token: IconDrag(id: c.id), point: CGPoint(x: 30, y: 35), fromBottom: true))
        #expect(editor.draft.keys == [cloud, sound])
    }
}
