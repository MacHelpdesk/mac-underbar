import AppKit

extension ArrangementEditorModel {
    func icons(in area: IconArea) -> [CatalogIcon] {
        switch area {
        case .left: left
        case .top: top
        case .bottom: bottom
        }
    }

    func orderedKeys(from area: IconArea) -> [RowKey] {
        (area.isBottom ? bottom : left + top).compactMap(\.key)
    }

    var selectedKeys: [RowKey] {
        orderedKeys(from: selection.area).filter(selection.keys.contains)
    }

    func moveKeys(for icon: CatalogIcon, fromBottom: Bool) -> [RowKey] {
        guard let key = icon.key else { return [] }
        if selection.contains(key, in: fromBottom ? .bottom : .left) { return selectedKeys }
        return [key]
    }

    func select(_ icon: CatalogIcon, in area: IconArea, flags: NSEvent.ModifierFlags = []) {
        guard let key = icon.key else { return }
        selection.click(key, in: area, order: orderedKeys(from: area), modifiers: flags)
    }

    func selectAll() {
        let area = selection.area
        selection.selectAll(icons(in: area).compactMap(\.key), in: area)
    }

    func clearSelection() {
        drag = nil
        marquee = nil
        selection.clear()
        hint = nil
    }

    func pickMode(_ mode: RowArrangement.Mode) {
        guard draft.mode != mode else { return }
        clearSelection()
        draft.mode = mode
    }

    func addSelection() {
        guard !selection.area.isBottom else { return }
        let selected = selectedKeys
        guard !selected.isEmpty else { return }
        draft.add(selected)
        clearSelection()
    }

    func removeSelection() {
        guard !selection.keys.isEmpty else { return }
        if selection.area.isBottom {
            customizeCurrentRow()
        } else if !draft.usesSelection {
            return
        }
        draft.removeAll(selection.keys)
        clearSelection()
    }

    func removeGroup(containing icon: CatalogIcon) {
        guard let key = icon.key else { return }
        if !selection.contains(key, in: .bottom) { select(icon, in: .bottom) }
        removeSelection()
    }

    func adjustGroup(containing icon: CatalogIcon, by direction: Int) {
        if !selection.contains(icon.key, in: .bottom) { select(icon, in: .bottom) }
        guard !selection.keys.isEmpty else { return }
        customizeCurrentRow()
        draft.step(selection.keys, by: direction)
    }

    func canStep(_ icon: CatalogIcon, by direction: Int) -> Bool {
        let moving = Set(moveKeys(for: icon, fromBottom: true))
        let row = bottom.compactMap(\.key)
        return row.indices.contains { i in
            moving.contains(row[i]) && row.indices.contains(i + direction) && !moving.contains(row[i + direction])
        }
    }

    func activate(_ icon: CatalogIcon, in area: IconArea) {
        if area.isBottom {
            returnToSystem(IconDrag(id: icon.id))
        } else {
            toggle(icon)
        }
        clearSelection()
    }

    var dragCount: Int {
        guard let drag, let icon = draggedIcon else { return 0 }
        return moveKeys(for: icon, fromBottom: drag.fromBottom).count
    }

    func finishDrag(_ movement: DragLocation) {
        defer { drag = nil }
        let origin = movement.fromBottom ? bottom : inventory
        guard let icon = origin.first(where: { $0.id == movement.token.id }) else { return }
        let group = moveKeys(for: icon, fromBottom: movement.fromBottom)
        guard !group.isEmpty else { return }
        if bottomBounds.contains(movement.point), !stripBounds.isNull {
            if movement.fromBottom { customizeCurrentRow() }
            guard let index = insertion(at: movement.point) else { return }
            if movement.fromBottom {
                draft.place(group, at: index)
            } else {
                draft.place(group, at: draft.usesSelection ? index : draft.keys.count)
            }
            selection.selectAll(group, in: .bottom)
        } else if movement.fromBottom && sourceBounds.contains(movement.point) {
            customizeCurrentRow()
            draft.removeAll(Set(group))
            clearSelection()
        }
        hint = nil
    }
}
