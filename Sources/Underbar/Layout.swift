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

enum PanelSide: Sendable { case bottom, left }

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

    let side: PanelSide
    let badgeWidth: CGFloat
    let notice: String?

    init(
        menu: MenuBar, screen: CGRect, pointer: CGPoint, count: Int, spacing: Int = 8, side: PanelSide = .bottom,
        notice: String? = nil
    ) {
        self.side = side
        let left = side == .left && !menu.indicator.isNull
        self.notice = notice
        badgeWidth = notice != nil ? 245 : (count == 0 ? 150 : 66)
        let controls = 2 * Self.inset + Self.controls + badgeWidth
        let right =
            left ? min(screen.maxX - 8, max(menu.indicator.maxX + 6, screen.minX + controls + 56)) : screen.maxX - 8
        let available = max(1, right - screen.minX - 8 - controls)
        slot = 28 + CGFloat(IconSpacing.clamped(spacing))
        // 下排優先換行，整組靠近游標。只有整個螢幕都容納不下時才要水平捲動。
        let fitAcross = max(1, Int(available / slot))
        let fitDown = max(1, Int((screen.maxY - menu.frame.maxY - Self.gap - 8) / Self.height))
        let n = max(0, count)
        let minimumRows = n == 0 ? 1 : 1 + (n - 1) / fitAcross
        rows = side == .bottom ? min(minimumRows, fitDown) : 1
        columns = n == 0 ? 0 : 1 + (n - 1) / rows
        contentWidth = CGFloat(columns) * slot
        let width = min(available, contentWidth) + controls
        let x = left ? right - width : max(screen.minX + 8, min(round(pointer.x - width / 2), right - width))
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

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }

    func flippingY(primaryHeight: CGFloat) -> CGRect {
        CGRect(x: minX, y: primaryHeight - maxY, width: width, height: height)
    }
}
