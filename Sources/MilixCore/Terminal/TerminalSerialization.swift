extension TerminalState: Codable {
    private enum CodingKeys: String, CodingKey {
        case type, uuid, directory, width, height, maximized, overrideCommand
        case profileID = "profile"
        case overrideTitle = "title"
        case overrideBadge = "badge"
        case isReadOnly = "readOnly"
        case synchronizeInputOverride = "synchronizedInput"
    }

    package init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let type = try values.decodeIfPresent(String.self, forKey: .type), type != "Terminal" {
            throw DecodingError.dataCorruptedError(forKey: .type, in: values, debugDescription: "Expected a Terminal node")
        }
        self.init(
            uuid: try values.decodeIfPresent(String.self, forKey: .uuid),
            profileID: ProfileStore.portableProfileID(try values.decode(String.self, forKey: .profileID)),
            directory: try values.decode(String.self, forKey: .directory),
            width: try values.decodeIfPresent(Int.self, forKey: .width),
            height: try values.decodeIfPresent(Int.self, forKey: .height),
            maximized: try values.decodeIfPresent(Bool.self, forKey: .maximized) ?? false,
            overrideTitle: try values.decodeIfPresent(String.self, forKey: .overrideTitle),
            overrideCommand: try values.decodeIfPresent(String.self, forKey: .overrideCommand),
            overrideBadge: try values.decodeIfPresent(String.self, forKey: .overrideBadge),
            isReadOnly: try values.decodeIfPresent(Bool.self, forKey: .isReadOnly) ?? false,
            synchronizeInputOverride: try values.decodeIfPresent(Bool.self, forKey: .synchronizeInputOverride) ?? true
        )
    }

    package func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode("Terminal", forKey: .type)
        try values.encode(ProfileStore.portableProfileID(profileID), forKey: .profileID)
        try values.encode(directory, forKey: .directory)
        try values.encodeIfPresent(uuid, forKey: .uuid)
        try values.encodeIfPresent(width, forKey: .width)
        try values.encodeIfPresent(height, forKey: .height)
        if maximized { try values.encode(true, forKey: .maximized) }
        if let overrideTitle, !overrideTitle.isEmpty { try values.encode(overrideTitle, forKey: .overrideTitle) }
        if let overrideCommand, !overrideCommand.isEmpty { try values.encode(overrideCommand, forKey: .overrideCommand) }
        if let overrideBadge, !overrideBadge.isEmpty { try values.encode(overrideBadge, forKey: .overrideBadge) }
        try values.encode(isReadOnly, forKey: .isReadOnly)
        try values.encode(synchronizeInputOverride, forKey: .synchronizeInputOverride)
    }
}
