import Foundation
import EyeCore

@main
struct AppModelSmoke {
    @MainActor static func main() throws {
        let suite = "EyeRest.AppModelSmoke.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var now: TimeInterval = 100
        var exits = 0
        var checks = 0
        func check(_ condition: Bool, _ name: String) {
            guard condition else { fatalError("FAIL: \(name)") }
            checks += 1
            print("PASS: \(name)")
        }
        let model = AppModel(defaults: defaults, now: { now }, terminate: { exits += 1 })
        check(model.engine.remaining == 1200, "isolated defaults and fake initial clock")
        var phases: [SessionPhase] = []
        model.phaseChanged = { phases.append(model.engine.phase) }
        defer { model.phaseChanged = nil }
        var settings = EyeSettings()
        settings.workMinutes = 2; settings.restSeconds = 5
        settings.allowSkip = false; settings.allowQuit = false
        settings.title = " saved "; settings.theme = "ocean"
        now = 110
        model.save(settings)
        model.tick()
        check(model.settings.title == "saved" && model.engine.remaining == 1190, "save normalizes without resetting current deadline")
        let persisted = try JSONDecoder().decode(EyeSettings.self, from: defaults.data(forKey: "eye.settings.v1")!)
        check(persisted == model.settings, "unchanged JSON key and all settings roundtrip")
        let reloaded = AppModel(defaults: defaults, now: { now }, terminate: {})
        check(reloaded.settings == model.settings && reloaded.engine.remaining == 120, "saved settings reload")
        check(phases.isEmpty, "ordinary tick and save do not notify phase")
        model.applyNow()
        check(model.engine.remaining == 120 && phases == [.working], "apply now restarts and notifies")
        now = 230; model.tick()
        check(model.engine.phase == .resting && model.engine.remaining == 5 && phases == [.working, .resting], "automatic rest uses next duration and notifies once")
        let before = model.settings
        model.save(EyeSettings()); model.applyNow(); model.pause(); model.skip(); model.quit()
        check(model.settings == before && model.engine.phase == .resting && model.engine.remaining == 5 && exits == 0, "strict rest blocks save restart pause skip and app quit")
        phases.removeAll()
        now = 235; model.tick(); model.tick()
        check(model.engine.phase == .working && model.engine.remaining == 120 && phases == [.working], "automatic completion notifies exactly once")
        model.quit()
        check(exits == 1, "work permits injected quit even with strict settings")
        model.systemWillSleep(); now = 1000; model.tick()
        check(model.engine.phase == .working && model.engine.remaining == 120, "sleep suppresses ticking")
        model.systemDidWake()
        check(model.engine.phase == .working && model.engine.remaining == 120, "wake restarts work")
        now = 1010; model.pause()
        let pausedRemaining = model.engine.remaining
        let notifications = phases.count
        model.systemWillSleep(); now = 2000; model.systemDidWake(); model.tick()
        check(model.engine.phase == .paused && model.engine.remaining == pausedRemaining && phases.count == notifications, "wake preserves explicit pause without notification")
        model.rest(); model.systemWillSleep(); now = 3000; model.systemDidWake()
        check(model.engine.phase == .working && model.engine.remaining == 120, "wake from rest starts fresh work")
        settings.allowSkip = true; settings.allowQuit = true
        model.save(settings); model.rest(); model.quit(); model.skip()
        check(exits == 2 && model.engine.phase == .working, "permissive rest permits injected quit and skip")
        defaults.set(Data("invalid".utf8), forKey: "eye.settings.v1")
        let fallback = AppModel(defaults: defaults, now: { now }, terminate: {})
        check(fallback.settings == EyeSettings(), "malformed saved JSON falls back to defaults")
        print("All \(checks) AppModel smoke checks passed (no runtime/timer started)")
    }
}
