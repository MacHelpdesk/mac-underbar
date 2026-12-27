import SwiftUI

@MainActor
struct CatalogIcon: Identifiable {
    let id: UUID
    let key: RowKey?
    let name: String
    let image: NSImage
    let overflow: Bool
    var unavailable = false
    var staysOnTop: Bool { !overflow && !unavailable }

    init(item: StatusItem) {
        id = item.id
        key = item.rowKey
        let app = NSRunningApplication(processIdentifier: item.pid)
        let base = item.label ?? app?.localizedName ?? String(localized: "選單列項目")
        name = item.rowKey?.ordinal.map { "\(base) (\($0))" } ?? base
        image = item.icon(size: 28)
        overflow = item.isOverflow
    }

    init(key: RowKey, name: String, symbol: String, overflow: Bool, unavailable: Bool = false) {
        id = UUID()
        self.key = key
        self.name = name
        self.image = NSImage(systemSymbolName: symbol, accessibilityDescription: name) ?? NSImage()
        self.overflow = overflow
        self.unavailable = unavailable
    }

    init(missing key: RowKey) {
        let source = key.source
        var name = String(source.dropFirst(source.hasPrefix("app.") ? 4 : 7))
        if source.hasPrefix("app."), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) {
            name = url.deletingPathExtension().lastPathComponent
        }
        if let number = key.ordinal { name += " (\(number))" }
        self.init(key: key, name: name, symbol: "app.dashed", overflow: false, unavailable: true)
    }
}

/// 拖曳只在設定視窗內傳遞，不使用剪貼簿。按「套用」才會更動選單列。
struct IconDrag: Equatable {
    let id: UUID
}

private enum BoardSpace: Hashable { case layout }

struct DragLocation: Equatable {
    let token: IconDrag
    let point: CGPoint
    let fromBottom: Bool
}

@MainActor @Observable
final class ArrangementEditorModel {
    private(set) var original: RowArrangement
    var draft: RowArrangement
    private(set) var inventory = [CatalogIcon]()
    private var catalog = [RowKey: CatalogIcon]()
    var loading = false
    private(set) var loaded = false
    var message: String?
    var hint: String?
    private let reader = MenuAccess()
    private let order: MenuOrderStore?
    /// 套用時一起把指定的圖示移出上排。
    var movesTop: Bool
    private var savedMovesTop: Bool
    /// 還沒還原的改寫。讀不出來時是 nil。
    private var orderRecord: OrderRecord?
    /// 上次套用沒有完成，同一份排列可以再套用。
    private var isUnfinished = false
    /// 上次套用後不在清單中的圖示。
    private var unlisted = Set<RowKey>()
    /// 圖示可能排不下、macOS 沒有列出的 App。
    var unlistedApps = UnlistedApps.Result.found([])
    private let isAllowed: @MainActor (MenuOrderStore) -> Bool
    private(set) var applying = false
    var askingAccess = false
    struct Display: Identifiable {
        let id: CGDirectDisplayID
        let name: String
        let frame: CGRect
    }
    private(set) var displays = [Display]()
    private(set) var displayID: CGDirectDisplayID?
    var selection = IconSelection()
    var marquee: CGRect?
    var scrollTarget: IconScrollTarget?
    @ObservationIgnored var iconFrames = IconFrames()
    var drag: DragLocation?
    var sourceBounds = CGRect.null
    var bottomBounds = CGRect.null
    var stripBounds = CGRect.null
    static let slot: CGFloat = 48

    var draggedIcon: CatalogIcon? {
        guard let token = drag?.token else { return nil }
        return catalog.values.first { $0.id == token.id }
    }

    func insertion(at point: CGPoint) -> Int? {
        guard bottomBounds.contains(point), !stripBounds.isNull else { return nil }
        let relative = point.x - stripBounds.minX
        return min(bottom.count, max(0, Int(floor((relative + Self.slot / 2) / Self.slot))))
    }

    var marker: CGPoint? {
        guard let point = drag?.point, let index = insertion(at: point) else { return nil }
        let x = stripBounds.minX + CGFloat(index) * Self.slot - 2
        return CGPoint(x: max(bottomBounds.minX + 4, min(x, bottomBounds.maxX - 4)), y: bottomBounds.midY)
    }

    init(
        original: RowArrangement, order: MenuOrderStore? = nil,
        isAllowed: @escaping @MainActor (MenuOrderStore) -> Bool = { MenuOrderAccess.activate($0) }
    ) {
        self.isAllowed = isAllowed
        self.original = original
        self.order = order
        draft = original
        movesTop = order?.enabled ?? false
        savedMovesTop = order?.enabled ?? false
        orderRecord = Self.record(of: order)
    }

    /// 系統分組供還原使用。排列視窗只在一個區域顯示每個圖示。
    var nativeLeft: [CatalogIcon] { inventory.filter(\.overflow) }
    var nativeTop: [CatalogIcon] { inventory.filter { !$0.overflow } }
    var top: [CatalogIcon] { remaining(nativeTop) }
    var left: [CatalogIcon] { remaining(nativeLeft) }
    var bottom: [CatalogIcon] {
        draft.usesSelection ? draft.keys.compactMap { catalog[$0] } : nativeLeft
    }
    private func remaining(_ icons: [CatalogIcon]) -> [CatalogIcon] {
        let assigned = Set(bottom.map(\.id))
        return icons.filter { !assigned.contains($0.id) }
    }
    func emptyBottom() {
        clearSelection()
        var empty = RowArrangement()
        empty.mode = .selection
        draft = empty
    }

    var gridHeight: CGFloat {
        guard loaded else { return 172 }
        let rows = min(4, max(2, (max(nativeTop.count, nativeLeft.count) + 6) / 7))
        return CGFloat(rows * 41 + 8)
    }
    var changed: Bool { draft != original }
    private struct OrderRecord { let keys: Set<RowKey>? }
    private static func record(of order: MenuOrderStore?) -> OrderRecord? {
        guard let order else { return OrderRecord(keys: nil) }
        do { return OrderRecord(keys: try order.changedKeys()) } catch { return nil }
    }
    var adjustsTop: Bool { movesTop && draft.usesSelection }
    /// 排列沒有變更時，只要上排還沒跟上，仍然可以再套用一次。
    var canApply: Bool {
        guard loaded, !loading, !applying else { return false }
        if changed || movesTop != savedMovesTop || isUnfinished { return true }
        // 紀錄讀不出來時，按「套用」會說明原因。
        guard let orderRecord else { return true }
        guard adjustsTop else { return orderRecord.keys != nil }
        // 上次的改寫屬於另一份清單，還沒有還原。
        if let keys = orderRecord.keys, keys != Set(draft.keys) { return true }
        return bottom.contains { $0.staysOnTop && ($0.key.map(MenuOrder.canMove) ?? false) }
    }
    var missingCount: Int { bottom.filter(\.unavailable).count }
    var onTopCount: Int { bottom.filter(\.staysOnTop).count }
    var liveCount: Int { bottom.count - missingCount - onTopCount }

    func populate(_ icons: [CatalogIcon]) {
        clearSelection()
        inventory = icons
        catalog = [:]
        for icon in icons {
            if let key = icon.key { catalog[key] = icon }
        }
        for key in Set(draft.keys + original.keys) where catalog[key] == nil {
            catalog[key] = CatalogIcon(missing: key)
        }
        loaded = true
        hint = nil
        message = orderRecord == nil ? String(localized: "讀不到上排的還原紀錄，不能調整或還原上排。") : nil
    }

    func refresh(on selected: CGDirectDisplayID? = nil) async {
        guard !applying else { return }
        await reload(on: selected)
    }

    /// 有沒有讀成。沒有讀成時，`message` 會說明原因，先前的內容不變。
    @discardableResult
    private func reload(on selected: CGDirectDisplayID?) async -> Bool {
        guard !loading else { return false }
        loading = true
        defer { loading = false }
        guard AXIsProcessTrusted(), let primary = NSScreen.screens.first else {
            message = String(localized: "請先允許輔助使用，再重新讀取。")
            return false
        }
        displays = NSScreen.screens.enumerated().compactMap { index, screen in
            guard
                let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
                    .uint32Value
            else { return nil }
            let frame = screen.frame.flippingY(primaryHeight: primary.frame.maxY)
            let label = index == 0 ? String(localized: "主螢幕") : String(localized: "螢幕 \(index + 1)")
            return Display(id: id, name: "\(label) · \(Int(frame.width)) × \(Int(frame.height))", frame: frame)
        }
        let current =
            (NSApp.keyWindow?.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
            .uint32Value
        guard let display = displays.first(where: { $0.id == (selected ?? displayID ?? current) }) ?? displays.first
        else {
            message = String(localized: "找不到螢幕，請重新讀取。")
            return false
        }
        guard let snapshot = await reader.inventory(on: display.frame), !Task.isCancelled else {
            message = String(localized: "請讓該螢幕的選單列顯示，再重新讀取。")
            return false
        }
        guard !snapshot.menu.expanded else {
            message = String(localized: "請先收起左側圖示，再重新讀取。")
            return false
        }
        displayID = display.id
        let left = snapshot.items.filter(\.isOverflow)
        let top = snapshot.items.filter { !$0.isOverflow }.sorted { $0.nativeX < $1.nativeX }
        populate((left + top).map(CatalogIcon.init(item:)))
        if let order {
            unlistedApps = UnlistedApps.look(
                for: snapshot.items, isAllowed: { isAllowed(order) }, table: order.table.saved,
                running: { UnlistedApps.running })
        }
        return true
    }

    /// 為了找出沒列出的 App 而選取順序檔。不改變上排，但之後調整上排會使用同一個授權。
    func selectOrderFile() async {
        guard let order else { return }
        let choice = MenuOrderAccess.request(
            order, note: String(localized: "現在只讀取順序，不會改變選單列。之後調整上排也會使用這個授權。"))
        await selectedOrderFile(choice) { await reload(on: displayID) }
    }

    /// `read` 回傳有沒有讀成。沒有讀成時，它會說明原因。
    func selectedOrderFile(_ choice: MenuOrderAccess.Choice, read: () async -> Bool) async {
        switch choice {
        case .cancelled: return
        case .otherFile: message = String(localized: "選到的不是 com.apple.MenuBar.plist，無法找出排不下的圖示。")
        case .granted, .once:
            while loading {
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
            }
            guard await read() else { return }
            // 重新讀取本身可能也有要說明的事，不能蓋掉。
            if unlistedApps == .needsFile {
                message = (message ?? "") + String(localized: "macOS 還沒有開放這個檔案。請重新開啟 Underbar，再試一次。")
            } else if choice == .once {
                message = (message ?? "") + String(localized: "授權沒有存下來，下次開啟 Underbar 後要再選一次檔案。")
            }
        }
    }

    func toggle(_ icon: CatalogIcon) {
        guard let key = icon.key else { return }
        customizeCurrentRow()
        if draft.keys.contains(key) {
            draft.remove(key)
        } else {
            draft.place(key)
        }
        hint = nil
    }

    func drop(_ token: IconDrag, before destination: RowKey?) {
        guard let key = catalog.values.first(where: { $0.id == token.id })?.key else { return }
        customizeCurrentRow()
        draft.place(key, before: destination)
        hint = nil
    }

    func customizeCurrentRow() {
        guard !draft.usesSelection else { return }
        var value = RowArrangement()
        value.mode = .selection
        for key in nativeLeft.compactMap(\.key) { value.place(key) }
        draft = value
    }

    func returnToSystem(_ token: IconDrag) {
        guard let key = bottom.first(where: { $0.id == token.id })?.key else { return }
        customizeCurrentRow()
        draft.remove(key)
        hint = nil
    }

    /// 先儲存下排，再調整上排。全部完成才回傳 true，否則視窗留著說明原因。
    func apply(to store: ArrangementStore, saved: (RowArrangement) -> Void) async -> Bool {
        guard canApply, save(to: store) else { return false }
        saved(draft)
        guard let order else { return true }
        do {
            if movesTop != savedMovesTop { try order.setEnabled(movesTop) }
            savedMovesTop = movesTop
        } catch {
            message = String(localized: "無法儲存上排的設定。下排已儲存。")
            return false
        }
        return await adjustTopRow()
    }

    private func adjustTopRow() async -> Bool {
        guard let order else { return true }
        // 還原不需要螢幕。預覽的螢幕不在時，其他調整會說明讀不到選單列。
        let frame = displays.first { $0.id == displayID }?.frame
        applying = true
        defer { applying = false }
        let reader = reader
        let isAllowed = isAllowed
        let mover = TopRowMover(
            store: order, isAllowed: { isAllowed(order) },
            read: {
                guard let frame, let snapshot = await reader.inventory(on: frame), !snapshot.menu.expanded else {
                    return nil
                }
                return snapshot.items
            })
        let outcome = await mover.apply(draft, awaiting: unlisted, isRetry: isUnfinished)
        orderRecord = Self.record(of: order)
        // 視窗還開著時，顯示的位置要和選單列一致。
        switch outcome {
        case .left, .outOfPlace, .kept, .notFollowed, .unconfirmed: await reload(on: displayID)
        default: break
        }
        return report(outcome)
    }

    /// 說明結果。全部完成才回傳 true。
    func report(_ outcome: TopRowMover.Outcome) -> Bool {
        switch outcome {
        case .unchanged, .moved, .restored:
            isUnfinished = false
            unlisted = []
            return true
        case .kept(let count):
            isUnfinished = false
            unlisted = []
            message = String(localized: "已套用。有 \(count) 個圖示放不回原位，維持目前的位置。可能是上次套用後又被移到別處。")
            return false
        case .outOfPlace(let count):
            message = String(localized: "已寫入順序，但有 \(count) 個圖示的位置還不一致。請按「重新讀取」確認結果，必要時登出再登入。")
        case .needsAccess:
            askingAccess = true
        case .left(let count, let unlisted):
            self.unlisted = unlisted
            var lines = [String]()
            if count > 0 {
                lines.append(String(localized: "還有 \(count) 個留在上排。可能是空位還夠，或無法確定怎麼移動它。"))
            }
            if !unlisted.isEmpty {
                lines.append(String(localized: "有 \(unlisted.count) 個暫時不在清單中，無法確認。請按「重新讀取」。"))
            }
            message = lines.joined(separator: "\n")
        case .notFollowed(let count):
            message = String(localized: "已寫入新順序，但選單列沒有變化，還有 \(count) 個在上排。可能要登出再登入。")
        case .unconfirmed:
            message = String(localized: "已寫入新順序，但讀不到選單列。請按「重新讀取」確認結果。")
        case .busy:
            message = String(localized: "其他程式正在更動順序，上排沒有調整。請稍後再套用。")
        case .unavailable:
            message = String(localized: "讀不到選單列或還原紀錄，上排沒有調整。下排已儲存。")
        }
        isUnfinished = true
        return false
    }

    /// 使用者親自在檔案面板選取順序檔，之後不必再選。
    func grantAccess() async -> Bool {
        guard let order else { return false }
        let choice = MenuOrderAccess.request(order)
        switch choice {
        case .cancelled:
            message = String(localized: "上排沒有調整。下排已儲存。")
            return false
        case .otherFile:
            message = String(localized: "選到的不是 com.apple.MenuBar.plist，上排沒有調整。")
            return false
        case .granted, .once:
            if await adjustTopRow() {
                guard choice == .once else { return true }
                message = String(localized: "上排已調整，但授權沒有存下來，下次開啟 Underbar 後要再選一次檔案。")
                return false
            }
            if askingAccess {
                askingAccess = false
                message = String(localized: "macOS 還沒有開放這個檔案。請重新開啟 Underbar，再套用一次。")
            }
            return false
        }
    }

    func save(to store: ArrangementStore) -> Bool {
        do {
            try store.save(draft, replacing: original)
            original = draft
            message = nil
            return true
        } catch ArrangementStore.Failure.changedElsewhere {
            message = String(localized: "其他視窗已更新排列。請取消後再開啟，避免蓋掉新設定。")
        } catch {
            message = String(localized: "無法儲存圖示排列，原設定仍保留。")
        }
        return false
    }
}

struct ArrangementEditor: View {
    @State private var editor: ArrangementEditorModel
    let store: ArrangementStore
    let onSave: (RowArrangement) -> Void
    let onClose: () -> Void

    init(
        original: RowArrangement, store: ArrangementStore, order: MenuOrderStore,
        onSave: @escaping (RowArrangement) -> Void, onClose: @escaping () -> Void
    ) {
        _editor = State(initialValue: ArrangementEditorModel(original: original, order: order))
        self.store = store
        self.onSave = onSave
        self.onClose = onClose
    }

    var body: some View {
        VStack(spacing: 18) {
            ArrangementBoard(editor: editor)
                .disabled(editor.applying)
                .allowsHitTesting(!editor.applying)
            Divider()
            HStack(spacing: 14) {
                Button("還原預設") {
                    editor.clearSelection()
                    editor.draft = RowArrangement()
                }
                .disabled(editor.draft == RowArrangement())
                .help("恢復預設的下排，並把上排的順序還原。按「套用」後才生效")
                Toggle("上排一起調整", isOn: $editor.movesTop)
                    .toggleStyle(.checkbox)
                    .disabled(!editor.draft.usesSelection)
                    .help("套用時改變 macOS 的圖示順序，讓指定到下排的圖示離開上排")
                Spacer()
                if editor.applying { ProgressView().controlSize(.small) }
                Button("取消", action: onClose).keyboardShortcut(.cancelAction)
                Button("套用") {
                    Task { if await editor.apply(to: store, saved: onSave) { onClose() } }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!editor.canApply)
            }
            .disabled(editor.applying)
        }
        .padding(24)
        .frame(width: 750)
        .task { await editor.refresh() }
        .alert("讓 Underbar 調整上排的順序", isPresented: $editor.askingAccess) {
            Button("選取檔案…") {
                Task { if await editor.grantAccess() { onClose() } }
            }
            Button("這次只套用下排", action: onClose)
            Button("取消", role: .cancel) {}
        } message: {
            Text(
                "下排已儲存。\nmacOS 把圖示順序存在受保護的檔案裡，要由你選取一次，Underbar 才能更動。請在下一個視窗選取 com.apple.MenuBar.plist，再按「允許」。\nUnderbar 只改圖示的順序，並保留原值供還原。\n不想調整上排，可以取消勾選「上排一起調整」。"
            )
        }
    }
}

struct ArrangementBoard: View {
    let editor: ArrangementEditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("排列圖示").font(.title2.bold())
                    Text("從空白處拖曳框選，按住 Shift 連選，或按住 ⌘ 逐個增減。")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if editor.loading {
                    ProgressView().controlSize(.small)
                } else {
                    ArrangementHelp()
                    Button("重新讀取", systemImage: "arrow.clockwise") {
                        Task { await editor.refresh() }
                    }
                }
            }
            DisplaySummary(editor: editor)
            HStack(alignment: .top, spacing: 12) {
                NativeIconGroup(editor: editor, overflow: true, icons: editor.left)
                NativeIconGroup(editor: editor, overflow: false, icons: editor.top)
            }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(BoardSpace.layout))
            } action: {
                editor.sourceBounds = $0
            }
            UnlistedAppsRow(editor: editor)
            BottomGroup(editor: editor)
            ArrangementNote(editor: editor)
        }
        .overlay { BoardInput(editor: editor) }
        .overlay(alignment: .topLeading) {
            if let box = editor.marquee {
                Rectangle()
                    .fill(Color.accentColor.opacity(0.12))
                    .overlay { Rectangle().strokeBorder(Color.accentColor, lineWidth: 1) }
                    .frame(width: box.width, height: box.height)
                    .position(x: box.midX, y: box.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if let drag = editor.drag, let icon = editor.draggedIcon {
                if let position = editor.marker {
                    Capsule().fill(.tint).frame(width: 3, height: 38)
                        .position(position).allowsHitTesting(false)
                }
                CatalogImage(icon: icon)
                    .frame(width: 42, height: 42)
                    .background(.regularMaterial, in: .rect(cornerRadius: 11))
                    .overlay(alignment: .topTrailing) {
                        if editor.dragCount > 1 {
                            Text(editor.dragCount, format: .number).font(.caption.bold())
                                .foregroundStyle(.white).padding(.horizontal, 5).frame(minHeight: 18)
                                .background(.tint, in: Capsule()).offset(x: 7, y: -6)
                        }
                    }
                    .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                    .position(drag.point)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .coordinateSpace(name: BoardSpace.layout)
    }
}

private struct DisplaySummary: View {
    let editor: ArrangementEditorModel
    var body: some View {
        HStack(spacing: 12) {
            if editor.displays.count > 1 {
                Menu {
                    ForEach(editor.displays) { screen in
                        Button {
                            Task { await editor.refresh(on: screen.id) }
                        } label: {
                            if editor.displayID == screen.id {
                                Label(screen.name, systemImage: "checkmark")
                            } else {
                                Text(verbatim: screen.name)
                            }
                        }
                    }
                } label: {
                    Label(
                        editor.displays.first(where: { $0.id == editor.displayID })?.name
                            ?? String(localized: "選擇螢幕"), systemImage: "display")
                }
                .fixedSize()
                .disabled(editor.loading)
                .help("只切換預覽。下排只排除所選螢幕的上排圖示，其他螢幕不受影響。")
            } else {
                Label("此螢幕", systemImage: "display")
            }
            Spacer()
            Text("共 \(editor.inventory.count) 個")
            Divider().frame(height: 13)
            Text("上排 \(editor.nativeTop.count)")
            if editor.draft.usesSelection { Text("左側 \(editor.left.count)") }
            Text("下排 \(editor.liveCount)").fontWeight(.semibold).foregroundStyle(.tint)
        }
        .font(.callout).monospacedDigit().foregroundStyle(.secondary)
        .controlSize(.small)
        .padding(.horizontal, 12).frame(height: 36)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
    }
}

/// 排不下的圖示沒有按鈕可用，只說明少了哪些 App。
private struct UnlistedAppsRow: View {
    let editor: ArrangementEditorModel

    @State private var explains = false

    var body: some View {
        if let row = editor.unlistedApps.row {
            HStack(spacing: 9) {
                Text(verbatim: row.text).foregroundStyle(.secondary)
                switch row.action {
                case .selectFile:
                    Button("找出是哪些 App…") { Task { await editor.selectOrderFile() } }
                case .explain(let apps):
                    Button("查看是哪些 App") { explains.toggle() }
                        .popover(isPresented: $explains) { UnlistedAppsHelp(apps: apps) }
                case nil: EmptyView()
                }
            }
            .controlSize(.small)
            .font(.callout)
        }
    }
}

private struct UnlistedAppsHelp: View {
    let apps: [UnlistedApps.App]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("圖示可能排不下的 App").font(.headline)
            Text("點一下雙箭頭，macOS 會往左展開收起的圖示，但空間有限。排不下的圖示不會展開，macOS 也不會列出，所以下排放不了，Underbar 也點不到。")
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(apps, id: \.pid) { app in
                        Label {
                            Text(verbatim: app.name)
                        } icon: {
                            UnlistedAppIcon(app: app).frame(width: 18, height: 18)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(CGFloat(apps.count) * 24, 192))
            Text("結束有圖示、但暫時用不到的 App，可以空出位置。已經在 App 裡關掉選單列圖示的，也可能出現在這裡。")
                .foregroundStyle(.secondary)
        }
        .frame(width: 288, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .lineSpacing(3)
        .padding()
    }
}

private struct UnlistedAppIcon: View {
    let app: UnlistedApps.App

    var body: some View {
        if let image = NSRunningApplication(processIdentifier: app.pid)?.icon {
            Image(nsImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit()
        }
    }
}

private struct ArrangementHelp: View {
    @State private var open = false

    var body: some View {
        Button("如何選取和排列圖示", systemImage: "questionmark.circle") { open.toggle() }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("如何選取和排列圖示")
            .popover(isPresented: $open) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("一次選取多個圖示").font(.headline)
                    Text("從空白處拖曳可框選。按住 Shift 點選另一個圖示可連選，按住 ⌘ 點選可增減項目。")
                    Text("⌘A 全選目前這一區，Esc 取消選取。已選取下排圖示時，按 Delete 可整組移除。")
                    Divider()
                    Text("上排和下排互補").font(.headline)
                    Text("「上排以外全部」會在下排補齊目前狀態列沒顯示的按鈕。即使其他螢幕看得到，這裡也會保留。自選清單的 ↑ 表示這個按鈕目前在上排。")
                    Text("點雙箭頭會往左展開 macOS 收起的圖示，包含已放進下排的。排不下的不會展開。")
                    Text("調整原圖示").font(.headline)
                    Text("勾選「上排一起調整」再套用，指定的圖示會移到雙箭頭收起的那一側。上排仍有空位時，macOS 可能會留下幾個。")
                    Text("要自己改變上排的順序，請按住 ⌘ 在螢幕上方的選單列內左右拖移圖示，再點「重新讀取」。")
                }
                .frame(width: 288, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
                .padding()
            }
    }
}

private struct SelectionStyle: ViewModifier {
    let editor: ArrangementEditorModel
    let icon: CatalogIcon
    let area: IconArea

    func body(content: Content) -> some View {
        let selected = editor.selection.contains(icon.key, in: area)
        content
            .background(Color.accentColor.opacity(selected ? 0.14 : 0), in: .rect(cornerRadius: 10))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .opacity(editor.drag?.fromBottom == area.isBottom && selected ? 0.52 : 1)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(BoardSpace.layout))
            } action: { frame in
                if let key = icon.key { editor.iconFrames.frames[area, default: [:]][key] = frame }
            }
    }
}

private struct ScrollWhileSelecting: ViewModifier {
    let editor: ArrangementEditorModel
    let area: IconArea
    @State private var position = ScrollPosition()

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollRange.self) { geometry in
                let rect = geometry.visibleRect
                return area.isBottom
                    ? ScrollRange(offset: rect.minX, limit: geometry.contentSize.width - rect.width)
                    : ScrollRange(offset: rect.minY, limit: geometry.contentSize.height - rect.height)
            } action: { _, range in
                editor.iconFrames.scroll[area] = range
            }
            .onChange(of: editor.scrollTarget) {
                guard let target = editor.scrollTarget, target.area == area else { return }
                if area.isBottom {
                    position.scrollTo(x: target.offset)
                } else {
                    position.scrollTo(y: target.offset)
                }
            }
    }
}

private struct NativeIconGroup: View {
    let editor: ArrangementEditorModel
    let overflow: Bool
    let icons: [CatalogIcon]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: overflow ? "chevron.left.2" : "menubar.rectangle")
                    .foregroundStyle(.tint)
                    .frame(width: 20)
                Text(overflow ? "左側" : "上排").font(.headline)
                Spacer()
                Text("尚未指定 \(icons.count) 個")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ScrollView {
                Grid(horizontalSpacing: 3, verticalSpacing: 4) {
                    ForEach(0..<((icons.count + 6) / 7), id: \.self) { row in
                        GridRow {
                            ForEach(icons.dropFirst(row * 7).prefix(7)) { icon in
                                SourceButton(icon: icon, editor: editor).frame(maxWidth: .infinity)
                            }
                            if row == 0 && icons.count < 7 {
                                ForEach(icons.count..<7, id: \.self) { _ in
                                    Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 3)
            }
            .modifier(ScrollWhileSelecting(editor: editor, area: overflow ? .left : .top))
            .frame(height: editor.gridHeight)
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(BoardSpace.layout))
            } action: {
                editor.iconFrames.viewports[overflow ? .left : .top] = $0
            }
            .overlay {
                if icons.isEmpty && editor.loaded {
                    let total = overflow ? editor.nativeLeft.count : editor.nativeTop.count
                    if total > 0 {
                        Label("全部 \(total) 個圖示都已指定到下排", systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    } else {
                        Text(overflow ? "目前沒有收起的圖示" : "目前沒有可加入的圖示").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(.background.opacity(0.72), in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(.quaternary) }
        .contentShape(Rectangle())
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(BoardSpace.layout))
        } action: {
            editor.iconFrames.areas[overflow ? .left : .top] = $0
        }
    }
}

private struct SourceButton: View {
    let icon: CatalogIcon
    let editor: ArrangementEditorModel
    @State private var hover = false

    var body: some View {
        let area: IconArea = icon.overflow ? .left : .top
        Button {
            editor.select(icon, in: area, flags: NSApp.currentEvent?.modifierFlags ?? [])
        } label: {
            CatalogImage(icon: icon)
                .frame(width: 38, height: 37)
                .background(
                    Color.accentColor.opacity(hover ? 0.08 : 0), in: .rect(cornerRadius: 10)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(icon.key == nil)
        .accessibilityLabel(Text(verbatim: icon.name))
        .accessibilityValue(Text("尚未加入下排"))
        .help(icon.name)
        .onHover { inside in
            hover = inside
            editor.hint = inside ? icon.name : nil
        }
        .modifier(SelectionStyle(editor: editor, icon: icon, area: area))
        .accessibilityAction(named: Text("加入下排")) { editor.activate(icon, in: area) }
        .contextMenu {
            Button("加入下排", systemImage: "plus") {
                if !editor.selection.contains(icon.key, in: area) { editor.select(icon, in: area) }
                editor.addSelection()
            }
        }
    }
}

private struct CatalogImage: View {
    let icon: CatalogIcon

    var body: some View {
        Image(nsImage: icon.image)
            .resizable().scaledToFit()
            .frame(width: icon.image.isTemplate ? 21 : 28, height: icon.image.isTemplate ? 21 : 28)
            .opacity(icon.unavailable ? 0.5 : 1)
            .overlay(alignment: .topLeading) {
                if let ordinal = icon.key?.ordinal {
                    Text(ordinal, format: .number)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(minWidth: 13, minHeight: 13)
                        .background(.indigo, in: Capsule())
                        .offset(x: -4, y: -3)
                }
            }
            .accessibilityHidden(true)
    }
}

private struct BottomGroup: View {
    @Bindable var editor: ArrangementEditorModel
    private var targeted: Bool { editor.marker != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "arrow.down.to.line.compact").foregroundStyle(.tint)
                Text("下排").font(.headline)
                if editor.draft.usesSelection {
                    Text("已指定 \(editor.bottom.count) 個")
                        .foregroundStyle(.secondary).monospacedDigit()
                } else {
                    Text("補齊上排沒顯示的按鈕")
                        .foregroundStyle(.secondary)
                }
                if editor.onTopCount > 0 {
                    Text("↑ \(editor.onTopCount) 個仍在上排").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("全部移回", systemImage: "arrow.up") { editor.emptyBottom() }
                    .controlSize(.small)
                    .disabled(editor.bottom.isEmpty)
                    .help("將下排圖示移回原區域，按「套用」後才儲存")
                Picker("下排內容", selection: Binding(get: { editor.draft.mode }, set: editor.pickMode)) {
                    Text("上排以外全部").tag(RowArrangement.Mode.overflow)
                    Text("自選圖示").tag(RowArrangement.Mode.selection)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(editor.bottom) { icon in
                            BottomButton(icon: icon, editor: editor).id(icon.id)
                        }
                        Color.clear.frame(width: 28, height: 44)
                    }
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named(BoardSpace.layout))
                    } action: {
                        editor.stripBounds = $0
                    }
                    .frame(minWidth: 686, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .modifier(ScrollWhileSelecting(editor: editor, area: .bottom))
                .onChange(of: editor.draft.keys) { previous, current in
                    if current.count > previous.count, let icon = editor.bottom.last, current.last != previous.last
                    {
                        proxy.scrollTo(icon.id, anchor: .trailing)
                    }
                }
            }
            .frame(height: 58)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(BoardSpace.layout))
            } action: {
                editor.bottomBounds = $0
                editor.iconFrames.areas[.bottom] = $0
                editor.iconFrames.viewports[.bottom] = $0
            }
            .background(Color.accentColor.opacity(targeted ? 0.16 : 0.06), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).stroke(
                    Color.accentColor.opacity(targeted ? 1 : 0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
                .allowsHitTesting(false)
                if editor.bottom.isEmpty {
                    Text("從左側或上排拖到這裡").foregroundStyle(.secondary).allowsHitTesting(false)
                }
            }
        }
    }
}

private struct BottomButton: View {
    let icon: CatalogIcon
    let editor: ArrangementEditorModel
    @State private var hover = false

    var body: some View {
        Button {
            editor.select(icon, in: .bottom, flags: NSApp.currentEvent?.modifierFlags ?? [])
        } label: {
            CatalogImage(icon: icon)
                .frame(width: 44, height: 44)
                .overlay(alignment: .bottomTrailing) {
                    if icon.staysOnTop {
                        Image(systemName: "arrow.up.circle.fill").font(.caption)
                            .symbolRenderingMode(.palette).foregroundStyle(.white, Color.secondary)
                            .accessibilityHidden(true)
                    }
                }
                .background(.background.opacity(hover ? 0.85 : 0), in: .rect(cornerRadius: 11))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(icon.key == nil)
        .modifier(SelectionStyle(editor: editor, icon: icon, area: .bottom))
        .accessibilityLabel(Text(verbatim: icon.name))
        .accessibilityAction(named: Text("從下排移除")) { editor.removeGroup(containing: icon) }
        .accessibilityValue(icon.staysOnTop ? Text("目前仍在上排") : Text("已指定到下排"))
        .help(icon.staysOnTop ? "\(icon.name) · 目前在上排，收起後才會出現在下排" : icon.name)
        .onHover { inside in
            hover = inside
            editor.hint = inside ? icon.name : nil
        }
        .contextMenu {
            Button("向左移", systemImage: "arrow.left") { editor.adjustGroup(containing: icon, by: -1) }
                .disabled(!editor.canStep(icon, by: -1))
            Button("向右移", systemImage: "arrow.right") { editor.adjustGroup(containing: icon, by: 1) }
                .disabled(!editor.canStep(icon, by: 1))
            Divider()
            Button("從下排移除", systemImage: "minus.circle") { editor.removeGroup(containing: icon) }
        }
        .accessibilityAction(named: Text("向左移")) { editor.adjustGroup(containing: icon, by: -1) }
        .accessibilityAction(named: Text("向右移")) { editor.adjustGroup(containing: icon, by: 1) }
    }
}

private struct ArrangementNote: View {
    let editor: ArrangementEditorModel

    var body: some View {
        HStack(spacing: 9) {
            if let movement = editor.drag {
                if movement.fromBottom && editor.sourceBounds.contains(movement.point) {
                    Label("放開即可從下排移除 \(editor.dragCount) 個圖示", systemImage: "minus.circle")
                } else {
                    Text("放到藍線位置即可移動 \(editor.dragCount) 個圖示。")
                }
            } else if let message = editor.message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            } else if !editor.selection.keys.isEmpty {
                SelectionActions(editor: editor)
            } else if let hint = editor.hint {
                Text(verbatim: hint).fontWeight(.medium)
            } else if editor.missingCount > 0 {
                Text("目前找不到 \(editor.missingCount) 個指定項目。位置會保留。")
            } else {
                if editor.onTopCount > 0 && editor.adjustsTop {
                    Text("↑ 的圖示還在上排。按「套用」會移到雙箭頭收起的那一側。")
                } else if editor.onTopCount > 0 {
                    Text("↑ 表示此螢幕的上排仍看得到。macOS 收起後，圖示就會出現在下排。")
                } else {
                    Text("點雙箭頭會往左展開 macOS 收起的圖示，包含已放進下排的。排不下的不會展開。")
                }
            }
        }
        .controlSize(.small)
        .font(.callout).foregroundStyle(.secondary)
        .lineLimit(1).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}

private struct SelectionActions: View {
    let editor: ArrangementEditorModel

    var body: some View {
        let keys = editor.selection.keys
        let lower = editor.selection.area.isBottom
        HStack(spacing: 9) {
            Text("已選取 \(keys.count) 個").monospacedDigit().fontWeight(.medium)
            if let hint = editor.hint { Text(verbatim: hint).truncationMode(.middle) }
            Spacer(minLength: 6)
            Button("取消選取", action: editor.clearSelection)
            if lower {
                Button("從下排移除", systemImage: "minus", action: editor.removeSelection)
            }
            if !lower {
                Button("加入下排", systemImage: "plus", action: editor.addSelection)
            }
        }
    }
}
