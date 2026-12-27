import Foundation

/// 套用排列時調整上排：還原先前的改寫、重讀選單列、計算並寫入新順序，再確認結果。
@MainActor
struct TopRowMover {
    enum Outcome: Equatable {
        case unchanged, moved, restored
        /// 其餘都完成了。這麼多個上次移過的圖示放不回原位，維持目前的位置。
        case kept(Int)
        /// 這麼多個圖示在選單列上的次序和順序表不同。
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

    /// 已經寫入順序表，但還沒有在選單列上確認。視窗保存到確認為止，再套用時先完成確認。
    struct Pending: Equatable {
        /// 放不回原位的項目，確認之後要說明。
        var kept = Set<String>()
        /// 寫入前列出的指定圖示。之後要再看到它們，才算完成。
        var expected = Set<RowKey>()
    }

    let store: MenuOrderStore
    /// 使用者選過順序檔才是 true。沒有選過就不讀寫。
    let isAllowed: () -> Bool
    let read: () async -> [StatusItem]?
    var pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(500)) }

    func apply(_ arrangement: RowArrangement) async -> Outcome {
        var pending: Pending?
        return await apply(arrangement, pending: &pending)
    }

    func apply(_ arrangement: RowArrangement, pending: inout Pending?) async -> Outcome {
        let outcome =
            arrangement.usesSelection && store.enabled
            ? await move(Set(arrangement.keys), arrangement.keys, &pending) : await restoreAll(&pending)
        switch outcome {
        case .unchanged, .moved, .restored, .kept: pending = nil
        default: break
        }
        return outcome
    }

    private func restoreAll(_ pending: inout Pending?) async -> Outcome {
        let done: Outcome
        do { done = try store.changedKeys() == nil ? .unchanged : .restored } catch { return .unavailable }
        if done == .restored, let problem = restore(&pending) { return problem }
        guard let written = pending else { return .unchanged }
        if let problem = await mismatch(afterWriting: true) { return problem }
        let table = store.table.read()
        let kept = written.kept.filter { table.map { $0.keys }?.contains($0) ?? true }
        return kept.isEmpty ? done : .kept(kept.count)
    }

    private func move(_ assigned: Set<RowKey>, _ keys: [RowKey], _ pending: inout Pending?) async -> Outcome {
        let changed: Set<RowKey>?
        do { changed = try store.changedKeys() } catch { return .unavailable }
        guard let items = await read() else { return .unavailable }
        // 只調整下排的次序時，上排不必重來一次，但仍要核對。
        if MenuOrder.waiting(items, assigned: assigned).isEmpty, changed == nil || changed == assigned {
            if let problem = await mismatch(afterWriting: pending != nil, assigned, pending) { return problem }
            return finished(.unchanged, items, assigned, pending)
        }
        if changed != nil, let problem = restore(&pending) { return problem }
        // 上次的寫入要先反映到選單列，後面的計算才是對的。
        let isSettled = pending == nil
        if !isSettled, let problem = await mismatch(afterWriting: true) { return problem }
        for attempt in 0..<3 {
            // 順序表變了，圖示的位置也可能變了，所以重算前要重讀。
            guard let fresh = attempt == 0 && isSettled ? items : await read() else { return .unavailable }
            let waiting = Set(MenuOrder.waiting(fresh, assigned: assigned).compactMap(\.rowKey))
            guard !waiting.isEmpty else {
                if let problem = await mismatch(afterWriting: true, assigned, pending) { return problem }
                return finished(changed == nil ? .unchanged : .restored, fresh, assigned, pending)
            }
            // 沒有收起的圖示就沒有交界可以排，不必請使用者選檔案。
            guard fresh.contains(where: { $0.isOverflow && $0.place != nil }) else {
                return .left(waiting.count, unlisted: [])
            }
            guard isAllowed(), let table = store.table.read() else { return .needsAccess }
            let changes = MenuOrder.changes(fresh, assigned: assigned, table: table)
            guard !changes.isEmpty else { return .left(waiting.count, unlisted: []) }
            do {
                try store.apply(changes, for: keys, basis: table)
                var written = pending ?? Pending()
                written.expected.formUnion(assigned.intersection(listed(fresh)))
                pending = written
                let outcome = await confirm(
                    assigned: assigned, expected: written.expected.intersection(assigned), before: fresh)
                return outcome == .moved ? finished(outcome, fresh, assigned, pending) : outcome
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

    /// 還有放不回原位的圖示時，改為說明有幾個。指定到下排的已經另外核對，不算在內。
    private func finished(
        _ outcome: Outcome, _ items: [StatusItem], _ assigned: Set<RowKey>, _ pending: Pending?
    ) -> Outcome {
        guard let kept = pending?.kept, !kept.isEmpty else { return outcome }
        guard let table = store.table.read() else { return .kept(kept.count) }
        let names = MenuOrder.entries(items, in: table)
        let picked = items.filter { $0.rowKey.map(assigned.contains) ?? false }.compactMap { names[$0.id] }
        let rest = kept.subtracting(picked).filter { table[$0] != nil }
        return rest.isEmpty ? outcome : .kept(rest.count)
    }

    /// 重讀選單列，每個圖示都在順序表的次序上，才回傳 nil。
    /// 有指定的圖示時，同一次讀到的清單裡也要看得到它們，而且都已經收起。
    /// 這次沒有寫入，又不能讀順序表時，沒有東西可以核對。
    private func mismatch(
        afterWriting: Bool, _ assigned: Set<RowKey> = [], _ pending: Pending? = nil
    ) async -> Outcome? {
        guard isAllowed(), afterWriting || store.table.read() != nil else {
            return afterWriting ? .needsAccess : nil
        }
        let expected = (pending?.expected ?? []).intersection(assigned)
        var problem: Outcome?
        for attempt in 0..<6 {
            // 剛寫入時，選單列還沒有更新。
            if attempt > 0 || afterWriting { await pause() }
            guard let items = await read(), let table = store.table.read() else { continue }
            let count = MenuOrder.outOfPlace(items, in: table)
            let onTop = MenuOrder.waiting(items, assigned: assigned).count
            let unlisted = expected.subtracting(listed(items))
            if onTop > 0 || !unlisted.isEmpty {
                problem = .left(onTop, unlisted: unlisted)
            } else if count > 0 {
                problem = .outOfPlace(count)
            } else {
                return nil
            }
        }
        return problem ?? .unconfirmed
    }

    /// 只有在清單裡看到它已經收起，才算完成。找不到不算，原本就收起的指定圖示也一樣。
    /// 其餘圖示的次序也要和表一致。
    private func confirm(
        assigned: Set<RowKey>, expected: Set<RowKey>, before: [StatusItem]
    ) async -> Outcome {
        let waiting = Set(MenuOrder.waiting(before, assigned: assigned).compactMap(\.rowKey))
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

    /// 只寫回順序表，還沒有核對選單列。沒有寫成時回傳原因。
    private func restore(_ pending: inout Pending?) -> Outcome? {
        guard isAllowed() else { return .needsAccess }
        do {
            var written = pending ?? Pending()
            // 只寫入一部分也算寫過，之後要核對。
            pending = written
            written.kept.formUnion(try store.restore())
            pending = written
            return nil
        } catch MenuOrderStore.Failure.refused {
            return .needsAccess
        } catch MenuOrderStore.Failure.changedElsewhere {
            return .busy
        } catch {
            return .unavailable
        }
    }
}
