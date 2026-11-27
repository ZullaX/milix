package struct BadgeRendererModel {
    package let text: String
    package let position: Quadrant
    package let color: TerminalColor?
    package let fontFamily: String?
    package let fontSize: Double

    package init(text: String, profile: Profile) {
        self.text = text
        position = profile.badgePosition
        color = TerminalColor(hex: profile.badgeColorSet ? profile.badgeColor : profile.foregroundColor)
        let parts = profile.badgeFont.split(separator: " ")
        let size = parts.last.flatMap { Double($0) }.flatMap { (1...200).contains($0) ? $0 : nil }
        fontFamily = profile.badgeUseSystemFont ? nil : (size == nil ? parts[...] : parts.dropLast()).joined(separator: " ")
        fontSize = profile.badgeUseSystemFont ? 13 : size ?? 12
    }
}
