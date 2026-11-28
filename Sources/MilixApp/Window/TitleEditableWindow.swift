import AppKit

final class TitleEditableWindow: NSWindow {
    var requiresControlForTitleEdit: () -> Bool = { false }
    var onEditTitle: (() -> Void)?

    private var titlePress: NSPoint?
    private var pendingTitleEdit: DispatchWorkItem?

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            pendingTitleEdit?.cancel()
            titlePress = event.clickCount == 1 && canEditTitle(at: event.locationInWindow, modifiers: event.modifierFlags)
                ? event.locationInWindow : nil
        case .rightMouseDown where event.modifierFlags.contains(.control) && canEditTitle(at: event.locationInWindow, modifiers: event.modifierFlags):
            pendingTitleEdit?.cancel()
            titlePress = nil
            onEditTitle?()
            return
        case .leftMouseDragged:
            titlePress = nil
        case .leftMouseUp:
            if titlePress != nil, canEditTitle(at: event.locationInWindow, modifiers: event.modifierFlags) {
                let edit = DispatchWorkItem { [weak self] in self?.onEditTitle?() }
                pendingTitleEdit = edit
                DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: edit)
            }
            titlePress = nil
        default:
            break
        }
        super.sendEvent(event)
    }

    func canEditTitle(at point: NSPoint, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard styleMask.contains(.titled), !styleMask.contains(.fullScreen), titleVisibility == .visible,
              attachedSheet == nil, !title.isEmpty, let contentView,
              !requiresControlForTitleEdit() || modifiers.contains(.control) else { return false }
        let edge = contentView.convert(contentView.bounds, to: nil).maxY
        let controls = standardWindowButton(.zoomButton).map { $0.convert($0.bounds, to: nil).maxX } ?? 0
        return point.y >= edge && point.y <= frame.height && point.x > controls + 8 && point.x < frame.width
    }
}
