import Foundation
import Observation

enum IconSpacing {
    static let range = 0...24

    static func clamped(_ points: Int) -> Int {
        min(range.upperBound, max(range.lowerBound, points))
    }
}

/// 上排由 macOS 讀取這台 Mac 的偏好設定。第二排的間距和停留時間只供 Underbar 使用。
struct SpacingStore {
    static var key: CFString { "NSStatusItemSpacing" as CFString }
    static let fallback = 16

    private struct Backup: Codable {
        // 0.1.1 只有這兩欄。保留舊值的型別，未設定時還原成沒有覆寫值。
        var previous: Data?
        var applied: Int?
        var secondRow: Int?
        var originalSecondRow: Int?
        var hoverDelayTenths: Int?

        var canRestoreRow: Bool {
            originalSecondRow != nil && originalSecondRow != secondRow
        }
    }

    enum Failure: Error {
        case changedElsewhere
        case writeFailed
    }

    let domain: CFString
    let file: URL

    init(domain: CFString = kCFPreferencesAnyApplication, file: URL? = nil) {
        self.domain = domain
        self.file =
            file
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".config/mac-second-row/spacing.plist")
    }

    var current: Int {
        let raw =
            localValue
            ?? CFPreferencesCopyValue(
                Self.key, domain, kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost)
        if let number = raw as? NSNumber { return number.intValue }
        if let text = raw as? String, let number = Int(text) { return number }
        return Self.fallback
    }

    var secondRow: Int {
        // 升級時沿用原本的顯示間距，首次套用後兩排就各自保存。
        (try? load().secondRow) ?? current
    }

    var hoverDelayTenths: Int {
        guard let value = try? load().hoverDelayTenths, HoverDelay.range.contains(value)
        else { return HoverDelay.defaultTenths }
        return value
    }

    var hasMenuOverride: Bool {
        guard let backup = try? load() else { return false }
        return ownsMenuSetting(backup)
    }

    var canRestore: Bool {
        guard let backup = try? load() else { return false }
        return ownsMenuSetting(backup) || backup.canRestoreRow
    }

    private var localValue: CFPropertyList? {
        CFPreferencesCopyValue(Self.key, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }

    private func ownsMenuSetting(_ backup: Backup) -> Bool {
        guard let applied = backup.applied else { return false }
        return (localValue as? NSNumber) == NSNumber(value: applied)
    }

    private func load() throws -> Backup {
        guard FileManager.default.fileExists(atPath: file.path) else { return Backup() }
        let backup = try PropertyListDecoder().decode(Backup.self, from: Data(contentsOf: file))
        guard backup.applied != nil || backup.secondRow != nil || backup.hoverDelayTenths != nil
        else { throw Failure.writeFailed }
        return backup
    }

    func apply(_ points: Int, row: Int? = nil, hoverDelayTenths: Int? = nil) throws {
        let initial = current
        var backup = try load()
        let oldRow = backup.secondRow ?? initial
        let newRow = row ?? oldRow
        guard points == initial || IconSpacing.range.contains(points),
            newRow == oldRow || IconSpacing.range.contains(newRow)
        else { throw Failure.writeFailed }
        let spacingChanged = points != initial || newRow != oldRow
        if let hoverDelayTenths {
            guard HoverDelay.range.contains(hoverDelayTenths) else { throw Failure.writeFailed }
            if hoverDelayTenths != (backup.hoverDelayTenths ?? HoverDelay.defaultTenths) {
                backup.hoverDelayTenths = hoverDelayTenths
                // 只改停留時間時，保留原本的間距備份和第二排跟隨上排的行為。
                if !spacingChanged { return try save(backup) }
            }
        }
        guard spacingChanged else { return }

        let oldValue = localValue
        if !ownsMenuSetting(backup) {
            // 其他工具改過選單列時，不再套用已經過期的還原值。
            backup.previous = nil
            backup.applied = nil
        }
        if points != initial {
            if backup.applied == nil {
                backup.previous = try oldValue.map {
                    try PropertyListSerialization.data(fromPropertyList: $0, format: .binary, options: 0)
                }
            }
            backup.applied = points
        }
        backup.originalSecondRow = backup.originalSecondRow ?? oldRow
        backup.secondRow = newRow

        // 先確認備份可以寫入，才更動系統。只調第二排時，完全不寫入系統設定。
        let oldBackup = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
        try save(backup)
        if points != initial && !write(NSNumber(value: points)) {
            if write(oldValue) {
                if let oldBackup {
                    try oldBackup.write(to: file, options: .atomic)
                } else {
                    try FileManager.default.removeItem(at: file)
                }
            }
            throw Failure.writeFailed
        }
    }

    func restore() throws {
        let backup = try load()
        let restoreMenu = ownsMenuSetting(backup)
        guard restoreMenu || backup.canRestoreRow else { throw Failure.changedElsewhere }
        let oldValue = localValue
        if restoreMenu {
            let previous = try backup.previous.map {
                try PropertyListSerialization.propertyList(from: $0, format: nil) as CFPropertyList
            }
            guard write(previous) else {
                _ = write(oldValue)
                throw Failure.writeFailed
            }
        }

        do {
            if let row = backup.originalSecondRow, row != current {
                try save(Backup(secondRow: row, originalSecondRow: row, hoverDelayTenths: backup.hoverDelayTenths))
            } else if let delay = backup.hoverDelayTenths {
                try save(Backup(hoverDelayTenths: delay))
            } else {
                try FileManager.default.removeItem(at: file)
            }
        } catch {
            if restoreMenu { _ = write(oldValue) }
            throw error
        }
    }

    private func save(_ backup: Backup) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(backup).write(to: file, options: .atomic)
    }

    private func write(_ value: CFPropertyList?) -> Bool {
        CFPreferencesSetValue(Self.key, value, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        else { return false }
        switch (localValue, value) {
        case (nil, nil): return true
        case (let saved?, let proposed?): return CFEqual(saved, proposed)
        default: return false
        }
    }
}

@MainActor @Observable
final class SpacingSettings {
    private let store: SpacingStore
    private(set) var current: Int
    private(set) var rowCurrent: Int
    private(set) var delayCurrent: Int
    private(set) var canRestore: Bool
    private(set) var hasMenuOverride: Bool
    var menuSelection: Int
    var rowSelection: Int
    var delaySelection: Int
    private(set) var menuWasSaved = false
    var error: LocalizedStringResource?
    var hasChanges: Bool {
        current != menuSelection || rowCurrent != rowSelection || delayCurrent != delaySelection
    }

    init(store: SpacingStore = SpacingStore()) {
        self.store = store
        let menu = store.current
        let row = store.secondRow
        let delay = store.hoverDelayTenths
        current = menu
        rowCurrent = row
        delayCurrent = delay
        menuSelection = menu
        rowSelection = row
        delaySelection = delay
        canRestore = store.canRestore
        hasMenuOverride = store.hasMenuOverride
    }

    func reload() {
        current = store.current
        rowCurrent = store.secondRow
        delayCurrent = store.hoverDelayTenths
        menuSelection = current
        rowSelection = rowCurrent
        delaySelection = delayCurrent
        canRestore = store.canRestore
        hasMenuOverride = store.hasMenuOverride
        error = nil
        menuWasSaved = false
    }

    @discardableResult
    func apply() -> Bool {
        guard hasChanges else { return true }
        return update { try store.apply(menuSelection, row: rowSelection, hoverDelayTenths: delaySelection) }
    }

    func restore() {
        _ = update { try store.restore() }
    }

    private func update(_ operation: () throws -> Void) -> Bool {
        do {
            guard store.current == current, store.secondRow == rowCurrent, store.hoverDelayTenths == delayCurrent
            else {
                throw SpacingStore.Failure.changedElsewhere
            }
            let previousMenu = current
            try operation()
            reload()
            menuWasSaved = previousMenu != current
            return true
        } catch SpacingStore.Failure.changedElsewhere {
            reload()
            error = "設定已變更。已重新讀取，請再選一次。"
        } catch {
            reload()
            self.error = "無法儲存設定，請再試一次。"
        }
        return false
    }
}
