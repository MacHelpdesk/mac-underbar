import Darwin
import Foundation

enum InstallError: LocalizedError {
    case invalidInstaller, invalidApp, duplicate, differentLocation, newer, busy, cannotWrite, changed, launch
    case recovery(URL)

    var errorDescription: String? {
        switch self {
        case .invalidInstaller: "無法確認安裝程式的簽章。請從 Underbar 的 GitHub 發布頁重新下載。"
        case .invalidApp: "無法確認 Underbar 的版本或簽章。請檢查是否有同名檔案或非正式版本。"
        case .duplicate: "個人與共用的「應用程式」資料夾都有 Underbar。請先選擇要保留的那份，再重新安裝。"
        case .differentLocation: "另一個位置的 Underbar 正在執行。請先結束它，再重新安裝。"
        case .newer: "這台 Mac 已安裝較新的 Underbar，已保留原版本。"
        case .busy: "Underbar 尚未結束。若「排列圖示」或其他對話面板還開著，請先關閉面板。結束 Underbar 後，再重新安裝。"
        case .cannotWrite: "無法寫入「應用程式」資料夾。請確認權限和可用空間後再試一次。"
        case .changed: "安裝期間檔案已變更。請確認原本的 Underbar 仍在原位，再試一次。"
        case .launch: "無法啟動新版，已取消安裝。若原本有安裝 Underbar，已保留舊版。"
        case .recovery(let backup): "無法自動回復舊版。請保留下列資料夾中的備份。\n\(backup.path)"
        }
    }
}

/// 使用檔案本身的身分，避免追蹤捷徑或在等待舊版結束時覆寫別人換入的檔案。
private struct DirectoryID: Equatable {
    let device: dev_t
    let inode: ino_t

    static func read(_ url: URL) throws -> DirectoryID? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw InstallError.cannotWrite
        }
        guard info.st_mode & S_IFMT == S_IFDIR else { throw InstallError.invalidApp }
        return DirectoryID(device: info.st_dev, inode: info.st_ino)
    }
}

/// 瀏覽器下載的檔案帶有這個標記。macOS 可能改從暫時的唯讀位置執行帶有標記的 App，新版就不會從安裝位置啟動。
private enum DownloadMark {
    private static let name = "com.apple.quarantine"

    static func remove(from app: URL) throws {
        var complete = true
        let items = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil) { _, _ in
            complete = false
            return false
        }
        guard let items else { throw InstallError.cannotWrite }
        for case let item as URL in items { try clear(item) }
        guard complete else { throw InstallError.cannotWrite }
        try clear(app)
    }

    private static func clear(_ item: URL) throws {
        if removexattr(item.path, name, XATTR_NOFOLLOW) == 0 { return }
        // 唯讀的項目即使沒有標記，移除時也會回報權限不足。確定沒有標記才繼續。
        guard getxattr(item.path, name, nil, 0, 0, XATTR_NOFOLLOW) == -1, errno == ENOATTR
        else { throw InstallError.cannotWrite }
    }
}

@MainActor
struct Installation {
    enum Result: Equatable { case installed, updated, current }

    let payload: URL
    let personal: URL
    let shared: URL
    let verifiedBuild: (URL) throws -> Int
    let stop: (URL) async throws -> Bool
    let launch: (URL) async throws -> Void

    private var files: FileManager { .default }

    private func destination() throws -> (URL, DirectoryID?) {
        var found: [(URL, DirectoryID)] = []
        for folder in [personal, shared] {
            guard try DirectoryID.read(folder) != nil else { continue }
            let url = folder.appending(path: "Underbar.app", directoryHint: .isDirectory)
            if let id = try DirectoryID.read(url) { found.append((url, id)) }
        }
        guard found.count < 2 else { throw InstallError.duplicate }
        if let existing = found.first { return existing }
        if try DirectoryID.read(personal) == nil {
            try files.createDirectory(at: personal, withIntermediateDirectories: false)
        }
        return (personal.appending(path: "Underbar.app", directoryHint: .isDirectory), nil)
    }

    func run() async throws -> Result {
        let build = try verifiedBuild(payload)
        let (target, original) = try destination()
        if original != nil {
            let installed = try verifiedBuild(target)
            guard installed <= build else { throw InstallError.newer }
            if installed == build {
                try await launch(target)
                return .current
            }
        }

        // 暫存位置與目標位於同一個卷宗。先備妥完整的新版，才請舊版結束。
        let folder = target.deletingLastPathComponent().appending(path: ".underbar-\(UUID().uuidString)")
        let staged = folder.appending(path: "Underbar.app", directoryHint: .isDirectory)
        try files.createDirectory(
            at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var keepBackup = false
        defer { if !keepBackup { try? files.removeItem(at: folder) } }
        try files.copyItem(at: payload, to: staged)
        guard try verifiedBuild(staged) == build, let prepared = try DirectoryID.read(staged),
            try DirectoryID.read(target) == original
        else { throw InstallError.changed }
        // 只處理通過簽章檢查的副本。下載的檔案保留標記。
        try DownloadMark.remove(from: staged)

        let wasRunning = try await stop(target)
        guard try DirectoryID.read(target) == original else { throw InstallError.changed }
        let mode = original == nil ? RENAME_EXCL : RENAME_SWAP
        guard renamex_np(staged.path, target.path, UInt32(mode)) == 0 else {
            if wasRunning { try? await launch(target) }
            throw InstallError.cannotWrite
        }

        // RENAME_SWAP 會把舊版留在暫存位置。新版確認啟動後，才清掉舊版。
        keepBackup = original != nil
        do {
            guard try DirectoryID.read(target) == prepared, try DirectoryID.read(staged) == original
            else { throw InstallError.changed }
            try await launch(target)
        } catch {
            guard (try? DirectoryID.read(target)) == prepared,
                (try? DirectoryID.read(staged)) == original,
                renamex_np(target.path, staged.path, UInt32(mode)) == 0
            else { throw InstallError.recovery(folder) }
            keepBackup = false
            if wasRunning { try? await launch(target) }
            throw InstallError.launch
        }
        keepBackup = false
        return original == nil ? .installed : .updated
    }
}
