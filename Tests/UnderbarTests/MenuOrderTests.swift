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
        #expect(["C", "E", "D", "A"].allSatisfy { (earlier[FakeBar.entry($0)] ?? 99) < 30 })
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

    // spectra-scenario: top-row-order / assigned icons are in the top row / random menu bars keep the order
    @Test func randomMenuBarsKeepTheOrder() {
        var random = SeededGenerator(state: 35)
        var changed = 0
        for round in 0..<500 {
            let names = (0..<Int.random(in: 2...30, using: &random)).map { "app\($0)" }
            var table = [String: Double]()
            for name in names + ["absent1", "absent2", "absent3"] {
                // 只有 40 個可能的值，經常會有相同的數字。
                table[FakeBar.entry(name)] = Double(Int.random(in: 0..<40, using: &random)) * 7.5
            }
            let bar = FakeBar(
                icons: names.map { .init(name: $0, width: CGFloat(Int.random(in: 16...90, using: &random))) },
                table: table, room: CGFloat(Int.random(in: 50...900, using: &random)))
            let items = bar.items
            let assigned = Set(names.filter { _ in Bool.random(using: &random) }.map(FakeBar.key))
            let changes = MenuOrder.changes(items, assigned: assigned, table: table)
            let result = table.merging(changes) { $1 }
            let label = "seed 35, round \(round)"
            let rightToLeft = Array(items.reversed())
            let chosen: (StatusItem) -> Bool = { $0.rowKey.map(assigned.contains) ?? false }
            let hidden = rightToLeft.filter(\.isOverflow)
            guard let last = hidden.compactMap({ table[FakeBar.entry($0.label ?? "")] }).max(),
                rightToLeft.contains(where: { !$0.isOverflow && chosen($0) })
            else {
                #expect(changes.isEmpty, "\(label)")
                continue
            }
            if !changes.isEmpty { changed += 1 }
            let value: (StatusItem) -> Double = { result[FakeBar.entry($0.label ?? "")] ?? .nan }
            let top = rightToLeft.filter { !$0.isOverflow && !chosen($0) }.map(value)
            let left = hidden.filter { !chosen($0) }.map(value)
            let picked = rightToLeft.filter(chosen)
            #expect(top == top.sorted(), "\(label)")
            #expect(left == left.sorted(), "\(label)")
            if let a = top.last, let b = left.first { #expect(a <= b, "\(label)") }
            if let a = (left.last ?? top.last), let b = picked.map(value).min() { #expect(a <= b, "\(label)") }
            let boundary = picked.min { value($0) < value($1) }
            #expect(boundary?.width == picked.map(\.width).max(), "\(label)")
            if let next = table.values.filter({ $0 > last }).min() {
                #expect(changes.values.allSatisfy { $0 < next }, "\(label)")
            }
        }
        #expect(changed > 100)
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
