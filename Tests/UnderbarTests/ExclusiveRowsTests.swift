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

    @Test func arrowOnlyConsumesTheVerifiedPlainClickAndItsMatchingRelease() {
        var press = IndicatorPress()
        var lookups = 0
        for flags: CGEventFlags in [.maskAlternate, .maskCommand, .maskShift, .maskControl, .maskSecondaryFn] {
            #expect(
                !press.consume(type: .leftMouseDown, flags: flags, number: 1) {
                    lookups += 1
                    return true
                })
            #expect(!press.consume(type: .leftMouseUp, flags: flags, number: 1) { true })
        }
        #expect(
            !press.consume(type: .rightMouseDown, flags: [], number: 2) {
                lookups += 1
                return true
            })
        #expect(lookups == 0)
        #expect(!press.consume(type: .leftMouseDown, flags: [], number: 3) { false })
        #expect(!press.consume(type: .leftMouseUp, flags: [], number: 3) { true })
        #expect(press.consume(type: .leftMouseDown, flags: [], number: 4) { true })
        #expect(press.consume(type: .leftMouseUp, flags: .maskAlternate, number: 4) { false })
        #expect(!press.consume(type: .leftMouseUp, flags: [], number: 4) { true })
        #expect(press.consume(type: .leftMouseDown, flags: [], number: 5) { true })
        #expect(!press.consume(type: .leftMouseUp, flags: [], number: 6) { true })
    }

    @Test func leftPanelEndsAtTheIndicatorAndScrollsOnNarrowScreens() throws {
        for origin in [CGPoint.zero, CGPoint(x: -1080, y: -1400), CGPoint(x: 1728, y: -1435)] {
            let screen = CGRect(origin: origin, size: CGSize(width: 1080, height: 900))
            let arrow = CGRect(x: origin.x + 350, y: origin.y + 1, width: 18, height: 28)
            let menu = try #require(
                MenuBar(
                    frame: CGRect(origin: origin, size: CGSize(width: 1080, height: 30)), indicator: arrow,
                    identifier: MenuBar.collapsedID))
            for count in [0, 2, 40] {
                let layout = RowLayout(menu: menu, screen: screen, pointer: arrow.center, count: count, side: .left)
                #expect(screen.contains(layout.frame))
                #expect(layout.frame.maxX == arrow.maxX + 6)
                #expect(layout.frame.minY == menu.frame.maxY + RowLayout.gap)
                #expect(layout.contains(CGPoint(x: arrow.midX, y: menu.frame.maxY + 2), menu: menu))
                if count == 0 { #expect(layout.contentWidth == 0) }
                if count == 40 { #expect(layout.contentWidth > layout.frame.width) }
            }
        }
    }

    @Test @MainActor func emptyLeftPanelHasOnlyAStatusMessageAndSettings() throws {
        _ = NSApplication.shared
        let panel = RowPanel()
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let menu = try #require(
            MenuBar(
                frame: CGRect(x: 0, y: 0, width: 1440, height: 32),
                indicator: CGRect(x: 860, y: 1, width: 18, height: 30), identifier: MenuBar.collapsedID))
        for (side, count) in [(PanelSide.bottom, 7), (.left, 3), (.left, 0)] {
            let items = (0..<count).map { make($0) }
            let layout = RowLayout(
                menu: menu, screen: screen, pointer: menu.indicator.center, count: count, side: side)
            panel.populate(items: items, layout: layout, onPress: { _ in })
            let content = try #require((panel.contentView as? NSGlassEffectView)?.contentView)
            let label = try #require(content.subviews.compactMap { $0 as? NSTextField }.first)
            let scroll = try #require(content.subviews.compactMap { $0 as? NSScrollView }.first)
            #expect(label.stringValue == (count == 0 ? "左側沒有其他圖示" : (side == .bottom ? "下排 7" : "左側 3")))
            #expect(scroll.documentView?.subviews.count == count)
            #expect(scroll.isHidden == (count == 0))
            #expect(panel.side == side)
            #expect(!label.frame.intersects(scroll.frame) || scroll.isHidden)
        }
        panel.dismiss()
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

    @Test func timeoutMemoryIsBriefScreenSpecificAndNeverUsedForTheExpandedMenu() throws {
        let frame = CGRect(x: 200, y: -800, width: 1100, height: 32)
        let rect = CGRect(x: 800, y: -799, width: 18, height: 30)
        let closed = try #require(MenuBar(frame: frame, indicator: rect, identifier: MenuBar.collapsedID))
        let open = try #require(MenuBar(frame: frame, indicator: rect, identifier: MenuBar.expandedID))
        var memory = RecentIndicator()
        #expect(!memory.contains(rect.center, at: 0))
        memory.update(closed, at: 1)
        #expect(memory.contains(rect.center, at: 1.6))
        #expect(!memory.contains(CGPoint(x: rect.maxX + 1, y: rect.midY), at: 1.6))
        #expect(!memory.contains(CGPoint(x: rect.midX, y: 16), at: 1.6))
        #expect(!memory.contains(rect.center, at: 2))
        memory.update(open, at: 3)
        #expect(!memory.contains(rect.center, at: 3.01))
        memory.update(closed, at: 4)
        memory.update(nil, at: 4.1)
        #expect(!memory.contains(rect.center, at: 4.2))
    }
}
