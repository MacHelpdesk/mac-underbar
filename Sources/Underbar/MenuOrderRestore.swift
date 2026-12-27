import Foundation

/// 把改寫過的項目放回原本的次序。
/// 表中的數字隨時會變：移動任何一個圖示，macOS 就依目前的次序，把執行中的圖示全部重新編號。所以這裡比對次序，不比對數字。
enum MenuOrderRestore {
    struct Plan {
        /// 要寫入的數字。
        var values = [String: Double]()
        /// 改寫之後又被移到別處，或放不回原本鄰居之間的項目，維持目前的位置。
        var kept = Set<String>()
    }

    /// `before` 和 `after` 是改寫前後的整張表，`changed` 是改寫過的項目。
    static func plan(
        _ changed: Set<String>, before: [String: Double], after: [String: Double], current: [String: Double]
    ) -> Plan {
        let all = Set(current.keys).filter { before[$0] != nil && after[$0] != nil }
        let changed = changed.intersection(all)
        // 沒在執行的 App 會留著舊數字，不能和重新編號過的比較。
        let renumbered = all.filter { !changed.contains($0) && current[$0] != after[$0] }
        let compared = renumbered.isEmpty ? all : renumbered.union(changed)

        // 前後次序一致的項目都沒有被移動。數量相同時，當作是改寫過的那一個被移走，不去動它。
        let sequence = sorted(compared, by: after)
        let rank = Dictionary(uniqueKeysWithValues: sorted(compared, by: current).enumerated().map { ($1, $0) })
        let count = sequence.count
        let common = Sequences.longestIncreasing(
            sequence.map { Double(rank[$0] ?? 0) }, weight: { changed.contains(sequence[$0]) ? count : count + 1 })
        let inPlace = Set(common.map { sequence[$0] })
        let owned = changed.filter { inPlace.contains($0) || current[$0] == after[$0] }

        var plan = Plan(kept: changed.subtracting(owned))
        var table = current
        var fixed = inPlace.subtracting(changed)
        let loose = all.subtracting(fixed).subtracting(owned)
        // 由右到左一個一個放，先放好的就是下一個的右邊鄰居。
        for entry in sorted(owned, by: before) {
            func isRight(_ other: String) -> Bool { precedes(other, entry, in: before) }
            let neighbours = fixed.compactMap { name in table[name].map { (isRight(name), $0) } }
            var lower = neighbours.filter(\.0).map(\.1).max() ?? -.infinity
            var upper = neighbours.filter { !$0.0 }.map(\.1).min() ?? .infinity
            // 其他項目落在這個空隙裡時，也維持原本的左右。
            lower = max(lower, loose.filter(isRight).compactMap { table[$0] }.filter { $0 < upper }.max() ?? lower)
            upper = min(
                upper, loose.filter { !isRight($0) }.compactMap { table[$0] }.filter { $0 > lower }.min() ?? upper)
            // 兩側的數字相同時沒有位置可放。
            guard let value = number(between: lower, and: upper, preferring: before[entry] ?? 0) else {
                plan.kept.insert(entry)
                continue
            }
            table[entry] = value
            fixed.insert(entry)
            if value != current[entry] { plan.values[entry] = value }
        }
        return plan
    }

    private static func number(between lower: Double, and upper: Double, preferring value: Double) -> Double? {
        let result =
            if value > lower, value < upper { value } else if lower.isInfinite {
                min(upper - 1, upper.nextDown)
            } else if upper.isInfinite { max(lower + 1, lower.nextUp) } else { lower + (upper - lower) / 2 }
        return result.isFinite && result > lower && result < upper ? result : nil
    }

    private static func precedes(_ first: String, _ second: String, in table: [String: Double]) -> Bool {
        (table[first] ?? 0, first) < (table[second] ?? 0, second)
    }

    private static func sorted(_ entries: Set<String>, by table: [String: Double]) -> [String] {
        entries.sorted { precedes($0, $1, in: table) }
    }
}

enum Sequences {
    /// 最長的遞增子序列的位置。`weight` 決定長度相同時留下哪些。
    static func longestIncreasing(
        _ values: [Double], weight: (Int) -> Int = { _ in 1 }, where usable: (Int) -> Bool = { _ in true }
    ) -> Set<Int> {
        var total = [Int](repeating: 0, count: values.count)
        var previous = [Int?](repeating: nil, count: values.count)
        for index in values.indices where usable(index) {
            let own = weight(index)
            total[index] = own
            for earlier in 0..<index
            where total[earlier] > 0 && values[earlier] < values[index] && total[earlier] + own > total[index] {
                total[index] = total[earlier] + own
                previous[index] = earlier
            }
        }
        var result = Set<Int>()
        var cursor = values.indices.filter { total[$0] > 0 }.max { total[$0] < total[$1] }
        while let index = cursor {
            result.insert(index)
            cursor = previous[index]
        }
        return result
    }
}
