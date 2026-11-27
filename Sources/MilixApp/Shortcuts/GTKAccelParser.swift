import AppKit

struct GTKAccelerator: Hashable {
    let key: String
    let modifiers: NSEvent.ModifierFlags

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.key == rhs.key && lhs.modifiers == rhs.modifiers }
    func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(modifiers.rawValue)
    }

    private static let relevant: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    init?(event: NSEvent) {
        guard event.type == .keyDown, let characters = event.charactersIgnoringModifiers, !characters.isEmpty else { return nil }
        key = characters == "\u{19}" ? "\t" : characters.lowercased()
        modifiers = event.modifierFlags.intersection(Self.relevant)
    }

    init?(_ source: String) {
        var rest = source.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        var flags: NSEvent.ModifierFlags = []
        while rest.first == "<" {
            guard let end = rest.firstIndex(of: ">") else { return nil }
            switch rest[rest.index(after: rest.startIndex)..<end].lowercased() {
            case "primary", "super", "meta": flags.insert(.command)
            case "ctrl", "control": flags.insert(.control)
            case "shift": flags.insert(.shift)
            case "alt", "mod1": flags.insert(.option)
            default: return nil
            }
            rest = rest[rest.index(after: end)...]
        }
        let name = rest.lowercased()
        if name == "iso_left_tab" { flags.insert(.shift) }
        if let value = Self.special[name] { key = value }
        else if name.first == "f", let number = Int(name.dropFirst()), (1...35).contains(number),
                let scalar = UnicodeScalar(0xF703 + number) { key = String(scalar) }
        else if name.count == 1 { key = name }
        else { return nil }
        if ["+", "_"].contains(key) { flags.remove(.shift) }
        modifiers = flags
    }

    private static let special: [String: String] = [
            "tab": "\t", "iso_left_tab": "\t", "return": "\r", "escape": "\u{1B}",
            "backspace": "\u{7F}", "space": " ", "grave": "`", "plus": "+", "minus": "-", "equal": "=",
            "left": "\u{F702}", "right": "\u{F703}", "up": "\u{F700}", "down": "\u{F701}",
            "home": "\u{F729}", "end": "\u{F72B}", "page_up": "\u{F72C}", "page_down": "\u{F72D}",
            "insert": "\u{F727}", "delete": "\u{F728}", "kp_add": "+", "kp_subtract": "-"
        ]
    var gtkString: String {
        let shortcut = unshiftedSymbol
        let tags: [(NSEvent.ModifierFlags, String)] = [
            (.command, "<Primary>"), (.control, "<Ctrl>"), (.option, "<Alt>"), (.shift, "<Shift>")
        ]
        let prefix = tags.compactMap { shortcut.modifiers.contains($0.0) ? $0.1 : nil }.joined()
        let aliases: [String: String] = ["\t": "Tab", "\r": "Return", "\u{7F}": "BackSpace",
            "\u{1B}": "Escape", "\u{F727}": "Insert", "\u{F728}": "Delete",
            "\u{F700}": "Up", "\u{F701}": "Down", "\u{F702}": "Left", "\u{F703}": "Right",
            "\u{F72C}": "Page_Up", "\u{F72D}": "Page_Down", "\u{F729}": "Home", "\u{F72B}": "End",
            " ": "space", "`": "grave", "+": "plus", "-": "minus", "=": "equal"]
        if let name = aliases[shortcut.key] { return prefix + name }
        if let scalar = shortcut.key.unicodeScalars.first, (0xF704...0xF726).contains(scalar.value) {
            return prefix + "F" + String(scalar.value - 0xF703)
        }
        return prefix + shortcut.key
    }

    var isReserved: Bool {
        guard modifiers == .command else { return false }
        return ["q", "w", "h", "m", ",", "c", "v", "a", "n", "t"].contains(key)
    }

    var unshiftedSymbol: Self {
        guard ["+", "_"].contains(key), modifiers.contains(.shift) else { return self }
        return Self(key: key, modifiers: modifiers.subtracting(.shift))
    }

    private init(key: String, modifiers: NSEvent.ModifierFlags) {
        self.key = key
        self.modifiers = modifiers
    }
}
