import Foundation
import Testing

@testable import Underbar

struct MenuInventoryTests {
    private func button(_ index: Int, top: Bool = false, system: String? = nil) -> StatusItem {
        StatusItem(
            id: UUID(), pid: pid_t(10 + index), systemIdentifier: system, label: nil, isOverflow: !top,
            nativeX: CGFloat(index * 32))
    }
    private var sources: [pid_t: String] {
        Dictionary(uniqueKeysWithValues: (0..<65).map { (pid_t(10 + $0), "example.item.\($0)") })
    }

    @Test func everyScreenShowsTheSameSetAcrossItsOwnTopAndDropdown() {
        let wide = (0..<36).map { button($0, top: $0 >= 14) }
        let narrow = (14..<36).map { button($0, top: $0 >= 20) }
        let internalDisplay = (0..<32).map { button($0, top: $0 >= 16) }
        let views = [wide, narrow, internalDisplay]
        let expected = Set(wide.compactMap { sources[$0.pid] }.map { RowKey(source: "app." + $0) })
        for index in views.indices {
            let catalog = MenuInventory.merge(views, current: index, sources: sources).map(\.item)
            let groups = RowArrangement().partition(catalog)
            let top = Set(groups.top.compactMap(\.rowKey))
            let bottom = Set(groups.bottom.compactMap(\.rowKey))
            #expect(top.isDisjoint(with: bottom))
            #expect(top.union(bottom) == expected)
            #expect(groups.top.map(\.pid) == views[index].filter { !$0.isOverflow }.map(\.pid))
            #expect(groups.bottom.count == expected.count - top.count)
            #expect(groups.left.isEmpty)
            #expect(catalog.count == expected.count)
        }
    }

    @Test func visibleElsewhereDoesNotRemoveAnItemFromThisDropdown() {
        let first = [button(1, top: true), button(2, top: true)]
        let second = [button(1), button(3, top: true)]
        let here = MenuInventory.merge([first, second], current: 0, sources: sources).map(\.item)
        let there = MenuInventory.merge([first, second], current: 1, sources: sources).map(\.item)
        #expect(RowArrangement().resolve(here).map(\.pid) == [second[1].pid])
        #expect(Set(RowArrangement().resolve(there).map(\.pid)) == Set(first.map(\.pid)))
        #expect(Set(here.compactMap(\.rowKey)) == Set(there.compactMap(\.rowKey)))
    }

    @Test func placeAndWidthComeFromThisScreenOnly() {
        var here = button(1, top: true)
        (here.width, here.place) = (24, 0)
        var there = [button(0), button(1)]
        for index in there.indices { (there[index].width, there[index].place) = (60, index) }
        let catalog = MenuInventory.merge([[here], there], current: 0, sources: sources).map(\.item)
        #expect(catalog.map(\.place) == [nil, 0])
        #expect(catalog.map(\.width) == [0, 24])
    }

    @Test func missingOnTheLargestScreenIsStillIncluded() {
        let menus = [
            [button(0), button(1), button(2)], [button(3, top: true), button(1)], [button(2), button(4)],
        ]
        for n in menus.indices {
            let catalog = MenuInventory.merge(menus, current: n, sources: sources)
            #expect(catalog.count == 5)
            #expect(Set(catalog.map(\.item.pid)) == Set([10, 11, 12, 13, 14]))
        }
    }

    @Test func multipleButtonsRemainDistinctAndTargetsAreKeptInOrder() throws {
        let a = button(0)
        let b = button(0, top: true)
        let c = button(0, top: true)
        let entries = MenuInventory.merge([[a, b], [c]], current: 1, sources: sources)
        try #require(entries.count == 2)
        #expect(entries[0].item.isOverflow)
        #expect(entries[0].item.rowKey?.ordinal == 1)
        #expect(entries[1].item.rowKey?.ordinal == 2)
        #expect(entries[0].candidates == [a.id])
        #expect(entries[1].candidates == [c.id, b.id])
        #expect(!entries[1].item.isOverflow)
        let keys = MenuInventory.merge([[a, b], [c]], current: 0, sources: sources).compactMap(\.item.rowKey)
        #expect(entries.compactMap(\.item.rowKey) == keys)
    }

    @Test func systemControlsSharingOneProcessAreNotTreatedAsOneButton() {
        let battery = button(7, top: true, system: "battery")
        let time = button(7, top: true, system: "clock")
        let focus = button(7, system: "focus")
        let current = [battery, time]
        let other = [focus, button(7, system: "clock"), button(7, system: "battery")]
        let merged = MenuInventory.merge([current, other], current: 0, sources: [:]).map(\.item)
        let groups = RowArrangement().partition(merged)
        #expect(merged.count == 3)
        #expect(groups.bottom.compactMap(\.systemIdentifier) == ["focus"])
        #expect(Set(groups.top.compactMap(\.systemIdentifier)) == ["battery", "clock"])
    }

    @Test func aSingleDisplayDoesNotLoseAnonymousItems() {
        let first = button(3)
        let second = button(4, top: true)
        let result = MenuInventory.merge([[first, second]], current: 0, sources: [:])
        #expect(result.map(\.item.id) == [first.id, second.id])
        #expect(result.allSatisfy { $0.item.rowKey == nil })
        #expect(RowArrangement().resolve(result.map(\.item)).map(\.id) == [first.id])
        #expect(MenuInventory.merge([], current: 0, sources: sources).isEmpty)
    }

    @Test func customSelectionHandlesSupplementalItemsAndPreservesOrder() {
        let local = [button(2, top: true), button(3)]
        let other = [button(0, top: true), button(1, top: true), button(2)]
        let merged = MenuInventory.merge([local, other], current: 0, sources: sources).map(\.item)
        var saved = RowArrangement()
        saved.add([1, 2, 0].map { RowKey(source: "app.example.item.\($0)") })
        let result = saved.partition(merged)
        #expect(result.top.map(\.pid) == [12])
        #expect(result.bottom.map(\.pid) == [11, 10])
        #expect(result.left.map(\.pid) == [13])
    }

    @Test func targetOnlyAppearsInAnotherMenuAndGoesAwayWhenDisconnected() {
        let local = [button(1, top: true)]
        let other = [button(2)]
        let joined = MenuInventory.merge([local, other], current: 0, sources: sources)
        #expect(joined.count == 2)
        #expect(joined.last?.candidates == [other[0].id])
        let reloaded = MenuInventory.merge([local], current: 0, sources: sources)
        #expect(reloaded.count == 1)
        #expect(RowArrangement().resolve(reloaded.map(\.item)).isEmpty)
    }
}
