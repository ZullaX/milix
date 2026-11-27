package struct SessionDocument: Equatable {
    package var uuid: String
    package var name: String
    package var width: Int
    package var height: Int
    package var synchronizeInput: Bool
    package var root: SplitNode
    package var terminals: [String: TerminalState]

    package init(uuid: String, name: String, width: Int, height: Int, synchronizeInput: Bool,
                 root: SplitNode, terminals: [String: TerminalState]) {
        self.uuid = uuid
        self.name = name
        self.width = width
        self.height = height
        self.synchronizeInput = synchronizeInput
        self.root = root
        self.terminals = terminals
    }
}
