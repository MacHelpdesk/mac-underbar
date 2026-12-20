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
            settings.menuSelection = 4
            #expect(store.current == 16)
            #expect(!store.canRestore)
            settings.reload()
            #expect(settings.menuSelection == 16)
            settings.menuSelection = 8
            #expect(settings.apply())
            #expect(store.current == 8)
            settings.menuSelection = 0
            CFPreferencesSetValue(
                SpacingStore.key, 10 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            #expect(!settings.apply())
            #expect(settings.error != nil)
            #expect(settings.menuSelection == 10)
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

    @Test @MainActor func menuOnlyChangeKeepsSecondRowAfterRelaunch() throws {
        try withStore { store in
            CFPreferencesSetValue(
                SpacingStore.key, 0 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            let settings = SpacingSettings(store: store)
            #expect(settings.menuSelection == 0)
            #expect(settings.rowSelection == 0)
            settings.menuSelection = 8
            #expect(settings.hasChanges)
            #expect(settings.rowSelection == 0)
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
            #expect(settings.apply())
            #expect(settings.menuWasSaved)
            #expect(settings.hasMenuOverride)
            let reopened = SpacingSettings(store: store)
            #expect(!reopened.menuWasSaved)
            #expect(reopened.hasMenuOverride)
            #expect(reopened.menuSelection == 8)
            #expect(reopened.rowSelection == 0)
            #expect(reopened.rowCurrent == 0)
            #expect(store.current == 8)
            #expect(store.canRestore)
            reopened.restore()
            #expect(reopened.menuSelection == 0)
            #expect(reopened.rowSelection == 0)
            #expect(!reopened.canRestore)
        }
    }

    @Test @MainActor func changingRowOnlyDoesNotCreateHostOverride() throws {
        try withStore { store in
            let settings = SpacingSettings(store: store)
            settings.rowSelection = 4
            #expect(settings.hasChanges)
            #expect(settings.apply())
            #expect(settings.rowCurrent == 4)
            #expect(!settings.menuWasSaved)
            #expect(!settings.hasMenuOverride)
            #expect(settings.current == 16)
            #expect(
                CFPreferencesCopyValue(
                    SpacingStore.key, store.domain,
                    kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) == nil)
            #expect(settings.canRestore)
            settings.restore()
            #expect(settings.rowCurrent == 16)
            #expect(!settings.canRestore)
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
        }
    }

    @Test @MainActor func migratesLegacyBackupWithoutLosingOriginal() throws {
        try withStore { store in
            CFPreferencesSetValue(
                SpacingStore.key, 0 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            let previous = try PropertyListSerialization.data(fromPropertyList: 11, format: .binary, options: 0)
            let legacy = try PropertyListSerialization.data(
                fromPropertyList: ["applied": 0, "previous": previous] as [String: Any],
                format: .binary, options: 0)
            try FileManager.default.createDirectory(
                at: store.file.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try legacy.write(to: store.file)
            let settings = SpacingSettings(store: store)
            #expect(settings.canRestore)
            #expect(settings.rowSelection == 0)
            #expect(try Data(contentsOf: store.file) == legacy)
            settings.menuSelection = 8
            settings.rowSelection = 4
            #expect(settings.apply())
            #expect(settings.current == 8)
            #expect(settings.rowCurrent == 4)
            settings.restore()
            #expect(store.current == 11)
            #expect(settings.rowCurrent == 0)
            #expect(!settings.canRestore)
        }
    }

    @Test @MainActor func legacyBackupWithNoPreviousValue() throws {
        try withStore { store in
            CFPreferencesSetValue(
                SpacingStore.key, 0 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            let legacy = try PropertyListSerialization.data(
                fromPropertyList: ["applied": 0], format: .binary, options: 0)
            try FileManager.default.createDirectory(
                at: store.file.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try legacy.write(to: store.file)
            let settings = SpacingSettings(store: store)
            settings.rowSelection = 4
            #expect(settings.apply())
            settings.menuSelection = 8
            #expect(settings.apply())
            settings.restore()
            #expect(
                CFPreferencesCopyValue(
                    SpacingStore.key, store.domain,
                    kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) == nil)
            #expect(settings.rowCurrent == 0)
            #expect(settings.current == 16)
        }
    }

    @Test @MainActor func bothCanChangeAndRestoreIndependentlyOfThirdPartyOverrides() throws {
        try withStore { store in
            let settings = SpacingSettings(store: store)
            settings.menuSelection = 8
            settings.rowSelection = 0
            #expect(settings.apply())
            CFPreferencesSetValue(
                SpacingStore.key, 6 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            settings.reload()
            #expect(settings.current == 6)
            #expect(settings.rowCurrent == 0)
            #expect(settings.canRestore)
            settings.restore()
            #expect(settings.current == 6)
            #expect(settings.rowCurrent == 16)
            #expect(!settings.canRestore)
        }
    }

    @Test @MainActor func invalidRecordNeverLosesOriginalOrWritesPreferences() throws {
        try withStore { store in
            try FileManager.default.createDirectory(
                at: store.file.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            let bad = Data([0, 1, 2])
            try bad.write(to: store.file)
            let settings = SpacingSettings(store: store)
            settings.menuSelection = 8
            #expect(!settings.apply())
            #expect(settings.error != nil)
            #expect(try Data(contentsOf: store.file) == bad)
            #expect(store.current == 16)
        }
    }

    @Test @MainActor func changingMenuOnlyPreservesAnUnusualExistingRow() throws {
        try withStore { store in
            CFPreferencesSetValue(
                SpacingStore.key, 11 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            let settings = SpacingSettings(store: store)
            settings.menuSelection = 4
            #expect(settings.apply())
            settings.reload()
            #expect(settings.current == 4)
            #expect(settings.rowCurrent == 11)
            settings.rowSelection = 8
            #expect(settings.apply())
            #expect(!settings.menuWasSaved)
            settings.restore()
            #expect(settings.current == 11)
            #expect(settings.rowCurrent == 11)
            #expect(settings.menuWasSaved)
            #expect(!settings.hasMenuOverride)
        }
    }

    @Test @MainActor func staleSecondWindowCannotOverwriteTheSavedRow() throws {
        try withStore { store in
            let first = SpacingSettings(store: store)
            let second = SpacingSettings(store: store)
            first.rowSelection = 0
            #expect(first.apply())
            second.menuSelection = 4
            #expect(!second.apply())
            #expect(second.error != nil)
            #expect(second.current == 16)
            #expect(second.rowCurrent == 0)
        }
    }

    @Test @MainActor func acceptsOnePointAdjustmentsAndKeepsThemAcrossLaunches() throws {
        try withStore { store in
            let settings = SpacingSettings(store: store)
            for points in 0...24 {
                settings.menuSelection = points
                settings.rowSelection = 24 - points
                try #require(settings.apply())
                let reopened = SpacingSettings(store: store)
                #expect(reopened.menuSelection == points)
                #expect(reopened.rowSelection == 24 - points)
                #expect(!reopened.hasChanges)
            }
            settings.restore()
            #expect(store.current == SpacingStore.fallback)
            #expect(store.secondRow == SpacingStore.fallback)
        }
    }

    @Test @MainActor func scrubbingDoesNotWriteAndClosingDiscardsBothValues() throws {
        try withStore { store in
            try store.apply(8, row: 0)
            let before = try Data(contentsOf: store.file)
            let settings = SpacingSettings(store: store)
            for points in 0...24 {
                settings.menuSelection = points
                settings.rowSelection = 24 - points
            }
            #expect(settings.hasChanges)
            #expect(try Data(contentsOf: store.file) == before)
            #expect(store.current == 8)
            #expect(store.secondRow == 0)
            settings.reload()
            #expect(settings.menuSelection == 8)
            #expect(settings.rowSelection == 0)
            #expect(!settings.hasChanges)
        }
    }

    @Test func rejectsInvalidValuesWithoutPartialWrites() throws {
        try withStore { store in
            for invalid in [-1, 25, Int.max, Int.min] {
                #expect(throws: SpacingStore.Failure.writeFailed) { try store.apply(invalid, row: 5) }
                #expect(throws: SpacingStore.Failure.writeFailed) { try store.apply(3, row: invalid) }
            }
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
            #expect(store.current == SpacingStore.fallback)
        }
    }

    @Test @MainActor func unrelatedCustomValueOutsideSliderRangeIsNotRewritten() throws {
        try withStore { store in
            CFPreferencesSetValue(
                SpacingStore.key, 30 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            let settings = SpacingSettings(store: store)
            settings.rowSelection = 7
            #expect(settings.apply())
            #expect(store.secondRow == 7)
            #expect(store.current == 30)
            #expect(!store.hasMenuOverride)
            settings.menuSelection = 19
            #expect(settings.apply())
            settings.restore()
            #expect(store.current == 30)
        }
    }

    @Test @MainActor func hoverDelayIsAppliedOnlyOnSaveAndDoesNotOverrideSpacing() throws {
        try withStore { store in
            let settings = SpacingSettings(store: store)
            #expect(settings.delaySelection == 3)
            settings.delaySelection = 25
            #expect(settings.hasChanges)
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
            settings.reload()
            #expect(settings.delaySelection == 3)
            #expect(!settings.hasChanges)

            for value in HoverDelay.range {
                settings.delaySelection = value
                try #require(settings.apply())
                let reopened = SpacingSettings(store: store)
                #expect(reopened.delaySelection == value)
                #expect(reopened.delayCurrent == value)
                #expect(!reopened.canRestore)
                #expect(!reopened.menuWasSaved)
                #expect(!reopened.hasMenuOverride)
            }
            // 只改秒數不應將第二排固定在當下的選單列間距。
            CFPreferencesSetValue(
                SpacingStore.key, 7 as NSNumber, store.domain,
                kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            #expect(store.secondRow == 7)
        }
    }

    @Test @MainActor func restoringSpacingKeepsDelayAndOldBackupsDefaultToThreeTenths() throws {
        try withStore { store in
            try store.apply(7, row: 2)
            let settings = SpacingSettings(store: store)
            #expect(settings.delayCurrent == 3)
            settings.delaySelection = 14
            settings.rowSelection = 8
            try #require(settings.apply())
            settings.restore()
            #expect(settings.current == SpacingStore.fallback)
            #expect(settings.rowCurrent == SpacingStore.fallback)
            #expect(!settings.canRestore)
            #expect(SpacingSettings(store: store).delayCurrent == 14)
        }
    }

    @Test @MainActor func existingExplicitOneSecondIsNotTreatedAsTheDefault() throws {
        try withStore { store in
            try FileManager.default.createDirectory(
                at: store.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            for value in [1, 3, 10, 30, 0, 31] {
                let saved = try PropertyListSerialization.data(
                    fromPropertyList: ["hoverDelayTenths": value, "secondRow": 9], format: .binary, options: 0)
                try saved.write(to: store.file)
                let settings = SpacingSettings(store: store)
                #expect(settings.delayCurrent == ((1...30).contains(value) ? value : 3))
                #expect(settings.rowCurrent == 9)
                #expect(!settings.hasChanges)
                #expect(try Data(contentsOf: store.file) == saved)
            }
        }
    }

    @Test @MainActor func invalidDelayCannotPartiallyApplySpacing() throws {
        try withStore { store in
            let settings = SpacingSettings(store: store)
            for value in [0, 31, Int.min, Int.max] {
                settings.delaySelection = value
                settings.menuSelection = 5
                #expect(!settings.apply())
                #expect(settings.error != nil)
                #expect(settings.current == SpacingStore.fallback)
                #expect(settings.delayCurrent == 3)
                #expect(!FileManager.default.fileExists(atPath: store.file.path))
            }
        }
    }

    @Test func rowMatchesSpacing() {
        let screen = CGRect(x: 0, y: 0, width: 1400, height: 900)
        let bar = MenuBar(
            frame: CGRect(x: 0, y: 0, width: 1400, height: 33),
            indicator: CGRect(x: 700, y: 1, width: 20, height: 30),
            identifier: MenuBar.collapsedID)!
        for n in IconSpacing.range {
            let row = RowLayout(menu: bar, screen: screen, pointer: bar.indicator.center, count: 6, spacing: n)
            #expect(row.slot == 28 + CGFloat(n))
        }
    }
}
