package enum SplitOrientation: Int, Codable {
    case horizontal = 0 // GTK horizontal places children left and right.
    case vertical = 1
}

package enum SplitSide: Hashable { case before, after }

package indirect enum SplitNode: Equatable {
    case leaf(terminalUUID: String)
    case branch(orientation: SplitOrientation, ratio: Double, first: SplitNode, second: SplitNode)

    package var terminalUUIDs: [String] {
        switch self {
        case let .leaf(id): return [id]
        case let .branch(_, _, first, second): return first.terminalUUIDs + second.terminalUUIDs
        }
    }

    package func splitting(_ id: String, with newID: String, orientation: SplitOrientation, side: SplitSide) -> SplitNode {
        guard id != newID, !terminalUUIDs.contains(newID) else { return self }
        return replacing(id) { leaf in
            let new = SplitNode.leaf(terminalUUID: newID)
            return .branch(orientation: orientation, ratio: 0.5,
                           first: side == .before ? new : leaf, second: side == .before ? leaf : new)
        }
    }

    package func removing(_ id: String) -> SplitNode? {
        switch self {
        case let .leaf(current): return current == id ? nil : self
        case let .branch(axis, ratio, first, second):
            guard let remainingFirst = first.removing(id) else { return second }
            guard let remainingSecond = second.removing(id) else { return first }
            return .branch(orientation: axis, ratio: ratio, first: remainingFirst, second: remainingSecond)
        }
    }

    package func withRatio(_ ratio: Double, at path: [SplitSide]) -> SplitNode {
        guard case let .branch(axis, previous, first, second) = self else { return self }
        guard let side = path.first else {
            return .branch(orientation: axis, ratio: Self.clampedRatio(ratio), first: first, second: second)
        }
        let tail = Array(path.dropFirst())
        return .branch(orientation: axis, ratio: previous,
                       first: side == .before ? first.withRatio(ratio, at: tail) : first,
                       second: side == .after ? second.withRatio(ratio, at: tail) : second)
    }

    package func divider(for id: String, orientation: SplitOrientation, side: SplitSide)
        -> (path: [SplitSide], ratio: Double)? {
        guard case let .branch(axis, ratio, first, second) = self else { return nil }
        let isFirst = first.terminalUUIDs.contains(id)
        guard isFirst || second.terminalUUIDs.contains(id) else { return nil }
        let child = isFirst ? first : second
        if let nested = child.divider(for: id, orientation: orientation, side: side) {
            return ([isFirst ? .before : .after] + nested.path, nested.ratio)
        }
        return axis == orientation && isFirst == (side == .after) ? ([], ratio) : nil
    }

    package static func clampedRatio(_ value: Double) -> Double {
        value.isFinite ? min(0.95, max(0.05, value)) : 0.5
    }

    private func replacing(_ id: String, with transform: (SplitNode) -> SplitNode) -> SplitNode {
        switch self {
        case let .leaf(current): return current == id ? transform(self) : self
        case let .branch(axis, ratio, first, second):
            return .branch(orientation: axis, ratio: ratio,
                           first: first.replacing(id, with: transform), second: second.replacing(id, with: transform))
        }
    }
}
