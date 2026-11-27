import AppKit
import MilixCore

final class SessionSplitHandleView: NSView {
    let orientation: SplitOrientation
    var onDrag: ((NSPoint) -> Void)?
    private var grabOffset: CGFloat = 0

    init(orientation: SplitOrientation) {
        self.orientation = orientation
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityLabel("Split divider")
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        let line = orientation == .horizontal
            ? NSRect(x: bounds.midX.rounded(.down), y: 0, width: 1, height: bounds.height)
            : NSRect(x: 0, y: bounds.midY.rounded(.down), width: bounds.width, height: 1)
        line.fill()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: orientation == .horizontal ? .resizeLeftRight : .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        grabOffset = orientation == .horizontal ? point.x : bounds.height - point.y
    }

    override func mouseDragged(with event: NSEvent) {
        var point = event.locationInWindow
        if orientation == .horizontal { point.x -= grabOffset } else { point.y += grabOffset }
        onDrag?(point)
    }
}
