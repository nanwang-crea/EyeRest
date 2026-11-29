import AppKit

/// Owns external event sources only; policy remains in AppModel/EyeCore.
@MainActor
final class RuntimeDriver {
    private weak var model: AppModel?
    private let center: NotificationCenter
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var generation = 0

    init(model: AppModel, center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.model = model
        self.center = center
    }

    func start() {
        guard timer == nil else { return }
        generation += 1
        let token = generation
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.model?.tick()
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.model?.systemWillSleep()
            }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.model?.systemDidWake()
            }
        })
    }

    func stop() {
        generation += 1 // Also invalidates already queued main-actor deliveries.
        timer?.invalidate()
        timer = nil
        observers.forEach { center.removeObserver($0) }
        observers.removeAll()
    }

    deinit {
        timer?.invalidate()
        observers.forEach { center.removeObserver($0) }
    }
}
