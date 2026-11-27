import AppKit

protocol SessionListDragSource: AnyObject {
    var dragTabs: SessionTabBarView? { get }
}

enum SessionDragCoordinator {
    static let sessionType = NSPasteboard.PasteboardType("com.gexperts.tilix.session-uuid")

    static func reorderedIndex(from: Int, before insertion: Int, count: Int) -> Int {
        let slot = min(count, max(0, insertion))
        return min(count - 1, max(0, slot - (from < slot ? 1 : 0)))
    }

    static func tabImage(of view: NSView) -> NSImage? {
        guard !view.bounds.isEmpty, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        return image
    }
}
