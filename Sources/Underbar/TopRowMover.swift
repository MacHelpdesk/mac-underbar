import Foundation

/// 套用排列時調整上排：還原先前的改寫、重讀選單列、計算並寫入新順序，再確認結果。
@MainActor
struct TopRowMover {
    enum Outcome: Equatable {
        case unchanged, moved, restored
        /// 還有這麼多個可以移動的指定圖示不能確認已經離開上排。
        case left(Int)
        /// 新順序已寫入，但選單列沒有任何變化，這麼多個還在上排。
        case notFollowed(Int)
        /// 新順序已寫入，但之後讀不到選單列。
        case unconfirmed
        /// 順序表一直被其他程式更動。
        case busy
        case needsAccess, unavailable
    }

    private struct Appearance: Equatable {
        let key: RowKey?
        let isOverflow: Bool
        let x: CGFloat
    }

    let store: MenuOrderStore
    /// 使用者選過順序檔才是 true。沒有選過就不讀寫。
    let isAllowed: () -> Bool
    let read: () async -> [StatusItem]?
    var pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(500)) }

    func apply(_ arrangement: RowArrangement) async -> Outcome {
        let changed: Set<RowKey>?
        do { changed = try store.changedKeys() } catch { return .unavailable }
        guard arrangement.usesSelection, store.enabled else {
            guard changed != nil else { return .unchanged }
            return restore() ?? .restored
        }
        let assigned = Set(arrangement.keys)
        guard let items = await read() else { return .unavailable }
        // 只調整下排的次序時，上排不必重來一次。
        if MenuOrder.waiting(items, assigned: assigned).isEmpty, changed == nil || changed == assigned {
            return .unchanged
        }
        if changed != nil {
            if let failure = restore() { return failure }
            await pause()
            await pause()
        }
        for _ in 0..<3 {
            guard let fresh = changed == nil ? items : await read() else { return .unavailable }
            let waiting = Set(MenuOrder.waiting(fresh, assigned: assigned).compactMap(\.rowKey))
            guard !waiting.isEmpty else { return changed == nil ? .unchanged : .restored }
            guard isAllowed(), let table = store.table.read() else { return .needsAccess }
            let changes = MenuOrder.changes(fresh, assigned: assigned, table: table)
            guard !changes.isEmpty else { return .left(waiting.count) }
            do {
                try store.apply(changes, for: arrangement.keys, basis: table)
                return await confirm(waiting, assigned: assigned, before: fresh)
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

    /// 只有在清單裡看到它已經收起，才算離開上排。找不到不算。
    private func confirm(_ waiting: Set<RowKey>, assigned: Set<RowKey>, before: [StatusItem]) async -> Outcome {
        var latest: [StatusItem]?
        var left = waiting
        for _ in 0..<5 {
            await pause()
            guard let items = await read() else { continue }
            latest = items
            let collapsed = Set(items.filter { $0.isOverflow && $0.place != nil }.compactMap(\.rowKey))
            left = waiting.subtracting(collapsed)
                .union(MenuOrder.waiting(items, assigned: assigned).compactMap(\.rowKey))
            if left.isEmpty { return .moved }
        }
        guard let latest else { return .unconfirmed }
        return latest.map(appearance) == before.map(appearance) ? .notFollowed(left.count) : .left(left.count)
    }

    private func restore() -> Outcome? {
        guard isAllowed() else { return .needsAccess }
        do {
            try store.restore()
            return nil
        } catch MenuOrderStore.Failure.refused {
            return .needsAccess
        } catch {
            return .unavailable
        }
    }

    private func appearance(_ item: StatusItem) -> Appearance {
        Appearance(key: item.rowKey, isOverflow: item.isOverflow, x: item.nativeX)
    }
}
