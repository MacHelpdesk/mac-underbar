import AppKit

/// 左側與上排都是捷徑來源，可以跨區選取。下排有自己獨立的選取範圍。
enum IconArea: CaseIterable {
    case left, top, bottom
    var isBottom: Bool { self == .bottom }
}

struct IconSelection: Equatable {
    private(set) var area: IconArea = .left
    private(set) var keys = Set<RowKey>()
    private(set) var anchor: RowKey?

    func contains(_ key: RowKey?, in area: IconArea) -> Bool {
        guard self.area.isBottom == area.isBottom, let key else { return false }
        return keys.contains(key)
    }

    mutating func clear(in area: IconArea? = nil) {
        self.area = area ?? self.area
        keys = []
        anchor = nil
    }

    mutating func selectAll(_ ordered: [RowKey], in area: IconArea) {
        self.area = area
        keys = Set(ordered)
        anchor = ordered.first
    }

    mutating func click(
        _ key: RowKey, in area: IconArea, order: [RowKey], modifiers: NSEvent.ModifierFlags
    ) {
        guard let end = order.firstIndex(of: key) else { return }
        if self.area.isBottom != area.isBottom { clear(in: area) }
        self.area = area
        if modifiers.contains(.shift), let anchor, let start = order.firstIndex(of: anchor) {
            let interval = order[min(start, end)...max(start, end)]
            if modifiers.contains(.command) { keys.formUnion(interval) } else { keys = Set(interval) }
            return
        }
        if modifiers.contains(.command) {
            if !keys.insert(key).inserted { keys.remove(key) }
        } else {
            keys = [key]
        }
        anchor = keys.contains(key) ? key : order.first(where: keys.contains)
    }

    /// 每一格都從按下時的狀態重算，讓選取框縮小時能回復原選取。
    mutating func enclose(
        _ hits: [RowKey], in area: IconArea, startingWith initial: IconSelection,
        modifiers: NSEvent.ModifierFlags
    ) {
        let previous = initial.area.isBottom == area.isBottom ? initial.keys : []
        self.area = area
        if modifiers.contains(.command) {
            keys = previous.symmetricDifference(hits)
        } else if modifiers.contains(.shift) {
            keys = previous.union(hits)
        } else {
            keys = Set(hits)
        }
        anchor = hits.first(where: keys.contains)
        if anchor == nil, let old = initial.anchor, keys.contains(old) { anchor = old }
    }
}

/// 座標全都相對於「排列圖示」中的三個區域，捲動後只比對仍在可見範圍內的圖示。
struct IconFrames {
    var areas: [IconArea: CGRect] = [:]
    var viewports: [IconArea: CGRect] = [:]
    var frames: [IconArea: [RowKey: CGRect]] = [:]
    var scroll: [IconArea: ScrollRange] = [:]

    func nextScroll(at point: CGPoint, in area: IconArea) -> IconScrollTarget? {
        guard let port = viewports[area], let range = scroll[area], range.limit > 0 else { return nil }
        let step: CGFloat
        if area.isBottom {
            guard point.y >= port.minY && point.y <= port.maxY else { return nil }
            step = point.x < port.minX + 22 ? -14 : (point.x > port.maxX - 22 ? 14 : 0)
        } else {
            guard point.x >= port.minX && point.x <= port.maxX else { return nil }
            step = point.y < port.minY + 12 ? -10 : (point.y > port.maxY - 12 ? 10 : 0)
        }
        guard step != 0, let next = range.advanced(by: step) else { return nil }
        return IconScrollTarget(area: area, offset: next)
    }

    func area(at point: CGPoint) -> IconArea? {
        IconArea.allCases.first { areas[$0]?.contains(point) == true }
    }

    func visible(_ key: RowKey, in area: IconArea) -> CGRect {
        guard let frame = frames[area]?[key], let viewport = viewports[area] else { return .null }
        return frame.intersection(viewport)
    }

    /// 捲動或移除圖示後，上一個畫面的座標可能仍在。只接受目前仍在這一區的項目。
    func hit(at point: CGPoint, in area: IconArea, order: [RowKey]) -> RowKey? {
        order.first { visible($0, in: area).contains(point) }
    }

    func hits(in rect: CGRect, from area: IconArea, order: [RowKey], scrolled: Bool = false) -> [RowKey] {
        let zones: [IconArea] = area.isBottom ? [.bottom] : [.left, .top]
        return order.filter { key in
            zones.contains { zone in
                let item = scrolled && zone == area ? (frames[zone]?[key] ?? .null) : visible(key, in: zone)
                return !item.isEmpty && !item.intersection(rect).isEmpty
            }
        }
    }
}

struct ScrollRange: Equatable {
    let offset: CGFloat
    let limit: CGFloat

    func advanced(by amount: CGFloat) -> CGFloat? {
        let position = min(max(0, limit), max(0, offset + amount))
        return abs(position - offset) > 0.5 ? position : nil
    }
}

struct IconScrollTarget: Equatable {
    let area: IconArea
    let offset: CGFloat
}
