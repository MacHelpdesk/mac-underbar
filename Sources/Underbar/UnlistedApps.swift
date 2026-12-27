import AppKit

/// macOS 只列出排得下的圖示，最左邊的會從清單消失。這裡用順序表找出可能排不下的 App。
/// 只有名稱，沒有按鈕，所以不能放進下排，也不能點按。
enum UnlistedApps {
    struct App: Equatable {
        let pid: pid_t
        /// Bundle ID 和執行檔名稱。順序表兩種都用。
        let names: [String]

        @MainActor var name: String {
            NSRunningApplication(processIdentifier: pid)?.localizedName ?? names.first ?? String(pid)
        }
    }

    enum Result: Equatable {
        /// 使用者還沒有選過順序檔，不能確定有沒有漏掉。
        case needsFile
        case unknown
        case found([App])
    }

    /// 沒有選過順序檔就不讀。全部排得下時不必讀，也不必請使用者選檔案。
    static func look(
        for items: [StatusItem], running: [App], isAllowed: () -> Bool, table: () -> [String: Double]?
    ) -> Result {
        guard items.contains(where: isCollapsed) else { return .found([]) }
        guard isAllowed() else { return .needsFile }
        guard let table = table(), let apps = find(items, table: table, running: running) else { return .unknown }
        return .found(apps)
    }

    /// 正在執行、一個圖示都沒列出，而且紀錄排在清單最左邊的 App。無法確定清單排到哪裡時回傳 nil。
    /// 順序表會留著舊紀錄，數字較小的那些如果真的有圖示，早就排進清單了。
    static func find(_ items: [StatusItem], table: [String: Double], running: [App]) -> [App]? {
        let collapsed = items.filter(isCollapsed)
        guard !collapsed.isEmpty else { return [] }
        var numbers = [String: [Double]]()
        for (entry, value) in table where entry.hasPrefix("status:") {
            guard let end = entry.range(of: "::") else { continue }
            numbers[String(entry[entry.index(entry.startIndex, offsetBy: 7)..<end.lowerBound]), default: []]
                .append(value)
        }
        let namesByPID = Dictionary(running.map { ($0.pid, $0.names) }, uniquingKeysWith: { first, _ in first })
        func names(_ item: StatusItem) -> [String] {
            guard item.systemIdentifier == nil else { return [] }
            let source = item.rowKey?.source ?? ""
            return (namesByPID[item.pid] ?? []) + (source.hasPrefix("app.") ? [String(source.dropFirst(4))] : [])
        }

        let entries = MenuOrder.entries(items, in: table)
        // 不知道是哪一筆時，至少不小於這個 App 最小的那一筆。
        let certain = collapsed.compactMap { item in
            entries[item.id].flatMap { table[$0] } ?? names(item).flatMap { numbers[$0] ?? [] }.min()
        }
        guard let leftmost = certain.max() else { return nil }

        let listedPIDs = Set(items.map(\.pid))
        var taken = Set(items.flatMap(names))
        return running.compactMap { app -> (app: App, value: Double)? in
            guard !listedPIDs.contains(app.pid),
                let value = app.names.flatMap({ numbers[$0] ?? [] }).filter({ $0 >= leftmost }).min()
            else { return nil }
            return (app, value)
        }
        .sorted { ($0.value, $0.app.names.first ?? "") < ($1.value, $1.app.names.first ?? "") }
        .compactMap { found in
            guard taken.isDisjoint(with: found.app.names) else { return nil }
            taken.formUnion(found.app.names)
            return found.app
        }
    }

    private static func isCollapsed(_ item: StatusItem) -> Bool { item.isOverflow && item.place != nil }

    @MainActor
    static var running: [App] {
        NSWorkspace.shared.runningApplications.map { app in
            App(
                pid: app.processIdentifier,
                names: [app.bundleIdentifier, app.executableURL?.lastPathComponent].compactMap { $0 })
        }
    }
}
