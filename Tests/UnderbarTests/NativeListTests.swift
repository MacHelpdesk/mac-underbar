import AppKit
import Testing

@testable import Underbar

/// 雙箭頭的點按由 macOS 處理。Underbar 只在展開後負責收起，自己的面板只有下排或一行提示。
struct NativeListTests {
    private let bar = CGRect(x: 0, y: 0, width: 1440, height: 33)
    private let arrow = CGRect(x: 900, y: 1, width: 18, height: 30)
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let outside = CGPoint(x: 720, y: 450)
    private var closed: MenuBar { MenuBar(frame: bar, indicator: arrow, identifier: MenuBar.collapsedID)! }
    private var open: MenuBar { MenuBar(frame: bar, indicator: arrow, identifier: MenuBar.expandedID)! }
    /// 讀得到選單列，但這次沒有讀到雙箭頭。
    private var arrowless: MenuBar {
        MenuBar(frame: bar, statusArea: CGRect(x: 1000, y: 0, width: 420, height: 33))!
    }

    private var repository: URL {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func infoPlist() throws -> String {
        try String(contentsOf: repository.appending(path: "Resources/Info.plist"), encoding: .utf8)
    }

    private func sources() throws -> [String: String] {
        let folder = repository.appending(path: "Sources/Underbar")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        var texts = [String: String]()
        for file in files { texts[file.lastPathComponent] = try String(contentsOf: file, encoding: .utf8) }
        try #require(texts["BarController.swift"] != nil)
        return texts
    }

    // spectra-scenario: native-menu-list / a plain click on the arrow / no event tap in the sources
    @Test func clicksAreNeverTakenFromTheSystem() throws {
        for (name, text) in try sources() {
            #expect(!text.contains("tapCreate"), "\(name) 建立了事件攔截")
        }
    }

    // spectra-scenario: native-menu-list / a plain click on the arrow / no text asks for the Option key
    @Test func textsDescribeThePlainClick() throws {
        let lines = try sources().merging(["Info.plist": infoPlist()]) { $1 }.flatMap { name, text in
            text.split(separator: "\n").filter { $0.contains("雙箭頭") }.map { "\(name)：\($0)" }
        }
        #expect(!lines.isEmpty)
        #expect(lines.contains { $0.hasPrefix("Info.plist") })
        for line in lines { #expect(!line.contains("Option") && !line.contains("⌥"), "\(line)") }
    }

    // spectra-scenario: native-menu-list / the button is held longer than a tap / a long press is followed until the list expands
    @Test func longPressIsFollowedUntilTheListExpands() {
        var click = NativeClick(at: arrow.center)
        #expect(click.next(closed, isPressed: true, at: 0.13) == .wait)
        #expect(click.next(closed, isPressed: true, at: 0.80) == .wait)
        #expect(click.next(closed, isPressed: false, at: 0.84) == .wait)
        #expect(click.next(open, isPressed: false, at: 0.92) == .watch(open))
    }

    // spectra-scenario: native-menu-list / the button is held longer than a tap / a press that expands nothing ends
    @Test(arguments: [true, false]) func pressThatExpandsNothingEnds(readable: Bool) {
        let menu = readable ? closed : nil
        var click = NativeClick(at: arrow.center)
        #expect(click.next(menu, isPressed: false, at: 0.13) == .wait)
        #expect(click.next(menu, isPressed: false, at: 0.70) == .wait)
        #expect(click.next(menu, isPressed: false, at: 0.74) == .stop)
    }

    // spectra-scenario: native-menu-list / the button is held longer than a tap / a press on another icon ends at once
    @Test func pressOnAnotherIconEndsAtOnce() {
        for menu in [closed, open] {
            var click = NativeClick(at: CGPoint(x: arrow.midX + 60, y: arrow.midY))
            #expect(click.next(menu, isPressed: true, at: 0.13) == .stop)
        }
    }

    // spectra-scenario: native-menu-list / the menu bar cannot be read completely / one reading without the arrow does not end the wait
    @Test func oneReadingWithoutTheArrowDoesNotEndTheWait() {
        var click = NativeClick(at: arrow.center)
        #expect(click.next(arrowless, isPressed: true, at: 0.13) == .wait)
        #expect(click.next(closed, isPressed: false, at: 0.20) == .wait)
        #expect(click.next(open, isPressed: false, at: 0.30) == .watch(open))
    }

    // spectra-scenario: native-menu-list / the menu bar cannot be read completely / a menu bar that stays unreadable is given up
    @Test(arguments: [true, false]) func unreadableMenuBarIsGivenUp(failed: Bool) {
        let menu = failed ? nil : arrowless
        var click = NativeClick(at: arrow.center)
        #expect(click.next(menu, isPressed: true, at: 0.13) == .wait)
        #expect(click.next(menu, isPressed: true, at: 0.70) == .wait)
        #expect(click.next(menu, isPressed: true, at: 0.74) == .stop)
    }

    /// 已經展開、正在追蹤的清單。
    private func watched() -> NativeList {
        var list = NativeList()
        _ = list.press(at: arrow.center, on: screen, at: 0)
        _ = list.next(open, pointer: arrow.center, isPressed: false, isTracking: false, at: 0.20)
        return list
    }

    // spectra-scenario: native-menu-list / another press while a list is open / two quick clicks on an open list
    @Test func quickClicksOnAnOpenListAreFollowed() {
        var list = watched()
        #expect(list.press(at: arrow.center, on: screen, at: 1.00) == nil)
        #expect(list.press(at: arrow.center, on: screen, at: 1.20) == nil)
        var closes = [Bool]()
        for (menu, pointer, time) in [
            (closed, arrow.center, 1.25), (open, arrow.center, 1.35), (open, outside, 1.50), (open, outside, 1.90),
        ] {
            #expect(!list.isIdle)
            closes.append(list.next(menu, pointer: pointer, isPressed: false, isTracking: false, at: time))
        }
        #expect(closes == [false, false, false, true])
        #expect(list.isIdle)
    }

    // spectra-scenario: native-menu-list / another press while a list is open / a click on the arrow of another display
    @Test func clickOnAnotherDisplayClosesTheFirstList() throws {
        let second = screen.offsetBy(dx: 1440, dy: 0)
        let other = try #require(
            MenuBar(
                frame: bar.offsetBy(dx: 1440, dy: 0), indicator: arrow.offsetBy(dx: 1440, dy: 0),
                identifier: MenuBar.expandedID))
        var list = watched()
        #expect(list.press(at: other.indicator.center, on: second, at: 1.00) == screen)
        #expect(list.screen == second)
        _ = list.next(other, pointer: other.indicator.center, isPressed: false, isTracking: false, at: 1.10)
        #expect(!list.isIdle && !list.isWaiting)
    }

    // spectra-scenario: native-menu-list / another press while a list is open / a click on another display before the first list expands
    @Test func clickOnAnotherDisplayReplacesTheWait() {
        let second = screen.offsetBy(dx: 1440, dy: 0)
        var list = NativeList()
        #expect(list.press(at: arrow.center, on: screen, at: 1.00) == nil)
        #expect(list.press(at: CGPoint(x: arrow.midX + 1440, y: arrow.midY), on: second, at: 1.10) == screen)
        #expect(list.screen == second && list.isWaiting)
    }

    // spectra-scenario: native-menu-list / another press while a list is open / a reading from before the press
    @Test func readingFromBeforeThePressIsNotUsed() {
        var list = watched()
        _ = list.press(at: arrow.center, on: screen, at: 1.00)
        #expect(list.next(open, pointer: arrow.center, isPressed: false, isTracking: false, at: 0.95) == false)
        #expect(list.isWaiting)
    }

    // spectra-scenario: native-menu-list / the user closes the expanded list / a closed list is no longer followed
    @Test(arguments: [true, false]) func closedListIsNoLongerFollowed(readable: Bool) {
        var list = watched()
        #expect(!list.isIdle)
        let menu = readable ? closed : nil
        #expect(list.next(menu, pointer: arrow.center, isPressed: false, isTracking: false, at: 0.50) == false)
        #expect(list.isIdle)
    }

    // spectra-scenario: native-menu-list / the pointer leaves the expanded list / leaving closes and returning keeps the list
    @Test func leavingClosesAndReturningKeepsTheList() {
        var session = NativeSession(menu: open)
        session.didClick(at: arrow.center)
        var closes = [Bool]()
        for (pointer, time) in [
            (arrow.center, 0), (outside, 1.0), (arrow.center, 1.2), (outside, 2.0), (outside, 2.5),
        ] {
            closes.append(session.shouldCollapse(at: time, pointer: pointer, isTracking: false))
        }
        #expect(closes == [false, false, false, false, true])
    }

    // spectra-scenario: native-menu-list / an item cannot be opened / the row and the message
    @Test @MainActor func panelShowsTheRowOrOneMessage() throws {
        _ = NSApplication.shared
        let panel = RowPanel()
        let message = "請點雙箭頭，使用原選單"
        for (count, notice) in [(7, nil), (0, message)] {
            let items = (0..<count).map { n in
                StatusItem(id: UUID(), pid: pid_t(100 + n), systemIdentifier: nil, label: nil)
            }
            let layout = RowLayout(
                menu: closed, screen: screen, pointer: arrow.center, count: count, notice: notice)
            panel.populate(items: items, layout: layout, onPress: { _ in })
            let content = try #require((panel.contentView as? NSGlassEffectView)?.contentView)
            let label = try #require(content.subviews.compactMap { $0 as? NSTextField }.first)
            let scroll = try #require(content.subviews.compactMap { $0 as? NSScrollView }.first)
            #expect(label.stringValue == notice ?? "下排 7")
            #expect(label.fittingSize.width <= label.frame.width)
            #expect(scroll.documentView?.subviews.count == count)
            #expect(scroll.isHidden == (count == 0))
        }
        panel.dismiss()
    }

    // spectra-scenario: native-menu-list / an item cannot be opened / the message below the arrow
    @Test func messageSitsBelowTheArrow() throws {
        let origins = [CGPoint.zero, CGPoint(x: -1200, y: -900), CGPoint(x: 1500, y: -600)]
        for (origin, inset) in origins.map({ ($0, 350.0) }) + [(.zero, 20.0)] {
            let screen = CGRect(origin: origin, size: CGSize(width: 1080, height: 900))
            let arrow = CGRect(x: origin.x + inset, y: origin.y + 1, width: 18, height: 28)
            let menu = try #require(
                MenuBar(
                    frame: CGRect(origin: origin, size: CGSize(width: 1080, height: 30)), indicator: arrow,
                    identifier: MenuBar.collapsedID))
            // 訊息在點選下排的圖示之後才出現，游標通常不在雙箭頭上。
            let pointer = CGPoint(x: screen.maxX - 60, y: menu.frame.maxY + 20)
            let layout = RowLayout(menu: menu, screen: screen, pointer: pointer, count: 0, notice: "提示")
            #expect(screen.contains(layout.frame))
            #expect(layout.frame.minY == menu.frame.maxY + 4)
            if inset == 350 { #expect(layout.frame.maxX == arrow.maxX + 6) }
        }
    }
}
