import AppKit
import Testing

@testable import Underbar

@MainActor
struct MenuAppTests {
    private let app = URL(fileURLWithPath: "/Applications/Example.app")
    private let identifier = "org.example.utility"

    @Test func installedUserAppsOnly() {
        let userApp = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Applications/Example.app")
        #expect(MenuApp.isEligible(identifier: identifier, url: app, policy: .regular))
        #expect(MenuApp.isEligible(identifier: identifier, url: userApp, policy: .accessory))
        #expect(!MenuApp.isEligible(identifier: identifier, url: app, policy: .prohibited))
    }

    @Test func excludesUnderbarAndSystemApps() {
        for id in ["", "com.apple.MenuBarAgent", "com.apple.systemuiserver", "org.machelpdesk.SecondRow"] {
            #expect(!MenuApp.isEligible(identifier: id, url: app, policy: .regular))
        }
        #expect(MenuApp(ProcessInfo.processInfo.processIdentifier) == nil)
    }

    @Test func excludesHelpersAndTransientLocations() {
        for path in [
            "/System/Applications/Example.app",
            "/Applications/Example.app/Contents/Library/LoginItems/Helper.app",
            "/Applications/Example.app/Contents/PlugIns/Extra.appex",
            "/Applications/Agent.xpc",
            "/Applications/../Downloads/Example.app",
            "/Applications2/Example.app",
            "/private/var/folders/sample/AppTranslocation/d/Example.app",
            "/Volumes/Image/Example.app",
        ] {
            #expect(
                !MenuApp.isEligible(identifier: identifier, url: URL(fileURLWithPath: path), policy: .accessory))
        }
    }
}
