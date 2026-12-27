import AppKit
import ApplicationServices

struct StatusItem: Identifiable, Sendable {
    let id: UUID
    let pid: pid_t
    let systemIdentifier: String?
    let label: String?
    /// macOS 自己的圖示，例如電池。不一定有識別碼。
    var isSystem = false
    var isOverflow = true
    var rowKey: RowKey?
    var nativeX: CGFloat = 0
    var width: CGFloat = 0
    /// 在目前螢幕的清單裡由左數來的位置。只有其他螢幕列出這個項目時是 nil。
    var place: Int?

    /// 每次點按仍使用新取得的 UUID。穩定識別碼只用來選取、排序這次找到的項目。
    static func numbered(_ items: [StatusItem], sources: [pid_t: String]) -> [StatusItem] {
        let identifiers = items.map { item -> String? in
            if let id = item.systemIdentifier, !id.isEmpty { return "system." + id }
            return sources[item.pid].map { "app." + $0 }
        }
        let totals = Dictionary(grouping: identifiers.compactMap { $0 }, by: { $0 }).mapValues(\.count)
        var numbers = [String: Int]()
        return zip(items, identifiers).map { value, source in
            var item = value
            if let source, let total = totals[source] {
                numbers[source, default: 0] += 1
                let key = RowKey(source: source, number: numbers[source] ?? 1, total: total)
                if key.valid { item.rowKey = key }
            }
            return item
        }
    }
}

struct BarSnapshot: Sendable {
    let menu: MenuBar
    let items: [StatusItem]
}

/// 展開時只向系統查詢，等游標停在個別項目或點選時才詢問該 App。選單可能要等到關閉才回應，避免在主執行緒等待。
actor MenuAccess {
    private struct Target {
        let screen: CGRect
        let group: AXUIElement
        let button: AXUIElement
    }

    private struct Host {
        let menu: MenuBar
        let indicator: AXUIElement?
        let children: [AXUIElement]
        let pid: pid_t
    }

    private var targets: [UUID: [Target]] = [:]

    func read(
        on screen: CGRect, pointer: CGPoint? = nil, arrangement: RowArrangement = RowArrangement()
    ) -> BarSnapshot? {
        guard let host = host(on: screen, allowNoIndicator: true) else { return nil }
        guard !host.menu.expanded, let pointer, host.menu.isOverStatusItems(pointer) else {
            return BarSnapshot(menu: host.menu, items: [])
        }
        let items = collectInventory(local: host, on: screen)
        return BarSnapshot(menu: host.menu, items: arrangement.partition(items).bottom)
    }

    /// 設定視窗使用獨立的 MenuAccess，不清除使用中面板的點按目標。
    func inventory(on screen: CGRect) -> BarSnapshot? {
        guard let host = host(on: screen, allowNoIndicator: true) else { return nil }
        let items = host.menu.expanded ? [] : collectInventory(local: host, on: screen)
        return BarSnapshot(menu: host.menu, items: items)
    }

    /// 同一次展開只讀取已連接螢幕的選單列，不沿用離線螢幕或已退出 App 的舊項目。
    private func collectInventory(local: Host, on screen: CGRect) -> [StatusItem] {
        var displays = Self.activeFrames()
        if !displays.contains(screen) { displays.insert(screen, at: 0) }
        var menus: [[StatusItem]] = []
        var current = 0
        var raw = [UUID: Target]()
        var sources = [pid_t: String]()
        for display in displays {
            let bar: Host
            if display == screen {
                current = menus.count
                bar = local
            } else {
                guard let other = host(on: display, allowNoIndicator: true), other.pid == local.pid else {
                    continue
                }
                bar = other
            }
            menus.append(collect(bar, on: display, into: &raw, sources: &sources))
        }
        let merged = MenuInventory.merge(menus, current: current, sources: sources)
        targets.removeAll(keepingCapacity: true)
        for entry in merged {
            targets[entry.item.id] = entry.candidates.compactMap { raw[$0] }
        }
        return merged.map(\.item)
    }

    private static func activeFrames() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = Array(repeating: CGDirectDisplayID(0), count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        var frames: [CGRect] = []
        for id in ids.prefix(Int(count)) {
            let frame = CGDisplayBounds(id)
            if !frame.isEmpty && !frames.contains(frame) { frames.append(frame) }
        }
        return frames
    }

    private func collect(
        _ host: Host, on screen: CGRect, into raw: inout [UUID: Target], sources: inout [pid_t: String]
    ) -> [StatusItem] {
        var items: [StatusItem] = []
        for group in host.children {
            let fields = group.fields([
                kAXRoleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute,
            ])
            guard fields.count == 4, fields[0] as? String == kAXGroupRole,
                let rect = Self.rect(position: fields[1], size: fields[2]),
                !rect.isEmpty, host.menu.frame.contains(rect.center),
                host.menu.isOverflowItem(rect) || host.menu.isOverStatusItems(rect.center) || host.menu.expanded,
                let child = (fields[3] as? [AXUIElement])?.first
            else { continue }

            let isSystem = child.pid == host.pid
            // 部分系統項目多包了一層檢視。只往下找一層，不走訪其他 App 的視窗或選單。
            let button: AXUIElement
            if isSystem, child.string(kAXRoleAttribute) == kAXGroupRole {
                guard
                    let extra = child.elements(kAXChildrenAttribute).first(where: {
                        $0.string(kAXRoleAttribute) == kAXMenuBarItemRole
                    })
                else { continue }
                button = extra
            } else {
                button = child
            }
            guard let pid = button.pid, pid > 0 else { continue }
            let item = StatusItem(
                id: UUID(), pid: pid,
                systemIdentifier: isSystem ? button.string(kAXIdentifierAttribute) : nil,
                label: isSystem ? button.string(kAXDescriptionAttribute) : nil, isSystem: isSystem,
                isOverflow: host.menu.isOverflowItem(rect), nativeX: rect.minX, width: rect.width,
                place: items.count)
            if !isSystem, sources[pid] == nil {
                guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { continue }
                sources[pid] = app.bundleIdentifier
            }
            raw[item.id] = Target(screen: screen, group: group, button: button)
            items.append(item)
        }
        return items
    }

    /// 同一個 App 可能有多個圖示，只讀取游標所指項目的簡短說明。
    func detail(for item: StatusItem) -> String? {
        guard let target = activeTarget(for: item) else { return nil }
        AXUIElementSetMessagingTimeout(target.button, 0.08)
        let values = target.button.fields([
            kAXRoleAttribute, kAXHelpAttribute,
            kAXDescriptionAttribute, kAXTitleAttribute,
        ])
        guard let role = values.first as? String, role == kAXButtonRole || role == kAXMenuBarItemRole
        else { return nil }
        for case let text as String in values.dropFirst() {
            let line = text.split(whereSeparator: \.isNewline).first?.trimmingCharacters(in: .whitespaces)
            if let line, !line.isEmpty { return String(line.prefix(100)) }
        }
        return nil
    }

    /// 副螢幕的子項目有時只代表 App。遇到這種狀況，改找同一個按鈕可用的表示法。
    private func activeTarget(for item: StatusItem) -> Target? {
        guard let choices = targets[item.id] else { return nil }
        for target in choices {
            guard target.button.pid == item.pid,
                let child = target.group.elements(kAXChildrenAttribute).first,
                child == target.button
                    || (child.pid == target.group.pid
                        && child.elements(kAXChildrenAttribute).contains(target.button))
            else { continue }
            AXUIElementSetMessagingTimeout(target.button, 0.08)
            if let role = target.button.string(kAXRoleAttribute),
                [kAXButtonRole, kAXMenuBarItemRole, kAXUnknownRole, kAXGroupRole].contains(role)
            {
                return target
            }
        }
        return nil
    }

    /// 只讀目前作用中選單列的位置，用於結束短暫切換後的焦點還原。
    func activeStatusPoint() -> CGPoint? {
        guard let rect = menuAgent()?.element(kAXExtrasMenuBarAttribute)?.frame, !rect.isEmpty else { return nil }
        return rect.center
    }

    enum PressResult: Equatable, Sendable {
        case delivered
        case needsDisplay(CGRect)
        case unavailable
    }

    /// 只有尚未送出點按、而且選單列只提供 App 參照時，才需要讓來源螢幕取得焦點。
    func requestPress(_ item: StatusItem) -> PressResult {
        if let direct = activeTarget(for: item) { return deliver(direct.button) }
        guard let representations = targets[item.id] else { return .unavailable }
        for target in representations {
            guard let child = target.group.elements(kAXChildrenAttribute).first,
                child.pid == item.pid, child == target.button,
                child.string(kAXRoleAttribute) == kAXApplicationRole
            else { continue }
            return .needsDisplay(target.screen)
        }
        return .unavailable
    }

    /// 切換焦點時 AppKit 會換掉輔助使用物件。先核對原程序和項目，絕不點選 AXApplication 本身。
    func requestAfterFocus(_ item: StatusItem, on screen: CGRect) -> PressResult {
        guard !Task.isCancelled, let original = targets[item.id]?.first(where: { $0.screen == screen }),
            let host = host(on: screen, allowNoIndicator: true), !host.menu.expanded,
            let app = NSRunningApplication(processIdentifier: item.pid), !app.isTerminated
        else { return .unavailable }
        var button: AXUIElement?
        if host.children.contains(original.group) {
            button = original.group.elements(kAXChildrenAttribute).first
        } else if let key = item.rowKey, key.total == 1, key.source == app.bundleIdentifier.map({ "app." + $0 }) {
            let possible = host.children.compactMap { group -> AXUIElement? in
                guard group.string(kAXRoleAttribute) == kAXGroupRole,
                    let first = group.elements(kAXChildrenAttribute).first, first.pid == item.pid
                else { return nil }
                return first
            }
            if possible.count == 1 { button = possible.first }
        }
        guard let button, button.pid == item.pid else { return .unavailable }
        AXUIElementSetMessagingTimeout(button, 0.08)
        let role = button.string(kAXRoleAttribute)
        if role == kAXApplicationRole { return .needsDisplay(screen) }
        guard role == kAXButtonRole || role == kAXMenuBarItemRole else { return .unavailable }
        return deliver(button)
    }

    private func deliver(_ button: AXUIElement) -> PressResult {
        guard !Task.isCancelled else { return .unavailable }
        AXUIElementSetMessagingTimeout(button, 0.25)
        let result = AXUIElementPerformAction(button, kAXPressAction as CFString)
        // 同步的 NSMenu 可能已顯示，卻尚未回應。逾時時重試會關閉選單或重複執行動作。
        return result == .success || result == .cannotComplete ? .delivered : .unavailable
    }

    func reveal(on screen: CGRect) async -> MenuBar? {
        guard let current = host(on: screen) else { return nil }
        if current.menu.expanded { return current.menu }
        guard let indicator = current.indicator,
            AXUIElementPerformAction(indicator, kAXPressAction as CFString) == .success
        else { return nil }
        try? await Task.sleep(for: .milliseconds(150))
        guard let menu = host(on: screen)?.menu, menu.expanded else { return nil }
        return menu
    }

    func collapse(on screen: CGRect) {
        // 再次確認狀態，以免重新展開使用者剛收起的選單列。
        guard let host = host(on: screen), host.menu.expanded,
            let indicator = host.indicator, indicator.string(kAXIdentifierAttribute) == MenuBar.expandedID
        else { return }
        AXUIElementPerformAction(indicator, kAXPressAction as CFString)
    }

    /// 只列出選單列的擁有者，不讀 App 的視窗或選單內容。沒有雙箭頭時也可以調間距。
    func statusItemOwners() -> Set<pid_t> {
        guard let agent = menuAgent() else { return [] }
        var owners = Set<pid_t>()
        for window in agent.elements(kAXWindowsAttribute) {
            guard let frame = window.frame, frame.width > 300, (12...80).contains(frame.height) else { continue }
            for item in window.elements(kAXChildrenAttribute) {
                let fields = item.fields([kAXRoleAttribute, kAXChildrenAttribute])
                guard fields.count == 2, fields[0] as? String == kAXGroupRole,
                    let pid = (fields[1] as? [AXUIElement])?.first?.pid,
                    pid > 0, pid != agent.pid
                else { continue }
                owners.insert(pid)
            }
        }
        return owners
    }

    private func menuAgent() -> AXUIElement? {
        guard AXIsProcessTrusted(),
            let pid = NSRunningApplication.runningApplications(
                withBundleIdentifier: "com.apple.MenuBarAgent"
            ).first?.processIdentifier
        else { return nil }
        let agent = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(agent, 0.15)
        return agent
    }

    private func host(on screen: CGRect, allowNoIndicator: Bool = false) -> Host? {
        guard let agent = menuAgent(), let pid = agent.pid else { return nil }
        let menuExtras = agent.element(kAXExtrasMenuBarAttribute)
        let extras = menuExtras?.frame
        let live = menuExtras?.elements(kAXChildrenAttribute) ?? []
        var fallback: Host?
        var plain: Host?
        for window in agent.elements(kAXWindowsAttribute) {
            guard let frame = window.frame, abs(frame.minY - screen.minY) < 3,
                frame.width > screen.width * 0.7, screen.contains(frame.center)
            else { continue }
            let children = window.elements(kAXChildrenAttribute)
            // 切換桌面後可能同時保留空白遮罩及舊的選單列，只優先使用目前的輔助使用項目。
            guard !children.isEmpty else { continue }
            for indicator in children.reversed() {
                guard let identifier = indicator.string(kAXIdentifierAttribute),
                    identifier == MenuBar.collapsedID || identifier == MenuBar.expandedID,
                    indicator.string(kAXRoleAttribute) == kAXButtonRole,
                    let rect = indicator.frame,
                    let menu = MenuBar(frame: frame, indicator: rect, identifier: identifier, extras: extras)
                else { continue }
                let candidate = Host(menu: menu, indicator: indicator, children: children, pid: pid)
                if live.contains(indicator) { return candidate }
                if fallback == nil { fallback = candidate }
                break
            }
            guard allowNoIndicator, fallback == nil else { continue }
            // 其他螢幕的 AXExtrasMenuBar 可能仍指向主螢幕。僅採用這個視窗內的狀態圖示範圍。
            let status = children.reduce(CGRect.null) { partial, group in
                guard group.string(kAXRoleAttribute) == kAXGroupRole, let area = group.frame,
                    !area.isEmpty, frame.contains(area.center), !group.elements(kAXChildrenAttribute).isEmpty
                else { return partial }
                return partial.union(area.intersection(frame))
            }
            guard !status.isEmpty, let menu = MenuBar(frame: frame, statusArea: status) else { continue }
            if plain == nil || children.contains(where: { live.contains($0) }) {
                plain = Host(menu: menu, indicator: nil, children: children, pid: pid)
            }
        }
        return fallback ?? plain
    }

    fileprivate static func rect(position: AnyObject, size: AnyObject) -> CGRect? {
        guard CFGetTypeID(position) == AXValueGetTypeID(),
            CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
            AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return CGRect(origin: point, size: extent)
    }
}

extension AXUIElement {
    fileprivate var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(self, &pid) == .success ? pid : nil
    }

    fileprivate var frame: CGRect? {
        let fields = fields([kAXPositionAttribute, kAXSizeAttribute])
        return fields.count == 2 ? MenuAccess.rect(position: fields[0], size: fields[1]) : nil
    }

    fileprivate func fields(_ names: [String]) -> [AnyObject] {
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(self, names as CFArray, [], &values) == .success
        else { return [] }
        return values as? [AnyObject] ?? []
    }

    fileprivate func element(_ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    fileprivate func elements(_ attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(self, attribute as CFString, &value)
        return value as? [AXUIElement] ?? []
    }

    fileprivate func string(_ attribute: String) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(self, attribute as CFString, &value)
        return value as? String
    }
}
