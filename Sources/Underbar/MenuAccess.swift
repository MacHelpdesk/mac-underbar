import AppKit
import ApplicationServices

struct StatusItem: Identifiable, Sendable {
    let id: UUID
    let pid: pid_t
    let systemIdentifier: String?
    let label: String?
}

struct BarSnapshot: Sendable {
    let menu: MenuBar
    let items: [StatusItem]
}

/// 展開時只向系統查詢，等游標停在個別項目或點選時才詢問該 App。選單可能要等到關閉才回應，避免在主執行緒等待。
actor MenuAccess {
    private struct Target {
        let group: AXUIElement
        let button: AXUIElement
    }

    private struct Host {
        let menu: MenuBar
        let indicator: AXUIElement
        let children: [AXUIElement]
        let pid: pid_t
    }

    private var targets: [UUID: Target] = [:]

    func read(on screen: CGRect, pointer: CGPoint? = nil) -> BarSnapshot? {
        guard let host = host(on: screen) else { return nil }
        guard !host.menu.expanded, let pointer, host.menu.isOverStatusItems(pointer) else {
            return BarSnapshot(menu: host.menu, items: [])
        }
        targets.removeAll(keepingCapacity: true)
        var items: [StatusItem] = []
        for group in host.children {
            let fields = group.fields([
                kAXRoleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute,
            ])
            guard fields.count == 4, fields[0] as? String == kAXGroupRole,
                let rect = Self.rect(position: fields[1], size: fields[2]),
                host.menu.isOverflowItem(rect),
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
                label: isSystem ? button.string(kAXDescriptionAttribute) : nil)
            targets[item.id] = Target(group: group, button: button)
            items.append(item)
        }
        return BarSnapshot(menu: host.menu, items: items)
    }

    /// 同一個 App 可能有多個圖示，只讀取游標所指項目的簡短說明。
    func detail(for item: StatusItem) -> String? {
        guard let target = targets[item.id], target.button.pid == item.pid else { return nil }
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

    func press(_ item: StatusItem) -> Bool {
        guard let target = targets[item.id], target.button.pid == item.pid,
            let child = target.group.elements(kAXChildrenAttribute).first,
            child == target.button
                || (child.pid == target.group.pid && child.elements(kAXChildrenAttribute).contains(target.button))
        else { return false }
        AXUIElementSetMessagingTimeout(target.button, 0.25)
        // 有些 App 在這裡回傳 AXApplication。只操作原本的控制項。
        guard let role = target.button.string(kAXRoleAttribute),
            [kAXButtonRole, kAXMenuBarItemRole, kAXUnknownRole, kAXGroupRole].contains(role)
        else { return false }
        let result = AXUIElementPerformAction(target.button, kAXPressAction as CFString)
        // 同步的 NSMenu 可能已顯示，卻尚未回應。逾時時重試會關閉選單或重複執行動作。
        return result == .success || result == .cannotComplete
    }

    func reveal(on screen: CGRect) async -> MenuBar? {
        guard let current = host(on: screen) else { return nil }
        if current.menu.expanded { return current.menu }
        guard AXUIElementPerformAction(current.indicator, kAXPressAction as CFString) == .success
        else { return nil }
        try? await Task.sleep(for: .milliseconds(150))
        guard let menu = host(on: screen)?.menu, menu.expanded else { return nil }
        return menu
    }

    func collapse(on screen: CGRect) {
        // 再次確認狀態，以免重新展開使用者剛收起的選單列。
        guard let host = host(on: screen), host.menu.expanded,
            host.indicator.string(kAXIdentifierAttribute) == MenuBar.expandedID
        else { return }
        AXUIElementPerformAction(host.indicator, kAXPressAction as CFString)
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

    private func host(on screen: CGRect) -> Host? {
        guard let agent = menuAgent(), let pid = agent.pid else { return nil }
        for window in agent.elements(kAXWindowsAttribute) {
            guard let frame = window.frame, abs(frame.minY - screen.minY) < 3,
                frame.width > screen.width * 0.7, screen.contains(frame.center)
            else { continue }
            let children = window.elements(kAXChildrenAttribute)
            for indicator in children.reversed() {
                guard let identifier = indicator.string(kAXIdentifierAttribute),
                    identifier == MenuBar.collapsedID || identifier == MenuBar.expandedID,
                    indicator.string(kAXRoleAttribute) == kAXButtonRole,
                    let rect = indicator.frame,
                    let menu = MenuBar(
                        frame: frame, indicator: rect, identifier: identifier,
                        extras: agent.element(kAXExtrasMenuBarAttribute)?.frame)
                else { continue }
                return Host(menu: menu, indicator: indicator, children: children, pid: pid)
            }
        }
        return nil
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
