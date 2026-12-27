import CoreGraphics
import Foundation
import Testing

@testable import Underbar

/// 模擬 macOS：依數字由右往左排，放不下時就停住，其餘收起。
struct FakeBar {
    struct Icon {
        let name: String
        var width: CGFloat = 20
    }
    var icons: [Icon]
    var table: [String: Double]
    var room: CGFloat

    static func entry(_ name: String) -> String { "status:\(name)::Item-0" }
    static func key(_ name: String) -> RowKey { RowKey(source: "app.\(name)") }

    var items: [StatusItem] {
        let order = icons.sorted { (table[Self.entry($0.name)] ?? 0) < (table[Self.entry($1.name)] ?? 0) }
        var x: CGFloat = 1000
        var full = false
        let placed = order.enumerated().map { index, icon in
            if x - icon.width < 1000 - room { full = true }
            if !full { x -= icon.width }
            return StatusItem(
                id: UUID(), pid: pid_t(100 + index), systemIdentifier: nil, label: icon.name, isOverflow: full,
                rowKey: Self.key(icon.name), nativeX: x, width: icon.width, place: order.count - index)
        }
        return placed.reversed()
    }

    /// 模擬使用者移動一個圖示之後：macOS 把執行中的圖示依次序重新編號，數字是右邊所有圖示的寬度總和。`other` 是 nil 就移到最右邊。
    func renumbered(moving name: String? = nil, behind other: String? = nil) -> [String: Double] {
        var order = icons.sorted { (table[Self.entry($0.name)] ?? 0) < (table[Self.entry($1.name)] ?? 0) }
        if let name, let from = order.firstIndex(where: { $0.name == name }) {
            let icon = order.remove(at: from)
            order.insert(icon, at: (order.firstIndex { $0.name == other } ?? -1) + 1)
        }
        var result = table
        var used = 150.5
        for icon in order {
            result[Self.entry(icon.name)] = used
            used += Double(icon.width)
        }
        return result
    }

    /// 由右到左的名稱。
    static func order(_ names: [String], in table: [String: Double]) -> String {
        names.sorted { (table[entry($0)] ?? 0) < (table[entry($1)] ?? 0) }.joined(separator: " ")
    }
}

struct MenuOrderTests {
    private func item(
        _ source: String, place: Int, left: Bool = false, width: CGFloat = 20, number: Int = 1, total: Int = 1
    ) -> StatusItem {
        StatusItem(
            id: UUID(), pid: 100, systemIdentifier: nil, label: nil, isOverflow: left,
            rowKey: RowKey(source: source, number: number, total: total), width: width, place: place)
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / the widest assigned icon is at the boundary
    @Test func widestAssignedIconStandsAtTheBoundary() {
        let items = [
            item("app.F", place: 0, left: true), item("app.E", place: 1, left: true, width: 70),
            item("app.D", place: 2, left: true, width: 60), item("app.C", place: 3), item("app.B", place: 4),
            item("app.A", place: 5),
        ]
        let table = Dictionary(
            uniqueKeysWithValues: zip(["A", "B", "C", "D", "E", "F"], [10.0, 20, 30, 40, 50, 60]).map {
                (FakeBar.entry($0), $1)
            })
        let changes = MenuOrder.changes(items, assigned: [FakeBar.key("A"), FakeBar.key("E")], table: table)
        let result = table.merging(changes) { $1 }
        #expect(FakeBar.order(["A", "B", "C", "D", "E", "F"], in: result) == "B C D F E A")
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / nothing is placed behind the last collapsed icon
    @Test func staysInFrontOfEntriesBehindTheCollapsedIcons() throws {
        let items = [item("app.C", place: 0, left: true), item("app.B", place: 1), item("app.A", place: 2)]
        let table = ["A", "B", "C", "X"].enumerated().reduce(into: [String: Double]()) {
            $0[FakeBar.entry($1.element)] = Double($1.offset + 1) * 10
        }
        let changes = MenuOrder.changes(items, assigned: [FakeBar.key("A")], table: table)
        #expect(Array(changes.keys) == [FakeBar.entry("A")])
        let value = try #require(changes[FakeBar.entry("A")])
        #expect(value > 30 && value < 40)
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / an uncertain entry stays behind the boundary
    @Test func uncertainEntriesStayBehindTheBoundary() throws {
        // 由右到左 A 在上排，C、U、E、D 收起。U 有兩筆紀錄，分不出是哪一筆。E 沒有指定，要移到 U 的右邊。
        let items = [
            item("app.D", place: 0, left: true, width: 70), item("app.E", place: 1, left: true),
            item("app.U", place: 2, left: true), item("app.C", place: 3, left: true), item("app.A", place: 4),
        ]
        var table = [
            FakeBar.entry("A"): 10.0, FakeBar.entry("C"): 20, "status:U::one": 30, "status:U::two": 40,
            FakeBar.entry("E"): 50, FakeBar.entry("D"): 60,
        ]
        let assigned = Set(["A", "D", "U"].map(FakeBar.key))
        let changes = MenuOrder.changes(items, assigned: assigned, table: table)
        #expect(Set(changes.keys) == Set(["A", "D", "E"].map(FakeBar.entry)))
        let values = try ["E", "D", "A"].map { try #require(changes[FakeBar.entry($0)]) }
        #expect(values == values.sorted() && values[0] > 20 && values[2] < 30)

        // U 在所有認得的收起圖示右邊時，交界也要在它右邊。
        table[FakeBar.entry("C")] = 45
        let first = [items[0], items[1], items[3], items[2], items[4]].enumerated().map { index, item in
            var item = item
            item.place = index
            return item
        }
        let earlier = MenuOrder.changes(first, assigned: assigned, table: table)
        let result = table.merging(earlier) { $1 }
        #expect(FakeBar.order(["A", "C", "D", "E"], in: result) == "C E D A")
        #expect(["A", "C", "D", "E"].allSatisfy { (result[FakeBar.entry($0)] ?? 99) < 30 })
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / no change without a reason
    @Test func leavesTheOrderAloneWithoutAReason() {
        let table = [
            FakeBar.entry("A"): 10.0, FakeBar.entry("B"): 20, "module:Clock": 0, FakeBar.entry("C"): 30,
        ]
        let clock = "system.com.apple.menuextra.clock"
        let bar = [
            item("app.C", place: 0, left: true), item("app.B", place: 1), item("app.A", place: 2),
            item(clock, place: 3),
        ]
        #expect(MenuOrder.changes(bar, assigned: [FakeBar.key("C")], table: table).isEmpty)
        #expect(MenuOrder.changes(bar, assigned: [RowKey(source: clock)], table: table).isEmpty)
        let everythingFits = Array(bar.dropFirst())
        #expect(MenuOrder.changes(everythingFits, assigned: [FakeBar.key("A")], table: table).isEmpty)
        #expect(!MenuOrder.changes(bar, assigned: [FakeBar.key("A")], table: table).isEmpty)
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / no certain collapsed icon
    @Test func movesCertainIconsWhenNoCollapsedIconIsCertain() throws {
        let items = [item("app.U", place: 0, left: true), item("app.B", place: 1), item("app.A", place: 2)]
        let table = [
            FakeBar.entry("A"): 10.0, FakeBar.entry("B"): 20, "status:U::one": 30, "status:U::two": 40,
        ]
        let changes = MenuOrder.changes(items, assigned: Set(["A", "U"].map(FakeBar.key)), table: table)
        #expect(Array(changes.keys) == [FakeBar.entry("A")])
        let value = try #require(changes[FakeBar.entry("A")])
        #expect(value > 20 && value < 30)
    }

    @Test func unknownCollapsedSystemIconsCountAsTheRightmost() {
        let unknown = "system.com.apple.menuextra.unknown"
        let items = [
            item(unknown, place: 0, left: true), item("app.D", place: 1, left: true, width: 70),
            item("app.C", place: 2, left: true), item("app.B", place: 3), item("app.A", place: 4),
        ]
        let table = Dictionary(
            uniqueKeysWithValues: zip(["A", "B", "C", "D"], [10.0, 20, 40, 50]).map { (FakeBar.entry($0), $1) }
        ).merging(["module:Mystery": 30]) { $1 }
        let changes = MenuOrder.changes(
            items, assigned: [FakeBar.key("A"), FakeBar.key("D"), RowKey(source: unknown)], table: table)
        #expect(["C", "D", "A"].allSatisfy { (changes[FakeBar.entry($0)] ?? 99) < 30 })
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / two icons of one app
    @Test func iconsOfOneAppKeepTheirOrder() {
        // 由右到左 S2、S1 在上排，C 收起。
        let items = [
            item("app.C", place: 0, left: true), item("app.S", place: 1, number: 1, total: 2),
            item("app.S", place: 2, number: 2, total: 2),
        ]
        let table = ["status:S::right": 10.0, "status:S::left": 20, FakeBar.entry("C"): 30]
        let right = RowKey(source: "app.S", number: 2, total: 2)
        let left = RowKey(source: "app.S", number: 1, total: 2)
        #expect(MenuOrder.changes(items, assigned: [right], table: table).isEmpty)
        #expect(Set(MenuOrder.changes(items, assigned: [left], table: table).keys) == ["status:S::left"])
        let both = table.merging(MenuOrder.changes(items, assigned: [left, right], table: table)) { $1 }
        let order = [FakeBar.entry("C"), "status:S::right", "status:S::left"].compactMap { both[$0] }
        #expect(order.count == 3 && order == order.sorted())
    }

    @Test func leavesTheOrderAloneWhenNoNumberFits() {
        let close = 1.0.nextUp
        let items = [
            item("app.D", place: 0, left: true, width: 20), item("app.C", place: 1, left: true),
            item("app.B", place: 2), item("app.A", place: 3, width: 30),
        ]
        let table = [
            FakeBar.entry("A"): 0.0, FakeBar.entry("B"): 0.5, FakeBar.entry("C"): close,
            FakeBar.entry("X"): close.nextUp, FakeBar.entry("D"): 2,
        ]
        #expect(MenuOrder.changes(items, assigned: Set(["A", "D"].map(FakeBar.key)), table: table).isEmpty)
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / an uncertain icon of the same app
    @Test func anAppMovesOnlyWhenAllItsIconsAreCertain() {
        // 由右到左 S2、B、S1 在上排，C 收起。S1 可能是 20 或 30。
        let items = [
            item("app.C", place: 0, left: true), item("app.S", place: 1, number: 1, total: 2),
            item("app.B", place: 2), item("app.S", place: 3, number: 2, total: 2),
        ]
        let table = [
            "status:S::right": 10.0, FakeBar.entry("B"): 15, "status:S::left": 20, "status:S::old": 30,
            FakeBar.entry("C"): 40,
        ]
        let both = Set([1, 2].map { RowKey(source: "app.S", number: $0, total: 2) })
        #expect(MenuOrder.changes(items, assigned: both, table: table).isEmpty)
        let changes = MenuOrder.changes(items, assigned: both.union([FakeBar.key("B")]), table: table)
        #expect(Set(changes.keys) == [FakeBar.entry("B")])
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / a collapsed icon follows its app
    @Test func collapsedIconsOfAnAppGoTogether() {
        // 由右到左 A、B 在上排，S2、S1 收起。只指定 S1，S2 也要在交界後面。
        let items = [
            item("app.S", place: 0, left: true, number: 1, total: 2),
            item("app.S", place: 1, left: true, number: 2, total: 2), item("app.B", place: 2),
            item("app.A", place: 3, width: 90),
        ]
        let table = [
            FakeBar.entry("A"): 10.0, FakeBar.entry("B"): 20, "status:S::right": 30, "status:S::left": 40,
        ]
        let assigned: Set = [FakeBar.key("A"), RowKey(source: "app.S", number: 1, total: 2)]
        let result = table.merging(MenuOrder.changes(items, assigned: assigned, table: table)) { $1 }
        let order = result.sorted { $0.value < $1.value }.map(\.key)
        #expect(order == [FakeBar.entry("B"), FakeBar.entry("A"), "status:S::right", "status:S::left"])
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / Control Center keeps its number
    @Test func fixedIconsKeepTheirNumbers() {
        let items = [
            item("system.com.apple.menuextra.controlcenter", place: 0, left: true),
            item("app.E", place: 1, left: true), item("app.D", place: 2, left: true, width: 90),
            item("app.B", place: 3), item("app.A", place: 4),
        ]
        let table = [
            FakeBar.entry("A"): 10.0, FakeBar.entry("B"): 20, FakeBar.entry("D"): 30, FakeBar.entry("E"): 40,
            "module:ControlCenter": 50,
        ]
        let changes = MenuOrder.changes(items, assigned: Set(["A", "D", "E"].map(FakeBar.key)), table: table)
        #expect(Set(changes.keys) == [FakeBar.entry("A")])
    }

    private struct Icon {
        let source: String
        let entry: String
        let value: Double
        let width: CGFloat
    }

    // spectra-scenario: top-row-order / assigned icons are in the top row / random menu bars keep the order
    @Test func randomMenuBarsKeepTheOrder() throws {
        var random = SeededGenerator(state: 35)
        var changed = 0
        var uncertainBars = 0
        for round in 0..<500 {
            let label = "seed 35, round \(round)"
            func number() -> Double { Double(Int.random(in: 0..<60, using: &random)) * 7.5 }
            // 有些 App 有多個圖示。數字常常相同，表裡也有沒在執行的項目與同一個 App 的舊紀錄。
            var icons = [Icon]()
            for index in 0..<Int.random(in: 2...30, using: &random) {
                let source = "s\(Int.random(in: 0..<24, using: &random))"
                icons.append(
                    Icon(
                        source: source, entry: "status:\(source)::\(index)", value: number(),
                        width: CGFloat(Int.random(in: 16...90, using: &random))))
            }
            var table = Dictionary(uniqueKeysWithValues: icons.map { ($0.entry, $0.value) })
            // 有四分之一的選單列沒有這些多餘的項目。
            let isPlain = round.isMultiple(of: 4)
            for index in 0..<(isPlain ? 0 : 4) { table["status:absent\(index)::x"] = number() }
            for index in 0..<(isPlain ? 0 : 3) {
                table["status:s\(Int.random(in: 0..<24, using: &random))::old\(index)"] = number()
            }

            // 由右到左排，放不下就收起。
            icons.shuffle(using: &random)
            icons.sort { $0.value < $1.value }
            let room = CGFloat(Int.random(in: 50...900, using: &random))
            var used: CGFloat = 0
            var full = false
            var items = [StatusItem]()
            for (index, icon) in icons.enumerated() {
                if used + icon.width > room { full = true }
                if !full { used += icon.width }
                items.append(
                    StatusItem(
                        id: UUID(), pid: pid_t(icon.source.dropFirst()) ?? 0, systemIdentifier: nil, label: nil,
                        isOverflow: full, nativeX: 1000 - used, width: icon.width, place: icons.count - index))
            }
            let sources = Dictionary(icons.map { (pid_t($0.source.dropFirst()) ?? 0, $0.source) }) { a, _ in a }
            let row = Array(StatusItem.numbered(items.reversed(), sources: sources).reversed())
            let assigned = Set(row.compactMap(\.rowKey).filter { _ in Bool.random(using: &random) })
            let chosen = row.map { assigned.contains($0.rowKey ?? RowKey(source: "")) }

            let found = MenuOrder.entries(row, in: table)
            for index in row.indices {
                #expect(found[row[index].id] == nil || found[row[index].id] == icons[index].entry, "\(label)")
            }
            let known = row.map { found[$0.id] != nil }
            // 上排的指定圖示，左邊沒有未指定的同伴才能移。收起的圖示，右邊有要移走的同伴時要跟著。
            func companion(_ index: Int, _ others: Range<Int>, _ test: (Int) -> Bool) -> Bool {
                others.contains { icons[$0].source == icons[index].source && test($0) }
            }
            let goes = row.indices.map { index in
                chosen[index] && !row[index].isOverflow
                    && !companion(index, index + 1..<row.count) { !chosen[$0] && !row[$0].isOverflow }
            }
            let behind = row.indices.map { index in
                row[index].isOverflow
                    && (chosen[index]
                        || companion(index, 0..<row.count) { goes[$0] || (chosen[$0] && row[$0].isOverflow) })
            }

            let changes = MenuOrder.changes(row, assigned: assigned, table: table)
            let result = table.merging(changes) { $1 }
            let moving = row.indices.filter { goes[$0] && known[$0] }
            guard row.contains(where: \.isOverflow), !moving.isEmpty else {
                #expect(changes.isEmpty, "\(label)")
                continue
            }
            // 有圖示對不到紀錄，才可能因為不能確定交界在哪裡而不動。其他沒有改變的，順序要原本就符合。
            if changes.isEmpty, known.contains(false) { continue }
            let value: (Int) -> Double = { result[icons[$0].entry] ?? .nan }
            let stays = row.indices.filter { !row[$0].isOverflow && !goes[$0] }
            let left = row.indices.filter { row[$0].isOverflow && !behind[$0] && known[$0] }
            let hidden = row.indices.filter { behind[$0] && known[$0] }
            let picked = moving + hidden
            let free = picked.enumerated().filter { offset, index in
                !picked[..<offset].contains { icons[$0].source == icons[index].source }
            }.map(\.element)
            let boundary = try #require(picked.min { value($0) < value($1) })
            #expect(free.contains(boundary), "\(label)")
            #expect(row[boundary].width == free.map { row[$0].width }.max(), "\(label)")

            // 完整順序：留下的上排、未指定的收起圖示、交界、其餘上排指定、其餘收起指定。
            let expected = left + [boundary] + picked.filter { $0 != boundary }
            let numbers = expected.map(value)
            #expect(zip(numbers, numbers.dropFirst()).allSatisfy { $0 < $1 }, "\(label)")
            if let top = stays.map(value).max(), let next = numbers.first { #expect(top <= next, "\(label)") }
            for index in row.indices where behind[index] && !known[index] {
                #expect(value(boundary) <= value(index), "\(label)")
            }
            for index in row.indices where !moving.contains(index) && !row[index].isOverflow {
                #expect(changes[icons[index].entry] == nil, "\(label)")
            }
            let last = row.indices.filter { row[$0].isOverflow && known[$0] }.map { icons[$0].value }.max()
            if let last, let next = table.values.filter({ $0 > last }).min() {
                #expect(changes.values.allSatisfy { $0 < next }, "\(label)")
            }
            let untouched = table.filter { changes[$0.key] == nil }.values
            #expect(Set(changes.values).isDisjoint(with: untouched), "\(label)")
            // 同一個 App 的圖示之間，左右次序不變。
            for (_, same) in Dictionary(grouping: row.indices, by: { icons[$0].source }) {
                #expect(zip(same, same.dropFirst()).allSatisfy { value($0) <= value($1) }, "\(label)")
            }
            if !changes.isEmpty { changed += 1 }
            if known.contains(false) { uncertainBars += 1 }
        }
        #expect(changed > 300 && uncertainBars > 50)
    }

    // spectra-scenario: top-row-order / an app has several entries / the neighbours decide
    @Test func neighboursDecideWhichEntryBelongsToAnIcon() {
        let items = [item("app.C", place: 0), item("app.B", place: 1), item("app.A", place: 2)]
        let table = [
            FakeBar.entry("A"): 10.0, "status:B::one": 20, "status:B::two": 90, FakeBar.entry("C"): 30,
        ]
        #expect(MenuOrder.entries(items, in: table)[items[1].id] == "status:B::one")
    }

    // spectra-scenario: top-row-order / an app has several entries / two entries fit
    @Test func leavesAnIconAloneWhenTwoEntriesFit() {
        let items = [item("app.C", place: 0), item("app.B", place: 1), item("app.A", place: 2)]
        let table = [
            FakeBar.entry("A"): 10.0, "status:B::one": 20, "status:B::two": 15, FakeBar.entry("C"): 30,
        ]
        let entries = MenuOrder.entries(items, in: table)
        #expect(entries[items[1].id] == nil)
        #expect(entries[items[0].id] == FakeBar.entry("C"))
        #expect(entries[items[2].id] == FakeBar.entry("A"))
    }

    // spectra-scenario: top-row-order / an app has several entries / equal numbers and missing entries
    @Test func doesNotGuessBetweenEqualNumbersOrMissingEntries() {
        let items = [
            item("app.C", place: 0), item("app.S", place: 1, number: 1, total: 2),
            item("app.S", place: 2, number: 2, total: 2),
        ]
        for own in [["status:S::one": 10.0, "status:S::two": 10], ["status:S::one": 10]] {
            let entries = MenuOrder.entries(items, in: own.merging([FakeBar.entry("C"): 30]) { $1 })
            #expect(entries == [items[0].id: FakeBar.entry("C")])
        }
    }

    // spectra-scenario: top-row-order / an app has several entries / an icon that only another display lists
    @Test func countsIconsOfOtherDisplays() {
        var other = item("app.S", place: 0, number: 1, total: 2)
        other.place = nil
        let here = item("app.S", place: 1, number: 2, total: 2)
        #expect(MenuOrder.entries([other, here], in: ["status:S::left": 20]).isEmpty)
        #expect(MenuOrder.entries([other, here], in: ["status:S::left": 20, "status:S::right": 10]).isEmpty)
    }

    // spectra-scenario: top-row-order / an app has several entries / a system icon as the neighbour
    @Test func visibleSystemIconsAreNeighbours() {
        var items = [
            item("system.com.apple.menuextra.battery", place: 0), item("app.B", place: 1), item("app.A", place: 2),
        ]
        // 系統圖示在清單的最前面，畫面上則在 B 的左邊。
        (items[0].nativeX, items[1].nativeX, items[2].nativeX) = (100, 200, 300)
        let table = [FakeBar.entry("A"): 10.0, "status:B::one": 20, "status:B::two": 90, "module:Battery": 30]
        #expect(MenuOrder.entries(items, in: table)[items[1].id] == "status:B::one")
    }

    @Test func matchesSeveralIconsOfOneAppInOrderAndSystemItemsByName() {
        let battery = "system.com.apple.menuextra.battery"
        let items = [
            item(battery, place: 0, left: true), item("app.S", place: 1, number: 1, total: 2),
            item("app.S", place: 2, number: 2, total: 2),
        ]
        // 系統圖示收起後在清單中的次序不可靠，只用名稱對應。
        let table = ["status:S::right": 10.0, "status:S::left": 20, "module:Battery": 15, "status:Sx::Item-0": 12]
        let entries = MenuOrder.entries(items, in: table)
        #expect(entries[items[0].id] == "module:Battery")
        #expect(entries[items[1].id] == "status:S::left")
        #expect(entries[items[2].id] == "status:S::right")
    }

    @Test func survivesATableThatDoesNotMatchTheMenuBar() {
        let items = [
            item("app.C", place: 0, left: true), item("app.B", place: 1, left: true), item("app.A", place: 2),
        ]
        let table = [
            FakeBar.entry("A"): 90.0, "status:B::one": 50, "status:B::two": 60, FakeBar.entry("C"): 5,
        ]
        #expect(MenuOrder.entries(items, in: table)[items[1].id] == nil)
        _ = MenuOrder.changes(items, assigned: [FakeBar.key("A"), FakeBar.key("C")], table: table)
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
