import ServiceManagement
import SwiftUI

@MainActor @Observable
final class WelcomeModel {
    let spacing = SpacingSettings()
    var authorized = false
    var loginStatus = SMAppService.mainApp.status
    var loginError = false

    func reload() {
        spacing.reload()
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
    let spacingChanged: () -> Void
    let finish: () -> Void

    var body: some View {
        VStack(spacing: 19) {
            GesturePreview(spacing: CGFloat(max(0, min(16, model.spacing.selection))))
                .background {
                    RadialGradient(
                        colors: [.blue.opacity(0.16), .cyan.opacity(0.06), .clear],
                        center: .center, startRadius: 0, endRadius: 98
                    )
                    .frame(height: 172)
                    .scaleEffect(x: 1.6, y: 1)
                    .allowsHitTesting(false)
                }
            Explanation()
            if model.authorized {
                SpacingControls(settings: model.spacing, changed: spacingChanged)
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
                        if model.spacing.apply() {
                            spacingChanged()
                            finish()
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
    var body: some View {
        VStack(spacing: 9) {
            Text(verbatim: Product.name)
                .font(.largeTitle.bold())
            Text("游標移到右上角，放不下的圖示就會往下展開。\n點選雙箭頭可往左展開。用完會自動收起。")
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct SpacingControls: View {
    @Bindable var settings: SpacingSettings
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("圖示間距").fontWeight(.medium)
                Spacer()
                Picker("圖示間距", selection: $settings.selection) {
                    Text("最小").tag(0)
                    Text("緊密").tag(4)
                    Text("適中").tag(8)
                    Text("寬鬆").tag(16)
                    if !SpacingSettings.choices.contains(settings.current) {
                        Text("目前").tag(settings.current)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if let error = settings.error {
                Text(error).foregroundStyle(.red).font(.callout)
            } else {
                Text("第二排立即更新。上排需重開 App，系統圖示可能不變。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if settings.canRestore {
                Button("還原間距") {
                    settings.restore()
                    changed()
                }
                .buttonStyle(.link)
                .font(.callout)
            }
        }
        .padding(.vertical, 3)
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
    let spacing: CGFloat
    @State private var toLeft = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if toLeft { ExtraIcons(spacing: spacing) }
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
                    HStack(spacing: 12) {
                        Image(systemName: "wifi")
                        Image(systemName: "battery.75percent")
                        Image(systemName: "switch.2")
                        Text(verbatim: "9:41").monospacedDigit().fontWeight(.medium)
                    }
                    .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(.background, in: Capsule()).shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            }
            if !toLeft { ExtraIcons(spacing: spacing) }
        }
        .font(.body.weight(.semibold))
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .top)
        .contentShape(Rectangle())
        .onHover { inside in if !inside { toLeft = false } }
    }
}

private struct ExtraIcons: View {
    let spacing: CGFloat

    var body: some View {
        HStack(spacing: 3 + spacing) {
            Image(systemName: "cloud")
            Image(systemName: "headphones")
            Image(systemName: "moon")
            Image(systemName: "clock.arrow.circlepath")
        }
        .foregroundStyle(.blue)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(.background, in: Capsule()).shadow(color: .black.opacity(0.12), radius: 3, y: 1)
        .accessibilityHidden(true)
    }
}
