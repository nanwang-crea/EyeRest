import SwiftUI
import AppKit
import EyeCore

struct RestView: View {
    @ObservedObject var model: AppModel
    private var colors: [Color] { EyeStyle.colors(model.settings.theme) }
    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            GeometryReader { geometry in
                ScrollView {
                VStack(spacing: 26) {
                    Label("目间  /  A MOMENT FOR YOUR EYES", systemImage: "leaf")
                        .font(.caption).tracking(3).opacity(0.65)
                    ZStack {
                        Circle().stroke(.white.opacity(0.04), lineWidth: 1).frame(width: 156, height: 156)
                        Circle().fill(.white.opacity(0.035)).frame(width: 120, height: 120)
                        Circle().stroke(.white.opacity(0.14), lineWidth: 1).frame(width: 120, height: 120)
                        Image(systemName: "leaf").font(.system(size: 38, weight: .ultraLight))
                    }.accessibilityHidden(true)
                    Text(model.settings.title).font(.system(size: 38, weight: .light)).multilineTextAlignment(.center)
                    Text(model.settings.message).font(.title3).lineSpacing(8).multilineTextAlignment(.center).opacity(0.8)
                    Text(model.timeText).font(.system(size: 76, weight: .ultraLight, design: .rounded)).monospacedDigit()
                        .accessibilityLabel("休息剩余 \(model.timeText)")
                    Text("暂时放下屏幕，让视线去更远的地方。") .font(.caption).opacity(0.6)
                    HStack(spacing: 20) {
                        if model.settings.allowSkip {
                            Button("结束本次休息") { model.skip() }.keyboardShortcut(.escape, modifiers: [])
                        }
                        if model.settings.allowQuit {
                            Button("退出应用") { model.quit() }
                        }
                    }.buttonStyle(.bordered)
                    if !model.settings.allowSkip && !model.settings.allowQuit {
                        Text("专注休息模式 · 倒计时结束后自动返回\n紧急情况下仍可使用 macOS 强制退出。")
                            .font(.caption).multilineTextAlignment(.center).opacity(0.6)
                    }
                }.padding(48).frame(maxWidth: 900)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }.scrollIndicators(.hidden)
            }
        }.foregroundStyle(.white).ignoresSafeArea()
    }
}
