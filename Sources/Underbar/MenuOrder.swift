import Foundation

/// 計算選單列圖示的新順序。macOS 用一張「項目 → 數字」的表排列圖示，數字越小越靠右，由右往左排到放不下為止。
enum MenuOrder {
    private struct Placed {
        let entry: String
        let value: Double
        let width: CGFloat
        let place: Int
        let isOverflow: Bool
        let isAssigned: Bool
    }

    /// 時鐘和控制中心固定在最右側。
    static func canMove(_ key: RowKey) -> Bool {
        ![
            "system.com.apple.menuextra.clock", "system.com.apple.menuextra.controlcenter",
            "app.com.apple.controlcenter",
        ].contains(key.source)
    }

    /// 需要移走的圖示：指定到下排、卻仍在這個螢幕的上排。
    static func waiting(_ items: [StatusItem], assigned: Set<RowKey>) -> [StatusItem] {
        items.filter { item in
            guard !item.isOverflow, item.place != nil, let key = item.rowKey else { return false }
            return assigned.contains(key) && canMove(key)
        }
    }

    // MARK: - 對應

    /// 找出每個圖示在表中的項目。無法確定時不猜，那個圖示就留在原位。
    static func entries(_ items: [StatusItem], in table: [String: Double]) -> [UUID: String] {
        var result = [UUID: String]()
        var modules = [String: [String]]()
        for name in table.keys where name.hasPrefix("module:") {
            modules[name.dropFirst(7).lowercased(), default: []].append(name)
        }
        // 系統圖示收起後在輔助使用清單裡的次序不可靠，只用名稱對應，也不拿它判斷相鄰圖示。
        for item in items where item.place != nil {
            guard let source = item.rowKey?.source, source.hasPrefix("system."),
                let name = source.split(separator: ".").last?.lowercased(), let found = modules[name], found.count == 1
            else { continue }
            result[item.id] = found[0]
        }

        let apps = items.compactMap { item -> (id: UUID, place: Int, source: String)? in
            guard let place = item.place, let source = item.rowKey?.source, source.hasPrefix("app.") else {
                return nil
            }
            return (item.id, place, String(source.dropFirst(4)))
        }.sorted { $0.place > $1.place }
        var candidates = [String: [(name: String, value: Double)]]()
        for source in Set(apps.map(\.source)) {
            candidates[source] = table.filter { $0.key.hasPrefix("status:\(source)::") }
                .map { ($0.key, $0.value) }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }
        }

        var known = [Int: (name: String, value: Double)]()
        for (source, indices) in Dictionary(grouping: apps.indices, by: { apps[$0].source }) {
            guard let found = candidates[source], found.count == indices.count else { continue }
            for (index, entry) in zip(indices, found) { known[index] = entry }
        }
        // 同一個 App 的紀錄比圖示多時，用左右相鄰圖示的數字判斷。每確定一個，其餘的範圍就可能縮小。
        var progress = true
        while progress {
            progress = false
            for index in apps.indices where known[index] == nil {
                let lower = known.filter { $0.key < index }.map(\.value.value).max() ?? -.infinity
                let upper = known.filter { $0.key > index }.map(\.value.value).min() ?? .infinity
                let used = Set(known.values.map(\.name))
                let fitting = (candidates[apps[index].source] ?? []).filter {
                    $0.value >= lower && $0.value <= upper && !used.contains($0.name)
                }
                guard fitting.count == 1 else { continue }
                known[index] = fitting[0]
                progress = true
            }
        }
        for (index, entry) in known { result[apps[index].id] = entry.name }
        return result
    }

    // MARK: - 排列

    /// 回傳需要改寫的項目。由右到左是：未指定的上排、未指定的收起圖示、最寬的指定圖示、其餘指定圖示。
    /// 移走圖示後空出來的位置，macOS 會依順序補滿。先讓未指定的圖示補，再用最寬的擋在交界，指定的就不容易被補回來。
    static func changes(
        _ items: [StatusItem], assigned: Set<RowKey>, table: [String: Double]
    ) -> [String: Double] {
        guard !waiting(items, assigned: assigned).isEmpty else { return [:] }
        let names = entries(items, in: table)
        let placed = items.compactMap { item -> Placed? in
            guard let entry = names[item.id], let value = table[entry], let place = item.place, let key = item.rowKey
            else { return nil }
            return Placed(
                entry: entry, value: value, width: item.width, place: place, isOverflow: item.isOverflow,
                isAssigned: assigned.contains(key) && canMove(key))
        }.sorted { ($0.value, -$0.place) < ($1.value, -$1.place) }

        let hidden = placed.filter(\.isOverflow)
        let moving = placed.filter { !$0.isOverflow && $0.isAssigned }
        guard let first = hidden.first?.value, let last = hidden.last?.value, !moving.isEmpty else { return [:] }

        var picked = moving + hidden.filter(\.isAssigned)
        // 一樣寬時選原本就收起的，少改一個數字。
        if let widest = picked.indices.max(by: {
            (picked[$0].width, picked[$0].isOverflow ? 1 : 0) < (picked[$1].width, picked[$1].isOverflow ? 1 : 0)
        }) {
            picked.insert(picked.remove(at: widest), at: 0)
        }
        let sequence = hidden.filter { !$0.isAssigned } + picked

        // 指定了、卻對不到紀錄的收起圖示動不了。交界要在它右邊，否則它會跟著空位跑進上排。
        let uncertain = items.filter { item in
            guard item.isOverflow, names[item.id] == nil, let key = item.rowKey, key.source.hasPrefix("app.")
            else { return false }
            return assigned.contains(key)
        }.compactMap(\.place).max()

        let own = Set(sequence.map(\.entry))
        let others = table.filter { !own.contains($0.key) }.values
        let hiddenFront = hidden.filter { !$0.entry.hasPrefix("module:") }.map(\.place).max() ?? 0
        let floor: Double?
        if let uncertain, uncertain > hiddenFront {
            // 連最右邊的收起圖示都在它左邊，就緊接在上排之後。
            floor = placed.filter { !$0.isOverflow }.map(\.value).max()
        } else {
            let top = placed.filter { !$0.isOverflow && !$0.isAssigned }.map(\.value).max()
            floor = [others.filter { $0 < first }.max(), top].compactMap { $0 }.max()
        }
        // 不排到收起圖示後面的項目之後。macOS 只列出一定數量的圖示，排在最後的會整個消失。
        let ceiling = others.filter { $0 > last }.min()

        let values = sequence.map(\.value)
        let boundary = sequence.count - picked.count
        let kept = longestIncreasing(values) { index in
            let settled = index > boundary || uncertain.map { sequence[index].place > $0 } ?? true
            return settled && (floor.map { values[index] > $0 } ?? true)
                && (ceiling.map { values[index] < $0 } ?? true)
        }
        var result = values
        var start = 0
        while start < values.count {
            guard !kept.contains(start) else {
                start += 1
                continue
            }
            let end = (start..<values.count).first(where: kept.contains) ?? values.count
            let count = Double(end - start)
            let next = end < values.count ? values[end] : ceiling
            let lower = start > 0 ? result[start - 1] : floor ?? (next ?? first) - count - 1
            // 緊接在右邊鄰居之後，不越過表中的下一個項目。越過了，對不到圖示的項目就會被擠進上排。
            let upper = (others.filter { $0 > lower } + [next].compactMap { $0 }).min()
            let step = ((upper ?? lower + count + 1) - lower) / (count + 1)
            for index in start..<end { result[index] = lower + step * Double(index - start + 1) }
            start = end
        }
        // 空隙小到分不出先後，或表和畫面不一致時，什麼都不改。
        guard zip(result, result.dropFirst()).allSatisfy({ $0 < $1 }),
            result.allSatisfy(\.isFinite), floor.map({ $0 < result[0] }) ?? true,
            ceiling.map({ result[result.count - 1] < $0 }) ?? true
        else { return [:] }
        return sequence.indices.reduce(into: [:]) { changes, index in
            if result[index] != values[index] { changes[sequence[index].entry] = result[index] }
        }
    }

    /// 最長的遞增子序列。這些圖示已經符合新順序，數字不必改。
    private static func longestIncreasing(_ values: [Double], where usable: (Int) -> Bool) -> Set<Int> {
        var length = [Int](repeating: 0, count: values.count)
        var previous = [Int?](repeating: nil, count: values.count)
        for index in values.indices where usable(index) {
            length[index] = 1
            for earlier in 0..<index
            where length[earlier] > 0 && values[earlier] < values[index] && length[earlier] + 1 > length[index] {
                length[index] = length[earlier] + 1
                previous[index] = earlier
            }
        }
        var result = Set<Int>()
        var cursor = values.indices.filter { length[$0] > 0 }.max { length[$0] < length[$1] }
        while let index = cursor {
            result.insert(index)
            cursor = previous[index]
        }
        return result
    }
}
