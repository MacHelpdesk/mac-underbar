import Foundation

/// 各狀態列可能只列出一部分按鈕。跨螢幕只合併身分，可見性一律取自當前狀態列。
struct MenuInventory {
    struct Entry {
        let item: StatusItem
        /// 一個按鈕可能有多個輔助使用表示法。只有確認為原按鈕的項目才能用來點按。
        let candidates: [UUID]
    }

    private struct Owner: Hashable {
        let pid: pid_t
        let systemIdentifier: String?
    }

    private struct Slot: Hashable {
        let owner: Owner
        let ordinalFromRight: Int
    }

    /// 優先採用項目較齊全的排列。窄螢幕漏掉前段時，從右端對齊同一 App 的多個圖示。
    private static func slots(_ items: [StatusItem]) -> [(Slot, StatusItem)] {
        var counts: [Owner: Int] = [:]
        var result: [(Slot, StatusItem)] = []
        for item in items.reversed() {
            let owner = Owner(pid: item.pid, systemIdentifier: item.systemIdentifier)
            let ordinal = counts[owner, default: 0] + 1
            counts[owner] = ordinal
            result.append((Slot(owner: owner, ordinalFromRight: ordinal), item))
        }
        return result.reversed()
    }

    static func merge(_ menus: [[StatusItem]], current: Int, sources: [pid_t: String]) -> [Entry] {
        guard menus.indices.contains(current) else { return [] }
        let order = menus.indices.sorted { a, b in
            menus[a].count == menus[b].count ? a < b : menus[a].count > menus[b].count
        }
        var sequence = [Slot]()
        var originals = [Slot: [StatusItem]]()
        var local = [Slot: StatusItem]()
        for index in order {
            for (slot, item) in slots(menus[index]) {
                if originals[slot] == nil { sequence.append(slot) }
                originals[slot, default: []].append(item)
                if index == current { local[slot] = item }
            }
        }
        var buttons = [StatusItem]()
        var candidates = [UUID: [UUID]]()
        for slot in sequence {
            guard let variants = originals[slot], var chosen = local[slot] ?? variants.first else { continue }
            if local[slot] == nil {
                // 在別處看得到不代表在這裡也看得到。
                chosen.isOverflow = true
                chosen.nativeX = 0
                chosen.width = 0
                chosen.place = nil
            }
            candidates[chosen.id] = [chosen.id] + variants.compactMap { $0.id == chosen.id ? nil : $0.id }
            buttons.append(chosen)
        }
        return StatusItem.numbered(buttons, sources: sources).map {
            Entry(item: $0, candidates: candidates[$0.id] ?? [$0.id])
        }
    }
}
