import SwiftUI

enum Product {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Underbar"
}

@main
@MainActor
final class Underbar: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let controller = BarController()
    private let model = WelcomeModel()
    private var welcome: NSWindow?
    private var permissionCheck: Task<Void, Never>?

    static func main() {
        let app = NSApplication.shared
        let delegate = Underbar()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.openSettings = { [weak self] in self?.showWelcome() }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.willSleepNotification,
            NSWorkspace.didWakeNotification, NSWorkspace.sessionDidResignActiveNotification,
        ] {
            workspace.addObserver(self, selector: #selector(screenChanged), name: name, object: nil)
        }
        refreshPermission()
        if !model.authorized { showWelcome() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWelcome()
        return true
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) { screenChanged() }

    @objc private func screenChanged() { controller.reset() }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        permissionCheck?.cancel()
        controller.stop()
    }

    func windowWillClose(_ notification: Notification) {
        permissionCheck?.cancel()
        permissionCheck = nil
        welcome = nil
        if !model.authorized { NSApp.terminate(nil) }
    }

    private func updateSettings() {
        controller.arrangement = model.arrangement
        controller.spacing = model.spacing.rowCurrent
        controller.hoverDelay = HoverDelay.duration(tenths: model.spacing.delayCurrent)
    }

    private func refreshPermission() {
        updateSettings()
        model.authorized = AXIsProcessTrusted()
        if model.authorized { controller.start() } else { controller.stop() }
        model.filtersIndicator = controller.filtersIndicator
    }

    private func showWelcome() {
        if welcome == nil { model.reload() }
        refreshPermission()
        if welcome == nil {
            let view = Welcome(model: model) { [weak self] in
                self?.updateSettings()
            } finish: { [weak self] in
                self?.welcome?.close()
            }
            let host = NSHostingController(rootView: view)
            host.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.title = Product.name
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(host.view.fittingSize)
            window.center()
            welcome = window
        }
        NSApp.activate()
        welcome?.makeKeyAndOrderFront(nil)
        if !model.authorized, permissionCheck == nil {
            permissionCheck = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled, let self else { return }
                    if AXIsProcessTrusted() {
                        self.refreshPermission()
                        return
                    }
                }
            }
        }
    }
}
