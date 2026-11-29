import SwiftUI
import AppKit
import EyeCore

struct MenuView: View {
    @ObservedObject var model: AppModel
    let openSettings: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Label("目间", systemImage: "leaf.fill").font(.headline)
                Spacer()
                Text("EYEREST").font(.system(size: 9, weight: .medium)).tracking(2).foregroundStyle(.secondary)
            }
            VStack(spacing: 8) {
                Text(model.phaseText).font(.caption).foregroundStyle(.secondary)
                CountdownText(countdown: model.countdown).font(.system(size: 44, weight: .light, design: .rounded)).monospacedDigit()
            }.padding(.vertical, 8)
            if model.engine.phase == .resting {
                Button("结束本次休息") { model.skip() }.disabled(!model.settings.allowSkip)
            } else {
                HStack {
                    Button("立即休息") { model.rest() }.buttonStyle(.borderedProminent).tint(EyeStyle.accent)
                    Button(model.engine.phase == .paused ? "继续" : "暂停") { model.pause() }
                }
            }
            Divider()
            HStack {
                Button("设置…", action: openSettings).disabled(model.engine.phase == .resting)
                Spacer()
                Button("退出应用") { model.quit() }.disabled(!model.canQuit)
            }
        }.padding(22).frame(width: 280).background(Color(nsColor: .windowBackgroundColor))
    }
}

