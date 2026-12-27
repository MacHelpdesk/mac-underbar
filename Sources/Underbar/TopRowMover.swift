import Foundation

/// 套用排列時調整上排：還原先前的改寫、重讀選單列、計算並寫入新順序，再確認結果。
@MainActor
struct TopRowMover {
    enum Outcome: Equatable {
        case unchanged, moved, restored
        /// 其餘都還原了。這麼多個在上次套用之後又被移到別處，維持目前的位置。
        case restoredExcept(Int)
        /// 已寫入順序表，但這麼多個圖示在選單列上的次序和表不同。
        case outOfPlace(Int)
        /// 還有這麼多個可以移動的指定圖示留在上排，另外這些不在清單中，無法確認。
        case left(Int, unlisted: Set<RowKey>)
        /// 新順序已寫入，但圖示的次序沒有變，這麼多個還在上排。
        case notFollowed(Int)
        /// 新順序已寫入，但之後讀不到選單列。
        case unconfirmed
        /// 順序表一直被其他程式更動。
        case busy
        case needsAccess, unavailable
    }

    let store: MenuOrderStore
    /// 使用者選過順序檔才是 true。沒有選過就不讀寫。
    let isAllowed: () -> Bool
    let read: () async -> [StatusItem]?
    var pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(500)) }

    /// `awaiting` 是上次套用後不在清單中的圖示，看到它們才算完成。
    func apply(_ arrangement: RowArrangement, awaiting: Set<RowKey> = []) async -> Outcome {
        let changed: Set<RowKey>?
        do { changed = try store.changedKeys() } catch { return .unavailable }
        guard arrangement.usesSelection, store.enabled else {
            guard changed != nil else { return .unchanged }
            return await restore(from: await read())
        }
        let assigned = Set(arrangement.keys)
        guard let items = await read() else { return .unavailable }
        // 只調整下排的次序時，上排不必重來一次。
        if MenuOrder.waiting(items, assigned: assigned).isEmpty, changed == nil || changed == assigned {
            let unlisted = awaiting.intersection(assigned).subtracting(listed(items))
            return unlisted.isEmpty ? .unchanged : .left(0, unlisted: unlisted)
        }
        if changed != nil {
            // 還原要先反映到選單列，後面的計算才是對的。
            switch await restore(from: items) {
            case .restored, .restoredExcept: break
            case let failure: return failure
            }
        }
        for attempt in 0..<3 {
            // 順序表變了，圖示的位置也可能變了，所以重算前要重讀。
            guard let fresh = attempt == 0 && changed == nil ? items : await read() else { return .unavailable }
            let waiting = Set(MenuOrder.waiting(fresh, assigned: assigned).compactMap(\.rowKey))
            guard !waiting.isEmpty else { return changed == nil ? .unchanged : .restored }
            // 沒有收起的圖示就沒有交界可以排，不必請使用者選檔案。
            guard fresh.contains(where: { $0.isOverflow && $0.place != nil }) else {
                return .left(waiting.count, unlisted: [])
            }
            guard isAllowed(), let table = store.table.read() else { return .needsAccess }
            let changes = MenuOrder.changes(fresh, assigned: assigned, table: table)
            guard !changes.isEmpty else { return .left(waiting.count, unlisted: []) }
            do {
                try store.apply(changes, for: arrangement.keys, basis: table)
                return await confirm(
                    assigned: assigned, before: fresh, known: MenuOrder.known(fresh, in: table),
                    table: table.merging(changes) { $1 })
            } catch MenuOrderStore.Failure.changedElsewhere {
                await pause()
            } catch MenuOrderStore.Failure.refused {
                return .needsAccess
            } catch {
                return .unavailable
            }
        }
        return .busy
    }

    /// 只有在清單裡看到它已經收起，才算完成。找不到不算，原本就收起的指定圖示也一樣。
    /// 其餘圖示的次序也要和表一致。
    private func confirm(
        assigned: Set<RowKey>, before: [StatusItem], known: [String: String], table: [String: Double]
    ) async -> Outcome {
        let waiting = Set(MenuOrder.waiting(before, assigned: assigned).compactMap(\.rowKey))
        let expected = assigned.intersection(listed(before))
        var latest: [StatusItem]?
        // 空位可能由另一個指定的圖示補上，所以每次重算有哪些在上排。
        var onTop = waiting
        var unlisted = Set<RowKey>()
        var misplaced = 0
        for _ in 0..<5 {
            await pause()
            guard let items = await read() else { continue }
            latest = items
            onTop = Set(MenuOrder.waiting(items, assigned: assigned).compactMap(\.rowKey))
            unlisted = expected.subtracting(listed(items))
            misplaced = MenuOrder.outOfPlace(items, known: known, in: table)
            if onTop.isEmpty, unlisted.isEmpty, misplaced == 0 { return .moved }
        }
        guard let latest else { return .unconfirmed }
        if onTop.isEmpty, unlisted.isEmpty { return .outOfPlace(misplaced) }
        // 清單本身會增減，只比較前後都有的圖示。
        let common = Set(MenuOrder.sequence(before)).intersection(MenuOrder.sequence(latest))
        let isSameOrder =
            MenuOrder.sequence(before).filter(common.contains)
            == MenuOrder.sequence(latest).filter(common.contains)
        return onTop == waiting && isSameOrder
            ? .notFollowed(onTop.count) : .left(onTop.count, unlisted: unlisted)
    }

    private func listed(_ items: [StatusItem]) -> Set<RowKey> {
        Set(items.filter { $0.place != nil }.compactMap(\.rowKey))
    }

    /// 還原之後重讀選單列，每個圖示都在表中的次序上，才算完成。`items` 是還原前的選單列。
    private func restore(from items: [StatusItem]?) async -> Outcome {
        guard isAllowed() else { return .needsAccess }
        let known = items.flatMap { items in store.table.read().map { MenuOrder.known(items, in: $0) } }
        let kept: Int
        do {
            kept = try store.restore()
        } catch MenuOrderStore.Failure.refused {
            return .needsAccess
        } catch {
            return .unavailable
        }
        guard let known, let table = store.table.read() else { return .unconfirmed }
        var misplaced: Int?
        for _ in 0..<5 {
            await pause()
            guard let items = await read() else { continue }
            let count = MenuOrder.outOfPlace(items, known: known, in: table)
            if count == 0 { return kept == 0 ? .restored : .restoredExcept(kept) }
            misplaced = count
        }
        return misplaced.map(Outcome.outOfPlace) ?? .unconfirmed
    }
}
