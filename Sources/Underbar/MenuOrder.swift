import Foundation

/// 計算選單列圖示的新順序。macOS 用一張「項目 → 數字」的表排列圖示，數字越小越靠右，由右往左排到放不下為止。
enum MenuOrder {
    private struct Placed {
        let entry: String
        let value: Double
        let width: CGFloat
        let place: Int
        let source: String
        let isOverflow: Bool
        /// 要放在交界後面的圖示：指定到下排的，以及必須跟在它們後面的同一個 App 的圖示。
        let isPicked: Bool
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
        match(items, in: table).entries
    }

    /// `ranges` 是對不到的圖示，數字可能落在哪裡。完全沒有線索的不列。
    private static func match(
        _ items: [StatusItem], in table: [String: Double]
    ) -> (entries: [UUID: String], ranges: [UUID: ClosedRange<Double>]) {
        var result = [UUID: String]()
        var modules = [String: [String]]()
        for name in table.keys where name.hasPrefix("module:") {
            modules[name.dropFirst(7).lowercased(), default: []].append(name)
        }
        // 系統圖示收起後在輔助使用清單裡的次序不可靠，只用名稱對應，也不拿它判斷相鄰圖示。
        for item in items where item.place != nil {
            guard let source = item.rowKey?.source, source.hasPrefix("system."),
                let name = source.split(separator: ".").last?.lowercased(), let found = modules[name],
                found.count == 1
            else { continue }
            result[item.id] = found[0]
        }

        // 由右到左排好。上排用畫面上的位置，收起的圖示用清單裡的次序。
        let row =
            rightToLeft(items.filter { !$0.isOverflow })
            + collapsed(items).filter { $0.appSource != nil }
        var candidates = [String: [(name: String, value: Double)]]()
        for source in Set(row.compactMap(\.appSource)) {
            candidates[source] = table.filter { $0.key.hasPrefix("status:\(source)::") }
                .map { ($0.key, $0.value) }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }
        }

        var known = [Int: (name: String, value: Double)]()
        for index in row.indices {
            if let name = result[row[index].id], let value = table[name] { known[index] = (name, value) }
        }
        // 同一個 App 的圖示要全部列在這個螢幕，才知道哪一筆紀錄是哪一個的。
        func isComplete(_ indices: [Int]) -> Bool { row[indices[0]].rowKey?.total == indices.count }
        var open = Set<Int>()
        for (source, indices) in Dictionary(
            grouping: row.indices.filter { row[$0].appSource != nil },
            by: {
                row[$0].appSource ?? ""
            })
        {
            // 紀錄比圖示少，就不知道少的是哪一個圖示的。
            guard let found = candidates[source], found.count >= indices.count, isComplete(indices) else {
                continue
            }
            if found.count == indices.count, Set(found.map(\.value)).count == found.count {
                for (index, entry) in zip(indices, found) { known[index] = entry }
            } else {
                open.formUnion(indices)
            }
        }
        // 紀錄比圖示多，或數字相同時，用左右相鄰圖示的數字判斷。每確定一個，其餘的範圍就可能縮小。
        func limits(_ index: Int) -> (lower: Double, upper: Double) {
            (
                known.filter { $0.key < index }.map(\.value.value).max() ?? -.infinity,
                known.filter { $0.key > index }.map(\.value.value).min() ?? .infinity
            )
        }
        func fitting(_ index: Int) -> [(name: String, value: Double)] {
            let (lower, upper) = limits(index)
            let used = Set(known.values.map(\.name))
            return (candidates[row[index].appSource ?? ""] ?? []).filter {
                $0.value >= lower && $0.value <= upper && !used.contains($0.name)
            }
        }
        var progress = true
        while progress {
            progress = false
            for index in open.sorted() {
                let options = fitting(index)
                // 只有一筆合用，而且同一個 App 的其他圖示都用不到它，才算確定。
                guard options.count == 1,
                    !open.contains(where: { other in
                        other != index && row[other].appSource == row[index].appSource
                            && fitting(other).contains { $0.name == options[0].name }
                    })
                else { continue }
                known[index] = options[0]
                open.remove(index)
                progress = true
            }
        }
        for (index, entry) in known { result[row[index].id] = entry.name }
        // 只對到一部分時，移動它們會越過其餘的同伴，所以整個 App 都不動。
        let partial = Set(row.indices.filter { known[$0] == nil }.compactMap { row[$0].appSource })

        let used = Set(result.values)
        let spare = table.filter { $0.key.hasPrefix("module:") && !used.contains($0.key) }.values
        var ranges = [UUID: ClosedRange<Double>]()
        for index in row.indices where known[index] == nil {
            let (lower, upper) = limits(index)
            let isSystem = row[index].appSource == nil
            let found = isSystem ? spare.filter { $0 >= lower && $0 <= upper } : fitting(index).map(\.value)
            // App 的紀錄不夠時，這個圖示可能沒有紀錄，只知道它在左右鄰居之間。
            if isSystem || open.contains(index), let first = found.min(), let last = found.max() {
                ranges[row[index].id] = first...last
            } else {
                ranges[row[index].id] = min(lower, upper)...max(lower, upper)
            }
        }
        // 收起的系統圖示次序不可靠，沒對到的系統項目都有可能。
        if let first = spare.min(), let last = spare.max() {
            for item in collapsed(items) where item.appSource == nil && result[item.id] == nil {
                ranges[item.id] = first...last
            }
        }
        for (index, entry) in known where row[index].appSource.map(partial.contains) ?? false {
            result[row[index].id] = nil
            ranges[row[index].id] = entry.value...entry.value
        }
        return (result, ranges)
    }

    /// 收起的圖示疊在一起，畫面上的位置沒有意義。
    private static func collapsed(_ items: [StatusItem]) -> [StatusItem] {
        items.filter { $0.isOverflow && $0.place != nil }.sorted { ($0.place ?? 0) > ($1.place ?? 0) }
    }

    private static func rightToLeft(_ items: [StatusItem]) -> [StatusItem] {
        items.filter { $0.place != nil }.sorted { ($0.nativeX, $0.place ?? 0) > ($1.nativeX, $1.place ?? 0) }
    }

    /// 一般 App 的圖示由右到左的次序。順序表有沒有生效，看這個次序有沒有變。
    static func sequence(_ items: [StatusItem]) -> [RowKey] {
        (rightToLeft(items.filter { !$0.isOverflow }) + collapsed(items)).filter { $0.appSource != nil }
            .compactMap(\.rowKey)
    }

    /// 選單列上有幾個圖示的次序和順序表不同。`known` 是寫入前就對好項目的圖示。
    /// 只能依 App 核對，同一個 App 的多個圖示之間不分辨。清單會增減，只比較前後都有的 App。
    static func outOfPlace(_ items: [StatusItem], known: [String: String], in table: [String: Double]) -> Int {
        let expected = known.filter { table[$0.key] != nil }
            .sorted { (table[$0.key] ?? 0, $0.key) < (table[$1.key] ?? 0, $1.key) }.map(\.value)
        let actual = sequence(items).map(\.source)
        func counts(_ sources: [String]) -> [String: Int] { Dictionary(grouping: sources) { $0 }.mapValues(\.count) }
        let (wanted, found) = (counts(expected), counts(actual))
        func numbered(_ sources: [String]) -> [String] {
            var seen = [String: Int]()
            return sources.filter { wanted[$0] == found[$0] }.map { source in
                seen[source, default: 0] += 1
                return "\(source) \(seen[source] ?? 0)"
            }
        }
        let rank = Dictionary(uniqueKeysWithValues: numbered(actual).enumerated().map { ($1, Double($0)) })
        let order = numbered(expected).compactMap { rank[$0] }
        return order.count - Sequences.longestIncreasing(order).count
    }

    /// 對得到項目的 App 圖示：項目 → 來源。
    static func known(_ items: [StatusItem], in table: [String: Double]) -> [String: String] {
        let names = entries(items, in: table)
        return items.reduce(into: [:]) { result, item in
            if item.appSource != nil, let name = names[item.id] { result[name] = item.rowKey?.source }
        }
    }

    // MARK: - 排列

    /// 回傳需要改寫的項目。由右到左是：未指定的上排、未指定的收起圖示、最寬的指定圖示、其餘指定圖示。
    /// 移走圖示後空出來的位置，macOS 會依順序補滿。先讓未指定的圖示補，再用最寬的擋在交界，指定的就不容易被補回來。
    static func changes(
        _ items: [StatusItem], assigned: Set<RowKey>, table: [String: Double]
    ) -> [String: Double] {
        let topItems = rightToLeft(items.filter { !$0.isOverflow })
        let hiddenItems = collapsed(items)
        guard !hiddenItems.isEmpty, !waiting(items, assigned: assigned).isEmpty else { return [:] }
        let (names, ranges) = match(items, in: table)
        let picked = pickedIcons(top: topItems, hidden: hiddenItems, assigned)
        let placed = items.compactMap { item -> Placed? in
            guard let entry = names[item.id], let value = table[entry], let place = item.place,
                let key = item.rowKey, canMove(key)
            else { return nil }
            return Placed(
                entry: entry, value: value, width: item.width, place: place, source: key.source,
                isOverflow: item.isOverflow, isPicked: picked.contains(item.id))
        }.sorted { ($0.value, -$0.place) < ($1.value, -$1.place) }

        let hidden = placed.filter(\.isOverflow)
        let moving = placed.filter { !$0.isOverflow && $0.isPicked }
        guard !moving.isEmpty, let topEnd = placed.filter({ !$0.isOverflow }).map(\.value).max()
        else { return [:] }
        let sequence = hidden.filter { !$0.isPicked } + boundaryFirst(moving + hidden.filter(\.isPicked))
        let boundary = hidden.filter { !$0.isPicked }.count

        let own = Set(sequence.map(\.entry))
        let others = table.filter { !own.contains($0.key) }.values
        // 留在上排的都要在交界右邊。對不到紀錄的，用它可能的最大數字。
        let stays = topItems.filter { !picked.contains($0.id) }.compactMap { item in
            names[item.id].flatMap { table[$0] } ?? ranges[item.id]?.upperBound
        }
        // 要放在交界後面、卻對不到紀錄的收起圖示動不了。交界要在它右邊，否則它會跟著空位跑進上排。
        let stuck = hiddenItems.filter { picked.contains($0.id) && names[$0.id] == nil }
        // 沒有線索的，就緊接在上排之後。
        let stayEnd = stays.max() ?? -.infinity
        let limit =
            stuck.map { ranges[$0.id]?.lowerBound ?? others.filter { $0 > stayEnd }.min() ?? .infinity }
            .min() ?? .infinity
        // 跳過收起圖示右邊的項目，它們可能是對不到紀錄的圖示，先讓它們補空位。
        let first = hidden.first?.value ?? topEnd
        let floor = max(stayEnd, others.filter { $0 <= first && $0 < limit }.max() ?? -.infinity)
        // 範圍重疊時，不能確定交界在哪裡，就不動。
        guard floor < limit else { return [:] }
        // 不排到收起圖示後面的項目之後。macOS 只列出一定數量的圖示，排在最後的會整個消失。
        let last = hidden.last?.value ?? topEnd
        let ceiling = others.filter { $0 > last }.min()

        let values = sequence.map(\.value)
        // 這些圖示已經符合新順序，數字不必改。
        let kept = Sequences.longestIncreasing(
            values,
            where: { index in
                values[index] > floor && (index > boundary || values[index] < limit)
                    && (ceiling.map { values[index] < $0 } ?? true)
            })
        guard
            let result = filled(
                values, keeping: kept, others: Array(others) + (limit.isFinite ? [limit] : []),
                floor: floor.isFinite ? floor : nil, ceiling: ceiling)
        else { return [:] }
        return sequence.indices.reduce(into: [:]) { changes, index in
            if result[index] != values[index] { changes[sequence[index].entry] = result[index] }
        }
    }

    /// 下排靠左右次序分辨同一個 App 的多個圖示，所以它們之間的次序不能改變，否則下排會指到另一個。
    /// 左邊還有未指定的同伴時，上排的圖示不移動。收起的同伴則一起放在交界後面。
    private static func pickedIcons(
        top: [StatusItem], hidden: [StatusItem], _ assigned: Set<RowKey>
    ) -> Set<UUID> {
        func isAssigned(_ item: StatusItem) -> Bool {
            item.rowKey.map { assigned.contains($0) && canMove($0) } ?? false
        }
        var result = Set<UUID>()
        var sources = Set<String>()
        for (index, item) in top.enumerated() where isAssigned(item) {
            guard let source = item.rowKey?.source,
                !top.dropFirst(index + 1).contains(where: { $0.rowKey?.source == source && !isAssigned($0) })
            else { continue }
            result.insert(item.id)
            sources.insert(source)
        }
        sources.formUnion(hidden.filter(isAssigned).compactMap { $0.rowKey?.source })
        for item in hidden {
            guard let source = item.rowKey?.source, sources.contains(source) else { continue }
            result.insert(item.id)
        }
        return result
    }

    /// 最寬的放在最前面。右邊有同一個 App 的圖示時不能越過它，就換下一個最寬的。
    private static func boundaryFirst(_ icons: [Placed]) -> [Placed] {
        let free = icons.indices.filter { index in
            !icons[..<index].contains { $0.source == icons[index].source }
        }
        // 一樣寬時選原本就收起的，少改一個數字。
        guard
            let widest = free.max(by: {
                (icons[$0].width, icons[$0].isOverflow ? 1 : 0) < (icons[$1].width, icons[$1].isOverflow ? 1 : 0)
            })
        else { return icons }
        return [icons[widest]] + icons[..<widest] + icons[(widest + 1)...]
    }

    /// 把沒有保留的位置填進空隙。空隙放不下時回傳 nil。
    private static func filled(
        _ values: [Double], keeping kept: Set<Int>, others: [Double], floor: Double?, ceiling: Double?
    ) -> [Double]? {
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
            // 右邊沒有任何界線時，從所有項目的右邊開始。
            let rightmost = (others + [next, values[start]].compactMap { $0 }).min() ?? values[start]
            let lower = start > 0 ? result[start - 1] : floor ?? rightmost - count - 1
            // 緊接在右邊鄰居之後，不越過表中的下一個項目。越過了，對不到圖示的項目就會被擠進上排。
            let upper = (others.filter { $0 > lower } + [next].compactMap { $0 }).min() ?? lower + count + 1
            let step = (upper - lower) / (count + 1)
            var previous = lower
            for index in start..<end {
                result[index] = lower + step * Double(index - start + 1)
                // 兩個數字太近時，中間沒有可用的值，算出來會和鄰居相同。
                guard result[index].isFinite, result[index] > previous, result[index] < upper else { return nil }
                previous = result[index]
            }
            start = end
        }
        return result
    }
}

extension StatusItem {
    /// 一般 App 的 bundle ID。系統圖示沒有。
    fileprivate var appSource: String? {
        guard let source = rowKey?.source, source.hasPrefix("app.") else { return nil }
        return String(source.dropFirst(4))
    }
}
