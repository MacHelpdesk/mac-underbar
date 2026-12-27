import AppKit
import UniformTypeIdentifiers

/// macOS 的圖示順序表。讀不到或格式不符時回傳 nil，不猜內容。
struct MenuOrderTable {
    static let name = "TrailingItemPreferredPositions"
    static let file = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: "Library/Group Containers/com.apple.MenuBar/Library/Preferences/com.apple.MenuBar.plist")

    let read: () -> [String: Double]?
    let write: ([String: Double]) -> Void

    static var system: MenuOrderTable { preferences(at: file) }

    /// 經由 CFPreferences 讀寫，選單列才會收到變更。直接改檔案會被系統的快取蓋掉。
    /// 指定使用者與主機，寫入後才會立刻讀到新值。
    static func preferences(at file: URL) -> MenuOrderTable {
        let domain = file.deletingPathExtension().path as CFString
        let key = name as CFString
        let user = kCFPreferencesCurrentUser
        let host = kCFPreferencesAnyHost
        return MenuOrderTable(
            read: {
                CFPreferencesSynchronize(domain, user, host)
                guard let table = CFPreferencesCopyValue(key, domain, user, host) as? [String: Double],
                    !table.isEmpty, table.values.allSatisfy(\.isFinite)
                else { return nil }
                return table
            },
            write: { table in
                CFPreferencesSetValue(key, table as CFDictionary, domain, user, host)
                CFPreferencesSynchronize(domain, user, host)
            })
    }
}

/// 保存改寫前後的數字，還原時只動仍等於 Underbar 寫入值的項目。
struct MenuOrderStore {
    enum Failure: Error { case refused }

    private struct Change: Codable {
        let previous: Double
        let applied: Double
    }

    private struct State: Codable {
        var enabled = true
        var changes = [String: Change]()
        var keys = [RowKey]()
        var bookmark: Data?
    }

    let table: MenuOrderTable
    let file: URL

    init(table: MenuOrderTable = .system, file: URL? = nil) {
        self.table = table
        self.file =
            file
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".config/mac-second-row/menu-order.plist")
    }

    var enabled: Bool { (try? load())?.enabled ?? true }
    var hasChanges: Bool { (try? load())?.changes.isEmpty == false }
    var keys: [RowKey] { (try? load())?.keys ?? [] }
    var bookmark: Data? { (try? load())?.bookmark }

    func setEnabled(_ enabled: Bool) throws {
        try update { $0.enabled = enabled }
    }

    func setBookmark(_ bookmark: Data) throws {
        try update { $0.bookmark = bookmark }
    }

    /// 先存原值再改寫。寫入後重讀，沒有生效就視為 macOS 拒絕。
    func apply(_ values: [String: Double], for keys: [RowKey]) throws {
        var state = try load()
        guard let current = table.read(), values.keys.allSatisfy({ current[$0] != nil }) else {
            throw Failure.refused
        }
        for (entry, value) in values {
            guard let found = current[entry] else { continue }
            let owned = state.changes[entry].flatMap { $0.applied == found ? $0.previous : nil }
            state.changes[entry] = Change(previous: owned ?? found, applied: value)
        }
        state.keys = keys
        try save(state)
        guard write(values, over: current) else {
            // 沒有寫進去的項目，現值不等於記錄的新值，之後也不會被當成 Underbar 改的。
            try update {
                $0.changes = [:]
                $0.keys = []
            }
            throw Failure.refused
        }
    }

    func restore() throws {
        let state = try load()
        guard !state.changes.isEmpty else { return }
        guard let current = table.read() else { throw Failure.refused }
        let owned = state.changes.filter { current[$0.key] == $0.value.applied }.mapValues(\.previous)
        guard owned.isEmpty || write(owned, over: current) else { throw Failure.refused }
        try update {
            $0.changes = [:]
            $0.keys = []
        }
    }

    private func write(_ values: [String: Double], over current: [String: Double]) -> Bool {
        table.write(current.merging(values) { $1 })
        guard let saved = table.read() else { return false }
        return values.allSatisfy { saved[$0.key] == $0.value }
    }

    private func load() throws -> State {
        guard FileManager.default.fileExists(atPath: file.path) else { return State() }
        return try PropertyListDecoder().decode(State.self, from: Data(contentsOf: file))
    }

    private func update(_ change: (inout State) -> Void) throws {
        var state = try load()
        change(&state)
        try save(state)
    }

    private func save(_ state: State) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(state).write(to: file, options: .atomic)
    }
}

/// 順序檔在 macOS 的受保護資料夾裡。使用者在檔案面板親自選取後，系統才允許 Underbar 讀寫這一個檔案。
@MainActor
enum MenuOrderAccess {
    private static var opened: URL?

    /// 啟用先前保存的授權。沒有授權時不碰那個檔案，也不跳出提示。
    static func activate(_ store: MenuOrderStore) {
        guard opened == nil, let bookmark = store.bookmark else { return }
        var stale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil,
                bookmarkDataIsStale: &stale), url.standardizedFileURL == MenuOrderTable.file.standardizedFileURL,
            url.startAccessingSecurityScopedResource()
        else { return }
        opened = url
        if stale { remember(url, in: store) }
    }

    enum Choice { case granted, cancelled, otherFile }

    static func request(_ store: MenuOrderStore) -> Choice {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.propertyList]
        panel.directoryURL = MenuOrderTable.file.deletingLastPathComponent()
        panel.message = String(localized: "請選取 com.apple.MenuBar.plist，再按「允許」。")
        panel.prompt = String(localized: "允許")
        guard panel.runModal() == .OK, let url = panel.url else { return .cancelled }
        guard url.standardizedFileURL == MenuOrderTable.file.standardizedFileURL else { return .otherFile }
        opened?.stopAccessingSecurityScopedResource()
        opened = url.startAccessingSecurityScopedResource() ? url : nil
        remember(url, in: store)
        return .granted
    }

    private static func remember(_ url: URL, in store: MenuOrderStore) {
        guard
            let bookmark = try? url.bookmarkData(
                options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        try? store.setBookmark(bookmark)
    }
}
