import AppKit

/// Temporarily hosts the existing session view while the source tab tracks the mouse.
final class LiveSessionDragWindow {
    private let panel: NSPanel
    private let sessionView: NSView
    private let restore: () -> Void

    init(sessionView: NSView, title: String, restore: @escaping () -> Void) {
        self.sessionView = sessionView
        self.restore = restore
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: sessionView.bounds.size),
                        styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = title
        if let sourceWindow = sessionView.window {
            panel.backgroundColor = sourceWindow.backgroundColor
            panel.isOpaque = sourceWindow.isOpaque
            panel.appearance = sourceWindow.effectiveAppearance
        }
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none
    }

    deinit { hide() }

    static func topLeft(at cursor: NSPoint) -> NSPoint {
        NSPoint(x: cursor.x - 26, y: cursor.y + 12)
    }

    func follow(_ cursor: NSPoint) {
        panel.setFrameTopLeftPoint(Self.topLeft(at: cursor))
        if panel.contentView !== sessionView {
            sessionView.removeFromSuperview()
            panel.contentView = sessionView
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        panel.orderOut(nil)
        guard panel.contentView === sessionView else { return }
        panel.contentView = nil
        restore()
    }
}
