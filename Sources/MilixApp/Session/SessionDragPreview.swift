import AppKit
import QuartzCore

final class SessionDragPreview {
    private let panel: NSPanel

    init?(content: NSView, title: String) {
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        guard let snapshot = SessionDragCoordinator.tabImage(of: content) else { return nil }
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: content.bounds.size),
                        styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = title
        panel.level = .popUpMenu
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.alphaValue = 0.9
        let image = NSImageView(image: snapshot)
        image.imageScaling = .scaleAxesIndependently
        panel.contentView = image
        panel.setContentSize(content.bounds.size)
    }

    var frame: NSRect { panel.frame }
    var isVisible: Bool { panel.isVisible }

    deinit { panel.orderOut(nil) }

    func follow(_ cursor: NSPoint) {
        panel.setFrameTopLeftPoint(NSPoint(x: cursor.x - 26, y: cursor.y + 12))
        if !panel.isVisible {
            panel.orderFrontRegardless()
            panel.displayIfNeeded()
            CATransaction.flush()
        }
    }

    func hide() { panel.orderOut(nil) }
}
