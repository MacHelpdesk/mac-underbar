import Foundation
import Observation

/// App 啟動時會讀取間距。只寫入目前使用者在這台 Mac 的值，保留跨裝置設定與點按範圍。
struct SpacingStore {
    static var key: CFString { "NSStatusItemSpacing" as CFString }
    static let fallback = 16

    private struct Backup: Codable {
        let previous: Data?
        let applied: Int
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

    var canRestore: Bool {
        guard let backup = try? load() else { return false }
        return (localValue as? NSNumber)?.intValue == backup.applied
    }

    private var localValue: CFPropertyList? {
        CFPreferencesCopyValue(Self.key, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }

    private func load() throws -> Backup {
        try PropertyListDecoder().decode(Backup.self, from: Data(contentsOf: file))
    }

    func apply(_ points: Int) throws {
        guard SpacingSettings.choices.contains(points) else { throw Failure.writeFailed }
        guard current != points else { return }
        let old = localValue
        let previous: Data?
        if canRestore {
            previous = try load().previous
        } else {
            previous = try old.map {
                try PropertyListSerialization.data(fromPropertyList: $0, format: .binary, options: 0)
            }
        }
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let oldBackup = try? Data(contentsOf: file)
        let data = try PropertyListEncoder().encode(Backup(previous: previous, applied: points))
        try data.write(to: file, options: .atomic)
        guard write(NSNumber(value: points)) else {
            if write(old) {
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
        guard (localValue as? NSNumber)?.intValue == backup.applied else { throw Failure.changedElsewhere }
        let previous = try backup.previous.map {
            try PropertyListSerialization.propertyList(from: $0, format: nil) as CFPropertyList
        }
        guard write(previous) else { throw Failure.writeFailed }
        try FileManager.default.removeItem(at: file)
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
    nonisolated static let choices = [0, 4, 8, 16]
    private let store: SpacingStore
    private(set) var current: Int
    private(set) var canRestore: Bool
    var selection: Int
    var error: LocalizedStringResource?
    var hasChanges: Bool { current != selection }

    init(store: SpacingStore = SpacingStore()) {
        self.store = store
        current = store.current
        selection = store.current
        canRestore = store.canRestore
    }

    func reload() {
        current = store.current
        selection = current
        canRestore = store.canRestore
        error = nil
    }

    @discardableResult
    func apply() -> Bool {
        guard hasChanges else { return true }
        return update {
            guard store.current == current else { throw SpacingStore.Failure.changedElsewhere }
            try store.apply(selection)
        }
    }

    func restore() {
        _ = update { try store.restore() }
    }

    private func update(_ operation: () throws -> Void) -> Bool {
        do {
            try operation()
            reload()
            return true
        } catch SpacingStore.Failure.changedElsewhere {
            reload()
            error = "其他 App 已調整間距。已重新讀取，請再選一次。"
        } catch {
            reload()
            self.error = "無法儲存間距，請檢查設定後再試一次。"
        }
        return false
    }
}
