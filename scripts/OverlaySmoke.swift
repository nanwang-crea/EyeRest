import AppKit
import EyeCore

// Uses the real model, renderer and rest view, without changing saved user settings.
@main
struct OverlaySmoke {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let suite = "EyeRest.OverlaySmoke.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let model = AppModel(defaults: defaults, terminate: {})
        let overlay = OverlayController(model: model)
        model.phaseChanged = {
            if model.engine.phase == .resting { overlay.show() }
            else { overlay.hide() }
        }
        var failures = 0
        func verify(_ condition: Bool, _ name: String) {
            print("\(condition ? "PASS" : "FAIL"): \(name)")
            if !condition { failures += 1 }
        }
        func verifyCoverage() {
            let screens = NSScreen.screens
            verify(!screens.isEmpty, "desktop session has screens")
            let windows = app.windows.filter { $0.level == .screenSaver && $0.isVisible }
            verify(windows.count == screens.count, "one visible overlay per screen")
            for screen in screens {
                let covered = windows.contains { $0.frame.equalTo(screen.frame) && $0.contentView?.bounds.size == screen.frame.size }
                verify(covered, "full coverage \(screen.frame); actual \(windows.map { $0.frame })")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            model.rest()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                verify(model.engine.phase == .resting, "immediate rest changes phase")
                verifyCoverage()
                overlay.show(rebuild: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    verifyCoverage()
                    model.skip()
                    verify(!app.windows.contains { $0.level == .screenSaver && $0.isVisible }, "skip removes overlays")
                    print("Overlay smoke failures: \(failures)")
                    fflush(stdout)
                    defaults.removePersistentDomain(forName: suite)
                    model.phaseChanged = nil
                    exit(failures == 0 ? 0 : 1)
                }
            }
        }
        app.run()
    }
}
