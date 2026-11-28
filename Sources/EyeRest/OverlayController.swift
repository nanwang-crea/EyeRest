import AppKit
import SwiftUI

/// Presentation is kept separate from the timer, so future renderers can replace it.
@MainActor
final class OverlayController {
    private let model: AppModel
    private var windows: [NSWindow] = []
    init(model: AppModel) { self.model = model }

    func show(rebuild: Bool = false) {
        if rebuild { hide() }
        guard windows.isEmpty else { return }
        for screen in NSScreen.screens {
            let window = RestWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.isOpaque = true
            window.backgroundColor = .black
            // A hosting controller sizes its window to SwiftUI's preferred size.
            // RestView contains a flexible ScrollView, whose ideal height can be zero.
            // The screen, not the SwiftUI content, must own this window's size.
            let hostingView = NSHostingView(rootView: RestView(model: model))
            hostingView.sizingOptions = []
            hostingView.frame = NSRect(origin: .zero, size: screen.frame.size)
            hostingView.autoresizingMask = [.width, .height]
            window.contentView = hostingView
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
        }
        windows.first?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
    }
    func hide() {
        windows.forEach { $0.orderOut(nil); $0.close() }
        windows.removeAll()
    }
}

private final class RestWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
