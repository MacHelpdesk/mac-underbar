import Foundation

/// 用 0.1 秒為單位儲存，讓滑桿與上下箭頭使用相同的整數刻度。
enum HoverDelay {
    static let range = 1...30
    static let defaultTenths = 10

    static func duration(tenths: Int) -> Duration {
        .milliseconds(100 * (range.contains(tenths) ? tenths : defaultTenths))
    }
}

/// 每次進入螢幕上緣時建立。離開狀態圖示區會取消倒數，圖示之間的移動則不影響。
struct HoverSession {
    let screen: CGRect
    let delay: Duration
    private(set) var menu: MenuBar?
    private(set) var deadline: ContinuousClock.Instant?
    private var initialDeadline: ContinuousClock.Instant?
    private var bounds = CGRect.null

    init(screen: CGRect, delay: Duration) {
        self.screen = screen
        self.delay = delay
    }

    mutating func resolve(_ menu: MenuBar, pointer: CGPoint, at now: ContinuousClock.Instant = .now) {
        self.menu = menu
        // 查詢期間只保留移動範圍。若全程都在圖示區，就從第一次移入起算。
        if let initialDeadline, menu.isOverStatusItems(bounds.origin),
            menu.isOverStatusItems(CGPoint(x: bounds.maxX, y: bounds.maxY))
        {
            deadline = initialDeadline
        }
        move(to: pointer, at: now)
    }

    mutating func move(to point: CGPoint, at now: ContinuousClock.Instant = .now) {
        guard let menu else {
            bounds = bounds.union(CGRect(origin: point, size: .zero))
            if initialDeadline == nil { initialDeadline = now + delay }
            // 範圍若包含左側選單，保守地從最後一次移動起算。
            deadline = now + delay
            return
        }
        if !menu.isOverStatusItems(point) {
            deadline = nil
        } else if deadline == nil {
            deadline = now + delay
        }
    }
}
