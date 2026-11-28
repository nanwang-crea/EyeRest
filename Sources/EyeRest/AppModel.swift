import AppKit
import SwiftUI
import EyeCore

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var settings: EyeSettings
    @Published private(set) var engine: SessionEngine
    @Published var notice = ""
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var sleeping = false
    var phaseChanged: (() -> Void)?
    private let defaults: UserDefaults
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loaded = defaults.data(forKey: "eye.settings.v1")
            .flatMap { try? JSONDecoder().decode(EyeSettings.self, from: $0) }
        let settings = (loaded ?? EyeSettings()).normalized()
        self.settings = settings
        self.engine = SessionEngine(settings: settings, now: Self.now)
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sleeping = true }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.sleeping = false
                // Treat system sleep as a break; preserve an explicitly paused session.
                if self.engine.phase != .paused {
                    self.engine.restartWork(now: Self.now, settings: self.settings)
                    self.phaseChanged?()
                }
            }
        })
    }

    var timeText: String {
        let seconds = Int(ceil(engine.remaining))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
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
        NSApp.terminate(nil)
    }
    private func tick() {
        guard !sleeping else { return }
        let previous = engine.phase
        engine.tick(now: Self.now, settings: settings)
        if engine.phase != previous { phaseChanged?() }
    }
    func rest() {
        guard engine.phase != .resting else { return }
        engine.startRest(now: Self.now, settings: settings)
        phaseChanged?()
    }
    func skip() {
        engine.skipRest(now: Self.now, settings: settings)
        phaseChanged?()
    }
    func pause() {
        engine.togglePause(now: Self.now, settings: settings)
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
        engine.restartWork(now: Self.now, settings: settings)
        phaseChanged?()
        notice = "已按当前设置开始新的工作周期。"
    }
}

#if !OVERLAY_SMOKE
@main
struct EyeRestApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        Settings { DashboardView(model: delegate.model) }
            .commands {
                CommandGroup(replacing: .appTermination) {
                    Button("退出目间") { delegate.model.quit() }
                        .keyboardShortcut("q")
                }
                CommandGroup(replacing: .appSettings) {
                    Button("护眼设置…") { delegate.showDashboard() }
                        .keyboardShortcut(",")
                }
            }
    }
}

#endif

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var status: NSStatusItem!
    private let popover = NSPopover()
    private var dashboard: NSWindow?
    private var overlays: OverlayController!
    private var screenObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        overlays = OverlayController(model: model)
        model.phaseChanged = { [weak self] in self?.sync() }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "EyeRest 护眼")
        status.button?.target = self
        status.button?.action = #selector(togglePopover)
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 280, height: 290)
        popover.contentViewController = NSHostingController(rootView: MenuView(model: model, openSettings: { [weak self] in self?.showDashboard() }))
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sync(rebuild: true) }
        }
        showDashboard()
    }
    @objc private func togglePopover() {
        guard let button = status.button else { return }
        if popover.isShown { popover.performClose(nil) }
        else { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
    }
    private func sync(rebuild: Bool = false) {
        if model.engine.phase == .resting {
            popover.performClose(nil)
            overlays.show(rebuild: rebuild)
        } else { overlays.hide() }
    }
    func showDashboard() {
        guard model.engine.phase != .resting else { return }
        popover.performClose(nil)
        if dashboard == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 740), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "EyeRest · 目间"
            window.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: DashboardView(model: model))
            hosting.sizingOptions = []
            hosting.autoresizingMask = [.width, .height]
            window.contentView = hosting
            window.contentMinSize = NSSize(width: 820, height: 560)
            let available = (NSScreen.main?.visibleFrame.height ?? 800) - 40
            window.setContentSize(NSSize(width: 860, height: max(560, min(740, available))))
            window.center()
            dashboard = window
        }
        dashboard?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
