import ServiceManagement
import SwiftUI

@MainActor @Observable
final class WelcomeModel {
    let spacing: SpacingSettings
    let arrangementStore: ArrangementStore
    var arrangement: RowArrangement
    var authorized = false
    var filtersIndicator = true
    var loginStatus = SMAppService.mainApp.status
    var loginError = false

    init(spacing: SpacingSettings = SpacingSettings(), arrangementStore: ArrangementStore = ArrangementStore()) {
        self.spacing = spacing
        self.arrangementStore = arrangementStore
        self.arrangement = (try? arrangementStore.load()) ?? RowArrangement()
    }

    func reload() {
        spacing.reload()
        arrangement = (try? arrangementStore.load()) ?? RowArrangement()
        loginStatus = SMAppService.mainApp.status
        loginError = false
    }

    func authorize() {
        let options = ["AXTrustedCheckOptionPrompt": true]
        if !AXIsProcessTrustedWithOptions(options as CFDictionary),
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(url)
        }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = false
        } catch {
            loginError = true
        }
        loginStatus = SMAppService.mainApp.status
    }
}

struct Welcome: View {
    let model: WelcomeModel
    let settingsChanged: () -> Void
    let finish: () -> Void
    @State private var arranging = false

    var body: some View {
        VStack(spacing: 19) {
            GesturePreview(menuSpacing: model.spacing.menuSelection, rowSpacing: model.spacing.rowSelection)
                .background {
                    RadialGradient(
                        colors: [.blue.opacity(0.16), .cyan.opacity(0.06), .clear],
                        center: .center, startRadius: 0, endRadius: 98
                    )
                    .frame(height: 172)
                    .scaleEffect(x: 1.6, y: 1)
                    .allowsHitTesting(false)
                }
            Explanation(delayTenths: model.spacing.delaySelection)
            if model.authorized {
                if !model.filtersIndicator {
                    Label("目前由 macOS 展開完整清單。請確認輔助使用權限後重新開啟 Underbar。", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button("排列圖示…", systemImage: "rectangle.2.swap") { arranging = true }
                    Spacer()
                    if model.arrangement.usesSelection {
                        Text("下排已指定 \(model.arrangement.keys.count) 個圖示").foregroundStyle(.secondary)
                    } else {
                        Text("下排補齊上排沒顯示的按鈕").foregroundStyle(.secondary)
                    }
                }
                .sheet(isPresented: $arranging) {
                    ArrangementEditor(original: model.arrangement, store: model.arrangementStore) { updated in
                        model.arrangement = updated
                        settingsChanged()
                        arranging = false
                    } onCancel: {
                        arranging = false
                    }
                }
                RowControls(settings: model.spacing, changed: settingsChanged)
                RunningControls(model: model)
            } else {
                Text("請在「輔助使用」中允許 \(Product.name) 操作選單列。\n不需要螢幕錄製權限。")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button("結束 \(Product.name)") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
                    .buttonStyle(.bordered)
                if model.authorized {
                    Button(model.spacing.hasChanges ? "套用" : "完成") {
                        let menuChanged = model.spacing.current != model.spacing.menuSelection
                        if model.spacing.apply() {
                            settingsChanged()
                            if !menuChanged { finish() }
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("開啟輔助使用設定…") { model.authorize() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 30)
        .padding(.top, 16)
        .padding(.bottom, 26)
        .frame(width: 444)
    }
}

private struct Explanation: View {
    let delayTenths: Int

    var body: some View {
        VStack(spacing: 9) {
            Text(verbatim: Product.name)
                .font(.largeTitle.bold())
            let seconds = Double(delayTenths) / 10
            Text("游標在右上角停留 \(seconds, format: .number) 秒，第二排就會展開。\n點雙箭頭看剩餘圖示，按住 Option 點按可看全部。")
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct RowControls: View {
    @Bindable var settings: SpacingSettings
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingSlider(label: "停留時間", selection: $settings.delaySelection, unit: .tenthsOfASecond)
            SettingSlider(label: "選單列", selection: $settings.menuSelection)
            SettingSlider(label: "第二排", selection: $settings.rowSelection)

            if let error = settings.error {
                Text(error).foregroundStyle(.red).font(.callout)
            } else if settings.menuWasSaved && !settings.hasChanges {
                Label("已儲存。重新開啟上排的 App 或下次登入後生效。", systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("選單列間距需重開各 App 才生效。其餘設定套用後立即生效。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if settings.hasChanges {
                    Button("取消調整") { settings.reload() }
                        .buttonStyle(.link)
                } else if settings.canRestore {
                    Button("還原間距") {
                        settings.restore()
                        changed()
                    }
                    .buttonStyle(.link)
                } else {
                    Text("停留時間可調整為 0.1 至 3 秒。").foregroundStyle(.secondary)
                }
                Spacer()
                if settings.hasMenuOverride || settings.menuWasSaved {
                    ReopenMenu().disabled(settings.hasChanges)
                }
            }
            .font(.callout)
            .frame(minHeight: 21)
        }
        .padding(.vertical, 3)
    }
}

private struct SettingSlider: View {
    enum Unit { case points, tenthsOfASecond }

    let label: LocalizedStringResource
    @Binding var selection: Int
    var unit: Unit = .points

    private var range: ClosedRange<Int> {
        unit == .points ? IconSpacing.range : HoverDelay.range
    }

    // 舊設定可能超出範圍，只限制控制項位置，不在顯示時改寫原值。
    private var ticks: Binding<Double> {
        Binding(
            get: { Double(min(range.upperBound, max(range.lowerBound, selection))) },
            set: { selection = Int($0.rounded()) }
        )
    }

    var body: some View {
        let bounds = Double(range.lowerBound)...Double(range.upperBound)
        let defaultSeconds = Double(HoverDelay.defaultTenths) / 10
        let value =
            unit == .points
            ? Text("\(selection) 點")
            : Text("\(Double(selection) / 10, format: .number.precision(.fractionLength(1))) 秒")
        HStack(spacing: 10) {
            Text(label).fontWeight(.medium).frame(minWidth: 52, alignment: .leading).accessibilityHidden(true)
            Slider(value: ticks, in: bounds, step: 1) {
                Text(label)
            }
            .labelsHidden()
            .accessibilityLabel(Text(label))
            .accessibilityValue(value)
            .help(
                unit == .points
                    ? Text("拖曳調整 0 至 24 點，按「套用」儲存。")
                    : Text("游標在狀態圖示區停留多久才展開第二排，預設為 \(defaultSeconds, format: .number) 秒。")
            )
            value
                .monospacedDigit()
                .frame(minWidth: 42, alignment: .trailing)
                .accessibilityHidden(true)
            Stepper(value: ticks, in: bounds, step: 1) {
                Text(label)
            }
            .labelsHidden()
            .accessibilityLabel(Text(label))
            .accessibilityValue(value)
            .help(unit == .points ? "每次調整 1 點" : "每次調整 0.1 秒")
        }
    }
}

private struct RunningControls: View {
    let model: WelcomeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("登入時開啟").fontWeight(.medium)
                Spacer()
                Toggle(
                    "登入時開啟",
                    isOn: Binding(
                        get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                        set: { model.setLogin($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            if model.loginStatus == .requiresApproval || model.loginError {
                Button("在系統設定中檢查登入項目") { SMAppService.openSystemSettingsLoginItems() }
                    .buttonStyle(.link)
            } else {
                Text("再打開 \(Product.name) 或點齒輪，就能回到這裡。")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }
        }
    }
}

/// 授權前也能在視窗內試用兩種展開方向。
private struct GesturePreview: View {
    let menuSpacing: Int
    let rowSpacing: Int
    @State private var toLeft = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if toLeft { ExtraIcons(spacing: menuSpacing, side: .left) }
                HStack(spacing: 12) {
                    Button {
                        toLeft.toggle()
                    } label: {
                        Image(systemName: toLeft ? "chevron.right.2" : "chevron.left.2")
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 23)
                            .background(.blue, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(toLeft ? "示範往下展開" : "示範往左展開")
                    HStack(spacing: 3 + CGFloat(IconSpacing.clamped(menuSpacing))) {
                        Image(systemName: "paperplane")
                        Image(systemName: "square.stack")
                        Image(systemName: "chart.bar.fill")
                    }
                    .accessibilityHidden(true)
                    if !toLeft {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi")
                            Image(systemName: "battery.75percent")
                            Text(verbatim: "9:41").monospacedDigit().fontWeight(.medium)
                        }
                        .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(.background, in: Capsule()).shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            }
            if !toLeft { ExtraIcons(spacing: rowSpacing, side: .bottom) }
        }
        .font(.body.weight(.semibold))
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .top)
        .contentShape(Rectangle())
        .onHover { inside in if !inside { toLeft = false } }
    }
}

private struct ExtraIcons: View {
    let spacing: Int
    let side: PanelSide

    var body: some View {
        HStack(spacing: 3 + CGFloat(IconSpacing.clamped(spacing))) {
            if side == .left {
                Image(systemName: "calendar")
                Image(systemName: "note.text")
                Image(systemName: "printer")
            } else {
                Image(systemName: "cloud")
                Image(systemName: "headphones")
                Image(systemName: "moon")
                Image(systemName: "clock.arrow.circlepath")
            }
        }
        .foregroundStyle(.blue)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(.background, in: Capsule()).shadow(color: .black.opacity(0.12), radius: 3, y: 1)
        .accessibilityHidden(true)
    }
}
