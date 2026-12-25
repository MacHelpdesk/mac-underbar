import Foundation
import Testing

@testable import UnderbarInstaller

@MainActor
struct InstallationTests {
    @Test func recognizesDownloadLocationsWithoutMatchingSimilarlyNamedFolders() {
        let downloads = URL(filePath: "/example/Downloads")
        for location in [
            "/example/Downloads/Underbar-2.app",
            "/var/folders/aa/example/T/AppTranslocation/example/d/Underbar-2.app",
            "/private/var/folders/aa/example/T/AppTranslocation/example/d/Underbar-2.app",
        ] {
            #expect(RunningApp.isDownload(URL(filePath: location), downloads: downloads))
        }
        for location in [
            "/example/Downloads-old/Underbar.app", "/example/Downloads/../Other/Underbar.app",
            "/Applications/Underbar.app", "/developer/AppTranslocation/Underbar.app",
        ] {
            #expect(!RunningApp.isDownload(URL(filePath: location), downloads: downloads))
        }
    }

    private final class Fixture {
        let files = FileManager.default
        let root: URL
        let personal: URL
        let shared: URL
        let payload: URL
        var stopped: [URL] = []
        var launched: [Int] = []
        var wasRunning = true
        var refuseStop = false
        var rejectStage = false
        var failLaunch = false
        var duringStop: (() throws -> Void)?
        var duringCheck: ((URL) -> Void)?
        var duringLaunch: ((URL) -> Void)?

        init() throws {
            root = files.temporaryDirectory.appending(path: UUID().uuidString)
            personal = root.appending(path: "UserApps")
            shared = root.appending(path: "SharedApps")
            payload = root.appending(path: "Package/Underbar.app")
            try create(payload, build: 6)
        }

        func create(_ app: URL, build: Int) throws {
            try files.createDirectory(at: app, withIntermediateDirectories: true)
            try Data(String(build).utf8).write(to: app.appending(path: "version"))
        }

        func read(_ app: URL) throws -> Int {
            guard let value = try? String(contentsOf: app.appending(path: "version"), encoding: .utf8),
                let build = Int(value), build > 0
            else { throw InstallError.invalidApp }
            return build
        }

        @MainActor func run() async throws -> Installation.Result {
            try await Installation(
                payload: payload, personal: personal, shared: shared,
                verifiedBuild: { url in
                    if url.deletingLastPathComponent().lastPathComponent.hasPrefix(".underbar-") {
                        self.duringCheck?(url)
                        if self.rejectStage { throw InstallError.invalidApp }
                    }
                    return try self.read(url)
                },
                stop: { url in
                    self.stopped.append(url)
                    if self.refuseStop { throw InstallError.busy }
                    try self.duringStop?()
                    return self.wasRunning
                },
                launch: { url in
                    let version = try self.read(url)
                    self.launched.append(version)
                    self.duringLaunch?(url)
                    if self.failLaunch && version == 6 { throw InstallError.launch }
                }
            ).run()
        }
    }

    /// 瀏覽器下載並解壓縮後，每個檔案和資料夾都會有的標記。
    private static let mark = "com.apple.quarantine"
    private static let other = "org.example.note"
    private static let marked = ["", "Contents", "Contents/data"]

    private static func set(_ name: String, on url: URL) throws {
        let value = Array("0083;00000000;Browser;".utf8)
        guard setxattr(url.path, name, value, value.count, 0, XATTR_NOFOLLOW) == 0
        else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    private static func has(_ name: String, _ url: URL) -> Bool {
        getxattr(url.path, name, nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    private static func markedItems(in app: URL) -> [String] {
        marked.filter { has(mark, $0.isEmpty ? app : app.appending(path: $0)) }
    }

    /// 在安裝程式裡的 App 放進一個資料夾與檔案，全部加上下載標記。
    private func markDownload(_ f: Fixture) throws {
        try f.files.createDirectory(at: f.payload.appending(path: "Contents"), withIntermediateDirectories: false)
        try Data([4]).write(to: f.payload.appending(path: "Contents/data"))
        for item in Self.marked {
            try Self.set(Self.mark, on: item.isEmpty ? f.payload : f.payload.appending(path: item))
        }
        try Self.set(Self.other, on: f.payload.appending(path: "Contents/data"))
        #expect(Self.markedItems(in: f.payload) == Self.marked)
    }

    private func fixture(_ test: (Fixture) async throws -> Void) async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await test(fixture)
        for folder in [fixture.personal, fixture.shared] {
            let contents = (try? fixture.files.contentsOfDirectory(atPath: folder.path)) ?? []
            #expect(!contents.contains { $0.hasPrefix(".underbar-") })
        }
    }

    @Test func firstInstallUsesPersonalApplications() async throws {
        try await fixture { f in
            f.wasRunning = false
            let result = try await f.run()
            #expect(result == .installed)
            #expect(try f.read(f.personal.appending(path: "Underbar.app")) == 6)
            #expect(!f.files.fileExists(atPath: f.shared.path))
            #expect(f.launched == [6])
            #expect(try f.read(f.payload) == 6)
        }
    }

    @Test(arguments: [false, true])
    func replacesOnlyTheExistingCopy(inShared: Bool) async throws {
        try await fixture { f in
            let folder = inShared ? f.shared : f.personal
            let target = folder.appending(path: "Underbar.app")
            try f.create(target, build: 5)
            let leftover = target.appending(path: "obsolete")
            try Data([1]).write(to: leftover)
            let settings = f.root.appending(path: "settings.plist")
            try Data([2]).write(to: settings)
            let result = try await f.run()
            #expect(result == .updated)
            #expect(try f.read(target) == 6)
            #expect(!f.files.fileExists(atPath: leftover.path))
            #expect(f.stopped.map(\.path) == [target.path])
            #expect(f.launched == [6])
            #expect(try Data(contentsOf: settings) == Data([2]))
            #expect(!f.files.fileExists(atPath: (inShared ? f.personal : f.shared).path))
        }
    }

    @Test func sameBuildDoesNotReplaceOrQuit() async throws {
        try await fixture { f in
            let target = f.personal.appending(path: "Underbar.app")
            try f.create(target, build: 6)
            let sentinel = target.appending(path: "sentinel")
            try Data([3]).write(to: sentinel)
            let result = try await f.run()
            #expect(result == .current)
            #expect(f.stopped.isEmpty)
            #expect(f.launched == [6])
            #expect(try Data(contentsOf: sentinel) == Data([3]))
        }
    }

    @Test func willNotDowngradeOrReplaceUnrecognizedApp() async throws {
        for version in [0, 7] {
            try await fixture { f in
                let target = f.personal.appending(path: "Underbar.app")
                try f.create(target, build: version)
                await #expect(throws: InstallError.self) { try await f.run() }
                #expect(f.stopped.isEmpty && f.launched.isEmpty)
                #expect(try Data(contentsOf: target.appending(path: "version")) == Data(String(version).utf8))
            }
        }
    }

    @Test func duplicateInstallationsAreNotTouched() async throws {
        try await fixture { f in
            try f.create(f.personal.appending(path: "Underbar.app"), build: 4)
            try f.create(f.shared.appending(path: "Underbar.app"), build: 5)
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(f.stopped.isEmpty && f.launched.isEmpty)
            #expect(try f.read(f.personal.appending(path: "Underbar.app")) == 4)
            #expect(try f.read(f.shared.appending(path: "Underbar.app")) == 5)
        }
    }

    @Test func fileOrSymlinkIsNotReplaced() async throws {
        try await fixture { f in
            try f.files.createDirectory(at: f.personal, withIntermediateDirectories: false)
            let target = f.personal.appending(path: "Underbar.app")
            try Data([9]).write(to: target)
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(try Data(contentsOf: target) == Data([9]))
            try f.files.removeItem(at: target)
            let other = f.root.appending(path: "Other.app")
            try f.create(other, build: 2)
            try f.files.createSymbolicLink(at: target, withDestinationURL: other)
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(try f.read(other) == 2)
            try f.files.removeItem(at: other)
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(try f.files.destinationOfSymbolicLink(atPath: target.path) == other.path)
            #expect(f.stopped.isEmpty && f.launched.isEmpty)
        }
    }

    @Test func refusesToQuitOrInvalidStageKeepsOldVersion() async throws {
        for refuseStop in [false, true] {
            try await fixture { f in
                let target = f.personal.appending(path: "Underbar.app")
                try f.create(target, build: 5)
                f.refuseStop = refuseStop
                f.rejectStage = !refuseStop
                await #expect(throws: InstallError.self) { try await f.run() }
                #expect(f.stopped.count == (refuseStop ? 1 : 0))
                #expect(f.launched.isEmpty)
                #expect(try f.read(target) == 5)
            }
        }
    }

    @Test func failedLaunchRestoresAndRestartsOnlyPreviouslyRunningCopy() async throws {
        for running in [false, true] {
            try await fixture { f in
                let target = f.shared.appending(path: "Underbar.app")
                try f.create(target, build: 5)
                f.wasRunning = running
                f.failLaunch = true
                await #expect(throws: InstallError.self) { try await f.run() }
                #expect(try f.read(target) == 5)
                #expect(f.launched == (running ? [6, 5] : [6]))
            }
        }
    }

    @Test func failedFreshInstallLeavesNoBrokenApp() async throws {
        try await fixture { f in
            f.wasRunning = false
            f.failLaunch = true
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(!f.files.fileExists(atPath: f.personal.appending(path: "Underbar.app").path))
            #expect(f.launched == [6])
        }
    }

    // spectra-scenario: installer / the installer was downloaded with a browser / a marked download is installed without the mark
    // spectra-scenario: installer / the installer was downloaded with a browser / a first installation from a marked download
    @Test(arguments: [false, true])
    func installsWithoutTheDownloadMark(update: Bool) async throws {
        try await fixture { f in
            try markDownload(f)
            let target = f.personal.appending(path: "Underbar.app")
            if update { try f.create(target, build: 5) }
            f.wasRunning = update
            var atLaunch: [String]?
            f.duringLaunch = { atLaunch = Self.markedItems(in: $0) }
            let result = try await f.run()
            #expect(result == (update ? .updated : .installed))
            #expect(atLaunch == [])
            #expect(try f.read(target) == 6)
            #expect(Self.has(Self.other, target.appending(path: "Contents/data")))
            #expect(Self.markedItems(in: f.payload) == Self.marked)
        }
    }

    // spectra-scenario: installer / the copy does not pass the signature check / the mark stays until the signature is checked
    @Test func keepsTheDownloadMarkUntilTheSignatureIsChecked() async throws {
        try await fixture { f in
            try markDownload(f)
            let target = f.personal.appending(path: "Underbar.app")
            try f.create(target, build: 5)
            f.rejectStage = true
            var atCheck: [String]?
            f.duringCheck = { atCheck = Self.markedItems(in: $0) }
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(atCheck == Self.marked)
            #expect(f.stopped.isEmpty && f.launched.isEmpty)
            #expect(try f.read(target) == 5)
        }
    }

    // spectra-scenario: installer / a mark cannot be removed / a file that cannot be changed
    @Test func stopsWhenTheDownloadMarkCannotBeRemoved() async throws {
        try await fixture { f in
            try markDownload(f)
            let target = f.personal.appending(path: "Underbar.app")
            try f.create(target, build: 5)
            try f.files.setAttributes(
                [.posixPermissions: 0o444], ofItemAtPath: f.payload.appending(path: "Contents/data").path)
            let error = await #expect(throws: InstallError.self) { try await f.run() }
            #expect(error?.errorDescription == InstallError.cannotWrite.errorDescription)
            #expect(f.stopped.isEmpty && f.launched.isEmpty)
            #expect(try f.read(target) == 5)
        }
    }

    // spectra-scenario: installer / a read-only item carries no mark / a read-only file without the mark
    @Test func installsAReadOnlyFileThatHasNoDownloadMark() async throws {
        try await fixture { f in
            let target = f.personal.appending(path: "Underbar.app")
            try f.create(target, build: 5)
            let file = f.payload.appending(path: "data")
            try Data([4]).write(to: file)
            try f.files.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
            #expect(try await f.run() == .updated)
            #expect(try f.read(target) == 6)
            #expect(f.launched == [6])
            let mode = try f.files.attributesOfItem(atPath: target.appending(path: "data").path)[.posixPermissions]
            #expect(mode as? Int == 0o444)
        }
    }

    // spectra-scenario: installer / a panel of the old version is open / the message about an open panel
    @Test func namesAnOpenPanelWhenTheOldVersionDoesNotQuit() async throws {
        try await fixture { f in
            let target = f.personal.appending(path: "Underbar.app")
            try f.create(target, build: 5)
            f.refuseStop = true
            let error = await #expect(throws: InstallError.self) { try await f.run() }
            let message = try #require(error?.errorDescription)
            for part in ["「排列圖示」", "關閉面板", "結束 Underbar", "重新安裝"] { #expect(message.contains(part)) }
            #expect(f.launched.isEmpty)
            #expect(try f.read(target) == 5)
        }
    }

    @Test func doesNotOverwriteAnAppChangedWhileQuitting() async throws {
        try await fixture { f in
            let target = f.personal.appending(path: "Underbar.app")
            try f.create(target, build: 5)
            let moved = f.root.appending(path: "Moved.app")
            f.duringStop = { [unowned f] in
                try f.files.moveItem(at: target, to: moved)
                try f.create(target, build: 8)
            }
            await #expect(throws: InstallError.self) { try await f.run() }
            #expect(try f.read(target) == 8)
            #expect(try f.read(moved) == 5)
            #expect(f.launched.isEmpty)
        }
    }
}
