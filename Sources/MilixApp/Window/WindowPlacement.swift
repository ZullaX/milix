import AppKit

extension NSWindow {
    /// Preserve a saved or cascaded frame when it already fits the requested screen.
    func keepOnScreen(_ screen: NSScreen) {
        let area = screen.visibleFrame
        guard !area.isEmpty, !area.contains(frame) else { return }
        let size = NSSize(width: min(frame.width, area.width), height: min(frame.height, area.height))
        setFrame(NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                        width: size.width, height: size.height), display: false)
    }
    func placeNearDrop(_ point: NSPoint, preferredScreen: NSScreen?) {
        guard let screen = preferredScreen ?? NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        var next = frame
        next.size.width = min(next.width, area.width)
        next.size.height = min(next.height, area.height)
        next.origin.x = min(max(point.x, area.minX), area.maxX - next.width)
        next.origin.y = min(max(point.y - next.height, area.minY), area.maxY - next.height)
        setFrame(next, display: false)
    }
}
