import AppKit

/// 面板不取得鍵盤焦點。移動游標時，使用者可以在原本的 App 繼續打字。
@MainActor
final class RowPanel: NSPanel {
    private let glass = NSGlassEffectView()
    private let scroller = HorizontalScrollView()
    private let strip = NSView()
    private let settings = NSButton()
    private let countLabel = NSTextField(labelWithString: "")
    private(set) var side: PanelSide = .bottom
    private let divider = NSBox()
    var openSettings: (() -> Void)?
    var detail: ((StatusItem) async -> String?)?

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        level = .popUpMenu
        hasShadow = true
        isFloatingPanel = true
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        isMovable = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        title = Product.name
        glass.cornerRadius = RowLayout.height / 2
        glass.effectIsInteractive = true
        scroller.drawsBackground = false
        scroller.scrollerStyle = .overlay
        scroller.autohidesScrollers = true
        scroller.horizontalScrollElasticity = .none
        scroller.verticalScrollElasticity = .none
        scroller.documentView = strip
        let container = NSView()
        countLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        countLabel.alignment = .center
        countLabel.textColor = .secondaryLabelColor
        countLabel.lineBreakMode = .byTruncatingTail
        countLabel.maximumNumberOfLines = 1
        container.addSubview(countLabel)
        container.addSubview(scroller)
        divider.boxType = .separator
        container.addSubview(divider)
        settings.title = ""
        settings.bezelStyle = .accessoryBarAction
        settings.isBordered = false
        settings.imagePosition = .imageOnly
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        settings.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        settings.toolTip = String(localized: "圖示間距與設定")
        settings.setAccessibilityLabel(String(localized: "圖示間距與設定"))
        settings.target = self
        settings.action = #selector(configure)
        container.addSubview(settings)
        glass.contentView = container
        contentView = glass
    }

    @objc private func configure() { openSettings?() }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(
        items: [StatusItem], layout: RowLayout, primaryHeight: CGFloat,
        onPress: @escaping (StatusItem) -> Void
    ) {
        setFrame(layout.frame.flippingY(primaryHeight: primaryHeight), display: false)
        populate(items: items, layout: layout, onPress: onPress)
        alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
        orderFrontRegardless()
        if alphaValue < 1 {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.11
                animator().alphaValue = 1
            }
        }
    }

    func populate(items: [StatusItem], layout: RowLayout, onPress: @escaping (StatusItem) -> Void) {
        let height = RowLayout.height
        side = layout.side
        let area = side == .left ? String(localized: "左側") : String(localized: "下排")
        let label = layout.notice ?? (items.isEmpty ? String(localized: "左側沒有其他圖示") : "\(area) \(items.count)")
        countLabel.stringValue = label
        countLabel.setAccessibilityLabel(label)
        countLabel.toolTip = String(localized: "按住 Option 點雙箭頭，可查看 macOS 原始清單。")
        let labelHeight = countLabel.fittingSize.height
        countLabel.frame = CGRect(
            x: RowLayout.inset, y: (height - labelHeight) / 2, width: layout.badgeWidth, height: labelHeight)
        scroller.isHidden = items.isEmpty
        scroller.frame = CGRect(
            x: countLabel.frame.maxX, y: 0,
            width: max(0, layout.frame.width - 2 * RowLayout.inset - layout.badgeWidth - RowLayout.controls),
            height: height)
        scroller.hasHorizontalScroller = layout.contentWidth > scroller.frame.width
        let controlX = scroller.frame.maxX
        divider.frame = CGRect(x: controlX + 2, y: 12, width: 1, height: height - 24)
        settings.frame = CGRect(x: controlX + 5, y: 0, width: RowLayout.controls - 5, height: height)
        for button in strip.subviews { button.removeFromSuperview() }
        strip.frame = CGRect(x: 0, y: 0, width: layout.contentWidth, height: height)
        let totals = Dictionary(grouping: items, by: \.pid).mapValues(\.count)
        var ordinals = [pid_t: Int]()
        for (index, item) in items.enumerated() {
            ordinals[item.pid, default: 0] += 1
            let ordinal = item.rowKey?.ordinal ?? ((totals[item.pid] ?? 0) > 1 ? ordinals[item.pid] : nil)
            let button = ItemButton(item: item, ordinal: ordinal, action: onPress)
            button.detail = detail
            button.frame = CGRect(
                x: CGFloat(index) * layout.slot, y: 0,
                width: layout.slot, height: height)
            strip.addSubview(button)
        }
        scroller.contentView.scroll(to: .zero)
        scroller.reflectScrolledClipView(scroller.contentView)
    }

    func dismiss() {
        orderOut(nil)
        for button in strip.subviews { button.removeFromSuperview() }
    }
}

private final class HorizontalScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        guard let documentView, documentView.frame.width > bounds.width else { return }
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let delta = abs(dx) > abs(dy) ? dx : dy
        let x = contentView.bounds.minX - delta * (event.hasPreciseScrollingDeltas ? 1 : 28)
        contentView.scroll(to: CGPoint(x: max(0, min(x, documentView.frame.width - bounds.width)), y: 0))
        reflectScrolledClipView(contentView)
    }
}

private final class ItemButton: NSButton {
    private let item: StatusItem
    private let ordinal: Int?
    private let invoke: (StatusItem) -> Void
    var detail: ((StatusItem) async -> String?)?
    private var tooltipTask: Task<Void, Never>?
    private let name: String
    private var tracking: NSTrackingArea?
    private var hovered = false { didSet { needsDisplay = true } }

    init(item: StatusItem, ordinal: Int?, action: @escaping (StatusItem) -> Void) {
        self.item = item
        self.ordinal = ordinal
        invoke = action
        let app = NSRunningApplication(processIdentifier: item.pid)
        let base = item.label ?? app?.localizedName ?? String(localized: "選單列項目")
        name = ordinal.map { "\(base) (\($0))" } ?? base
        super.init(frame: .zero)
        title = ""
        isBordered = false
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyDown
        toolTip = name
        setAccessibilityLabel(name)
        setAccessibilityHelp(String(localized: "開啟選單列項目"))
        image = item.icon(size: 26)
        if item.systemIdentifier != nil { symbolConfiguration = .init(pointSize: 16, weight: .medium) }
        target = self
        self.action = #selector(trigger)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        tooltipTask?.cancel()
        tooltipTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard let self, !Task.isCancelled, let detail,
                let text = await detail(item), !Task.isCancelled, text != name
            else { return }
            toolTip = "\(name)\n\(text)"
        }
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        tooltipTask?.cancel()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { tooltipTask?.cancel() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func draw(_ dirtyRect: NSRect) {
        if hovered || isHighlighted {
            let side = min(bounds.width, 34)
            let rect = CGRect(
                x: (bounds.width - side) / 2, y: (bounds.height - side) / 2,
                width: side, height: side)
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.2 : 0.1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
        }
        super.draw(dirtyRect)
        if let number = ordinal {
            let badge = NSRect(x: bounds.midX + 3, y: 5, width: 12, height: 12)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(ovalIn: badge).fill()
            let text = NSAttributedString(
                string: String(number),
                attributes: [
                    .font: NSFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: NSColor.white,
                ])
            text.draw(at: NSPoint(x: badge.midX - text.size().width / 2, y: badge.midY - text.size().height / 2))
        }
    }

    @objc private func trigger() { invoke(item) }
}

extension StatusItem {
    @MainActor
    func icon(size: CGFloat) -> NSImage {
        if let identifier = systemIdentifier,
            let symbol = NSImage(
                systemSymbolName: Self.symbols[identifier] ?? "menubar.rectangle",
                accessibilityDescription: label)
        {
            return symbol
        }
        if let icon = NSRunningApplication(processIdentifier: pid)?.icon?.copy() as? NSImage {
            icon.size = NSSize(width: size, height: size)
            return icon
        }
        return NSImage(systemSymbolName: "app.dashed", accessibilityDescription: label) ?? NSImage()
    }

    private static let symbols = [
        "com.apple.menuextra.wifi": "wifi", "com.apple.menuextra.battery": "battery.100",
        "com.apple.menuextra.sound": "speaker.wave.2",
        "com.apple.menuextra.bluetooth": "dot.radiowaves.left.and.right",
        "com.apple.menuextra.focusmode": "moon", "com.apple.menuextra.clock": "clock",
        "com.apple.menuextra.timemachine": "clock.arrow.circlepath",
        "com.apple.menuextra.display": "display", "com.apple.menuextra.controlcenter": "switch.2",
    ]
}
