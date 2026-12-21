import AppKit
import ApplicationServices

/// 只接收送往 MenuBarAgent 的左鍵事件。其餘按鍵、其他程式及非雙箭頭的按鈕均交給系統。
struct IndicatorPress {
    private var claimed: Int64?

    mutating func consume(
        type: CGEventType, flags: CGEventFlags, number: Int64, isCollapsedArrow: () -> Bool
    ) -> Bool {
        if type == .leftMouseUp {
            defer { claimed = nil }
            return claimed == number
        }
        guard type == .leftMouseDown else { return false }
        claimed = nil
        let modifiers: CGEventFlags = [.maskAlternate, .maskCommand, .maskControl, .maskShift, .maskSecondaryFn]
        guard flags.intersection(modifiers).isEmpty, isCollapsedArrow() else { return false }
        claimed = number
        return true
    }
}

/// 點按送達時系統偶爾來不及回覆。只在這個螢幕剛確認的雙箭頭矩形內容許短暫逾時。
struct RecentIndicator {
    private var rect = CGRect.null
    private var time: TimeInterval = 0

    mutating func update(_ menu: MenuBar?, at now: TimeInterval) {
        rect = menu.flatMap { $0.expanded ? nil : $0.indicator } ?? .null
        time = now
    }

    func contains(_ point: CGPoint, at now: TimeInterval) -> Bool {
        (0...0.85).contains(now - time) && !rect.isNull && rect.contains(point)
    }
}

@MainActor
final class IndicatorClick {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var agent: NSRunningApplication?
    private var target: AXUIElement?
    private var press = IndicatorPress()
    private var recent = RecentIndicator()

    func remember(_ menu: MenuBar?) {
        recent.update(menu, at: ProcessInfo.processInfo.systemUptime)
    }
    var onClick: ((CGPoint) -> Void)?
    private var disabledByUser = false

    var available: Bool {
        guard let port, agent?.isTerminated == false else { return false }
        return CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port)
    }

    /// NSEvent 的通知可能比目標程序的事件先到或晚到，避免第二次切換同一個面板。
    func handlesPlainClick(at point: CGPoint, flags: NSEvent.ModifierFlags) -> Bool {
        guard available, let agent, let target,
            flags.intersection([.shift, .command, .option, .control, .function]).isEmpty
        else { return false }
        if recent.contains(point, at: ProcessInfo.processInfo.systemUptime) { return true }
        return Self.isArrow(at: point, in: target, pid: agent.processIdentifier) == true
    }

    func connect() {
        guard !disabledByUser, !available else { return }
        stop()
        guard AXIsProcessTrusted(),
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent")
                .first(where: { !$0.isTerminated }), app.processIdentifier > 0
        else { return }
        let events: CGEventMask = 1 << CGEventType.leftMouseDown.rawValue | 1 << CGEventType.leftMouseUp.rawValue
        guard
            let tap = CGEvent.tapCreateForPid(
                pid: app.processIdentifier, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: events,
                callback: { _, type, event, context in
                    guard let context else { return Unmanaged.passUnretained(event) }
                    let object = Unmanaged<IndicatorClick>.fromOpaque(context).takeUnretainedValue()
                    let point = event.location
                    let flags = event.flags
                    let number = event.getIntegerValueField(.mouseEventNumber)
                    let handled = MainActor.assumeIsolated {
                        object.receive(type: type, point: point, flags: flags, number: number)
                    }
                    return handled ? nil : Unmanaged.passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return
        }
        let target = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(target, 0.04)
        self.target = target
        self.port = tap
        self.source = source
        self.agent = app
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    isolated deinit { stop() }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        remember(nil)
        port = nil
        source = nil
        target = nil
        agent = nil
        press = IndicatorPress()
    }

    private func receive(type: CGEventType, point: CGPoint, flags: CGEventFlags, number: Int64) -> Bool {
        if type == .tapDisabledByTimeout {
            press = IndicatorPress()
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        if type == .tapDisabledByUserInput {
            disabledByUser = true
            press = IndicatorPress()
            return false
        }
        guard let target, let agent, let onClick else { return false }
        let pid = agent.processIdentifier
        let justConfirmed = recent.contains(point, at: ProcessInfo.processInfo.systemUptime)
        let consumed = press.consume(type: type, flags: flags, number: number) {
            Self.isArrow(at: point, in: target, pid: pid) ?? justConfirmed
        }
        if consumed && type == .leftMouseDown {
            Task { @MainActor in onClick(point) }
        }
        return consumed
    }

    /// 每次都核對目前的按鈕，避免螢幕或圖示位置改變後用舊座標攔到其他項目。
    private static func isArrow(at point: CGPoint, in target: AXUIElement, pid: pid_t) -> Bool? {
        var hit: AXUIElement?
        var owner: pid_t = 0
        let hitResult = AXUIElementCopyElementAtPosition(target, Float(point.x), Float(point.y), &hit)
        if hitResult == .cannotComplete { return nil }
        guard hitResult == .success, let hit, AXUIElementGetPid(hit, &owner) == .success, owner == pid
        else { return false }
        AXUIElementSetMessagingTimeout(hit, 0.04)
        var attrs: CFArray?
        let result = AXUIElementCopyMultipleAttributeValues(
            hit, [kAXRoleAttribute, kAXIdentifierAttribute] as CFArray, [], &attrs)
        if result == .cannotComplete { return nil }
        return result == .success && (attrs as? [String]) == [kAXButtonRole, MenuBar.collapsedID]
    }
}
