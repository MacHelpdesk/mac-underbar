import AppKit
import Testing

@testable import Underbar

struct MenuFocusTests {
    @Test func ordinaryButtonReturnsWithoutWaitingForAMenuThatNeverAppears() {
        var session = MenuFocus(now: 10)
        let wait8 = session.shouldWait(now: 10.05, visible: false, ownsFocus: true, cancelled: false)
        #expect(wait8)
        let wait9 = session.shouldWait(now: 10.3, visible: false, ownsFocus: true, cancelled: false)
        #expect(!wait9)
    }

    @Test func openMenuAndSubmenuTransitionsHoldFocusUntilFinished() {
        var session = MenuFocus(now: 0)
        let wait14 = session.shouldWait(now: 0.1, visible: true, ownsFocus: true, cancelled: false)
        #expect(wait14)
        let wait15 = session.shouldWait(now: 1.5, visible: true, ownsFocus: true, cancelled: false)
        #expect(wait15)
        let wait16 = session.shouldWait(now: 1.56, visible: false, ownsFocus: true, cancelled: false)
        #expect(wait16)
        let wait17 = session.shouldWait(now: 1.61, visible: true, ownsFocus: true, cancelled: false)
        #expect(wait17)
        let wait18 = session.shouldWait(now: 35, visible: true, ownsFocus: true, cancelled: false)
        #expect(wait18)
        let wait19 = session.shouldWait(now: 35.2, visible: false, ownsFocus: true, cancelled: false)
        #expect(!wait19)
    }

    @Test func cancellationAndAUserSwitchStopTracking() {
        var session = MenuFocus(now: 0)
        let wait24 = session.shouldWait(now: 0.08, visible: true, ownsFocus: false, cancelled: false)
        #expect(!wait24)
        let wait25 = session.shouldWait(now: 0.15, visible: true, ownsFocus: true, cancelled: true)
        #expect(!wait25)
    }

    @Test func restorationNeverOverridesAnotherWindowOrApp() {
        #expect(
            MenuFocus.restorePrevious(ownsFocus: true, sameWindow: true, previousIsRunning: true, isUnderbar: false)
        )
        #expect(
            !MenuFocus.restorePrevious(
                ownsFocus: false, sameWindow: true, previousIsRunning: true, isUnderbar: false))
        #expect(
            !MenuFocus.restorePrevious(
                ownsFocus: true, sameWindow: false, previousIsRunning: true, isUnderbar: false))
        #expect(
            !MenuFocus.restorePrevious(
                ownsFocus: true, sameWindow: true, previousIsRunning: false, isUnderbar: false))
        #expect(
            !MenuFocus.restorePrevious(ownsFocus: true, sameWindow: true, previousIsRunning: true, isUnderbar: true)
        )
    }

    @Test func recognizesMenuShadowsOnUpperAndLowerDisplays() {
        let screen = CGRect(x: 80, y: -900, width: 1450, height: 900)
        let panel = CGRect(x: 650, y: -944, width: 208, height: 179)
        #expect(MenuFocus.isMenu(panel, level: 101, screen: screen))
        #expect(!MenuFocus.isMenu(panel, level: 0, screen: screen))
        #expect(!MenuFocus.isMenu(panel.offsetBy(dx: 1600, dy: 0), level: 101, screen: screen))
        #expect(!MenuFocus.isMenu(panel.offsetBy(dx: 0, dy: 300), level: 101, screen: screen))
        #expect(!MenuFocus.isMenu(screen, level: 101, screen: screen))
        #expect(
            MenuFocus.isMenu(panel.offsetBy(dx: 0, dy: 1500), level: 101, screen: screen.offsetBy(dx: 0, dy: 1500)))
    }

    @Test func repairOnlyAnImmediateSystemChangeWithoutUserInput() {
        #expect(FocusHandoff.shouldRestore(elapsed: 0.19, idle: 1.50, previous: 11, current: 13, target: 12))
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.19, idle: 0.08, previous: 11, current: 13, target: 12))
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.19, idle: 0.19, previous: 11, current: 13, target: 12))
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.75, idle: 1.5, previous: 11, current: 13, target: 12))
    }

    @Test func noSecondActivationForTheOriginalAppOrTheClickedApp() {
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.13, idle: 2, previous: 11, current: 11, target: 12))
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.13, idle: 2, previous: 11, current: 12, target: 12))
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.13, idle: 2, previous: 11, current: 0, target: 12))
        #expect(!FocusHandoff.shouldRestore(elapsed: 0.13, idle: 2, previous: 0, current: 11, target: 12))
    }
}
