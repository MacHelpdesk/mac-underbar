import AppKit

/// macOS 只列出排得下的圖示，最左邊的會從清單消失。這裡用順序表找出可能排不下的 App。
/// 只有名稱，沒有按鈕，所以不能放進下排，也不能點按。
enum UnlistedApps {
    struct App: Equatable {
        let pid: pid_t
        let bundleID: String?
        /// 有些 App 在順序表用執行檔名稱登記。
        let executable: String?

        /// Bundle ID 相同的是同一個 App。沒有 bundle ID 時分不出來，每個程序各算一個。
        var identity: String { bundleID ?? "pid:\(pid)" }
    }

    enum Result: Equatable {
        /// 沒有可用的授權，不能確定有沒有漏掉。
        case needsFile
        case unknown
        case found([App])

        /// 視窗裡那一列的內容。沒有要說明的事時是 nil。
        var row: Row? {
            switch self {
            case .needsFile: Row(text: String(localized: "少了圖示？macOS 不會列出排不下的圖示。"), action: .selectFile)
            case .unknown: Row(text: String(localized: "無法確定有沒有排不下的圖示。"), action: nil)
            case .found([]): nil
            case .found(let apps):
                Row(text: String(localized: "可能有 \(apps.count) 個 App 的圖示排不下"), action: .explain(apps))
            }
        }
    }

    struct Row: Equatable {
        enum Action: Equatable {
            case selectFile
            case explain([App])
        }

        let text: String
        let action: Action?
    }

    /// 沒有選過順序檔就不讀。全部排得下時不必讀，也不必請使用者選檔案。
    static func look(
        for items: [StatusItem], isAllowed: () -> Bool, table: () -> [String: Double]?, running: () -> [App]
    ) -> Result {
        // macOS 自己的圖示不照順序表排進清單。
        let items = items.filter { !$0.isSystem }
        guard items.contains(where: isCollapsed) else { return .found([]) }
        guard isAllowed() else { return .needsFile }
        guard let table = table(), let apps = find(items, table: table, running: running()) else { return .unknown }
        return .found(apps)
    }

    /// 正在執行、一個圖示都沒列出，而且紀錄排在清單最左邊的 App。無法確定清單排到哪裡時回傳 nil。
    /// 順序表會留著舊紀錄，數字較小的那些如果真的有圖示，早就排進清單了。
    private static func find(_ items: [StatusItem], table: [String: Double], running: [App]) -> [App]? {
        var numbers = [String: [Double]]()
        for (entry, value) in table where entry.hasPrefix("status:") {
            let name = entry.dropFirst("status:".count)
            guard let end = name.range(of: "::"), end.lowerBound > name.startIndex else { continue }
            numbers[String(name[..<end.lowerBound]), default: []].append(value)
        }

        let copies = Dictionary(grouping: running.filter { $0.bundleID != "com.apple.MenuBarAgent" }, by: \.identity)
        // 好幾個 App 都用同一個名稱時，看不出那筆紀錄是誰的。Bundle ID 只屬於一個 App。
        var owners = [String: Set<String>]()
        for app in copies.values.joined() {
            for name in Set([app.bundleID, app.executable].compactMap(\.self)) {
                owners[name, default: []].insert(app.identity)
            }
        }
        let entries = copies.mapValues { apps in
            let names = Set(apps.compactMap(\.executable)).filter { owners[$0]?.count == 1 }
            return names.union(apps.compactMap(\.bundleID)).flatMap { numbers[$0] ?? [] }.sorted()
        }

        // 一個 App 列出 n 個圖示，不論是哪幾筆紀錄，其中一個的數字至少是第 n 小的。
        let certain = copies.compactMap { identity, apps -> Double? in
            let pids = Set(apps.map(\.pid))
            let icons = items.filter { $0.place != nil && pids.contains($0.pid) }
            guard icons.contains(where: isCollapsed), let values = entries[identity], values.count >= icons.count
            else { return nil }
            return values[icons.count - 1]
        }
        guard let leftEnd = certain.max() else { return nil }

        let listed = Set(items.map(\.pid))
        return copies.compactMap { identity, apps -> (app: App, value: Double)? in
            guard !apps.contains(where: { listed.contains($0.pid) }),
                let value = entries[identity]?.first(where: { $0 >= leftEnd }), let app = apps.first
            else { return nil }
            return (app, value)
        }
        .sorted { ($0.value, $0.app.identity) < ($1.value, $1.app.identity) }
        .map(\.app)
    }

    private static func isCollapsed(_ item: StatusItem) -> Bool { item.isOverflow && item.place != nil }

    @MainActor
    static var running: [App] {
        NSWorkspace.shared.runningApplications.map { app in
            App(
                pid: app.processIdentifier, bundleID: app.bundleIdentifier,
                executable: app.executableURL?.lastPathComponent)
        }
    }
}

extension UnlistedApps.App {
    @MainActor
    var name: String {
        NSRunningApplication(processIdentifier: pid)?.localizedName ?? bundleID ?? executable ?? String(pid)
    }
}
