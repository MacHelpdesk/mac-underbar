import Foundation
import Testing

@testable import Underbar

/// 每項測試都使用獨立的暫存偏好設定，不更動使用者的全域設定。
struct SpacingTests {
    func withStore(_ body: (SpacingStore) throws -> Void) throws {
        let domain = "org.machelpdesk.Underbar.tests.\(UUID().uuidString)" as CFString
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = SpacingStore(domain: domain, file: folder.appending(path: "spacing.plist"))
        defer {
            for host in [kCFPreferencesCurrentHost, kCFPreferencesAnyHost] {
                for key in [SpacingStore.key, "NSStatusItemSelectionPadding" as CFString] {
                    CFPreferencesSetValue(key, nil, domain, kCFPreferencesCurrentUser, host)
                }
                CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, host)
            }
            try? FileManager.default.removeItem(at: folder)
        }
        try body(store)
    }

    @Test func restoresAbsentSettingAfterRepeatedChanges() throws {
        try withStore { store in
            #expect(store.current == 16)
            #expect(!store.canRestore)
            try store.apply(16)
            #expect(!store.canRestore)
            try store.apply(0)
            try store.apply(4)
            #expect(store.canRestore)
            #expect(store.current == 4)
            try store.restore()
            #expect(store.current == 16)
            #expect(!store.canRestore)
            #expect(
                CFPreferencesCopyValue(
                    SpacingStore.key, store.domain, kCFPreferencesCurrentUser,
                    kCFPreferencesCurrentHost) == nil)
        }
    }

    @Test func respectsInheritedSpacingAndLeavesPaddingAlone() throws {
        try withStore { store in
            let key = "NSStatusItemSelectionPadding" as CFString
            CFPreferencesSetValue(
                SpacingStore.key, 0 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            CFPreferencesSetValue(
                key, 5 as NSNumber, store.domain, kCFPreferencesCurrentUser,
                kCFPreferencesCurrentHost)
            #expect(store.current == 0)
            try store.apply(8)
            #expect(store.current == 8)
            #expect(
                CFPreferencesCopyValue(
                    SpacingStore.key, store.domain, kCFPreferencesCurrentUser,
                    kCFPreferencesAnyHost) as? Int == 0)
            #expect(
                CFPreferencesCopyValue(
                    key, store.domain, kCFPreferencesCurrentUser,
                    kCFPreferencesCurrentHost) as? Int == 5)
            try store.restore()
            #expect(store.current == 0)
        }
    }

    @Test func preservesCustomValuesAcrossLaunches() throws {
        try withStore { store in
            CFPreferencesSetValue(
                SpacingStore.key, "11" as CFString, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            try store.apply(4)
            let reopened = SpacingStore(domain: store.domain, file: store.file)
            try reopened.apply(8)
            try reopened.restore()
            #expect(reopened.current == 11)
            #expect(
                CFPreferencesCopyValue(
                    SpacingStore.key, store.domain, kCFPreferencesCurrentUser,
                    kCFPreferencesCurrentHost) as? String == "11")
        }
    }

    @Test func refusesStaleUndo() throws {
        try withStore { store in
            try store.apply(4)
            CFPreferencesSetValue(
                SpacingStore.key, 12 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            #expect(!store.canRestore)
            #expect(throws: SpacingStore.Failure.changedElsewhere) { try store.restore() }
            #expect(store.current == 12)
            try store.apply(0)
            try store.restore()
            #expect(store.current == 12)
        }
    }

    @Test @MainActor func previewDoesNotWrite() throws {
        try withStore { store in
            let settings = SpacingSettings(store: store)
            settings.selection = 4
            #expect(store.current == 16)
            #expect(!store.canRestore)
            settings.reload()
            #expect(settings.selection == 16)
            settings.selection = 8
            #expect(settings.apply())
            #expect(store.current == 8)
            settings.selection = 0
            CFPreferencesSetValue(
                SpacingStore.key, 10 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            #expect(!settings.apply())
            #expect(settings.error != nil)
            #expect(settings.selection == 10)
            #expect(store.current == 10)
        }
    }

    @Test func invalidSpacingAndUnwritableBackup() throws {
        try withStore { store in
            #expect(throws: SpacingStore.Failure.writeFailed) { try store.apply(-4) }
            #expect(store.current == 16)
            try FileManager.default.createDirectory(at: store.file, withIntermediateDirectories: true)
            #expect(throws: (any Error).self) { try store.apply(4) }
            #expect(store.current == 16)
        }
    }

    @Test func rowMatchesSpacing() {
        let screen = CGRect(x: 0, y: 0, width: 1400, height: 900)
        let bar = MenuBar(
            frame: CGRect(x: 0, y: 0, width: 1400, height: 33),
            indicator: CGRect(x: 700, y: 1, width: 20, height: 30),
            identifier: MenuBar.collapsedID)!
        for n in SpacingSettings.choices {
            let row = RowLayout(menu: bar, screen: screen, pointer: bar.indicator.center, count: 6, spacing: n)
            #expect(row.slot == 28 + CGFloat(n))
        }
    }
}
