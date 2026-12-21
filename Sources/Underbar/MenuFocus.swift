import Foundation

/// 只追蹤指定 App 的新選單視窗。避免在選單尚未出現或子選單交接時提早把焦點交還。
struct MenuFocus {
    private let openedAt: TimeInterval
    private var lastVisible: TimeInterval?

    init(now: TimeInterval) { openedAt = now }

    mutating func shouldWait(now: TimeInterval, visible: Bool, ownsFocus: Bool, cancelled: Bool) -> Bool {
        guard !cancelled, ownsFocus else { return false }
        if visible {
            lastVisible = now
            return true
        }
        if let lastVisible { return now - lastVisible < 0.14 }
        return now - openedAt < 0.24
    }

    static func restorePrevious(ownsFocus: Bool, sameWindow: Bool, previousIsRunning: Bool, isUnderbar: Bool)
        -> Bool
    {
        ownsFocus && sameWindow && previousIsRunning && !isUnderbar
    }

    static func isMenu(_ frame: CGRect, level: Int, screen: CGRect) -> Bool {
        guard screen.intersects(frame), !frame.isEmpty, frame.width < screen.width else { return false }
        return (3...101).contains(level) && frame.minY <= screen.minY + 85 && frame.maxY > screen.minY + 28
    }
}

/// 交接後若使用者已經輸入、目標 App 自己取得焦點，或已回到原 App，都不再切換。
enum FocusHandoff {
    static func shouldRestore(
        elapsed: TimeInterval, idle: TimeInterval, previous: pid_t, current: pid_t, target: pid_t
    ) -> Bool {
        (0...0.5).contains(elapsed) && idle > elapsed && previous > 0 && current > 0
            && previous != current && target != current
    }
}
