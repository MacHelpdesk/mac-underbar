import AppKit
import Testing

@testable import Underbar

/// 雙箭頭的點按由 macOS 處理。Underbar 只在展開後負責收起，自己的面板只有下排或一行提示。
struct NativeListTests {
    private let bar = CGRect(x: 0, y: 0, width: 1440, height: 33)
    private let arrow = CGRect(x: 900, y: 1, width: 18, height: 30)
    private var closed: MenuBar { MenuBar(frame: bar, indicator: arrow, identifier: MenuBar.collapsedID)! }
    private var open: MenuBar { MenuBar(frame: bar, indicator: arrow, identifier: MenuBar.expandedID)! }

    private func sources() throws -> [String: String] {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/Underbar")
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
        let lines = try sources().flatMap { name, text in
            text.split(separator: "\n").filter { $0.contains("雙箭頭") }.map { "\(name)：\($0)" }
        }
        #expect(!lines.isEmpty)
        for line in lines { #expect(!line.contains("Option"), "\(line)") }
    }

    // spectra-scenario: native-menu-list / the button is held longer than a tap / a long press is followed until the list expands
    @Test func longPressIsFollowedUntilTheListExpands() {
        var click = NativeClick(at: arrow.center)
        #expect(click.next(closed, isPressed: true, at: 0.13) == .wait)
        #expect(click.next(closed, isPressed: true, at: 0.43) == .wait)
        #expect(click.next(closed, isPressed: false, at: 0.47) == .wait)
        #expect(click.next(open, isPressed: false, at: 0.55) == .watch(open))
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

    // spectra-scenario: native-menu-list / the pointer leaves the expanded list / leaving closes and returning keeps the list
    @Test func leavingClosesAndReturningKeepsTheList() {
        var session = NativeSession(menu: open)
        let outside = CGPoint(x: 720, y: 450)
        #expect(session.shouldCollapse(at: 1.0, pointer: outside, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 1.2, pointer: arrow.center, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 2.0, pointer: outside, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 2.5, pointer: outside, isTracking: false) == true)
    }

    // spectra-scenario: native-menu-list / an item cannot be opened / the row and the message
    @Test @MainActor func panelShowsTheRowOrOneMessage() throws {
        _ = NSApplication.shared
        let panel = RowPanel()
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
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
        let origins = [CGPoint.zero, CGPoint(x: -1080, y: -1400), CGPoint(x: 1728, y: -1435)]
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
