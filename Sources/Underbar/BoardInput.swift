import SwiftUI

/// 只有編輯視窗的圖示區會處理滑鼠事件。其他控制項、右鍵選單與捲動仍交給原檢視。
struct BoardInput: NSViewRepresentable {
    let editor: ArrangementEditorModel

    func makeNSView(context: Context) -> BoardPointerView { BoardPointerView(editor: editor) }
    func updateNSView(_ view: BoardPointerView, context: Context) { view.editor = editor }
}

@MainActor
final class BoardPointerView: NSView {
    private struct Press {
        let point: CGPoint
        let area: IconArea
        let icon: CatalogIcon?
        let original: IconSelection
        let originalOffset: CGFloat
        let flags: NSEvent.ModifierFlags
        var moved = false
    }

    var editor: ArrangementEditorModel
    private var press: Press?
    private var scrolling: Task<Void, Never>?
    private var pointer = CGPoint.zero
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(editor: ArrangementEditorModel) {
        self.editor = editor
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, !editor.applying, let event = NSApp.currentEvent,
            [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type),
            let superview
        else { return nil }
        let local = convert(point, from: superview)
        guard bounds.contains(local), editor.iconFrames.area(at: local) != nil else { return nil }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let area = editor.iconFrames.area(at: point) else { return }
        window?.makeFirstResponder(self)
        let flags = event.modifierFlags.intersection([.command, .shift])
        let icons = editor.icons(in: area)
        let key = editor.iconFrames.hit(at: point, in: area, order: icons.compactMap(\.key))
        let icon = key.flatMap { found in icons.first { $0.key == found } }
        stopScrolling()
        press = Press(
            point: point, area: area, icon: icon, original: editor.selection,
            originalOffset: editor.iconFrames.scroll[area]?.offset ?? 0, flags: flags)
        if let icon {
            if event.clickCount == 2, flags.isEmpty {
                press = nil
                editor.activate(icon, in: area)
            } else if !flags.isEmpty || !editor.selection.contains(icon.key, in: area) {
                editor.select(icon, in: area, flags: flags)
            }
        } else if flags.isEmpty {
            editor.selection.clear(in: area)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard var start = press else { return }
        let pt = convert(event.locationInWindow, from: nil)
        guard start.moved || hypot(pt.x - start.point.x, pt.y - start.point.y) >= 4 else { return }
        start.moved = true
        press = start
        pointer = pt
        scrollIfNeeded()
        if let icon = start.icon {
            if !editor.selection.contains(icon.key, in: start.area) { editor.select(icon, in: start.area) }
            editor.drag = DragLocation(token: IconDrag(id: icon.id), point: pt, fromBottom: start.area.isBottom)
        } else {
            enclose(start, at: pt)
        }
    }

    private func nextScroll() -> IconScrollTarget? {
        guard let press else { return nil }
        let area: IconArea = press.icon == nil ? press.area : .bottom
        return editor.iconFrames.nextScroll(at: pointer, in: area)
    }

    private func scrollIfNeeded() {
        guard nextScroll() != nil else {
            stopScrolling()
            return
        }
        guard scrolling == nil else { return }
        scrolling = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(170))
            while !Task.isCancelled, let self, let target = self.nextScroll() {
                self.editor.scrollTarget = target
                try? await Task.sleep(for: .milliseconds(45))
                guard !Task.isCancelled else { return }
                if let start = self.press, start.icon == nil { self.enclose(start, at: self.pointer) }
                if self.nextScroll() == target { break }
            }
            if !Task.isCancelled { self?.stopScrolling() }
        }
    }

    private func stopScrolling() {
        scrolling?.cancel()
        scrolling = nil
        editor.scrollTarget = nil
    }

    private func enclose(_ start: Press, at point: CGPoint) {
        let bounds = start.area.isBottom ? editor.bottomBounds : editor.sourceBounds
        let delta = start.originalOffset - (editor.iconFrames.scroll[start.area]?.offset ?? 0)
        var origin = start.point
        if start.area.isBottom { origin.x += delta } else { origin.y += delta }
        let rect = CGRect(
            x: min(point.x, origin.x), y: min(point.y, origin.y),
            width: max(1, abs(point.x - origin.x)), height: max(1, abs(point.y - origin.y)))
        editor.marquee = rect.intersection(bounds)
        let hits = editor.iconFrames.hits(
            in: rect, from: start.area, order: editor.orderedKeys(from: start.area),
            scrolled: abs(delta) > 0.5)
        editor.selection.enclose(hits, in: start.area, startingWith: start.original, modifiers: start.flags)
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = press else { return }
        stopScrolling()
        press = nil
        let end = convert(event.locationInWindow, from: nil)
        if start.moved, let icon = start.icon {
            editor.finishDrag(
                DragLocation(token: IconDrag(id: icon.id), point: end, fromBottom: start.area.isBottom))
        } else if start.moved {
            enclose(start, at: end)
            editor.marquee = nil
        } else if let icon = start.icon, start.flags.isEmpty {
            editor.select(icon, in: start.area)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.isKeyWindow == true, event.type == .keyDown else { return false }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "a" {
            window?.makeFirstResponder(self)
            editor.selectAll()
            return true
        }
        if flags.isEmpty, event.keyCode == 53, press != nil || !editor.selection.keys.isEmpty {
            cancelOperation(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @objc override func selectAll(_ sender: Any?) { editor.selectAll() }

    override func cancelOperation(_ sender: Any?) {
        stopScrolling()
        if let start = press {
            press = nil
            editor.selection = start.original
            editor.drag = nil
            editor.marquee = nil
        } else {
            editor.clearSelection()
        }
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "a" {
            editor.selectAll()
        } else if flags.isEmpty && [51, 117].contains(event.keyCode) && editor.selection.area.isBottom {
            editor.removeSelection()
        } else if flags.isEmpty && event.keyCode == 49 && !editor.selection.keys.isEmpty {
            if editor.selection.area.isBottom { editor.removeSelection() } else { editor.addSelection() }
        } else if flags.isEmpty && event.keyCode == 53 {
            cancelOperation(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, press != nil { cancelOperation(nil) }
        super.viewWillMove(toWindow: newWindow)
    }
}
