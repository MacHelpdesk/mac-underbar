import Foundation

/// 實際顯示面板前，一律使用左上角為原點的輔助使用座標。
struct MenuBar: Equatable, Sendable {
    let frame: CGRect
    let indicator: CGRect
    let expanded: Bool
    let statusStart: CGFloat

    static let collapsedID = "menu-bar-overflow-indicator"
    static let expandedID = "menu-bar-overflow-indicator-expanded"

    init?(frame: CGRect, indicator: CGRect, identifier: String, extras: CGRect? = nil) {
        guard identifier == Self.collapsedID || identifier == Self.expandedID,
            frame.width > frame.height, (12...80).contains(frame.height),
            !indicator.isEmpty, frame.contains(indicator.center)
        else { return nil }
        self.frame = frame
        self.indicator = indicator
        expanded = identifier == Self.expandedID
        if let extras, extras.intersects(indicator), frame.contains(extras.center) {
            statusStart = min(extras.minX, indicator.minX)
        } else {
            statusStart = indicator.minX
        }
    }

    /// 即使此螢幕沒有雙箭頭，也可能仍有可從其他狀態列補回的按鈕。
    init?(frame: CGRect, statusArea: CGRect) {
        guard frame.width > frame.height, (12...80).contains(frame.height),
            !statusArea.isEmpty, frame.contains(statusArea.center), statusArea.intersects(frame),
            statusArea.minX >= frame.minX, statusArea.maxX <= frame.maxX + 1
        else { return nil }
        self.frame = frame
        indicator = .null
        expanded = false
        statusStart = statusArea.minX
    }

    /// macOS 27 會把收起的項目靠齊雙箭頭的右緣。文字較長時，左緣可能離箭頭很遠。
    func isOverflowItem(_ rect: CGRect) -> Bool {
        !indicator.isNull && !expanded && !rect.isEmpty && frame.contains(rect.center)
            && rect.intersects(indicator) && abs(rect.maxX - indicator.maxX) <= 2
    }

    func isOverStatusItems(_ point: CGPoint) -> Bool {
        frame.contains(point) && point.x >= statusStart - 8
    }

    func isOverIndicator(_ point: CGPoint) -> Bool {
        !indicator.isNull && indicator.insetBy(dx: -5, dy: -4).contains(point)
    }

    /// 選單視窗包含陰影，可能超出螢幕上緣。
    func isAttachedMenu(_ rect: CGRect, layer: Int) -> Bool {
        (3...101).contains(layer) && rect.minY <= frame.maxY + 16
            && rect.maxY > frame.maxY + 8 && rect.maxX > frame.minX && rect.minX < frame.maxX
            && rect.width < frame.width && rect.height > 12
    }
}

struct RowLayout: Equatable, Sendable {
    static let inset: CGFloat = 6
    static let height: CGFloat = 44
    static let gap: CGFloat = 4
    static let controls: CGFloat = 38

    let frame: CGRect
    let slot: CGFloat
    let contentWidth: CGFloat
    let rows: Int
    let columns: Int

    let badgeWidth: CGFloat
    let notice: String?

    init(
        menu: MenuBar, screen: CGRect, pointer: CGPoint, count: Int, spacing: Int = 8, notice: String? = nil
    ) {
        self.notice = notice
        badgeWidth = notice == nil ? 66 : 245
        // 提示要使用者去點雙箭頭，所以靠齊雙箭頭，不跟著游標。
        let atIndicator = notice != nil && !menu.indicator.isNull
        let controls = 2 * Self.inset + Self.controls + badgeWidth
        let edge = screen.maxX - 8
        let right = atIndicator ? min(edge, max(menu.indicator.maxX + 6, screen.minX + 8 + controls)) : edge
        let available = max(1, right - screen.minX - 8 - controls)
        slot = 28 + CGFloat(IconSpacing.clamped(spacing))
        // 下排優先換行，整組靠近游標。只有整個螢幕都容納不下時才要水平捲動。
        let fitAcross = max(1, Int(available / slot))
        let fitDown = max(1, Int((screen.maxY - menu.frame.maxY - Self.gap - 8) / Self.height))
        let n = max(0, count)
        let minimumRows = n == 0 ? 1 : 1 + (n - 1) / fitAcross
        rows = min(minimumRows, fitDown)
        columns = n == 0 ? 0 : 1 + (n - 1) / rows
        contentWidth = CGFloat(columns) * slot
        let width = min(available, contentWidth) + controls
        let x =
            atIndicator ? right - width : max(screen.minX + 8, min(round(pointer.x - width / 2), right - width))
        frame = CGRect(x: x, y: menu.frame.maxY + Self.gap, width: width, height: Self.height * CGFloat(rows))
    }

    /// AppKit 的原點在左下角，依照閱讀順序從最上列開始排。
    func buttonFrame(at index: Int) -> CGRect {
        guard index >= 0, columns > 0, index / columns < rows else { return .zero }
        return CGRect(
            x: CGFloat(index % columns) * slot, y: CGFloat(rows - 1 - index / columns) * Self.height,
            width: slot, height: Self.height)
    }

    /// 游標通過兩排之間的空隙時，維持展開。
    func contains(_ point: CGPoint, menu: MenuBar) -> Bool {
        menu.isOverStatusItems(point)
            || frame.union(
                CGRect(
                    x: frame.minX, y: menu.frame.minY, width: frame.width,
                    height: menu.frame.height + Self.gap)
            ).contains(point)
    }
}

/// 按下雙箭頭之後，等 macOS 展開清單。macOS 在放開滑鼠鍵後才展開。
struct NativeClick {
    enum Step: Equatable {
        case wait, stop
        case watch(MenuBar)
    }

    private let point: CGPoint
    private var onIndicator = false
    private var deadline: TimeInterval?

    init(at point: CGPoint) { self.point = point }

    /// 沒有讀到選單列，或讀到的選單列缺少雙箭頭，都視為尚未展開。
    mutating func next(_ menu: MenuBar?, isPressed: Bool, at time: TimeInterval) -> Step {
        if let menu, !menu.indicator.isNull {
            guard menu.isOverIndicator(point) else { return .stop }
            onIndicator = true
            if menu.expanded { return .watch(menu) }
        }
        // 確認點在雙箭頭上之後，按著多久都繼續等。還沒確認時一律限時，以免一直讀取。
        if isPressed, onIndicator {
            deadline = nil
            return .wait
        }
        guard let deadline else {
            deadline = time + 0.6
            return .wait
        }
        return time < deadline ? .wait : .stop
    }
}

struct NativeSession {
    let menu: MenuBar
    var usedItem = false
    private var canCloseSince: TimeInterval?

    init(menu: MenuBar) {
        self.menu = menu
    }

    mutating func didClick(at point: CGPoint) {
        usedItem = !menu.isOverIndicator(point)
        canCloseSince = nil
    }

    /// 選單或子選單仍在使用時，保持原生選單列展開。
    mutating func shouldCollapse(
        at time: TimeInterval, pointer: CGPoint,
        isTracking: Bool
    ) -> Bool {
        guard !isTracking, usedItem || !menu.frame.contains(pointer) else {
            canCloseSince = nil
            return false
        }
        guard let since = canCloseSince else {
            canCloseSince = time
            return false
        }
        return time - since >= 0.32
    }
}

/// 原生清單從按下到收起的狀態。一次只追蹤一個螢幕的清單，但每次按下都重新等待展開。
struct NativeList {
    private(set) var screen: CGRect?
    private var click: NativeClick?
    private var session: NativeSession?
    private var pressedAt: TimeInterval = 0

    var isIdle: Bool { click == nil && session == nil }
    var isWaiting: Bool { click != nil }

    /// `screen` 是按下的選單列所在的螢幕，不在選單列上就是 nil。
    /// 改按另一個螢幕時，不再等待或追蹤原本的清單，並回傳那個螢幕，由呼叫端收起。
    mutating func press(at point: CGPoint, on screen: CGRect?, at time: TimeInterval) -> CGRect? {
        pressedAt = time
        session?.didClick(at: point)
        guard let screen else { return nil }
        let previous = !isIdle && self.screen != screen ? self.screen : nil
        if previous != nil { session = nil }
        self.screen = screen
        click = NativeClick(at: point)
        return previous
    }

    /// `time` 是開始讀取的時間。回傳 true 表示該收起清單。
    mutating func next(
        _ menu: MenuBar?, pointer: CGPoint, isPressed: Bool, isTracking: Bool, at time: TimeInterval
    ) -> Bool {
        // 按下之前就開始的讀取，看不到這次按下的結果。
        guard time >= pressedAt else { return false }
        switch click?.next(menu, isPressed: isPressed, at: time) {
        case .watch(let menu):
            click = nil
            session = NativeSession(menu: menu)
        case .stop: click = nil
        case .wait, nil: break
        }
        guard menu?.expanded == true else {
            session = nil
            return false
        }
        guard session?.shouldCollapse(at: time, pointer: pointer, isTracking: isTracking) == true else {
            return false
        }
        session = nil
        return true
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }

    func flippingY(primaryHeight: CGFloat) -> CGRect {
        CGRect(x: minX, y: primaryHeight - maxY, width: width, height: height)
    }
}
