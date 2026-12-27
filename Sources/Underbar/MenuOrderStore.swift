import AppKit
import UniformTypeIdentifiers

/// macOS 的圖示順序表。讀不到或格式不符時回傳 nil，不猜內容。
struct MenuOrderTable {
    static let name = "TrailingItemPreferredPositions"
    static let file = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: "Library/Group Containers/com.apple.MenuBar/Library/Preferences/com.apple.MenuBar.plist")

    let read: () -> [String: Double]?
    /// 只讀磁碟上的檔案，略過不是數字的項目，所以不能用來改寫。
    /// `read` 會先同步，也會送出這個程式先前沒寫成功的變更。
    var saved: () -> [String: Double]? = { nil }
    /// 回傳系統是否接受。接受之後仍要重讀，才能確定內容。
    let write: ([String: Double]) -> Bool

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
                // 同步失敗時，拿到的可能是舊的內容。
                guard CFPreferencesSynchronize(domain, user, host),
                    let table = CFPreferencesCopyValue(key, domain, user, host) as? [String: Double],
                    !table.isEmpty, table.values.allSatisfy(\.isFinite)
                else { return nil }
                return table
            },
            saved: {
                let content = NSDictionary(contentsOf: file)?[name] as? [String: Any]
                let table = content?.compactMapValues { $0 as? Double }.filter(\.value.isFinite)
                return table?.isEmpty == false ? table : nil
            },
            write: { table in
                CFPreferencesSetValue(key, table as CFDictionary, domain, user, host)
                return CFPreferencesSynchronize(domain, user, host)
            })
    }
}

/// 保存改寫前後的順序表，還原時只動之後沒有再被移走的項目。
struct MenuOrderStore {
    enum Failure: Error {
        case refused
        /// 計算之後，順序表被其他程式改過。
        case changedElsewhere
    }

    private struct Change: Codable {
        let previous: Double
        let applied: Double
    }

    private struct State: Codable {
        var enabled = true
        var changes = [String: Change]()
        var keys = [RowKey]()
        var bookmark: Data?
        /// 改寫前後的整張表，用來認出圖示原本的左右。舊版的紀錄沒有。
        var before: [String: Double]?
        var after: [String: Double]?

        mutating func forget() {
            changes = [:]
            keys = []
            before = nil
            after = nil
        }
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
    var bookmark: Data? { (try? load())?.bookmark }

    /// 改寫過、還沒還原的圖示。沒有就是 nil。紀錄讀不出來時丟出錯誤，不當成沒有改過。
    func changedKeys() throws -> Set<RowKey>? {
        let state = try load()
        return state.changes.isEmpty ? nil : Set(state.keys)
    }

    func setEnabled(_ enabled: Bool) throws {
        try update { $0.enabled = enabled }
    }

    func setBookmark(_ bookmark: Data) throws {
        try update { $0.bookmark = bookmark }
    }

    /// 先存原值再改寫，寫入後重讀確認。`basis` 是計算時用的順序表，表已經不同就不寫。
    /// 系統沒有「內容未變才寫入」的介面，核對和寫入之間仍有極短的空窗。
    func apply(_ values: [String: Double], for keys: [RowKey], basis: [String: Double]) throws {
        let original = try load()
        var state = original
        for (entry, value) in values {
            guard let found = basis[entry] else { throw Failure.changedElsewhere }
            let owned = state.changes[entry].flatMap { $0.applied == found ? $0.previous : nil }
            state.changes[entry] = Change(previous: owned ?? found, applied: value)
        }
        state.keys = keys
        // 先前的改寫還在時，原本的次序是那時候的。
        state.before =
            original.changes.isEmpty
            ? basis : original.before ?? basis.merging(original.changes.mapValues(\.previous)) { $1 }
        state.after = basis.merging(values) { $1 }
        try save(state)
        // 還沒有寫入，紀錄就回到原本的樣子。這時表裡剛好有同一個數字，也不是 Underbar 寫的。
        guard let current = table.read() else {
            try save(original)
            throw Failure.refused
        }
        guard current == basis else {
            try save(original)
            throw Failure.changedElsewhere
        }
        guard write(values, over: current) else {
            try settle(keeping: original.changes)
            throw Failure.refused
        }
    }

    /// 回傳放不回去、維持目前位置的項目。已經不在順序表裡的不算。
    func restore() throws -> Set<String> {
        let state = try load()
        guard !state.changes.isEmpty else { return [] }
        for _ in 0..<3 {
            guard let current = table.read() else { throw Failure.refused }
            let plan = plan(for: state, in: current)
            // 計算之後表又變了，就重新計算。
            guard let latest = table.read() else { throw Failure.refused }
            guard latest == current else { continue }
            if !plan.values.isEmpty, !write(plan.values, over: current) {
                try keepUnrestored(plan, from: current)
            } else {
                try update { $0.forget() }
            }
            return plan.kept
        }
        throw Failure.changedElsewhere
    }

    /// 還原只寫入一部分時，留下其餘的紀錄，之後可以再試。數字和寫入前不同的，是其他程式改的，不再認領。
    private func keepUnrestored(_ plan: MenuOrderRestore.Plan, from current: [String: Double]) throws {
        guard let saved = table.read() else { throw Failure.refused }
        try update { state in
            for (entry, change) in state.changes {
                let isLeft = plan.values[entry].map { $0 != saved[entry] } ?? false
                let left = isLeft && saved[entry] == current[entry] ? saved[entry] : nil
                state.changes[entry] = left.map { Change(previous: change.previous, applied: $0) }
            }
            if state.before != nil { state.after = saved }
            if state.changes.isEmpty { state.forget() }
        }
        throw Failure.refused
    }

    private func plan(for state: State, in current: [String: Double]) -> MenuOrderRestore.Plan {
        if let before = state.before, let after = state.after {
            return MenuOrderRestore.plan(Set(state.changes.keys), before: before, after: after, current: current)
        }
        // 舊版的紀錄只有數字，數字變了就不知道原本在哪裡。
        let exact = state.changes.filter { current[$0.key] == $0.value.applied }
        return MenuOrderRestore.Plan(
            values: exact.mapValues(\.previous),
            kept: Set(state.changes.keys).subtracting(exact.keys).filter { current[$0] != nil })
    }

    private func write(_ values: [String: Double], over current: [String: Double]) -> Bool {
        guard table.write(current.merging(values) { $1 }), let saved = table.read() else { return false }
        return values.allSatisfy { saved[$0.key] == $0.value }
    }

    /// 寫入失敗之後使用。表裡仍是 Underbar 存下的數字，才算 Underbar 改的，其餘的紀錄都丟掉。
    /// 讀不到順序表就全部留著，之後還能還原。
    private func settle(keeping earlier: [String: Change] = [:]) throws {
        guard let current = table.read() else { return }
        try update { state in
            for (entry, change) in state.changes.merging(earlier, uniquingKeysWith: { new, _ in new }) {
                let candidates = [change, earlier[entry]].compactMap { $0 }
                state.changes[entry] = candidates.first { $0.applied == current[entry] }
            }
            if state.changes.isEmpty { state.forget() } else { state.after = current }
        }
    }

    private func load() throws -> State {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return State()
        }
        return try PropertyListDecoder().decode(State.self, from: data)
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
        // 內容包含 App 的識別碼，所以先寫入只有這個使用者讀得到的檔案，再換上去。
        let data = try PropertyListEncoder().encode(state)
        let draft = file.appendingPathExtension(UUID().uuidString)
        guard
            FileManager.default.createFile(
                atPath: draft.path, contents: data, attributes: [.posixPermissions: 0o600]),
            rename(draft.path, file.path) == 0
        else {
            try? FileManager.default.removeItem(at: draft)
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

/// 順序檔在 macOS 的受保護資料夾裡。使用者在檔案面板親自選取後，系統才允許 Underbar 讀寫這一個檔案。
@MainActor
enum MenuOrderAccess {
    private static var opened: URL?

    /// 啟用先前保存的授權。使用者沒有選過檔案就回傳 false，呼叫端不得讀寫順序檔，即使程式本來就有權限。
    static func activate(_ store: MenuOrderStore) -> Bool {
        if opened != nil { return true }
        guard let bookmark = store.bookmark else { return false }
        var stale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil,
                bookmarkDataIsStale: &stale), url.standardizedFileURL == MenuOrderTable.file.standardizedFileURL,
            url.startAccessingSecurityScopedResource()
        else { return false }
        opened = url
        if stale { remember(url, in: store) }
        return true
    }

    /// `once`：這次可以使用，但授權沒有存下來。
    enum Choice { case granted, once, cancelled, otherFile }

    static func request(_ store: MenuOrderStore, note: String = "") -> Choice {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.propertyList]
        panel.directoryURL = MenuOrderTable.file.deletingLastPathComponent()
        panel.message = String(localized: "請選取 com.apple.MenuBar.plist，再按「允許」。") + note
        panel.prompt = String(localized: "允許")
        guard panel.runModal() == .OK, let url = panel.url else { return .cancelled }
        guard url.standardizedFileURL == MenuOrderTable.file.standardizedFileURL else { return .otherFile }
        opened?.stopAccessingSecurityScopedResource()
        opened = url.startAccessingSecurityScopedResource() ? url : nil
        return remember(url, in: store) ? .granted : .once
    }

    @discardableResult
    static func remember(_ url: URL, in store: MenuOrderStore) -> Bool {
        do {
            try store.setBookmark(
                url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil))
            return true
        } catch {
            return false
        }
    }
}
