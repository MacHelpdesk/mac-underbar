import Foundation
import Testing

@testable import Underbar

struct LayoutTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let bar = CGRect(x: 0, y: 0, width: 1440, height: 33)
    private let arrow = CGRect(x: 900, y: 1, width: 18, height: 30)
    private var menu: MenuBar { MenuBar(frame: bar, indicator: arrow, identifier: MenuBar.collapsedID)! }
    private var expanded: MenuBar { MenuBar(frame: bar, indicator: arrow, identifier: MenuBar.expandedID)! }

    @Test func picksOnlyOverflow() {
        for width in [13.0, 21, 72, 104.5] {
            let group = CGRect(x: 917 - width, y: 0, width: width, height: 33)
            #expect(menu.isOverflowItem(group))
            #expect(!expanded.isOverflowItem(group))
        }
        #expect(!menu.isOverflowItem(CGRect(x: 924, y: 0, width: 22, height: 33)))
        #expect(!menu.isOverflowItem(CGRect(x: 840, y: 0, width: 49, height: 33)))
        #expect(!menu.isOverflowItem(CGRect(x: 895, y: 900, width: 22, height: 33)))
        #expect(!menu.isOverflowItem(CGRect(x: 917, y: 0, width: 0, height: 33)))
    }

    @Test func unknownOrHiddenMenuIsIgnored() {
        #expect(MenuBar(frame: bar, indicator: arrow, identifier: "unrelated") == nil)
        #expect(MenuBar(frame: bar, indicator: .zero, identifier: MenuBar.collapsedID) == nil)
        #expect(
            MenuBar(
                frame: bar.offsetBy(dx: 0, dy: 600), indicator: arrow,
                identifier: MenuBar.collapsedID) == nil)
        #expect(!menu.isOverStatusItems(CGPoint(x: 60, y: 4)))
        #expect(menu.isOverStatusItems(arrow.center))
    }

    @Test func includesStatusIconsBeforeChevronOnlyOnSameScreen() throws {
        let activity = CGRect(x: 785, y: 0, width: 630, height: 33)
        let m = try #require(
            MenuBar(
                frame: bar, indicator: arrow, identifier: MenuBar.collapsedID,
                extras: activity))
        #expect(m.isOverStatusItems(CGPoint(x: 790, y: 12)))
        #expect(!m.isOverStatusItems(CGPoint(x: 200, y: 5)))
        let other = try #require(
            MenuBar(
                frame: bar, indicator: arrow, identifier: MenuBar.collapsedID,
                extras: activity.offsetBy(dx: -1440, dy: 0)))
        #expect(!other.isOverStatusItems(CGPoint(x: 790, y: 12)))
    }

    @Test func smallScreenKeepsSpacingAndWraps() {
        let narrow = CGRect(x: 0, y: 0, width: 1080, height: 720)
        let minimal = RowLayout(menu: menu, screen: narrow, pointer: arrow.center, count: 30, spacing: 0)
        let loose = RowLayout(menu: menu, screen: narrow, pointer: arrow.center, count: 30, spacing: 16)
        #expect(minimal.contentWidth < minimal.frame.width)
        #expect(loose.rows == 2 && loose.columns == 15)
        #expect(loose.contentWidth < loose.frame.width)
        #expect(loose.frame.height == RowLayout.height * 2)
        #expect(loose.slot - minimal.slot == 16)
        #expect(narrow.contains(loose.frame))
    }

    @Test func continuousHoverArea() {
        let layout = RowLayout(menu: menu, screen: screen, pointer: arrow.center, count: 8)
        for y in 0...Int(layout.frame.maxY - 1) {
            #expect(layout.contains(CGPoint(x: arrow.midX, y: CGFloat(y)), menu: menu))
        }
        #expect(layout.contains(CGPoint(x: 1430, y: 5), menu: menu))
        #expect(!layout.contains(CGPoint(x: 35, y: 15), menu: menu))
        #expect(!layout.contains(CGPoint(x: arrow.midX, y: layout.frame.maxY + 5), menu: menu))
    }

    @Test func panelWidthAndBounds() {
        let tiny = RowLayout(menu: menu, screen: screen, pointer: CGPoint(x: 1439, y: 12), count: 1)
        #expect(tiny.frame.maxX == screen.maxX - 8)
        #expect(tiny.slot == 36)
        let wide = RowLayout(menu: menu, screen: screen, pointer: arrow.center, count: 70, spacing: 0)
        #expect(screen.contains(wide.frame))
        #expect(wide.rows == 2 && wide.columns == 35)
        #expect(wide.contentWidth < wide.frame.width)
        #expect(wide.slot == 28)
        let regular = RowLayout(menu: menu, screen: screen, pointer: arrow.center, count: 34)
        #expect(regular.contentWidth <= regular.frame.width)
        #expect(regular.slot > wide.slot)
    }

    @Test func nonPrimaryScreens() {
        for origin in [CGPoint(x: -1440, y: 240), CGPoint(x: 500, y: -900)] {
            let s = CGRect(origin: origin, size: screen.size)
            let m = MenuBar(
                frame: bar.offsetBy(dx: origin.x, dy: origin.y),
                indicator: arrow.offsetBy(dx: origin.x, dy: origin.y),
                identifier: MenuBar.collapsedID)!
            let p = RowLayout(menu: m, screen: s, pointer: m.indicator.center, count: 12)
            #expect(s.contains(p.frame))
            #expect(p.frame.minY == m.frame.maxY + 4)
            let flipped = p.frame.flippingY(primaryHeight: 900)
            #expect(flipped.flippingY(primaryHeight: 900) == p.frame)
        }
    }

    @Test func nativeStaysUntilFinished() {
        var session = NativeSession(menu: expanded)
        let point = CGPoint(x: 420, y: 16)
        #expect(session.shouldCollapse(at: 0, pointer: point, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 10, pointer: point, isTracking: false) == false)
        session.didClick(at: point)
        #expect(session.shouldCollapse(at: 11, pointer: point, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 12, pointer: point, isTracking: true) == false)
        #expect(session.shouldCollapse(at: 20, pointer: point, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 20.4, pointer: point, isTracking: false) == true)
    }

    @Test func nativeClosesAfterLeavingOnly() {
        var session = NativeSession(menu: expanded)
        session.didClick(at: arrow.center)
        #expect(session.shouldCollapse(at: 0, pointer: arrow.center, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 1, pointer: screen.center, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 1.2, pointer: arrow.center, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 2, pointer: screen.center, isTracking: false) == false)
        #expect(session.shouldCollapse(at: 2.5, pointer: screen.center, isTracking: false) == true)
    }

    @Test func menuWindows() {
        #expect(menu.isAttachedMenu(CGRect(x: 410, y: -40, width: 220, height: 180), layer: 101))
        #expect(menu.isAttachedMenu(CGRect(x: 805, y: 38, width: 280, height: 381), layer: 25))
        #expect(!menu.isAttachedMenu(bar, layer: 24))
        #expect(!menu.isAttachedMenu(CGRect(x: 480, y: 33, width: 924, height: 833), layer: 0))
        #expect(!menu.isAttachedMenu(CGRect(x: -625, y: 30, width: 200, height: 210), layer: 101))
    }

    @Test func portraitDropdownShowsEveryButtonWithoutScrolling() {
        let display = CGRect(x: 1440, y: -1300, width: 1080, height: 1920)
        let menu = MenuBar(
            frame: CGRect(x: 1440, y: -1300, width: 1080, height: 30),
            indicator: CGRect(x: 1870, y: -1299, width: 18, height: 28), identifier: MenuBar.collapsedID)!
        let grid = RowLayout(menu: menu, screen: display, pointer: menu.indicator.center, count: 39, spacing: 2)
        #expect(grid.rows == 2 && grid.columns == 20)
        #expect(grid.slot == 30)
        #expect(display.contains(grid.frame))
        let available = grid.frame.width - grid.badgeWidth - RowLayout.controls - RowLayout.inset * 2
        let area = CGRect(x: 0, y: 0, width: available, height: grid.frame.height)
        for index in 0..<39 {
            let r = grid.buttonFrame(at: index)
            #expect(area.contains(r))
            for j in 0..<index { #expect(!grid.buttonFrame(at: j).intersects(r)) }
        }
        #expect(grid.buttonFrame(at: 0).minY > grid.buttonFrame(at: 20).minY)
        #expect(grid.buttonFrame(at: 38).minX == grid.slot * 18)
        #expect(grid.contains(CGPoint(x: grid.frame.midX, y: grid.frame.maxY - 3), menu: menu))
    }

    @Test func extremeCountsStillAllowHorizontalScrollingWithinScreen() {
        let short = CGRect(x: 0, y: 0, width: 500, height: 150)
        let grid = RowLayout(menu: menu, screen: short, pointer: CGPoint(x: 450, y: 12), count: 500, spacing: 24)
        #expect(grid.rows == 2)
        #expect(grid.contentWidth > grid.frame.width)
        #expect(short.contains(grid.frame))
        let empty = RowLayout(menu: menu, screen: screen, pointer: arrow.center, count: 0)
        #expect(empty.rows == 1 && empty.columns == 0 && empty.buttonFrame(at: 0).isEmpty)
    }
}
