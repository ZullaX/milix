import AppKit
import Carbon

final class GlobalHotKey {
    private static let signature: OSType = 0x544C5851 // TLXQ
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private let callback: () -> Void

    init(callback: @escaping () -> Void) { self.callback = callback }

    deinit { unregister() }

    func register(_ value: String) throws {
        unregister()
        if value.isEmpty || value.localizedCaseInsensitiveCompare("disabled") == .orderedSame { return }
        guard let shortcut = GTKAccelerator(value), let keyCode = Self.keyCode(shortcut.key) else {
            throw Failure.unsupported
        }
        let flags: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey),
                                                     (.shift, shiftKey), (.command, cmdKey)]
        let modifiers = flags.reduce(UInt32(0)) { $0 | (shortcut.modifiers.contains($1.0) ? UInt32($1.1) : 0) }
        guard modifiers != 0 || shortcut.key.unicodeScalars.first.map({ (0xF704...0xF717).contains($0.value) }) == true else {
            throw Failure.unsupported
        }
        let target = GetApplicationEventTarget()
        var specification = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(target, { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var identity = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identity)
            guard status == noErr, identity.signature == GlobalHotKey.signature, identity.id == 1 else {
                return OSStatus(eventNotHandledErr)
            }
            let owner = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { [weak owner] in owner?.callback() }
            return noErr
        }, 1, &specification, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { throw Failure.unavailable(status) }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let result = RegisterEventHotKey(keyCode, modifiers, id, target, 0, &registration)
        if result != noErr {
            unregister()
            throw Failure.unavailable(result)
        }
    }

    private func unregister() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private static func keyCode(_ character: String) -> UInt32? {
        let ansi: [String: Int] = [
            "`": kVK_ANSI_Grave, "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D,
            "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I,
            "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N,
            "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S,
            "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
            "y": kVK_ANSI_Y, "z": kVK_ANSI_Z, "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2,
            "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7,
            "8": kVK_ANSI_8, "9": kVK_ANSI_9, " ": kVK_Space, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal,
            "\\": kVK_ANSI_Backslash, "/": kVK_ANSI_Slash, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
            ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote
        ]
        if let value = ansi[character] { return UInt32(value) }
        let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                         kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        if let scalar = character.unicodeScalars.first, (0xF704...0xF717).contains(scalar.value) {
            return UInt32(functions[Int(scalar.value - 0xF704)])
        }
        return nil
    }

    enum Failure: LocalizedError {
        case unsupported, unavailable(OSStatus)
        var errorDescription: String? {
            switch self {
            case .unsupported: return "Choose an ANSI letter, digit, or punctuation key with a modifier, or a function key."
            case let .unavailable(status): return "The system could not register this global shortcut (\(status)). Choose another combination."
            }
        }
    }
}
