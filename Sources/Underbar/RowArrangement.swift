import Foundation

/// 同一個 App 可以有數個項目。數量不符時先保留原設定，不把捷徑指向其他按鈕。
struct RowKey: Hashable, Codable, Sendable {
    let source: String
    let number: Int
    let total: Int

    init(source: String, number: Int = 1, total: Int = 1) {
        self.source = source
        self.number = number
        self.total = total
    }

    var valid: Bool {
        !source.isEmpty && source.count <= 512 && !source.contains("/")
            && number > 0 && number <= total && total <= 1024
    }

    var ordinal: Int? { total > 1 ? number : nil }
}

struct RowArrangement: Equatable, Codable, Sendable {
    enum Mode: String, Codable { case overflow, selection }
    var mode: Mode = .overflow
    private(set) var keys: [RowKey] = []

    var usesSelection: Bool { mode == .selection }

    /// 輸入已合併的清單，只扣除當前狀態列顯示的按鈕。其他螢幕的顯示狀態不影響下排。
    func partition(_ items: [StatusItem]) -> DisplayItems {
        let top = items.filter { !$0.isOverflow }
        let hidden = items.filter(\.isOverflow)
        guard usesSelection else { return DisplayItems(top: top, left: [], bottom: hidden) }
        var matches = [RowKey: StatusItem]()
        var duplicates = Set<RowKey>()
        for item in items {
            guard let key = item.rowKey else { continue }
            if matches.updateValue(item, forKey: key) != nil { duplicates.insert(key) }
        }
        let bottom = keys.compactMap { key -> StatusItem? in
            guard !duplicates.contains(key), let item = matches[key], item.isOverflow else { return nil }
            return item
        }
        let assigned = Set(bottom.map(\.id))
        return DisplayItems(top: top, left: hidden.filter { !assigned.contains($0.id) }, bottom: bottom)
    }

    func resolve(_ items: [StatusItem]) -> [StatusItem] { partition(items).bottom }

    mutating func place(_ key: RowKey, before destination: RowKey? = nil) {
        guard key.valid, destination != key else { return }
        mode = .selection
        keys.removeAll { $0 == key }
        let index = destination.flatMap { keys.firstIndex(of: $0) } ?? keys.endIndex
        keys.insert(key, at: index)
    }

    /// 插入點採用拖曳前的位置，先扣除左側已選取的項目，避免向右拖曳時偏移。
    mutating func place(_ group: [RowKey], at position: Int) {
        var moved = Set<RowKey>()
        let unique = group.filter { $0.valid && moved.insert($0).inserted }
        guard !unique.isEmpty else { return }
        let index = keys.prefix(max(0, position)).filter { !moved.contains($0) }.count
        keys.removeAll(where: moved.contains)
        keys.insert(contentsOf: unique, at: index)
        mode = .selection
    }

    mutating func add(_ group: [RowKey]) {
        var seen = Set(keys)
        let additions = group.filter { $0.valid && seen.insert($0).inserted }
        guard !group.isEmpty else { return }
        keys.append(contentsOf: additions)
        mode = .selection
    }

    mutating func removeAll(_ selected: Set<RowKey>) {
        keys.removeAll(where: selected.contains)
    }

    mutating func step(_ selected: Set<RowKey>, by direction: Int) {
        guard keys.count > 1, direction == -1 || direction == 1 else { return }
        let order = direction < 0 ? Array(keys.indices.dropFirst()) : Array(keys.indices.dropLast().reversed())
        for index in order where selected.contains(keys[index]) && !selected.contains(keys[index + direction]) {
            keys.swapAt(index, index + direction)
        }
    }

    mutating func remove(_ key: RowKey) {
        keys.removeAll { $0 == key }
    }

    mutating func step(_ key: RowKey, by direction: Int) {
        guard let index = keys.firstIndex(of: key), direction == -1 || direction == 1,
            keys.indices.contains(index + direction)
        else { return }
        keys.swapAt(index, index + direction)
    }

    var valid: Bool {
        keys.count <= 1024 && keys.allSatisfy(\.valid) && Set(keys).count == keys.count
    }
}

struct DisplayItems: Sendable {
    let top: [StatusItem]
    let left: [StatusItem]
    let bottom: [StatusItem]
}

/// 和間距備份各自儲存。只寫入選取的識別碼與順序，不儲存圖像、視窗標題或選單內容。
struct ArrangementStore {
    enum Failure: Error { case invalid, changedElsewhere }
    let file: URL

    init(file: URL? = nil) {
        self.file =
            file
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".config/mac-second-row/arrangement.plist")
    }

    func load() throws -> RowArrangement {
        guard FileManager.default.fileExists(atPath: file.path) else { return RowArrangement() }
        let value = try PropertyListDecoder().decode(RowArrangement.self, from: Data(contentsOf: file))
        guard value.valid else { throw Failure.invalid }
        return value
    }

    func save(_ value: RowArrangement, replacing previous: RowArrangement) throws {
        guard value.valid else { throw Failure.invalid }
        guard try load() == previous else { throw Failure.changedElsewhere }
        guard value != previous else { return }
        let manager = FileManager.default
        if value == RowArrangement() {
            try manager.removeItem(at: file)
            return
        }
        try manager.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try PropertyListEncoder().encode(value).write(to: file, options: .atomic)
    }
}
