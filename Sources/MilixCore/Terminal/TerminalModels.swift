import Foundation

package enum DragQuadrant {
    case top, right, bottom, left
}

package enum SyncInputEvent {
    case raw(Data)
    case paste(String)
    case reset(clear: Bool)
    case terminalNumber
}

package struct TerminalState: Equatable {
    package var uuid: String?
    package var profileID: String
    package var directory: String
    package var width: Int?
    package var height: Int?
    package var maximized: Bool
    package var overrideTitle: String?
    package var overrideCommand: String?
    package var overrideBadge: String?
    package var isReadOnly: Bool
    package var synchronizeInputOverride: Bool

    package init(
        uuid: String? = nil, profileID: String, directory: String = "",
        width: Int? = nil, height: Int? = nil, maximized: Bool = false,
        overrideTitle: String? = nil, overrideCommand: String? = nil, overrideBadge: String? = nil,
        isReadOnly: Bool = false, synchronizeInputOverride: Bool = true
    ) {
        self.uuid = uuid
        self.profileID = profileID
        self.directory = directory
        self.width = width
        self.height = height
        self.maximized = maximized
        self.overrideTitle = overrideTitle
        self.overrideCommand = overrideCommand
        self.overrideBadge = overrideBadge
        self.isReadOnly = isReadOnly
        self.synchronizeInputOverride = synchronizeInputOverride
    }
}
