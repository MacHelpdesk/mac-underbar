import Testing

@testable import Underbar

@MainActor
struct DockIconTests {
    @Test func staysWhileAnythingNeedsIt() {
        var changes = [Bool]()
        let icon = DockIcon {
            changes.append($0)
            return true
        }
        #expect(icon.show(for: .settings))
        // 設定視窗開著時點第二排的圖示，選單結束後 Dock 圖示要留著。
        #expect(icon.show(for: .menu))
        icon.hide(for: .menu)
        #expect(changes == [true])
        icon.hide(for: .settings)
        icon.hide(for: .settings)
        #expect(changes == [true, false])

        // 選單還開著時關閉設定視窗，不影響選單。
        _ = icon.show(for: .menu)
        _ = icon.show(for: .settings)
        icon.hide(for: .settings)
        #expect(changes == [true, false, true])
    }

    @Test func aRefusedChangeIsNotRemembered() {
        var allowed = false
        let icon = DockIcon { _ in allowed }
        #expect(!icon.show(for: .menu))
        allowed = true
        #expect(icon.show(for: .menu))
    }
}
