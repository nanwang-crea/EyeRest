import Foundation
import Combine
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
        // Independent publication regression, with a fractional monotonic deadline.
        defaults.removePersistentDomain(forName: suite)
        now = 4000.125
        let measured = AppModel(defaults: defaults, now: { now }, terminate: {})
        var modelEvents = 0
        var secondsEvents = 0
        let modelSubscription = measured.objectWillChange.sink { modelEvents += 1 }
        let secondsSubscription = measured.countdown.objectWillChange.sink { secondsEvents += 1 }
        defer { modelSubscription.cancel(); secondsSubscription.cancel() }
        for step in 1...40 { now = 4000.125 + Double(step) * 0.25; measured.tick() }
        check(modelEvents == 0 && secondsEvents == 10, "40 quarter-second ticks: zero model, exactly ten countdown publications")
        check(measured.engine.remaining == 1190 && measured.timeText == "19:50", "display projection preserves precise engine")
        measured.pause()
        check(modelEvents == 1, "pause publishes phase once")
        let frozenModelEvents = modelEvents
        let frozenSecondsEvents = secondsEvents
        for _ in 0..<40 { now += 0.25; measured.tick() }
        measured.systemWillSleep(); now += 100; measured.systemDidWake()
        check(modelEvents == frozenModelEvents && secondsEvents == frozenSecondsEvents, "paused ticks and sleep/wake publish nothing")
        measured.pause()
        measured.systemWillSleep()
        let sleepCounts = (modelEvents, secondsEvents)
        now += 100; measured.tick()
        check(modelEvents == sleepCounts.0 && secondsEvents == sleepCounts.1, "sleeping work ticks publish nothing")
        measured.systemDidWake()
        var revised = EyeSettings()
        revised.workMinutes = 1.0125; revised.restSeconds = 5.5
        measured.save(revised)
        check(measured.engine.remaining == 1200, "saving fractional durations does not restart active work")
        var callbackIsSynchronous = false
        var callbackCount = 0
        measured.phaseChanged = {
            callbackCount += 1
            callbackIsSynchronous = measured.countdown.seconds == Int(ceil(measured.engine.remaining))
        }
        measured.applyNow()
        let started = now
        check(abs(measured.engine.remaining - 60.75) < 0.000001 && callbackCount == 1 && callbackIsSynchronous, "applyNow resets precise duration and synchronizes projection before callback")
        now = started + 60.5; measured.tick()
        check(measured.engine.phase == .working && measured.engine.remaining == 0.25 && measured.countdown.seconds == 1, "ceil display never transitions early")
        let beforeBoundary = modelEvents
        callbackIsSynchronous = false
        now = started + 60.75; measured.tick()
        check(measured.engine.phase == .resting && measured.engine.remaining == 5.5 && modelEvents == beforeBoundary + 1 && callbackCount == 2 && callbackIsSynchronous, "quarter-second detection retains fractional deadline and one phase publication")
        callbackIsSynchronous = false
        now += 5.5; measured.tick()
        check(measured.engine.phase == .working && abs(measured.engine.remaining - 60.75) < 0.000001 && callbackCount == 3 && callbackIsSynchronous, "next work cycle uses saved fractional duration")
        let beforeSkip = modelEvents
        callbackIsSynchronous = false
        measured.skip()
        check(modelEvents == beforeSkip && callbackCount == 4 && callbackIsSynchronous, "no-op skip retains synchronous callback without model publication")
        measured.phaseChanged = nil
        print("All \(checks) AppModel smoke checks passed (no runtime/timer started)")
    }
}
