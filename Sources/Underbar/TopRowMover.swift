import Foundation

/// 套用排列時調整上排：還原先前的改寫、重讀選單列、計算並寫入新順序，再確認結果。
@MainActor
struct TopRowMover {
    enum Outcome: Equatable {
        case unchanged, moved, restored
        /// 上排還有空位，macOS 仍顯示這麼多個指定的圖示。
        case left(Int)
        /// 新順序已寫入，但選單列沒有任何變化。
        case notFollowed
        case needsAccess, unavailable
    }

    private struct Appearance: Equatable {
        let key: RowKey?
        let isOverflow: Bool
        let x: CGFloat
    }

    let store: MenuOrderStore
    let read: () async -> [StatusItem]?
    var pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(500)) }

    func apply(_ arrangement: RowArrangement) async -> Outcome {
        guard arrangement.usesSelection, store.enabled else {
            guard store.hasChanges else { return .unchanged }
            return restore() ?? .restored
        }
        let assigned = Set(arrangement.keys)
        guard var items = await read() else { return .unavailable }
        let hadChanges = store.hasChanges
        // 只調整下排的次序時，上排不必重來一次。
        if MenuOrder.waiting(items, assigned: assigned).isEmpty, !hadChanges || Set(store.keys) == assigned {
            return .unchanged
        }
        if hadChanges {
            if let failure = restore() { return failure }
            await pause()
            await pause()
            guard let fresh = await read() else { return .unavailable }
            items = fresh
        }
        let waiting = MenuOrder.waiting(items, assigned: assigned).count
        guard waiting > 0 else { return hadChanges ? .restored : .unchanged }
        guard let table = store.table.read() else { return .needsAccess }
        let changes = MenuOrder.changes(items, assigned: assigned, table: table)
        guard !changes.isEmpty else { return .left(waiting) }
        do {
            try store.apply(changes, for: arrangement.keys)
        } catch MenuOrderStore.Failure.refused {
            return .needsAccess
        } catch {
            return .unavailable
        }

        let before = items.map(appearance)
        var latest = items
        for _ in 0..<5 {
            await pause()
            guard let fresh = await read() else { continue }
            latest = fresh
            if MenuOrder.waiting(latest, assigned: assigned).isEmpty { return .moved }
        }
        let left = MenuOrder.waiting(latest, assigned: assigned).count
        return latest.map(appearance) == before ? .notFollowed : .left(left)
    }

    private func restore() -> Outcome? {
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
