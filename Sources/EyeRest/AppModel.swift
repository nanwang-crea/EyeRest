import Foundation
import Combine
import EyeCore

/// Display projection only; the engine retains its precise monotonic deadline.
@MainActor
final class CountdownState: ObservableObject {
    @Published private(set) var seconds: Int
    init(remaining: TimeInterval) { seconds = Int(ceil(remaining)) }
    var text: String { String(format: "%02d:%02d", seconds / 60, seconds % 60) }
    func update(remaining: TimeInterval) {
        let next = Int(ceil(remaining))
        if next != seconds { seconds = next }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var settings: EyeSettings
    private(set) var engine: SessionEngine
    let countdown: CountdownState
    @Published var notice = ""
    private var sleeping = false
    var phaseChanged: (() -> Void)?
    private let defaults: UserDefaults
    private let now: () -> TimeInterval
    private let terminate: () -> Void

    // Construction has no timer, workspace or application lifecycle side effects.
    init(defaults: UserDefaults = .standard,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         terminate: @escaping () -> Void) {
        self.defaults = defaults
        self.now = now
        self.terminate = terminate
        let loaded = defaults.data(forKey: "eye.settings.v1")
            .flatMap { try? JSONDecoder().decode(EyeSettings.self, from: $0) }
        let settings = (loaded ?? EyeSettings()).normalized()
        self.settings = settings
        let engine = SessionEngine(settings: settings, now: now())
        self.engine = engine
        self.countdown = CountdownState(remaining: engine.remaining)
    }

    func systemWillSleep() { sleeping = true }

    func systemDidWake() {
        sleeping = false
        // System sleep counts as a break, but explicit pause survives wake.
        guard engine.phase != .paused else { return }
        updateEngine { $0.restartWork(now: now(), settings: settings) }
        phaseChanged?()
    }

    var timeText: String { countdown.text }

    // Publish before committing a phase change, never for subsecond bookkeeping.
    // Countdown does not forward objectWillChange to the parent model.
    private func updateEngine(_ update: (inout SessionEngine) -> Void) {
        var next = engine
        update(&next)
        if next.phase != engine.phase { objectWillChange.send() }
        engine = next
        countdown.update(remaining: next.remaining)
    }
    var phaseText: String {
        switch engine.phase {
        case .working: return "距离下次休息"
        case .resting: return "正在休息"
        case .paused: return "提醒已暂停"
        }
    }
    var canQuit: Bool { engine.phase != .resting || settings.allowQuit }
    func quit() {
        guard canQuit else { return }
        terminate()
    }
    func tick() {
        guard !sleeping else { return }
        let previous = engine.phase
        updateEngine { $0.tick(now: now(), settings: settings) }
        if engine.phase != previous { phaseChanged?() }
    }
    func rest() {
        guard engine.phase != .resting else { return }
        updateEngine { $0.startRest(now: now(), settings: settings) }
        phaseChanged?()
    }
    func skip() {
        updateEngine { $0.skipRest(now: now(), settings: settings) }
        phaseChanged?()
    }
    func pause() {
        updateEngine { $0.togglePause(now: now(), settings: settings) }
        phaseChanged?()
    }
    func save(_ value: EyeSettings) {
        guard engine.phase != .resting else { return }
        settings = value.normalized()
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: "eye.settings.v1")
        }
        notice = "设置已保存；时长从下一个周期生效。"
    }
    func applyNow() {
        guard engine.phase != .resting else { return }
        updateEngine { $0.restartWork(now: now(), settings: settings) }
        phaseChanged?()
        notice = "已按当前设置开始新的工作周期。"
    }
}
