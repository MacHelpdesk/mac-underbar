import AppKit

/// Dock 圖示只在有需要時出現。設定視窗與開啟原選單都會用到，所以記錄誰還需要，都不需要時才收起。
@MainActor
final class DockIcon {
    enum Reason { case settings, menu }

    static let shared = DockIcon { NSApp.setActivationPolicy($0 ? .regular : .accessory) }

    private let setVisible: (Bool) -> Bool
    private var reasons = Set<Reason>()

    init(setVisible: @escaping (Bool) -> Bool) {
        self.setVisible = setVisible
    }

    /// 系統不允許時回傳 false。
    func show(for reason: Reason) -> Bool {
        guard !reasons.isEmpty || setVisible(true) else { return false }
        reasons.insert(reason)
        return true
    }

    func hide(for reason: Reason) {
        guard reasons.remove(reason) != nil, reasons.isEmpty else { return }
        _ = setVisible(false)
    }
}
