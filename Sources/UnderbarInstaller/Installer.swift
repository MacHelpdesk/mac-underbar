import SwiftUI

@main @MainActor
final class Installer: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Installer()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { await install() }
    }

    private func install() async {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let host = NSHostingController(rootView: InstallStatus(version: version, result: nil))
        host.safeAreaRegions = []
        let window = NSPanel(contentViewController: host)
        window.styleMask = [.titled, .fullSizeContentView, .nonactivatingPanel]
        window.title = "安裝 Underbar"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.level = .floating
        window.setContentSize(host.view.fittingSize)
        window.center()
        window.orderFrontRegardless()
        do {
            let verification = try Verification()
            let running = RunningApp(verification: verification)
            let payload = Bundle.main.bundleURL.appending(path: "Contents/Helpers/Underbar.app")
            let installation = Installation(
                payload: payload,
                personal: FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications"),
                shared: URL(filePath: "/Applications", directoryHint: .isDirectory),
                verifiedBuild: verification.build, stop: running.stop, launch: running.launch)
            let result = try await installation.run()
            host.rootView = InstallStatus(version: version, result: result)
            try? await Task.sleep(for: .seconds(2))
        } catch {
            window.orderOut(nil)
            let alert = NSAlert()
            alert.messageText = "未完成安裝"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "好")
            NSApp.activate()
            alert.runModal()
        }
        window.close()
        NSApp.terminate(nil)
    }
}

struct InstallStatus: View {
    let version: String
    let result: Installation.Result?

    private var title: LocalizedStringResource {
        switch result {
        case nil: "正在安裝 Underbar \(version)"
        case .installed: "已安裝 Underbar \(version)"
        case .updated: "已更新至 Underbar \(version)"
        case .current: "已安裝相同版本的 Underbar"
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().frame(width: 58, height: 58)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                if result == nil {
                    Text("如有舊版，會在原位置更新。")
                } else {
                    Text("Underbar 已開啟。再開啟一次可調整設定。")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if result == nil {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green).font(.title2)
                    .accessibilityHidden(true)
            }
        }
        .padding(20)
        .frame(width: 410, height: 108)
    }
}
