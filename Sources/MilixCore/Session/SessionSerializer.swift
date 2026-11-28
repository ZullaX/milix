import Foundation

package enum SessionSerializer {
    package static func encode(_ document: SessionDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }

    fileprivate static let floatingPositionsKey = CodingUserInfoKey(rawValue: "TilixFloatingPositions")!

    package static func decode(_ data: Data) throws -> SessionDocument {
        let decoder = JSONDecoder()
        // JSONDecoder coerces both 1 and 1.0 to Double. Tilix uses their
        // original JSON types to distinguish percents from fractions.
        if let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var floatingPositions: Set<[String]> = []
            recordFloatingPositions(in: root["child"], path: ["child"], positions: &floatingPositions)
            decoder.userInfo[floatingPositionsKey] = floatingPositions
        }
        return try decoder.decode(SessionDocument.self, from: data)
    }

    private static func recordFloatingPositions(in value: Any?, path: [String], positions: inout Set<[String]>) {
        guard let node = value as? [String: Any], node["type"] as? String == "Paned" else { return }
        if let position = node["position"] as? NSNumber, ["d", "f"].contains(String(cString: position.objCType)) {
            positions.insert(path)
        }
        for child in ["child1", "child2"] {
            recordFloatingPositions(in: node[child], path: path + [child], positions: &positions)
        }
    }
}

extension SessionDocument: Codable {
    private enum Key: String, CodingKey {
        case version, type, uuid, name, width, height, child, child1, child2, orientation, position, ratio
        case synchronizeInput = "synchronizedInput"
    }

    package init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        guard try values.decode(String.self, forKey: .type) == "Session" else {
            throw DecodingError.dataCorruptedError(forKey: .type, in: values, debugDescription: "Expected a Session")
        }
        var terminals: [String: TerminalState] = [:]
        let root = try Self.readNode(values.superDecoder(forKey: .child), fractions: (1, 1), terminals: &terminals)
        self.init(uuid: try values.decodeIfPresent(String.self, forKey: .uuid) ?? UUID().uuidString,
                  name: try values.decode(String.self, forKey: .name),
                  width: try values.decode(Int.self, forKey: .width),
                  height: try values.decode(Int.self, forKey: .height),
                  synchronizeInput: try values.decodeIfPresent(Bool.self, forKey: .synchronizeInput) ?? false,
                  root: root, terminals: terminals)
    }

    package func encode(to encoder: Encoder) throws {
        let ids = root.terminalUUIDs
        guard ids.count == Set(ids).count, Set(ids) == Set(terminals.keys) else {
            throw EncodingError.invalidValue(root, .init(codingPath: encoder.codingPath,
                                                         debugDescription: "Terminal IDs do not match the split tree"))
        }
        var values = encoder.container(keyedBy: Key.self)
        try values.encode("1.0", forKey: .version)
        try values.encode("Session", forKey: .type)
        try values.encode(uuid, forKey: .uuid)
        try values.encode(name, forKey: .name)
        try values.encode(width, forKey: .width)
        try values.encode(height, forKey: .height)
        try values.encode(synchronizeInput, forKey: .synchronizeInput)
        try write(root, to: values.superEncoder(forKey: .child), fractions: (1, 1))
    }

    private static func readNode(_ decoder: Decoder, fractions: (width: Double, height: Double), terminals: inout [String: TerminalState]) throws -> SplitNode {
        let values = try decoder.container(keyedBy: Key.self)
        switch try values.decode(String.self, forKey: .type) {
        case "Terminal":
            var terminal = try TerminalState(from: decoder)
            let id = terminal.uuid.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
            guard terminals[id] == nil else {
                throw DecodingError.dataCorruptedError(forKey: .uuid, in: values, debugDescription: "Duplicate terminal UUID")
            }
            terminal.uuid = id
            terminals[id] = terminal
            return .leaf(terminalUUID: id)
        case "Paned":
            let axis = try values.decode(SplitOrientation.self, forKey: .orientation)
            let directRatio = try values.decodeIfPresent(Double.self, forKey: .ratio)
            let position = try values.decodeIfPresent(Double.self, forKey: .position)
            let span = axis == .horizontal ? fractions.width : fractions.height
            let floatingPositions = decoder.userInfo[SessionSerializer.floatingPositionsKey] as? Set<[String]>
            let fractionalPosition = floatingPositions?.contains(decoder.codingPath.map(\.stringValue))
            let legacyRatio = position.map { value in
                let fractional = fractionalPosition ?? (value.rounded() != value)
                return (fractional ? value : value / 100) / span
            }
            let ratio = SplitNode.clampedRatio(directRatio ?? legacyRatio ?? 0.5)
            let children = childFractions(axis: axis, ratio: ratio, fractions: fractions)
            let first = try readNode(values.superDecoder(forKey: .child1), fractions: children.first, terminals: &terminals)
            let second = try readNode(values.superDecoder(forKey: .child2), fractions: children.second, terminals: &terminals)
            return .branch(orientation: axis, ratio: ratio, first: first, second: second)
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: values, debugDescription: "Unknown split node")
        }
    }

    private func write(_ node: SplitNode, to encoder: Encoder, fractions: (width: Double, height: Double)) throws {
        switch node {
        case let .leaf(id):
            guard var terminal = terminals[id] else {
                throw EncodingError.invalidValue(id, .init(codingPath: encoder.codingPath, debugDescription: "Missing terminal"))
            }
            terminal.uuid = id
            try terminal.encode(to: encoder)
        case let .branch(axis, rawRatio, first, second):
            let ratio = SplitNode.clampedRatio(rawRatio)
            var values = encoder.container(keyedBy: Key.self)
            try values.encode("Paned", forKey: .type)
            try values.encode(axis, forKey: .orientation)
            try values.encode(ratio, forKey: .ratio)
            let span = axis == .horizontal ? fractions.width : fractions.height
            try values.encode(Int(span * ratio * 100), forKey: .position)
            let children = Self.childFractions(axis: axis, ratio: ratio, fractions: fractions)
            try write(first, to: values.superEncoder(forKey: .child1), fractions: children.first)
            try write(second, to: values.superEncoder(forKey: .child2), fractions: children.second)
        }
    }
    private static func childFractions(axis: SplitOrientation, ratio: Double, fractions: (width: Double, height: Double))
        -> (first: (Double, Double), second: (Double, Double)) {
        let (width, height) = fractions
        if axis == .horizontal { return ((width * ratio, height), (width * (1 - ratio), height)) }
        return ((width, height * ratio), (width, height * (1 - ratio)))
    }
}
