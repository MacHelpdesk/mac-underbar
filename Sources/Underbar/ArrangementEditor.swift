import SwiftUI

@MainActor
struct CatalogIcon: Identifiable {
    let id: UUID
    let key: RowKey?
    let name: String
    let image: NSImage
    let overflow: Bool
    var unavailable = false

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

/// 拖曳只在設定視窗內傳遞，不更動系統選單列，也不使用剪貼簿。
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
    private(set) var loading = false
    private(set) var loaded = false
    var message: String?
    var hint: String?
    private let reader = MenuAccess()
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
        guard draft.usesSelection || drag?.fromBottom == true else { return 0 }
        let relative = point.x - stripBounds.minX
        return min(bottom.count, max(0, Int(floor((relative + Self.slot / 2) / Self.slot))))
    }

    var marker: CGPoint? {
        guard let point = drag?.point, let index = insertion(at: point) else { return nil }
        let x = stripBounds.minX + CGFloat(index) * Self.slot - 2
        return CGPoint(x: max(bottomBounds.minX + 4, min(x, bottomBounds.maxX - 4)), y: bottomBounds.midY)
    }

    init(original: RowArrangement) {
        self.original = original
        draft = original
    }

    var top: [CatalogIcon] { inventory.filter { !$0.overflow } }
    var left: [CatalogIcon] { inventory.filter(\.overflow) }
    var bottom: [CatalogIcon] {
        draft.usesSelection ? draft.keys.compactMap { catalog[$0] } : left
    }
    var gridHeight: CGFloat {
        guard loaded else { return 172 }
        let rows = min(4, max(2, (max(top.count, left.count) + 6) / 7))
        return CGFloat(rows * 41 + 8)
    }
    var changed: Bool { draft != original }
    var missingCount: Int { bottom.filter(\.unavailable).count }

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
        message = nil
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        guard AXIsProcessTrusted(), let primary = NSScreen.screens.first else {
            message = String(localized: "請先允許輔助使用，再重新讀取。")
            return
        }
        let frame = primary.frame.flippingY(primaryHeight: primary.frame.maxY)
        guard let snapshot = await reader.inventory(on: frame), !Task.isCancelled else {
            message = String(localized: "還沒讀到選單列。請讓主螢幕的選單列顯示，再重新讀取。")
            return
        }
        guard !snapshot.menu.expanded else {
            message = String(localized: "請先收起左側圖示，再重新讀取。")
            return
        }
        let left = snapshot.items.filter(\.isOverflow)
        let top = snapshot.items.filter { !$0.isOverflow }.sorted { $0.nativeX < $1.nativeX }
        populate((left + top).map(CatalogIcon.init(item:)))
    }

    func toggle(_ icon: CatalogIcon) {
        guard let key = icon.key else { return }
        if draft.usesSelection, draft.keys.contains(key) {
            draft.remove(key)
        } else {
            draft.place(key)
        }
        hint = nil
    }

    func drop(_ token: IconDrag, before destination: RowKey?) {
        guard let key = catalog.values.first(where: { $0.id == token.id })?.key else { return }
        draft.place(key, before: destination)
        hint = nil
    }

    func customizeCurrentRow() {
        guard !draft.usesSelection else { return }
        var value = RowArrangement()
        value.mode = .selection
        for key in left.compactMap(\.key) { value.place(key) }
        draft = value
    }

    func returnToSystem(_ token: IconDrag) {
        guard let key = bottom.first(where: { $0.id == token.id })?.key else { return }
        customizeCurrentRow()
        draft.remove(key)
        hint = nil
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
    let onCancel: () -> Void

    init(
        original: RowArrangement, store: ArrangementStore, onSave: @escaping (RowArrangement) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _editor = State(initialValue: ArrangementEditorModel(original: original))
        self.store = store
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(spacing: 18) {
            ArrangementBoard(editor: editor)
            Divider()
            HStack {
                Button("還原預設") {
                    editor.clearSelection()
                    editor.draft = RowArrangement()
                }
                .disabled(editor.draft == RowArrangement())
                Spacer()
                Button("取消", action: onCancel).keyboardShortcut(.cancelAction)
                Button("套用") {
                    if editor.save(to: store) { onSave(editor.draft) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!editor.loaded || editor.loading || !editor.changed)
            }
        }
        .padding(24)
        .frame(width: 750)
        .task { await editor.refresh() }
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
            HStack(alignment: .top, spacing: 12) {
                NativeIconGroup(editor: editor, overflow: true, icons: editor.left)
                NativeIconGroup(editor: editor, overflow: false, icons: editor.top)
            }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(BoardSpace.layout))
            } action: {
                editor.sourceBounds = $0
            }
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
                    Text("調整原圖示").font(.headline)
                    Text("要改變上排的順序，請按住 ⌘ 在螢幕上方的選單列內左右拖移圖示，再點「重新讀取」。")
                    Text("macOS 會依空間決定哪些圖示收在左側。下排只加入捷徑，不會移除原圖示。")
                        .foregroundStyle(.secondary)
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
                Text(icons.count, format: .number).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Text(overflow ? "按雙箭頭展開" : "目前看得到")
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
                    Text(overflow ? "目前沒有收起的圖示" : "目前沒有可加入的圖示").foregroundStyle(.secondary)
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
        let chosen = editor.draft.usesSelection && icon.key.map(editor.draft.keys.contains) == true
        let area: IconArea = icon.overflow ? .left : .top
        Button {
            editor.select(icon, in: area, flags: NSApp.currentEvent?.modifierFlags ?? [])
        } label: {
            CatalogImage(icon: icon)
                .frame(width: 38, height: 37)
                .background(
                    Color.accentColor.opacity(hover ? 0.08 : 0), in: .rect(cornerRadius: 10)
                )
                .overlay(alignment: .bottomTrailing) {
                    if chosen {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                            .font(.system(size: 12, weight: .bold))
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(icon.key == nil)
        .accessibilityLabel(Text(verbatim: icon.name))
        .accessibilityValue(chosen ? Text("已加入下排") : Text("尚未加入"))
        .help(icon.name)
        .onHover { inside in
            hover = inside
            editor.hint = inside ? icon.name : nil
        }
        .modifier(SelectionStyle(editor: editor, icon: icon, area: area))
        .accessibilityAction(named: Text(chosen ? "從下排移除" : "加入下排")) { editor.activate(icon, in: area) }
        .contextMenu {
            Button("加入下排", systemImage: "plus") {
                if !editor.selection.contains(icon.key, in: area) { editor.select(icon, in: area) }
                editor.addSelection()
            }
            if chosen {
                Button("從下排移除", systemImage: "minus") {
                    if !editor.selection.contains(icon.key, in: area) { editor.select(icon, in: area) }
                    editor.removeSelection()
                }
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
                Text(editor.bottom.count - editor.missingCount, format: .number)
                    .foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Picker("下排內容", selection: Binding(get: { editor.draft.mode }, set: editor.pickMode)) {
                    Text("左側全部").tag(RowArrangement.Mode.overflow)
                    Text("只顯示自選圖示").tag(RowArrangement.Mode.selection)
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
                .background(.background.opacity(hover ? 0.85 : 0), in: .rect(cornerRadius: 11))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(icon.key == nil)
        .modifier(SelectionStyle(editor: editor, icon: icon, area: .bottom))
        .accessibilityLabel(Text(verbatim: icon.name))
        .accessibilityAction(named: Text("從下排移除")) { editor.removeGroup(containing: icon) }
        .help(icon.name)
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
                Text("有 \(editor.missingCount) 個圖示目前無法使用。App 重開後會再比對。")
            } else {
                Text("拖曳已選的圖示可整組移動。按兩下可加入或移除單一捷徑。原圖示仍由 macOS 管理。")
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
            if lower || (editor.draft.usesSelection && !keys.isDisjoint(with: editor.draft.keys)) {
                Button("從下排移除", systemImage: "minus", action: editor.removeSelection)
            }
            if !lower {
                Button("加入下排", systemImage: "plus", action: editor.addSelection)
                    .disabled(editor.draft.usesSelection && keys.isSubset(of: editor.draft.keys))
            }
        }
    }
}
