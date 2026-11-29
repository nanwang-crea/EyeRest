import AppKit
import EyeCore

// Real RunLoop Timer and NotificationCenter; only monotonic time is controlled.
@main
struct RuntimeSmoke {
    @MainActor static func main() {
        Task { @MainActor in await run() }
        RunLoop.main.run()
    }

    @MainActor static func run() async {
        let suite = "EyeRest.RuntimeSmoke.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var now: TimeInterval = 100
        var reads = 0
        var callbacks = 0
        var failures = 0
        var checks = 0
        func check(_ value: Bool, _ name: String) {
            checks += 1
            print("\(value ? "PASS" : "FAIL"): \(name)")
            if !value { failures += 1 }
        }
        func settle() async { try? await Task.sleep(nanoseconds: 650_000_000) }
        func waitUntil(_ condition: () -> Bool) async {
            let deadline = ProcessInfo.processInfo.systemUptime + 3
            while !condition() && ProcessInfo.processInfo.systemUptime < deadline {
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
        }
        let model = AppModel(defaults: defaults, now: { reads += 1; return now }, terminate: {})
        model.phaseChanged = { callbacks += 1 }
        let center = NotificationCenter()
        let driver = RuntimeDriver(model: model, center: center)
        // Reflect real sources without production test hooks; fire() queues the real callback.
        func timer() -> Timer? {
            Mirror(reflecting: driver).children.first { $0.label == "timer" }?.value as? Timer
        }
        func observerCount() -> Int {
            (Mirror(reflecting: driver).children.first { $0.label == "observers" }?.value as? [NSObjectProtocol])?.count ?? -1
        }
        driver.start()
        let first = timer()
        driver.start(); driver.start()
        check(first != nil && timer() === first && first?.timeInterval == 0.25 && observerCount() == 2,
              "repeated start retains exactly one real quarter-second timer and two observers")
        now += 10
        await waitUntil { reads > 1 && model.engine.remaining == 1190 }
        check(reads > 1 && model.engine.remaining == 1190, "real timer ticks the deadline")
        // No suspension between firing the real timer and invalidating its generation.
        let beforeStoppedFire = reads
        first?.fire()
        driver.stop()
        await settle() // Negative observation window: queued Task must not read time.
        check(first != nil && reads == beforeStoppedFire && first?.isValid == false,
              "real timer fired before same-turn stop cannot read clock")

        driver.start()
        let oldTimer = timer()
        let beforeRestartedFire = reads
        oldTimer?.fire()
        driver.stop(); driver.start()
        let newTimer = timer()
        let savedFireDate = newTimer?.fireDate
        newTimer?.fireDate = .distantFuture // Isolate old queued Task from natural new ticks.
        await settle()
        check(oldTimer != nil && newTimer != nil && oldTimer !== newTimer &&
              oldTimer?.isValid == false && reads == beforeRestartedFire,
              "real old timer fired before same-turn stop/start cannot read clock")
        if let savedFireDate { newTimer?.fireDate = savedFireDate }
        let beforeCurrentFire = reads
        newTimer?.fire()
        await waitUntil { reads > beforeCurrentFire }
        check(reads > beforeCurrentFire, "new-generation real timer still reads clock after fireDate restoration")

        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        await waitUntil { callbacks == 1 }
        check(callbacks == 1 && model.engine.remaining == 1200, "one wake delivery after repeated start")
        driver.stop(); driver.stop()
        let stoppedReads = reads
        now += 10
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        await settle()
        check(reads == stoppedReads && callbacks == 1 && first?.isValid == false && observerCount() == 0,
              "stop is idempotent, invalidates timer and removes notification deliveries")
        driver.start()
        await settle()
        check(model.engine.remaining == 1190 && timer() !== first && observerCount() == 2, "stop/start installs fresh working sources; stopped sleep was not delivered")

        // Posting and stopping in one MainActor turn leaves observer Tasks queued.
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        driver.stop(); driver.start()
        now += 10
        await settle()
        check(model.engine.remaining == 1180, "queued old-generation sleep is invalid after stop/start")
        let beforeWake = callbacks
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        driver.stop(); driver.start()
        now += 10
        await settle()
        check(callbacks == beforeWake && model.engine.remaining == 1170, "queued old-generation wake cannot reset new deadline")
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        await settle()
        let sleepingReads = reads
        now += 5000
        await settle()
        check(reads == sleepingReads && model.engine.remaining == 1170, "delivered sleep suppresses real timer ticks")
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        await settle()
        check(callbacks == beforeWake + 1 && model.engine.phase == .working && model.engine.remaining == 1200,
              "current wake delivered exactly once and starts fresh work")
        model.pause()
        let pausedCallbacks = callbacks
        let pausedRemaining = model.engine.remaining
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        await settle()
        now += 5000
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        await settle()
        check(model.engine.phase == .paused && model.engine.remaining == pausedRemaining && callbacks == pausedCallbacks,
              "explicit pause survives sleep/wake without phase callback")
        model.rest()
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        await settle()
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        await settle()
        check(model.engine.phase == .working && model.engine.remaining == 1200, "wake from rest starts fresh work")
        driver.stop()
        model.phaseChanged = nil
        defaults.removePersistentDomain(forName: suite)
        print("Runtime smoke checks: \(checks), failures: \(failures)")
        fflush(stdout)
        exit(failures == 0 ? 0 : 1)
    }
}
