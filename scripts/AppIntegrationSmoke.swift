import AppKit
import SwiftUI
import EyeCore

// Runs the production delegate, not a parallel smoke-only synchronization path.
@main
struct AppIntegrationSmoke {
    @MainActor static func main() {
        let app = NSApplication.shared
        let suite = "EyeRest.AppIntegrationSmoke.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var now: TimeInterval = 100
        var reads = 0
        let model = AppModel(defaults: defaults, now: { reads += 1; return now }, terminate: {})
        let workspace = NotificationCenter()
        let screens = NotificationCenter()
        let delegate = AppDelegate(model: model, workspaceCenter: workspace, screenCenter: screens)
        app.delegate = delegate // NSApplication.run delivers the real launch callback.
        Task { @MainActor in
            var failures = 0
            var checks = 0
            func check(_ value: Bool, _ name: String) {
                checks += 1
                print("\(value ? "PASS" : "FAIL"): \(name)")
                if !value { failures += 1 }
            }
            func settle() async { try? await Task.sleep(nanoseconds: 750_000_000) }
            func waitUntil(_ condition: () -> Bool) async {
                let deadline = ProcessInfo.processInfo.systemUptime + 3
                while !condition() && ProcessInfo.processInfo.systemUptime < deadline {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
            }
            @MainActor func overlays() -> [NSWindow] { app.windows.filter { $0.level == .screenSaver && $0.isVisible } }
            @MainActor func dashboards() -> [NSWindow] { app.windows.filter { $0.title == "EyeRest · 目间" } }
            @MainActor func coverage() {
                check(!NSScreen.screens.isEmpty && overlays().count == NSScreen.screens.count, "one overlay per current screen")
                for screen in NSScreen.screens {
                    check(overlays().contains { $0.frame.equalTo(screen.frame) && $0.contentView?.bounds.size == screen.frame.size }, "overlay covers screen \(screen.frame)")
                }
            }
            await waitUntil { reads > 1 && dashboards().count == 1 }
            check(delegate.model === model && reads > 1 && dashboards().count == 1, "real launch starts runtime and opens dashboard with injected model")
            let dashboard = dashboards().first
            dashboard?.close()
            delegate.showDashboard(); delegate.showDashboard()
            check(dashboards().count == 1 && dashboards().first === dashboard && dashboard?.isVisible == true, "closed dashboard is reused on repeated settings requests")
            check((dashboard?.contentView as? NSHostingView<DashboardView>)?.sizingOptions == [], "dashboard retains explicit sizing policy")
            dashboard?.orderOut(nil)
            now = 1300
            await waitUntil { model.engine.phase == .resting }
            check(model.engine.phase == .resting, "real runtime automatically advances work to rest")
            coverage()
            delegate.showDashboard()
            check(dashboard?.isVisible == false && dashboards().count == 1, "settings request during rest does not open dashboard")
            let oldWindows = overlays() // Retain old windows so identity comparisons cannot reuse addresses.
            screens.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            await waitUntil { oldWindows.allSatisfy { !$0.isVisible } && !overlays().isEmpty }
            coverage()
            check(!oldWindows.isEmpty && oldWindows.allSatisfy { old in !old.isVisible && !overlays().contains { $0 === old } }, "screen notification rebuilds real overlay windows")
            now = 1320
            await waitUntil { model.engine.phase == .working && overlays().isEmpty }
            check(model.engine.phase == .working && overlays().isEmpty, "real timer completes rest and sync hides overlays")
            now = 2520
            await waitUntil { model.engine.phase == .resting && !overlays().isEmpty }
            check(model.engine.phase == .resting && !overlays().isEmpty, "next automatic cycle presents overlays")
            model.skip()
            check(model.engine.phase == .working && overlays().isEmpty, "skip synchronously flows through delegate sync to hide overlays")
            model.rest()
            check(!overlays().isEmpty, "rest visible before termination cleanup")
            // Queue a screen delivery and terminate in the same MainActor turn.
            screens.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            // Invoke the actual lifecycle handler without terminating before assertions.
            delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification, object: app))
            check(overlays().isEmpty && model.phaseChanged == nil, "terminate clears overlays and phase callback")
            await settle()
            check(overlays().isEmpty, "queued pre-termination screen Task cannot recreate overlays")
            let stoppedReads = reads
            let remaining = model.engine.remaining
            now += 5000
            workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
            screens.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            await settle()
            check(reads == stoppedReads && model.engine.phase == .resting && model.engine.remaining == remaining && overlays().isEmpty,
                  "terminate stops timer, workspace observers and screen rebuild observer")
            delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification, object: app))
            dashboard?.close()
            defaults.removePersistentDomain(forName: suite)
            print("App integration smoke checks: \(checks), failures: \(failures)")
            fflush(stdout)
            withExtendedLifetime(delegate) { exit(failures == 0 ? 0 : 1) }
        }
        app.run()
    }
}
