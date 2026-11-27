import AppKit
import MilixCore

final class SessionLayoutView: NSView {
    override var isFlipped: Bool { true }
    private var tree: SplitNode?
    private var panes: [String: NSView] = [:]
    private var handles: [[SplitSide]: SessionSplitHandleView] = [:]
    private var dividerBounds: [[SplitSide]: NSRect] = [:]
    private(set) var paneFrames: [String: NSRect] = [:]
    var onRatioChange: (([SplitSide], Double) -> Void)?
    var handleWidth: CGFloat = 5 { didSet { needsLayout = true } }

    func display(_ tree: SplitNode?, views: [String: NSView]) {
        self.tree = tree
        let visible = Set(tree?.terminalUUIDs ?? [])
        for (id, pane) in panes where !visible.contains(id) { pane.removeFromSuperview() }
        panes = views.filter { visible.contains($0.key) }
        for pane in panes.values where pane.superview !== self { addSubview(pane) }
        var active: Set<[SplitSide]> = []
        if let tree { installHandles(tree, at: [], active: &active) }
        for path in Array(handles.keys) where !active.contains(path) { handles.removeValue(forKey: path)?.removeFromSuperview() }
        needsLayout = true
    }

    func updateRatios(_ tree: SplitNode) {
        self.tree = tree
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    func dividerLength(at path: [SplitSide], axis: SplitOrientation) -> CGFloat {
        guard let rect = dividerBounds[path] else { return 0 }
        return max(0, length(rect, axis: axis) - handleWidth)
    }

    override func layout() {
        super.layout()
        paneFrames.removeAll(keepingCapacity: true)
        dividerBounds.removeAll(keepingCapacity: true)
        if let tree { layout(tree, inside: bounds, at: []) }
    }

    private func installHandles(_ node: SplitNode, at path: [SplitSide], active: inout Set<[SplitSide]>) {
        guard case let .branch(axis, _, first, second) = node else { return }
        active.insert(path)
        if handles[path]?.orientation != axis {
            handles[path]?.removeFromSuperview()
            let handle = SessionSplitHandleView(orientation: axis)
            handle.onDrag = { [weak self] windowPoint in
                guard let self, let region = dividerBounds[path] else { return }
                let point = convert(windowPoint, from: nil)
                let offset = axis == .horizontal ? point.x - region.minX : point.y - region.minY
                let span = dividerLength(at: path, axis: axis)
                if span > 0 { onRatioChange?(path, Double(offset / span)) }
            }
            handles[path] = handle
            addSubview(handle)
        }
        installHandles(first, at: path + [.before], active: &active)
        installHandles(second, at: path + [.after], active: &active)
    }

    private func layout(_ node: SplitNode, inside region: NSRect, at path: [SplitSide]) {
        switch node {
        case let .leaf(id):
            paneFrames[id] = region
            panes[id]?.frame = region
        case let .branch(axis, ratio, first, second):
            dividerBounds[path] = region
            let span = length(region, axis: axis)
            let divider = min(span, handleWidth)
            let firstLength = ((span - divider) * SplitNode.clampedRatio(ratio)).rounded(.down)
            let secondLength = span - divider - firstLength
            let cut = axis == .horizontal ? CGRectEdge.minXEdge : .minYEdge
            let pieces = region.divided(atDistance: firstLength, from: cut)
            let dividerPieces = pieces.remainder.divided(atDistance: divider, from: cut)
            var remaining = dividerPieces.remainder
            if axis == .horizontal { remaining.size.width = secondLength } else { remaining.size.height = secondLength }
            handles[path]?.frame = dividerPieces.slice
            layout(first, inside: pieces.slice, at: path + [.before])
            layout(second, inside: remaining, at: path + [.after])
        }
    }

    private func length(_ rect: NSRect, axis: SplitOrientation) -> CGFloat {
        axis == .horizontal ? rect.width : rect.height
    }
}
