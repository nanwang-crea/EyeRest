import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    private let workspaceCenter: NotificationCenter
    private let screenCenter: NotificationCenter
    private lazy var runtime = RuntimeDriver(model: model, center: workspaceCenter)

    override convenience init() {
        self.init(model: AppModel(terminate: { NSApp.terminate(nil) }))
    }

    init(model: AppModel,
         workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
         screenCenter: NotificationCenter = .default) {
        self.model = model
        self.workspaceCenter = workspaceCenter
        self.screenCenter = screenCenter
        super.init()
    }
    private var status: NSStatusItem!
    private let popover = NSPopover()
    private var dashboard: NSWindow?
    private var overlays: OverlayController!
    private var screenObserver: NSObjectProtocol?
    private var lifecycleGeneration = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        lifecycleGeneration += 1
        let generation = lifecycleGeneration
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
        screenObserver = screenCenter.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.lifecycleGeneration == generation else { return }
                self.sync(rebuild: true)
            }
        }
        runtime.start()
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
    func applicationWillTerminate(_ notification: Notification) {
        lifecycleGeneration += 1 // Invalidate screen deliveries already queued on MainActor.
        runtime.stop()
        if let screenObserver { screenCenter.removeObserver(screenObserver) }
        screenObserver = nil
        model.phaseChanged = nil
        overlays?.hide()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
