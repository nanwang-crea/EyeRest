import SwiftUI
import AppKit
import EyeCore

private struct SettingsCard<Content: View>: View {
    let title: String
    let symbol: String
    let content: Content
    init(_ title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            content
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.06)))
    }
}

final class SettingsDraft: ObservableObject {
    @Published var value = EyeSettings()
}

private struct DurationControl: View {
    let title: String
    let unit: String
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    let step: Double
    let presets: [Int]
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(title)
                Spacer()
                Button { value = max(bounds.lowerBound, value - step) } label: {
                    Image(systemName: "minus").frame(width: 32, height: 32).contentShape(Rectangle())
                }.disabled(value <= bounds.lowerBound).accessibilityLabel("减少\(title)")
                Text("\(Int(value))").monospacedDigit().frame(width: 60)
                Text(unit).foregroundStyle(.secondary)
                Button { value = min(bounds.upperBound, value + step) } label: {
                    Image(systemName: "plus").frame(width: 32, height: 32).contentShape(Rectangle())
                }.disabled(value >= bounds.upperBound).accessibilityLabel("增加\(title)")
            }
            HStack {
                ForEach(presets, id: \.self) { preset in
                    Button { value = Double(preset) } label: {
                        Text("\(preset)\(unit)").frame(maxWidth: .infinity, minHeight: 32)
                            .background(value == Double(preset) ? EyeStyle.accent.opacity(0.15) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            Slider(value: $value, in: bounds, step: 1)
                .accessibilityLabel("\(title)，\(unit)")
        }
    }
}

struct DashboardView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("目间", systemImage: "leaf.fill").font(.system(size: 25, weight: .medium))
                    Text("A MOMENT FOR YOUR EYES").font(.system(size: 8, weight: .medium)).tracking(1.6).opacity(0.6)
                }
                Text("给专注留一点\n呼吸的时间。")
                    .font(.system(size: 24, weight: .light)).lineSpacing(8)
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Circle().fill(Color.white.opacity(0.7)).frame(width: 6, height: 6)
                        Text(model.phaseText).font(.caption).opacity(0.75)
                    }
                    CountdownText(countdown: model.countdown).font(.system(size: 49, weight: .light, design: .rounded)).monospacedDigit()
                }.padding(.vertical, 12)
                Button { model.rest() } label: {
                    HStack { Text("休息一下"); Spacer(); Image(systemName: "arrow.up.right") }
                        .font(.system(size: 13, weight: .medium)).padding(14)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)))
                }.buttonStyle(.plain)
                Button(model.engine.phase == .paused ? "恢复提醒" : "暂停提醒") { model.pause() }.controlSize(.large)
                Spacer()
                Text("20 · 20 · 远眺\n规律休息，比持续盯着屏幕更重要。")
                    .font(.caption).lineSpacing(6).opacity(0.7)
                Text("仅作休息提醒，不替代医疗建议。") .font(.caption2).opacity(0.6)
            }
            .padding(24).frame(width: 230).frame(maxHeight: .infinity)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: EyeStyle.colors("forest"), startPoint: .topLeading, endPoint: .bottomTrailing))
            SettingsEditor(model: model)
        }
        .frame(minWidth: 820, minHeight: 560)
        .clipped()
        .disabled(model.engine.phase == .resting)
    }
}

/// Draft changes invalidate the editor, not the sidebar or countdown.
private struct SettingsEditor: View {
    @ObservedObject var model: AppModel
    @StateObject private var editor = SettingsDraft()
    var body: some View {
            VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("你的护眼节奏").font(.title2.bold())
                        Text("自定义时间、画面，以及休息时的退出规则。") .foregroundStyle(.secondary)
                    }
                    SettingsCard("时间安排", symbol: "clock") {
                        VStack(alignment: .leading, spacing: 14) {
                            DurationControl(title: "工作间隔", unit: "分钟", value: $editor.value.workMinutes, bounds: 1...180, step: 1, presets: [20, 30, 45, 60])
                            Divider()
                            DurationControl(title: "休息时长", unit: "秒", value: $editor.value.restSeconds, bounds: 5...1800, step: 5, presets: [20, 30, 60, 120])
                            Text("休息是屏幕遮罩，不会让 Mac 系统睡眠。唤醒后重新计算工作周期。")
                                .font(.caption).foregroundStyle(.secondary)
                        }.tint(EyeStyle.accent)
                    }
                    SettingsCard("休息画面", symbol: "rectangle.on.rectangle") {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("标题").font(.caption).foregroundStyle(.secondary)
                                TextField("休息标题", text: $editor.value.title)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Text("提示文字").font(.caption).foregroundStyle(.secondary)
                                TextField("提示内容", text: $editor.value.message, axis: .vertical).lineLimit(2...4)
                            }
                            HStack(spacing: 10) {
                                themeOption("forest", title: "森林")
                                themeOption("ocean", title: "海洋")
                                themeOption("night", title: "夜色")
                            }
                            Text("标题最多 80 字，内容最多 500 字；留空使用默认内容。")
                                .font(.caption).foregroundStyle(.secondary)
                        }.textFieldStyle(.roundedBorder)
                    }
                    SettingsCard("退出规则", symbol: "slider.horizontal.3") {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("允许提前结束本次休息", isOn: $editor.value.allowSkip).toggleStyle(.switch)
                            Toggle("允许休息期间直接退出应用", isOn: $editor.value.allowQuit).toggleStyle(.switch)
                            Text("关闭后仅限制应用内操作，不阻止系统强制退出、切换应用或关机。休息期间不可修改设置。")
                                .font(.caption).foregroundStyle(.secondary)
                        }.tint(EyeStyle.accent)
                    }
                }.padding(22)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button("恢复默认") { editor.value = EyeSettings() }
                        Spacer()
                        Button("保存设置") { model.save(editor.value); editor.value = model.settings }
                            .buttonStyle(.borderedProminent).tint(Color(red: 0.2, green: 0.45, blue: 0.36))
                    }
                    Button("按已保存设置重新计时") { model.applyNow() }
                    Text(model.notice.isEmpty ? "保存不打断当前周期；新时长在下一个周期生效。" : model.notice)
                        .font(.caption).foregroundStyle(.secondary)
                }.controlSize(.large).padding(20)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(nsColor: .windowBackgroundColor))
        .onAppear { editor.value = model.settings }
    }
    private func themeOption(_ id: String, title: String) -> some View {
        Button { editor.value.theme = id } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "leaf")
                    Spacer()
                    Image(systemName: editor.value.theme == id ? "checkmark.circle.fill" : "circle")
                }
                Text(title).font(.system(size: 12, weight: .medium))
            }.foregroundStyle(.white).padding(12).frame(maxWidth: .infinity)
                .background(LinearGradient(colors: EyeStyle.colors(id), startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 10))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(editor.value.theme == id ? EyeStyle.accent : .clear, lineWidth: 2))
        }.buttonStyle(.plain).accessibilityLabel("\(title)主题")
            .accessibilityValue(editor.value.theme == id ? "已选中" : "未选中")
    }
}

