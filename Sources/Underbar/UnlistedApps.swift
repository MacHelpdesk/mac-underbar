import AppKit

/// macOS 只列出排得下的圖示，最左邊的會從清單消失。這裡用順序表找出可能排不下的 App。
/// 只有名稱，沒有按鈕，所以不能放進下排，也不能點按。
enum UnlistedApps {
    struct App: Equatable {
        let pid: pid_t
        /// Bundle ID，沒有時是執行檔名稱。相同的視為同一個 App。
        let id: String
        /// 有些 App 在順序表用執行檔名稱登記。
        let executable: String?
    }

    enum Result: Equatable {
        /// 沒有可用的授權，不能確定有沒有漏掉。
        case needsFile
        case unknown
        case found([App])

        /// 要不要提供選取順序檔的按鈕。
        var offersFile: Bool { self == .needsFile }

        /// 沒有要說明的事時是 nil。
        var text: String? {
            switch self {
            case .needsFile: String(localized: "少了圖示？macOS 不會列出排不下的圖示。")
            case .unknown: String(localized: "無法確定有沒有排不下的圖示。")
            case .found(let apps):
                apps.isEmpty ? nil : String(localized: "可能有 \(apps.count) 個 App 的圖示排不下")
            }
        }
    }

    /// 沒有選過順序檔就不讀。全部排得下時不必讀，也不必請使用者選檔案。
    static func look(
        for items: [StatusItem], isAllowed: () -> Bool, table: () -> [String: Double]?, running: () -> [App]
    ) -> Result {
        guard items.contains(where: isCollapsed) else { return .found([]) }
        guard isAllowed() else { return .needsFile }
        guard let table = table(), let apps = find(items, table: table, running: running()) else { return .unknown }
        return .found(apps)
    }

    /// 選取順序檔並重新讀取之後要說明的事。沒有讀成時，保留讀取失敗的原因。
    static func messageAfterSelecting(wasRead: Bool, result: Result, isStored: Bool) -> String? {
        guard wasRead else { return nil }
        if result == .needsFile { return String(localized: "macOS 還沒有開放這個檔案。請重新開啟 Underbar，再試一次。") }
        return isStored ? nil : String(localized: "授權沒有存下來，下次開啟 Underbar 後要再選一次檔案。")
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
        // 好幾個 App 的執行檔同名時，看不出那筆紀錄是誰的。
        var owners = [String: Set<String>]()
        for app in running {
            for name in [app.id, app.executable].compactMap({ $0 }) { owners[name, default: []].insert(app.id) }
        }
        func entries(of app: App) -> [Double] {
            let own = numbers[app.id] ?? []
            guard let name = app.executable, name != app.id, owners[name]?.count == 1 else { return own }
            return own + (numbers[name] ?? [])
        }

        let appsByPID = Dictionary(running.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let listed = Dictionary(grouping: items.filter { $0.place != nil && $0.systemIdentifier == nil }) {
            appsByPID[$0.pid]?.id
        }
        // 一個 App 列出 n 個圖示，不論是哪幾筆紀錄，其中一個的數字至少是第 n 小的。
        let certain = listed.values.compactMap { icons -> Double? in
            guard icons.contains(where: isCollapsed), let app = appsByPID[icons[0].pid] else { return nil }
            let values = entries(of: app).sorted()
            return values.count < icons.count ? nil : values[icons.count - 1]
        }
        guard let leftEnd = certain.max() else { return nil }

        var seen = Set(items.compactMap { appsByPID[$0.pid]?.id })
        return running.compactMap { app -> (app: App, value: Double)? in
            guard seen.insert(app.id).inserted, let value = entries(of: app).filter({ $0 >= leftEnd }).min()
            else { return nil }
            return (app, value)
        }
        .sorted { ($0.value, $0.app.id) < ($1.value, $1.app.id) }
        .map(\.app)
    }

    private static func isCollapsed(_ item: StatusItem) -> Bool { item.isOverflow && item.place != nil }

    @MainActor
    static var running: [App] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            let executable = app.executableURL?.lastPathComponent
            return (app.bundleIdentifier ?? executable).map {
                App(pid: app.processIdentifier, id: $0, executable: executable)
            }
        }
    }
}

extension UnlistedApps.App {
    @MainActor
    var name: String { NSRunningApplication(processIdentifier: pid)?.localizedName ?? id }
}
