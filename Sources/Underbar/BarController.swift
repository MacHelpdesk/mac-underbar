import AppKit

@MainActor
final class BarController {
    private let access = MenuAccess()
    var arrangement = RowArrangement() {
        didSet { if oldValue != arrangement { dismiss() } }
    }
    var spacing = SpacingStore.fallback
    var hoverDelay = HoverDelay.duration(tenths: HoverDelay.defaultTenths) {
        didSet {
            if hoverDelay != oldValue && !panel.isVisible { dismiss() }
        }
    }
    var openSettings: (() -> Void)? {
        didSet {
            panel.openSettings = { [weak self] in
                self?.dismiss()
                self?.openSettings?()
            }
        }
    }
    private let panel = RowPanel()
    private let indicator = IndicatorClick()
    var filtersIndicator: Bool { indicator.available }
    private var monitors: [Any] = []
    private var screens: [CGRect] = []
    private var primaryHeight: CGFloat = 0
    private var hover: HoverSession?
    private var hoverTask: Task<Void, Never>?
    private var clickTask: Task<Void, Never>?
    private var nativeTask: Task<Void, Never>?
    private var activationTask: Task<Void, Never>?
    private var native: NativeSession?
    private var blockUntilExit = false

    func start() {
        indicator.onClick = { [weak self] point in self?.toggleLeft(at: point) }
        indicator.connect()
        guard monitors.isEmpty else { return }
        reset()
        panel.detail = { [access] item in await access.detail(for: item) }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(
            matching: mask,
            handler: { [weak self] event in
                self?.handle(event)
            })
        {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(
            matching: mask,
            handler: { [weak self] event in
                if event.window !== self?.panel { self?.handle(event) }
                return event
            })
        {
            monitors.append(local)
        }
    }

    func stop() {
        activationTask?.cancel()
        indicator.stop()
        indicator.onClick = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        reset()
    }

    func reset() {
        indicator.remember(nil)
        if !monitors.isEmpty { indicator.connect() }
        dismiss()
        clickTask?.cancel()
        clickTask = nil
        nativeTask?.cancel()
        nativeTask = nil
        native = nil
        blockUntilExit = false
        primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        screens = NSScreen.screens.map { $0.frame.flippingY(primaryHeight: primaryHeight) }
    }

    private var pointer: CGPoint {
        let location = NSEvent.mouseLocation
        return CGPoint(x: location.x, y: primaryHeight - location.y)
    }

    private func handle(_ event: NSEvent) {
        guard activationTask == nil else { return }
        let point = pointer
        let screen = screens.first { $0.contains(point) && point.y < $0.minY + 48 }
        if event.type != .mouseMoved {
            if event.type == .leftMouseDown, screen != nil, native == nil,
                indicator.handlesPlainClick(at: point, flags: event.modifierFlags)
            {
                return
            }
            dismiss()
            blockUntilExit = screen != nil
            if native != nil {
                native?.didClick(at: point)
            } else if event.type == .leftMouseDown, let screen {
                checkNativeClick(screen: screen, point: point)
            }
            return
        }

        if screen == nil { blockUntilExit = false }
        // 展開後交給 RowLayout 判斷，讓游標能穿過兩排之間的空隙。
        guard !panel.isVisible else { return }
        guard let screen, !blockUntilExit, clickTask == nil,
            native == nil, NSEvent.pressedMouseButtons == 0
        else {
            if hover != nil { dismiss() }
            return
        }
        if hover?.screen != screen {
            dismiss()
            hover = HoverSession(screen: screen, delay: hoverDelay)
        }
        hover?.move(to: point)
        guard hover?.deadline != nil else {
            hoverTask?.cancel()
            hoverTask = nil
            return
        }
        guard hoverTask == nil else { return }
        hoverTask = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.hoverTask = nil } }
            if self.hover?.menu == nil {
                // 略過快速滑過的游標。先查範圍，滿足停留時間後才讀取各個圖示。
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                if !self.indicator.available { self.indicator.connect() }
                let menu = await self.access.read(on: screen, arrangement: self.arrangement)?.menu
                guard !Task.isCancelled else { return }
                self.indicator.remember(menu)
                guard let menu, !menu.expanded else {
                    self.hover = nil
                    return
                }
                self.hover?.resolve(menu, pointer: self.pointer)
            }
            guard let deadline = self.hover?.deadline else { return }
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled else { return }
            await self.showWhileHovering(on: screen)
            if !Task.isCancelled { self.hover = nil }
        }
    }

    private func showWhileHovering(on screen: CGRect) async {
        let p = pointer
        guard screen.contains(p), p.y < screen.minY + 48, NSEvent.pressedMouseButtons == 0,
            let snapshot = await access.read(on: screen, pointer: p, arrangement: arrangement),
            !Task.isCancelled, NSEvent.pressedMouseButtons == 0, !snapshot.items.isEmpty,
            snapshot.menu.isOverStatusItems(pointer), !Self.hasMenu(attachedTo: snapshot.menu)
        else { return }

        await present(snapshot, on: screen, point: pointer, side: .bottom)
    }

    /// 只有確認為未展開的系統雙箭頭，才改顯示此螢幕尚未放入下排的項目。
    private func toggleLeft(at point: CGPoint) {
        guard activationTask == nil, !monitors.isEmpty, let screen = screens.first(where: { $0.contains(point) })
        else { return }
        let closing = panel.isVisible && panel.side == .left
        dismiss()
        clickTask?.cancel()
        clickTask = nil
        nativeTask?.cancel()
        nativeTask = nil
        native = nil
        blockUntilExit = true
        guard !closing else { return }
        hoverTask = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.hoverTask = nil } }
            guard
                let snapshot = await self.access.read(
                    on: screen, pointer: point, arrangement: self.arrangement, side: .left),
                !Task.isCancelled, !snapshot.menu.expanded, snapshot.menu.isOverIndicator(point)
            else { return }
            await self.present(snapshot, on: screen, point: point, side: .left)
        }
    }

    private func present(_ snapshot: BarSnapshot, on screen: CGRect, point: CGPoint, side: PanelSide) async {
        indicator.remember(snapshot.menu)
        let layout = RowLayout(
            menu: snapshot.menu, screen: screen, pointer: point, count: snapshot.items.count, spacing: spacing,
            side: side)
        panel.show(items: snapshot.items, layout: layout, primaryHeight: primaryHeight) { [weak self] item in
            self?.select(item, screen: screen, menu: snapshot.menu)
        }
        let started = ProcessInfo.processInfo.systemUptime
        // 快速切換 App 或操作選單時，系統可能略過游標移動事件。只在展開期間定時檢查位置。
        var outsideSince: TimeInterval?
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if snapshot.items.isEmpty && now - started > 2.2 && !layout.frame.contains(pointer) { break }
            if layout.contains(pointer, menu: snapshot.menu) {
                outsideSince = nil
            } else if let outsideSince {
                if now - outsideSince >= 0.12 { break }
            } else {
                outsideSince = now
            }
        }
        if !Task.isCancelled { panel.dismiss() }
    }

    private func dismiss() {
        hover = nil
        hoverTask?.cancel()
        hoverTask = nil
        if panel.isVisible { panel.dismiss() }
    }

    private func select(_ item: StatusItem, screen: CGRect, menu: MenuBar) {
        guard activationTask == nil else { return }
        dismiss()
        blockUntilExit = true
        activationTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.activationTask = nil
                let p = self.pointer
                if !self.screens.contains(where: { $0.contains(p) && p.y < $0.minY + 48 }) {
                    self.blockUntilExit = false
                }
            }
            let result = await self.access.requestPress(item)
            guard !Task.isCancelled else { return }
            let notice: String
            switch result {
            case .delivered: return
            case .needsDisplay(let source):
                if await MenuActivationWindow.open(item, on: source, using: self.access) { return }
                guard !Task.isCancelled else { return }
                let index = self.screens.firstIndex(of: source) ?? 0
                let label = index == 0 ? String(localized: "主螢幕") : String(localized: "螢幕 \(index + 1)")
                notice = String(localized: "請在\(label)用 Option 點雙箭頭查看原圖示")
            case .unavailable:
                notice = String(localized: "請按住 Option 點雙箭頭，使用原選單")
            }
            // 特殊選單保留原生操作入口，不猜測其他 App 的按鈕位置。
            let layout = RowLayout(
                menu: menu, screen: screen, pointer: self.pointer, count: 0, side: .left, notice: notice)
            self.panel.show(items: [], layout: layout, primaryHeight: self.primaryHeight) { _ in }
            self.hoverTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { self?.panel.dismiss() }
            }
        }
    }

    private func checkNativeClick(screen: CGRect, point: CGPoint) {
        clickTask?.cancel()
        clickTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(130))
            guard let self, !Task.isCancelled else { return }
            let snapshot = await self.access.read(on: screen)
            guard !Task.isCancelled else { return }
            self.clickTask = nil
            guard let menu = snapshot?.menu, menu.expanded, menu.isOverIndicator(point) else { return }
            self.track(menu: menu, screen: screen)
        }
    }

    private func track(menu: MenuBar, screen: CGRect, grace: TimeInterval = 0) {
        indicator.remember(nil)
        nativeTask?.cancel()
        let earliestClose = ProcessInfo.processInfo.systemUptime + grace
        native = NativeSession(menu: menu)
        nativeTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(160))
                guard let self, !Task.isCancelled else { return }
                guard await self.access.read(on: screen)?.menu.expanded == true else { break }
                guard !Task.isCancelled else { return }
                guard ProcessInfo.processInfo.systemUptime >= earliestClose else { continue }
                let tracking = NSEvent.pressedMouseButtons != 0 || Self.hasMenu(attachedTo: menu)
                if self.native?.shouldCollapse(
                    at: ProcessInfo.processInfo.systemUptime,
                    pointer: self.pointer, isTracking: tracking) == true
                {
                    await self.access.collapse(on: screen)
                    break
                }
            }
            if !Task.isCancelled {
                self?.native = nil
                self?.nativeTask = nil
            }
        }
    }

    /// 只判斷視窗位置與大小，不讀取標題或擷取螢幕。
    private static func hasMenu(attachedTo bar: MenuBar) -> Bool {
        guard
            let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID) as? [[String: Any]]
        else { return false }
        return windows.contains { window in
            guard let level = window[kCGWindowLayer as String] as? Int, (3...101).contains(level),
                let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                let rect = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return bar.isAttachedMenu(rect, layer: level)
        }
    }
}
