import AppKit
import Testing

@testable import Underbar

@MainActor
struct PanelTests {
    @Test func hiddenPanelButtonsRemainIndependent() throws {
        _ = NSApplication.shared
        let panel = RowPanel()
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 720)
        let menu = try #require(
            MenuBar(
                frame: CGRect(x: 0, y: 0, width: 1280, height: 30),
                indicator: CGRect(x: 825, y: 1, width: 18, height: 28),
                identifier: MenuBar.collapsedID))
        let items = (1...2).map { _ in
            StatusItem(
                id: UUID(), pid: ProcessInfo.processInfo.processIdentifier,
                systemIdentifier: "com.apple.menuextra.sound", label: "測試")
        }
        var selected: [UUID] = []
        var opened = 0
        panel.openSettings = { opened += 1 }
        let layout = RowLayout(
            menu: menu, screen: screen, pointer: menu.indicator.center,
            count: items.count, spacing: 0)
        panel.populate(items: items, layout: layout) { selected.append($0.id) }
        let glass = try #require(panel.contentView as? NSGlassEffectView)
        let content = try #require(glass.contentView)
        let scroll = try #require(content.subviews.compactMap { $0 as? NSScrollView }.first)
        let strip = try #require(scroll.documentView)
        let buttons = strip.subviews.compactMap { $0 as? NSButton }
        try #require(buttons.count == 2)
        #expect(buttons[0].accessibilityLabel() != buttons[1].accessibilityLabel())
        #expect(buttons.allSatisfy { $0.image != nil })
        #expect(!buttons[0].frame.intersects(buttons[1].frame))
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        for b in buttons.reversed() {
            _ = b.sendAction(b.action, to: b.target)
        }
        #expect(selected == items.reversed().map(\.id))
        let settings = try #require(content.subviews.compactMap { $0 as? NSButton }.first)
        _ = settings.sendAction(settings.action, to: settings.target)
        #expect(opened == 1)
        #expect(selected.count == items.count)
        panel.dismiss()
        #expect(strip.subviews.isEmpty)
    }

    @Test func wrappedDropdownKeepsEveryButtonVisibleAndPressable() throws {
        _ = NSApplication.shared
        let panel = RowPanel()
        let screen = CGRect(x: 0, y: 0, width: 1080, height: 1920)
        let menu = try #require(
            MenuBar(
                frame: CGRect(x: 0, y: 0, width: 1080, height: 30),
                indicator: CGRect(x: 340, y: 1, width: 18, height: 27), identifier: MenuBar.collapsedID))
        let items = (0..<39).map { n in
            StatusItem(
                id: UUID(), pid: ProcessInfo.processInfo.processIdentifier,
                systemIdentifier: "com.apple.menuextra.sound", label: "測試 \(n)")
        }
        let layout = RowLayout(
            menu: menu, screen: screen, pointer: menu.indicator.center, count: items.count, spacing: 2)
        var presses = [UUID]()
        panel.populate(items: items, layout: layout) { presses.append($0.id) }
        let glass = try #require(panel.contentView as? NSGlassEffectView)
        let root = try #require(glass.contentView)
        let scroller = try #require(root.subviews.compactMap { $0 as? NSScrollView }.first)
        let doc = try #require(scroller.documentView)
        let buttons = doc.subviews.compactMap { $0 as? NSButton }
        #expect(buttons.count == 39 && !scroller.hasHorizontalScroller)
        #expect(layout.frame.height == 88)
        #expect(buttons.allSatisfy { doc.bounds.contains($0.frame) })
        #expect(doc.frame.width <= scroller.frame.width)
        for button in buttons { _ = button.sendAction(button.action, to: button.target) }
        #expect(presses == items.map(\.id))
        let small = RowLayout(menu: menu, screen: screen, pointer: menu.indicator.center, count: 2, spacing: 2)
        panel.populate(items: Array(items.prefix(2)), layout: small) { _ in }
        #expect(doc.frame.height == 44 && doc.subviews.count == 2)
        panel.dismiss()
    }
}
