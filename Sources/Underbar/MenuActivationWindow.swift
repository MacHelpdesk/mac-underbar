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
            contentRect: CGRect(origin: origin, size: size), styleMask: [.borderless], backing: .buffered,
            defer: false)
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
        let window = MenuActivationWindow(screen: screen)
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
        NSApp.activate()
        defer {
            // 使用者已切到另一個 App 或按鈕已打開新視窗時，不把焦點拉回來。
            let canRestore = NSApp.isActive && (NSApp.keyWindow == nil || NSApp.keyWindow === window)
            window.orderOut(nil)
            if canRestore {
                if let oldWindow, oldWindow.isVisible {
                    oldWindow.makeKeyAndOrderFront(nil)
                } else if let previous, previous != .current, !previous.isTerminated {
                    previous.activate()
                }
            }
        }
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return false }
            guard NSApp.isActive, window.isMainWindow, window.screen == screen else { continue }
            switch await access.requestAfterFocus(item, on: source) {
            case .delivered: return true
            case .needsDisplay: continue
            case .unavailable: return false
            }
        }
        return false
    }
}
