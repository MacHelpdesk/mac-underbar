import Foundation
import Testing

@testable import Underbar

struct HoverTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let menu = MenuBar(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 33),
        indicator: CGRect(x: 900, y: 1, width: 18, height: 30),
        identifier: MenuBar.collapsedID)!
    private let icon = CGPoint(x: 1100, y: 10)
    private let start = ContinuousClock.now

    @Test func waitsThreeTenthsWithoutRestartingBetweenIcons() {
        var hover = HoverSession(screen: screen, delay: HoverDelay.duration(tenths: HoverDelay.defaultTenths))
        hover.move(to: icon, at: start)
        hover.move(to: CGPoint(x: 1095, y: 12), at: start + .milliseconds(70))
        hover.resolve(menu, pointer: icon, at: start + .milliseconds(100))
        hover.move(to: menu.indicator.center, at: start + .milliseconds(290))
        #expect(hover.deadline == start + .milliseconds(300))
    }

    @Test func enteringFromLeftDuringMenuLookupStartsANewDelay() {
        var hover = HoverSession(screen: screen, delay: .seconds(1))
        hover.move(to: CGPoint(x: 10, y: 5), at: start)
        hover.move(to: icon, at: start + .milliseconds(80))
        hover.resolve(menu, pointer: icon, at: start + .milliseconds(100))
        #expect(hover.deadline == start + .milliseconds(1080))
    }

    @Test func leavingStatusAreaRestartsTheFullDelay() {
        for point in [CGPoint(x: 400, y: 10), CGPoint(x: 1100, y: 40), CGPoint(x: 1600, y: 5)] {
            var hover = HoverSession(screen: screen, delay: .milliseconds(400))
            hover.resolve(menu, pointer: icon, at: start)
            hover.move(to: point, at: start + .milliseconds(350))
            #expect(hover.deadline == nil)
            hover.move(to: icon, at: start + .milliseconds(360))
            #expect(hover.deadline == start + .milliseconds(760))
        }
    }

    @Test func invalidDurationFallsBackToThreeTenths() {
        for value in [Int.min, 0, 31, Int.max] {
            #expect(HoverDelay.duration(tenths: value) == .milliseconds(300))
        }
    }

    @Test func delayUsesTenthsOfASecond() {
        #expect(HoverDelay.duration(tenths: 1) == .milliseconds(100))
        #expect(HoverDelay.duration(tenths: 17) == .milliseconds(1700))
        #expect(HoverDelay.duration(tenths: 30) == .seconds(3))
    }
}
