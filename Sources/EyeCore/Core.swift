import Foundation

public struct EyeSettings: Codable, Equatable {
    public var workMinutes: Double = 20
    public var restSeconds: Double = 20
    public var title: String = "让眼睛，休息一下"
    public var message: String = "望向远处，放松双眼与肩颈。"
    public var allowSkip: Bool = true
    public var allowQuit: Bool = true
    public var theme: String = "forest"

    public init() {}

    /// Trims text and limits title/message to 80/500 extended grapheme clusters.
    /// Invalid themes and non-finite durations fall back to their defaults.
    public func normalized() -> EyeSettings {
        let defaults = EyeSettings()
        var result = self
        result.workMinutes = workMinutes.isFinite
            ? min(max(workMinutes, 1), 180) : defaults.workMinutes
        result.restSeconds = restSeconds.isFinite
            ? min(max(restSeconds, 5), 1800) : defaults.restSeconds
        result.title = Self.normalizeText(title, fallback: defaults.title, limit: 80)
        result.message = Self.normalizeText(message, fallback: defaults.message, limit: 500)
        if !["forest", "ocean", "night"].contains(theme) {
            result.theme = defaults.theme
        }
        return result
    }

    private static func normalizeText(_ text: String, fallback: String, limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(limit))
    }
}

public enum SessionPhase: Equatable {
    case working
    case resting
    case paused
}

/// A deterministic timer driven by finite, monotonically nondecreasing timestamps.
/// Settings changes affect the next phase, not the current phase's deadline.
public struct SessionEngine {
    public private(set) var phase: SessionPhase
    public private(set) var remaining: TimeInterval
    private var deadline: TimeInterval

    public init(settings: EyeSettings, now: TimeInterval) {
        let duration = settings.normalized().workMinutes * 60
        phase = .working
        remaining = duration
        deadline = now + duration
    }

    /// Advances at most one phase. Missed historical cycles are never replayed.
    public mutating func tick(now: TimeInterval, settings: EyeSettings) {
        guard phase != .paused else { return }
        remaining = max(0, deadline - now)
        guard remaining == 0 else { return }
        switch phase {
        case .working:
            startRest(now: now, settings: settings)
        case .resting:
            restartWork(now: now, settings: settings)
        case .paused:
            break
        }
    }

    /// Starts a fresh rest, including when invoked manually while paused.
    public mutating func startRest(now: TimeInterval, settings: EyeSettings) {
        begin(.resting, duration: settings.normalized().restSeconds, now: now)
    }

    public mutating func skipRest(now: TimeInterval, settings: EyeSettings) {
        guard phase == .resting, settings.allowSkip else { return }
        restartWork(now: now, settings: settings)
    }

    public mutating func togglePause(now: TimeInterval, settings: EyeSettings) {
        switch phase {
        case .working:
            // Reconcile an expired work deadline before attempting to pause.
            tick(now: now, settings: settings)
            guard phase == .working else { return }
            phase = .paused
        case .paused:
            deadline = now + remaining
            phase = .working
        case .resting:
            break
        }
    }

    public mutating func restartWork(now: TimeInterval, settings: EyeSettings) {
        begin(.working, duration: settings.normalized().workMinutes * 60, now: now)
    }

    private mutating func begin(_ phase: SessionPhase, duration: TimeInterval, now: TimeInterval) {
        self.phase = phase
        remaining = duration
        deadline = now + duration
    }
}
