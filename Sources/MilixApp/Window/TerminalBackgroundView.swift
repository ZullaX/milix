import AppKit
import MilixCore

final class TerminalBackgroundView: NSView {
    private var image: CGImage?
    private var path: String?
    private var mode: BackgroundImageMode = .scale
    private var interpolation: CGInterpolationQuality = .medium

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func display(path: String, mode: BackgroundImageMode, scale: BackgroundImageScale) {
        if self.path != path {
            self.path = path
            let expanded = (path as NSString).expandingTildeInPath
            image = path.isEmpty ? nil : NSImage(contentsOfFile: expanded)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        self.mode = mode
        switch scale {
        case .nearest: interpolation = .none
        case .fast: interpolation = .low
        case .good, .bilinear: interpolation = .medium
        case .best: interpolation = .high
        }
        isHidden = image == nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, let context = NSGraphicsContext.current?.cgContext, !bounds.isEmpty else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: dirtyRect.intersection(bounds))
        context.interpolationQuality = interpolation
        let imageSize = NSSize(width: image.width, height: image.height)
        let size: NSSize
        switch mode {
        case .tile:
            let tile = NSRect(x: bounds.minX, y: bounds.maxY - imageSize.height,
                              width: imageSize.width, height: imageSize.height)
            context.draw(image, in: tile, byTiling: true)
            return
        case .stretch:
            size = bounds.size
        case .center:
            size = imageSize
        case .scale:
            let ratio = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
            size = NSSize(width: ratio * imageSize.width, height: ratio * imageSize.height)
        }
        context.draw(image, in: NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                                       width: size.width, height: size.height))
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { needsDisplay = true }
        super.setFrameSize(newSize)
    }
}
