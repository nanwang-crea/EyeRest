import SwiftUI

#if !OVERLAY_SMOKE && !APP_MODEL_SMOKE
@main
struct EyeRestApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        Settings { DashboardView(model: delegate.model) }
            .commands {
                CommandGroup(replacing: .appTermination) {
                    Button("退出目间") { delegate.model.quit() }
                        .keyboardShortcut("q")
                }
                CommandGroup(replacing: .appSettings) {
                    Button("护眼设置…") { delegate.showDashboard() }
                        .keyboardShortcut(",")
                }
            }
    }
}

#endif

