import Foundation
import XCTest
@testable import EyeCore

final class CoreTests: XCTestCase {
    private var shortSettings: EyeSettings {
        var settings = EyeSettings()
        settings.workMinutes = 1
        settings.restSeconds = 5
        return settings
    }

    func testDefaultsAndNormalizationIdempotence() {
        let defaults = EyeSettings()
        XCTAssertEqual(defaults.workMinutes, 20)
        XCTAssertEqual(defaults.restSeconds, 20)
        XCTAssertEqual(defaults.title, "让眼睛，休息一下")
        XCTAssertEqual(defaults.message, "望向远处，放松双眼与肩颈。")
        XCTAssertTrue(defaults.allowSkip)
        XCTAssertTrue(defaults.allowQuit)
        XCTAssertEqual(defaults.theme, "forest")
        XCTAssertEqual(defaults.normalized(), defaults)
        var settings = defaults
        settings.workMinutes = -10
        settings.title = "  标题  "
        settings.theme = "invalid"
        XCTAssertEqual(settings.normalized().normalized(), settings.normalized())
        XCTAssertEqual(settings.workMinutes, -10, "Normalization must not mutate its input")
    }

    func testDurationClampingAndExactBounds() {
        var settings = EyeSettings()
        settings.workMinutes = -1
        settings.restSeconds = 0
        XCTAssertEqual(settings.normalized().workMinutes, 1)
        XCTAssertEqual(settings.normalized().restSeconds, 5)
        settings.workMinutes = 181
        settings.restSeconds = 1801
        XCTAssertEqual(settings.normalized().workMinutes, 180)
        XCTAssertEqual(settings.normalized().restSeconds, 1800)
        for (work, rest) in [(1.0, 5.0), (180.0, 1800.0), (1.5, 5.5)] {
            settings.workMinutes = work
            settings.restSeconds = rest
            XCTAssertEqual(settings.normalized().workMinutes, work)
            XCTAssertEqual(settings.normalized().restSeconds, rest)
        }
    }

    func testNonFiniteDurationsUseDefaults() {
        for value in [Double.nan, Double.infinity, -Double.infinity] {
            var settings = EyeSettings()
            settings.workMinutes = value
            settings.restSeconds = value
            XCTAssertEqual(settings.normalized().workMinutes, 20)
            XCTAssertEqual(settings.normalized().restSeconds, 20)
        }
    }

    func testTextTrimmingFallbackAndUnicodeLimits() {
        var settings = EyeSettings()
        settings.title = " \n\t "
        settings.message = "\r\n "
        XCTAssertEqual(settings.normalized().title, EyeSettings().title)
        XCTAssertEqual(settings.normalized().message, EyeSettings().message)
        settings.title = "  标题\n"
        settings.message = "\n正文  "
        XCTAssertEqual(settings.normalized().title, "标题")
        XCTAssertEqual(settings.normalized().message, "正文")
        let character = "👨‍👩‍👧‍👦"
        settings.title = String(repeating: character, count: 81)
        settings.message = String(repeating: character, count: 501)
        XCTAssertEqual(settings.normalized().title, String(repeating: character, count: 80))
        XCTAssertEqual(settings.normalized().message, String(repeating: character, count: 500))
    }

    func testThemesAndFlags() {
        var settings = EyeSettings()
        settings.allowSkip = false
        settings.allowQuit = false
        for theme in ["forest", "ocean", "night"] {
            settings.theme = theme
            XCTAssertEqual(settings.normalized().theme, theme)
        }
        settings.theme = "unknown"
        XCTAssertEqual(settings.normalized().theme, "forest")
        XCTAssertFalse(settings.normalized().allowSkip)
        XCTAssertFalse(settings.normalized().allowQuit)
    }

    func testCodableRoundTrip() throws {
        var settings = shortSettings
        settings.title = "测试"
        settings.theme = "night"
        settings.allowQuit = false
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(EyeSettings.self, from: data), settings)
    }

    func testInitialStateAndDeadlineWithoutTickDrift() {
        let settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 100)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remaining, 60)
        for now in [100.25, 103.75, 121.125, 159.875] {
            engine.tick(now: now, settings: settings)
            XCTAssertEqual(engine.remaining, 160 - now, accuracy: 0.000001)
            XCTAssertEqual(engine.phase, .working)
        }
        engine.tick(now: 159.875, settings: settings)
        XCTAssertEqual(engine.remaining, 0.125, accuracy: 0.000001)
    }

    func testExactWorkAndRestBoundaries() {
        let settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 10)
        engine.tick(now: 70, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remaining, 5)
        engine.tick(now: 74.5, settings: settings)
        XCTAssertEqual(engine.remaining, 0.5)
        engine.tick(now: 75, settings: settings)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remaining, 60)
    }

    func testLongIntervalsTransitionOnlyOnce() {
        let settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 0)
        engine.tick(now: 10000, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remaining, 5)
        engine.tick(now: 10000, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remaining, 5)
        engine.tick(now: 20000, settings: settings)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remaining, 60)
    }

    func testPauseCapturesFreshRemainingAndResumeRebasesDeadline() {
        let settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 0)
        engine.togglePause(now: 12.5, settings: settings)
        XCTAssertEqual(engine.phase, .paused)
        XCTAssertEqual(engine.remaining, 47.5)
        engine.tick(now: 900, settings: settings)
        XCTAssertEqual(engine.phase, .paused)
        XCTAssertEqual(engine.remaining, 47.5)
        engine.togglePause(now: 1000, settings: settings)
        XCTAssertEqual(engine.phase, .working)
        engine.tick(now: 1047, settings: settings)
        XCTAssertEqual(engine.remaining, 0.5)
        engine.tick(now: 1047.5, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
    }

    func testRestCannotPauseAndExpiredWorkCannotBeFrozen() {
        let settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 0)
        engine.togglePause(now: 60, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        engine.togglePause(now: 61, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        engine.tick(now: 65, settings: settings)
        XCTAssertEqual(engine.phase, .working)
    }

    func testSkipHonorsPermissionAndOnlyAppliesToRest() {
        var settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 0)
        engine.skipRest(now: 10, settings: settings)
        engine.tick(now: 10, settings: settings)
        XCTAssertEqual(engine.remaining, 50)
        engine.togglePause(now: 10, settings: settings)
        engine.skipRest(now: 11, settings: settings)
        XCTAssertEqual(engine.phase, .paused)
        XCTAssertEqual(engine.remaining, 50)
        engine.startRest(now: 20, settings: settings)
        settings.allowSkip = false
        engine.skipRest(now: 21, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        engine.tick(now: 21, settings: settings)
        XCTAssertEqual(engine.remaining, 4)
        settings.allowSkip = true
        engine.skipRest(now: 22, settings: settings)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remaining, 60)
        engine.tick(now: 82, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
    }

    func testManualRestAndRestartFromPausedOrResting() {
        let settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 0)
        engine.togglePause(now: 10, settings: settings)
        engine.restartWork(now: 20, settings: settings)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remaining, 60)
        engine.startRest(now: 21, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remaining, 5)
        engine.restartWork(now: 22, settings: settings)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertEqual(engine.remaining, 60)
        engine.togglePause(now: 23, settings: settings)
        engine.startRest(now: 24, settings: settings)
        XCTAssertEqual(engine.phase, .resting)
        XCTAssertEqual(engine.remaining, 5)
    }

    func testSettingsChangesApplyToNextPhaseAndEngineNormalizes() {
        var settings = shortSettings
        var engine = SessionEngine(settings: settings, now: 0)
        settings.workMinutes = 2
        settings.restSeconds = 10
        engine.tick(now: 30, settings: settings)
        XCTAssertEqual(engine.remaining, 30)
        engine.tick(now: 60, settings: settings)
        XCTAssertEqual(engine.remaining, 10)
        engine.tick(now: 70, settings: settings)
        XCTAssertEqual(engine.remaining, 120)
        settings.workMinutes = -1
        settings.restSeconds = .infinity
        engine = SessionEngine(settings: settings, now: 100)
        XCTAssertEqual(engine.remaining, 60)
        engine.startRest(now: 101, settings: settings)
        XCTAssertEqual(engine.remaining, 20)
        engine.restartWork(now: 102, settings: settings)
        XCTAssertEqual(engine.remaining, 60)
    }
}
