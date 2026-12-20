import AppKit
import SwiftUI

/// 只有使用者在選單中點名、再次確認的 App 可以收到正常結束要求。
@MainActor
struct MenuApp: Identifiable {
    let app: NSRunningApplication
    let url: URL
    let name: String
    let id: pid_t

    static func isEligible(identifier: String, url: URL, policy: NSApplication.ActivationPolicy) -> Bool {
        guard !identifier.isEmpty, !identifier.hasPrefix("com.apple."),
            identifier != Bundle.main.bundleIdentifier, identifier != "org.machelpdesk.SecondRow",
            policy != .prohibited, url.isFileURL, url.pathExtension.lowercased() == "app"
        else { return false }

        // 不直接重開系統元件、其他 App 內的輔助程式、下載目錄或暫存的 App。
        let path = url.standardizedFileURL.path
        let userApps = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications").path
        return (path.hasPrefix("/Applications/") || path.hasPrefix(userApps + "/"))
            && !path.lowercased().contains(".app/")
    }

    init?(_ pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid), app != .current, !app.isTerminated,
            let identifier = app.bundleIdentifier, let url = app.bundleURL, let name = app.localizedName,
            Self.isEligible(identifier: identifier, url: url, policy: app.activationPolicy)
        else { return nil }
        self.id = pid
        self.app = app
        self.url = url
        self.name = name
    }

    func reopen() async -> LocalizedStringResource? {
        let owners = await MenuAccess().statusItemOwners()
        guard owners.contains(id), let target = MenuApp(id), target.app == app, target.url == url,
            let bundle = Bundle(url: url), bundle.bundleIdentifier == app.bundleIdentifier,
            let executable = bundle.executableURL, FileManager.default.isExecutableFile(atPath: executable.path)
        else { return "這個項目已變更，請重新選擇。" }
        guard app.terminate() else { return "無法結束這個 App，請手動重新開啟。" }
        // 尊重 App 的儲存提示或拒絕結束，不重複傳送要求，也不強制結束。
        for _ in 0..<100 {
            if app.isTerminated { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard app.isTerminated else { return "App 仍在執行，請處理儲存提示或稍後再試。" }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            return nil
        } catch {
            return "未能重新開啟 App，請從「應用程式」手動打開。"
        }
    }
}

struct ReopenMenu: View {
    @State private var choices: [MenuApp] = []
    @State private var target: MenuApp?
    @State private var confirming = false
    @State private var busy = false
    @State private var error: LocalizedStringResource?
    @State private var failed = false

    var body: some View {
        Menu {
            if choices.isEmpty {
                Text("目前沒有可直接重開的 App")
            }
            ForEach(choices) { item in
                Button {
                    target = item
                    confirming = true
                } label: {
                    Text(verbatim: item.name)
                }
            }
        } label: {
            Text(busy ? "正在重新開啟…" : "重新開啟 App…")
        }
        .fixedSize()
        .controlSize(.small)
        .disabled(busy)
        .task { await load() }
        .alert("重新開啟「\(target?.name ?? "")」？", isPresented: $confirming) {
            Button("取消", role: .cancel) {}
            Button("重新開啟") {
                guard let target, !busy else { return }
                busy = true
                Task {
                    error = await target.reopen()
                    failed = error != nil
                    await load()
                    busy = false
                }
            }
        } message: {
            Text("請先儲存工作。只會結束並重開你選的 App，讓選單列間距生效。")
        }
        .alert("重新開啟未完成", isPresented: $failed) {
            Button("好") {}
        } message: {
            if let error { Text(error) }
        }
    }

    private func load() async {
        let ids = await MenuAccess().statusItemOwners()
        choices = ids.compactMap { MenuApp($0) }.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
