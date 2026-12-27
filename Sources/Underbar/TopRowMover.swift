import Foundation

/// 套用排列時調整上排：還原先前的改寫、重讀選單列、計算並寫入新順序，再確認結果。
@MainActor
struct TopRowMover {
    enum Outcome: Equatable {
        case unchanged, moved, restored
        /// 其餘都完成了。這麼多個上次移過的圖示放不回原位，維持目前的位置。
        case kept(Int)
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
    /// `isRetry`：上次寫入之後，還沒有確認選單列和順序表一致。
    func apply(
        _ arrangement: RowArrangement, awaiting: Set<RowKey> = [], isRetry: Bool = false
    ) async -> Outcome {
        let changed: Set<RowKey>?
        do { changed = try store.changedKeys() } catch { return .unavailable }
        guard arrangement.usesSelection, store.enabled else {
            guard changed != nil else {
                return isRetry ? await inPlace(.unchanged, wasWritten: true) : .unchanged
            }
            switch restore() {
            case .success(let kept): return await inPlace(kept.isEmpty ? .restored : .kept(kept.count), wasWritten: true)
            case .failure(let problem): return problem.outcome
            }
        }
        let assigned = Set(arrangement.keys)
        guard let items = await read() else { return .unavailable }
        // 只調整下排的次序時，上排不必重來一次。
        if MenuOrder.waiting(items, assigned: assigned).isEmpty, changed == nil || changed == assigned {
            let unlisted = awaiting.intersection(assigned).subtracting(listed(items))
            return unlisted.isEmpty ? await inPlace(.unchanged, wasWritten: isRetry) : .left(0, unlisted: unlisted)
        }
        var kept = Set<String>()
        if changed != nil {
            switch restore() {
            case .success(let entries): kept = entries
            case .failure(let problem): return problem.outcome
            }
            // 還原要先反映到選單列，後面的計算才是對的。
            let outcome = await inPlace(.restored, wasWritten: true)
            guard outcome == .restored else { return outcome }
        }
        for attempt in 0..<3 {
            // 順序表變了，圖示的位置也可能變了，所以重算前要重讀。
            guard let fresh = attempt == 0 && changed == nil ? items : await read() else { return .unavailable }
            let waiting = Set(MenuOrder.waiting(fresh, assigned: assigned).compactMap(\.rowKey))
            func finished(_ outcome: Outcome, _ table: [String: Double]?) -> Outcome {
                // 指定到下排的已經另外核對，不算放不回去。
                let names = table.map { MenuOrder.entries(fresh, in: $0) } ?? [:]
                let picked = fresh.filter { $0.rowKey.map(assigned.contains) ?? false }.compactMap { names[$0.id] }
                let rest = kept.subtracting(picked)
                return rest.isEmpty ? outcome : .kept(rest.count)
            }
            guard !waiting.isEmpty else {
                return finished(changed == nil ? .unchanged : .restored, kept.isEmpty ? nil : store.table.read())
            }
            // 沒有收起的圖示就沒有交界可以排，不必請使用者選檔案。
            guard fresh.contains(where: { $0.isOverflow && $0.place != nil }) else {
                return .left(waiting.count, unlisted: [])
            }
            guard isAllowed(), let table = store.table.read() else { return .needsAccess }
            let changes = MenuOrder.changes(fresh, assigned: assigned, table: table)
            guard !changes.isEmpty else { return .left(waiting.count, unlisted: []) }
            do {
                try store.apply(changes, for: arrangement.keys, basis: table)
                let outcome = await confirm(assigned: assigned, before: fresh)
                return outcome == .moved ? finished(outcome, table) : outcome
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

    /// 重讀選單列，每個圖示都在順序表的次序上，才回傳 `outcome`。沒有寫過順序表，又讀不到它時，沒有東西可以核對。
    private func inPlace(_ outcome: Outcome, wasWritten: Bool) async -> Outcome {
        guard wasWritten || (isAllowed() && store.table.read() != nil) else { return outcome }
        guard isAllowed() else { return .needsAccess }
        var misplaced: Int?
        for attempt in 0..<6 {
            // 剛寫入時，選單列還沒有更新。
            if attempt > 0 || wasWritten { await pause() }
            guard let items = await read(), let table = store.table.read() else { continue }
            let count = MenuOrder.outOfPlace(items, in: table)
            if count == 0 { return outcome }
            misplaced = count
        }
        return misplaced.map(Outcome.outOfPlace) ?? .unconfirmed
    }

    /// 只有在清單裡看到它已經收起，才算完成。找不到不算，原本就收起的指定圖示也一樣。
    /// 其餘圖示的次序也要和表一致。
    private func confirm(assigned: Set<RowKey>, before: [StatusItem]) async -> Outcome {
        let waiting = Set(MenuOrder.waiting(before, assigned: assigned).compactMap(\.rowKey))
        let expected = assigned.intersection(listed(before))
        var latest: [StatusItem]?
        // 空位可能由另一個指定的圖示補上，所以每次重算有哪些在上排。
        var onTop = waiting
        var unlisted = Set<RowKey>()
        var misplaced: Int?
        for _ in 0..<5 {
            await pause()
            guard let items = await read() else { continue }
            latest = items
            onTop = Set(MenuOrder.waiting(items, assigned: assigned).compactMap(\.rowKey))
            unlisted = expected.subtracting(listed(items))
            misplaced = store.table.read().map { MenuOrder.outOfPlace(items, in: $0) }
            if onTop.isEmpty, unlisted.isEmpty, misplaced == 0 { return .moved }
        }
        guard let latest else { return .unconfirmed }
        if onTop.isEmpty, unlisted.isEmpty { return misplaced.map(Outcome.outOfPlace) ?? .unconfirmed }
        // 清單本身會增減，只比較前後都有的圖示。
        let common = Set(MenuOrder.sequence(before)).intersection(MenuOrder.sequence(latest))
        let isSameOrder =
            MenuOrder.sequence(before).filter(common.contains)
            == MenuOrder.sequence(latest).filter(common.contains)
        return onTop == waiting && isSameOrder && unlisted.isEmpty
            ? .notFollowed(onTop.count) : .left(onTop.count, unlisted: unlisted)
    }

    private func listed(_ items: [StatusItem]) -> Set<RowKey> {
        Set(items.filter { $0.place != nil }.compactMap(\.rowKey))
    }

    private struct Problem: Error { let outcome: Outcome }

    /// 只寫回順序表，還沒有核對選單列。
    private func restore() -> Result<Set<String>, Problem> {
        guard isAllowed() else { return .failure(Problem(outcome: .needsAccess)) }
        do {
            return .success(try store.restore())
        } catch MenuOrderStore.Failure.refused {
            return .failure(Problem(outcome: .needsAccess))
        } catch MenuOrderStore.Failure.changedElsewhere {
            return .failure(Problem(outcome: .busy))
        } catch {
            return .failure(Problem(outcome: .unavailable))
        }
    }
}
