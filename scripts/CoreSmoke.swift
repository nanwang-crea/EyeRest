import Foundation

// CLT-only fallback: compiled together with Core.swift; no XCTest dependency.
@main
struct CoreSmoke {
    static func main() throws {
        var checks = 0
        func check(_ condition: Bool, _ name: String) {
            guard condition else { fatalError("FAIL: \(name)") }
            checks += 1
            print("PASS: \(name)")
        }
        var s = EyeSettings()
        check(s.workMinutes == 20 && s.restSeconds == 20, "defaults")
        s.workMinutes = -.infinity; s.restSeconds = .nan
        check(s.normalized().workMinutes == 20 && s.normalized().restSeconds == 20, "nonfinite values")
        s.workMinutes = -1; s.restSeconds = 5000
        check(s.normalized().workMinutes == 1 && s.normalized().restSeconds == 1800, "clamping")
        s.title = "  "; s.message = String(repeating: "👨‍👩‍👧‍👦", count: 501); s.theme = "invalid"
        check(s.normalized().title == EyeSettings().title && s.normalized().message.count == 500 && s.normalized().theme == "forest", "text and theme normalization")
        s = s.normalized()
        check(s.normalized() == s, "idempotence")
        let encoded = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(EyeSettings.self, from: encoded)
        check(decoded == s, "persistence roundtrip")
        s.workMinutes = 1; s.restSeconds = 5
        var e = SessionEngine(settings: s, now: 0)
        e.tick(now: 12.5, settings: s)
        check(e.remaining == 47.5, "deadline without drift")
        e.togglePause(now: 15, settings: s)
        e.tick(now: 100, settings: s)
        check(e.phase == .paused && e.remaining == 45, "pause")
        e.togglePause(now: 100, settings: s)
        e.tick(now: 145, settings: s)
        check(e.phase == .resting && e.remaining == 5, "resume and work boundary")
        e.togglePause(now: 146, settings: s)
        check(e.phase == .resting, "rest cannot pause")
        s.allowSkip = false; e.skipRest(now: 146, settings: s)
        check(e.phase == .resting, "skip denied")
        e.tick(now: 150, settings: s)
        check(e.phase == .working && e.remaining == 60, "rest completion")
        e.tick(now: 10000, settings: s)
        check(e.phase == .resting && e.remaining == 5, "long delay transitions once")
        s.allowSkip = true; e.skipRest(now: 10001, settings: s)
        check(e.phase == .working, "skip allowed")
        s.workMinutes = 2; s.restSeconds = 10
        e.tick(now: 10031, settings: s)
        check(e.remaining == 30, "settings preserve current deadline")
        e.tick(now: 10061, settings: s)
        check(e.remaining == 10, "new settings next phase")
        print("All \(checks) core smoke checks passed")
    }
}
