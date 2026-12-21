import AppKit

/// 僅在使用者點選了系統只提供 App 參照的項目後，短暫讓原圖示所在的螢幕取得焦點。
/// 不移動游標，也不透過座標模擬點按。一般選單按鈕不會使用這個視窗。
@MainActor
final class MenuActivationWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(screen: NSScreen) {
        let size = CGSize(width: 162, height: 36)
        let origin = NSPoint(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.maxY - size.height - 8)
        super.init(
            contentRect: CGRect(origin: origin, size: size), styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        level = .floating
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        collectionBehavior = [.transient, .fullScreenAuxiliary, .moveToActiveSpace]
        let glass = NSGlassEffectView()
        glass.cornerRadius = size.height / 2
        let container = NSView(frame: CGRect(origin: .zero, size: size))
        let text = NSTextField(labelWithString: String(localized: "正在開啟原選單…"))
        text.font = .systemFont(ofSize: 13, weight: .medium)
        text.alignment = .center
        text.frame = CGRect(
            x: 0, y: (size.height - text.fittingSize.height) / 2, width: size.width, height: text.fittingSize.height
        )
        container.addSubview(text)
        glass.contentView = container
        contentView = glass
        setFrameOrigin(origin)
    }

    static func open(_ item: StatusItem, on source: CGRect, using access: MenuAccess) async -> Bool {
        guard !Task.isCancelled, let main = NSScreen.screens.first,
            let screen = NSScreen.screens.first(where: {
                $0.frame.flippingY(primaryHeight: main.frame.maxY) == source
            })
        else { return false }
        let previous = NSWorkspace.shared.frontmostApplication
        let oldWindow = NSApp.keyWindow
        let activePoint = await access.activeStatusPoint()
        guard !Task.isCancelled, NSWorkspace.shared.frontmostApplication == previous else { return false }
        let originalScreen =
            oldWindow?.screen ?? activePoint.flatMap { point in
                NSScreen.screens.first { $0.frame.flippingY(primaryHeight: main.frame.maxY).contains(point) }
            } ?? NSScreen.main ?? main
        let alreadyVisible = menuWindows(for: item.pid, on: source)
        let policy = NSApp.activationPolicy()
        guard policy == .regular || (policy == .accessory && NSApp.setActivationPolicy(.regular)) else {
            return false
        }
        let window = MenuActivationWindow(screen: screen)
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
        // 只有主動點選且找不到直接按鈕時，才會從選單列工具暫時切換成一般 App。
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
        let delivered = await forward(item, on: source, using: access, window: window, previous: previous)
        if delivered {
            window.alphaValue = 0
            await waitForMenu(item: item, on: source, window: window, alreadyVisible: alreadyVisible)
        }
        // 若從另一個螢幕移除最後一個作用中視窗，macOS 可能把焦點交給該螢幕背後的 App。
        // 只有仍持有焦點時，才將已淡出的暫用視窗移回原螢幕。全程不改動使用者視窗。
        if !Task.isCancelled, NSApp.isActive, NSApp.keyWindow === window,
            originalScreen != screen, NSScreen.screens.contains(originalScreen)
        {
            window.alphaValue = 0
            let home = originalScreen.visibleFrame
            window.setFrameOrigin(
                NSPoint(x: home.midX - window.frame.width / 2, y: home.maxY - window.frame.height - 8))
            for _ in 0..<8 {
                try? await Task.sleep(for: .milliseconds(22))
                if Task.isCancelled || !NSApp.isActive || NSScreen.main == originalScreen { break }
            }
        }
        let ownWindow = NSApp.keyWindow == nil || NSApp.keyWindow === window
        let restore = MenuFocus.restorePrevious(
            ownsFocus: NSApp.isActive, sameWindow: ownWindow,
            previousIsRunning: previous?.isTerminated == false, isUnderbar: previous == .current)
        if restore, let previous { NSApp.yieldActivation(to: previous) }
        // 先關閉暫用視窗、還原背景模式。若還在前景時就交還，Dock 消失時可能再次改變焦點。
        let handoffStarted = ProcessInfo.processInfo.systemUptime
        window.orderOut(nil)
        window.close()
        if policy == .accessory { NSApp.setActivationPolicy(.accessory) }
        if restore, let previous, !previous.isTerminated {
            _ = previous.activate(from: .current, options: [])
            // Dock 退出時系統可能再次選中來源螢幕後方的視窗。只在短暫交接期間、
            // 沒有任何新輸入且目標 App 未接手的情況下，才補交一次原焦點。
            try? await Task.sleep(for: .milliseconds(90))
            let front = NSWorkspace.shared.frontmostApplication
            if !Task.isCancelled, !previous.isTerminated, !previous.isHidden,
                let front, let anyInput = CGEventType(rawValue: UInt32.max),
                FocusHandoff.shouldRestore(
                    elapsed: ProcessInfo.processInfo.systemUptime - handoffStarted,
                    idle: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput),
                    previous: previous.processIdentifier, current: front.processIdentifier,
                    target: item.pid)
            {
                let app = AXUIElementCreateApplication(previous.processIdentifier)
                AXUIElementSetMessagingTimeout(app, 0.12)
                AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            }
        } else if previous == .current, ownWindow, NSApp.isActive, let oldWindow, oldWindow.isVisible {
            oldWindow.makeKeyAndOrderFront(nil)
        }
        return delivered
    }

    /// 只等候可用的按鈕出現。送出動作後無論結果都不再送第二次。
    private static func forward(
        _ item: StatusItem, on source: CGRect, using access: MenuAccess, window: MenuActivationWindow,
        previous: NSRunningApplication?
    ) async -> Bool {
        var acquired = false
        for attempt in 0..<18 {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return false }
            if !NSApp.isActive, acquired || NSWorkspace.shared.frontmostApplication != previous { return false }
            acquired = acquired || NSApp.isActive
            if attempt == 5 && !NSApp.isActive {
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
                window.makeMain()
            }
            guard NSApp.isActive, window.isMainWindow, let main = NSScreen.screens.first,
                window.screen?.frame.flippingY(primaryHeight: main.frame.maxY) == source
            else { continue }
            switch await access.requestAfterFocus(item, on: source) {
            case .delivered: return true
            case .needsDisplay: continue
            case .unavailable: return false
            }
        }
        return false
    }

    private static func waitForMenu(
        item: StatusItem, on screen: CGRect, window: MenuActivationWindow, alreadyVisible: Set<CGWindowID>
    ) async {
        var state = MenuFocus(now: ProcessInfo.processInfo.systemUptime)
        while !Task.isCancelled {
            let ownsFocus = NSApp.isActive && (NSApp.keyWindow == nil || NSApp.keyWindow === window)
            let visible = !menuWindows(for: item.pid, on: screen).isSubset(of: alreadyVisible)
            guard
                state.shouldWait(
                    now: ProcessInfo.processInfo.systemUptime, visible: visible, ownsFocus: ownsFocus,
                    cancelled: Task.isCancelled)
            else { break }
            try? await Task.sleep(for: .milliseconds(60))
        }
    }

    /// 只比對來源 App、視窗層級和位置，不讀取視窗標題或選單內容。
    private static func menuWindows(for pid: pid_t, on screen: CGRect) -> Set<CGWindowID> {
        guard
            let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return Set(
            windows.compactMap { entry in
                guard let owner = entry[kCGWindowOwnerPID as String] as? Int32, owner == pid,
                    let level = entry[kCGWindowLayer as String] as? Int,
                    let values = entry[kCGWindowBounds as String] as? NSDictionary,
                    let frame = CGRect(dictionaryRepresentation: values),
                    MenuFocus.isMenu(frame, level: level, screen: screen)
                else { return nil }
                return entry[kCGWindowNumber as String] as? CGWindowID
            })
    }
}
