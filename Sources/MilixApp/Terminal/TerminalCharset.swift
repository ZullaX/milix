import Darwin

/// Bridges a terminal wire encoding to the UTF-8 consumed by SwiftTerm.
final class TerminalCharset {
    static let utf8 = "UTF-8"
    private static let candidates = [
        "ISO-8859-1", "ISO-8859-2", "ISO-8859-3", "ISO-8859-4", "ISO-8859-5", "ISO-8859-6",
        "ISO-8859-7", "ISO-8859-8", "ISO-8859-8-I", "ISO-8859-9", "ISO-8859-10", "ISO-8859-13",
        "ISO-8859-14", "ISO-8859-15", "ISO-8859-16", "ARMSCII-8", "BIG5", "BIG5-HKSCS", "CP866",
        "EUC-JP", "EUC-KR", "EUC-TW", "GB18030", "GB2312", "GBK", "GEORGIAN-PS", "IBM850", "IBM852",
        "IBM855", "IBM857", "IBM862", "IBM864", "ISO-2022-JP", "ISO-2022-KR", "ISO-IR-111", "KOI8-R", "KOI8-U", "MAC_ARABIC",
        "MAC_CE", "MAC_CROATIAN", "MAC-CYRILLIC", "MAC_DEVANAGARI", "MAC_FARSI", "MAC_GREEK",
        "MAC_GUJARATI", "MAC_GURMUKHI", "MAC_HEBREW", "MAC_ICELANDIC", "MAC_ROMAN",
        "MAC_ROMANIAN", "MAC_TURKISH", "MAC_UKRAINIAN", "SHIFT_JIS", "TCVN", "TIS-620", "UHC", "VISCII", "WINDOWS-1250", "WINDOWS-1251",
        "WINDOWS-1252", "WINDOWS-1253", "WINDOWS-1254", "WINDOWS-1255", "WINDOWS-1256", "WINDOWS-1257",
        "WINDOWS-1258"
    ]

    // Keep profile and menu names compatible with Tilix. Darwin exposes some of these under aliases.
    private static let wireNames = [
        "ISO-8859-8-I": "ISO-8859-8",
        "MAC_ARABIC": "MACARABIC",
        "MAC_CE": "MACCENTRALEUROPE",
        "MAC_CROATIAN": "MACCROATIAN",
        "MAC_DEVANAGARI": "MACDEVANAGARI",
        "MAC_FARSI": "MACFARSI",
        "MAC_GREEK": "CP10006",
        "MAC_GUJARATI": "MACGUJARATI",
        "MAC_GURMUKHI": "MACGURMUKHI",
        "MAC_HEBREW": "MACHEBREW",
        "MAC_ICELANDIC": "CP10079",
        "MAC_ROMAN": "CP10000",
        "MAC_ROMANIAN": "MACROMANIAN",
        "MAC_TURKISH": "CP10081",
        "MAC_UKRAINIAN": "MACUKRAINIAN",
        "SHIFT_JIS": "CP932"
    ]

    private static let tcvnLetters: Set<UInt8> = [1, 2, 4, 5, 6, 17, 18, 19, 20, 21, 22, 23]

    static let supported = [utf8] + candidates.filter {
        guard let charset = TerminalCharset($0) else { return false }
        let ascii = Array(UInt8(0)...127)
        // VISCII uses six C0 slots that SwiftTerm does not interpret on output.
        let visciiLetters: Set<UInt8> = [2, 5, 6, 20, 25, 30]
        let letterSlots: Set<UInt8>
        switch $0 {
        case "IBM864": letterSlots = [37] // Arabic percent sign in text.
        case "VISCII": letterSlots = visciiLetters
        case "TCVN": letterSlots = tcvnLetters
        case "ISO-2022-JP", "ISO-2022-KR": letterSlots = [14, 15, 27]
        default: letterSlots = []
        }
        let outputProbe = ascii.filter { !letterSlots.contains($0) }
        return charset.decode(outputProbe[...]) == outputProbe && charset.encode(ascii[...]) == ascii
    }

    private let decoder: iconv_t
    private let encoder: iconv_t
    private enum EscapeState {
        case text, escape, csi, controlString, stringEscape
    }
    private let iso2022Designations: Set<[UInt8]>
    private var escapeState = EscapeState.text
    private var pendingEscape: [UInt8] = []
    private let preservesTerminalEscapes: Bool
    private let isISO2022KR: Bool
    private let isTCVN: Bool
    private let passesThroughDelete: Bool
    private let usesArmenianPunctuationAliases: Bool
    private var tail: [UInt8] = []

    init?(_ name: String) {
        let wireName = Self.wireNames[name] ?? name
        guard let decoder = Self.open(to: Self.utf8, from: wireName) else { return nil }
        let isISO2022KR = name == "ISO-2022-KR"
        // Some macOS releases decode ISO-2022-KR but cannot encode Korean with it.
        guard let encoder = Self.open(to: isISO2022KR ? "EUC-KR" : wireName, from: Self.utf8) else {
            iconv_close(decoder)
            return nil
        }
        self.decoder = decoder
        self.encoder = encoder
        self.isISO2022KR = isISO2022KR
        switch name {
        case "ISO-2022-JP":
            iso2022Designations = Set(["$@", "$B", "(B", "(J", "(I"].map { [27] + Array($0.utf8) })
        case "ISO-2022-KR":
            iso2022Designations = [[27, 36, 41, 67]]
        default:
            iso2022Designations = []
        }
        preservesTerminalEscapes = !iso2022Designations.isEmpty || name == "IBM864"
        isTCVN = name == "TCVN"
        passesThroughDelete = ["MAC-CYRILLIC", "MAC_CROATIAN", "MAC_UKRAINIAN"].contains(name)
        usesArmenianPunctuationAliases = name == "ARMSCII-8"
    }

    private static func open(to: String, from: String) -> iconv_t? {
        guard let handle = iconv_open(to, from), Int(bitPattern: handle) != -1 else { return nil }
        return handle
    }

    deinit {
        iconv_close(decoder)
        iconv_close(encoder)
    }

    func decode(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
        if isTCVN { return convertTCVN(bytes, decoding: true) }
        if preservesTerminalEscapes { return decodeWithTerminalEscapes(bytes) }
        return decodeText(Array(bytes))
    }

    private func decodeText(_ bytes: [UInt8]) -> [UInt8] {
        let input = tail + bytes
        tail.removeAll(keepingCapacity: true)
        return convert(input, with: decoder, decoding: true)
    }

    func encode(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
        if isTCVN { return convertTCVN(bytes, decoding: false) }
        var output = convert(Array(bytes), with: encoder, decoding: false)
        if isISO2022KR { return encodeKoreanShifts(output) }
        if !iso2022Designations.isEmpty { output += finishEncodingShift() }
        guard usesArmenianPunctuationAliases else { return output }
        // iconv prefers duplicate high-byte forms of ASCII punctuation in ARMSCII-8.
        return output.map {
            switch $0 {
            case 0xA5: return 0x28
            case 0xA4: return 0x29
            case 0xAB: return 0x2C
            case 0xAC: return 0x2D
            case 0xA9: return 0x2E
            default: return $0
            }
        }
    }

    private func encodeKoreanShifts(_ bytes: [UInt8]) -> [UInt8] {
        // EUC-KR and ISO-2022-KR share KS X 1001. ISO-2022-KR sends its
        // two-byte characters with the high bits cleared inside SO/SI.
        var result: [UInt8] = []
        var designated = false
        var shifted = false
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if (0xA1...0xFE).contains(byte), index + 1 < bytes.count,
               (0xA1...0xFE).contains(bytes[index + 1]) {
                if !designated {
                    result += [27, 36, 41, 67]
                    designated = true
                }
                if !shifted {
                    result.append(14)
                    shifted = true
                }
                result += [byte & 0x7F, bytes[index + 1] & 0x7F]
                index += 2
            } else {
                if shifted {
                    result.append(15)
                    shifted = false
                }
                result.append(byte < 128 ? byte : 63)
                index += 1
            }
        }
        if shifted { result.append(15) }
        return result
    }

    private func decodeWithTerminalEscapes(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
        var result: [UInt8] = []
        var text: [UInt8] = []
        for byte in bytes {
            switch escapeState {
            case .text:
                if byte == 27 {
                    result += decodeText(text)
                    text.removeAll(keepingCapacity: true)
                    pendingEscape = [byte]
                    escapeState = .escape
                } else {
                    text.append(byte)
                }
            case .escape:
                if byte == 27 {
                    result += pendingEscape
                    pendingEscape = [byte]
                    continue
                }
                pendingEscape.append(byte)
                if (0x20...0x2F).contains(byte), pendingEscape.count < 4 { continue }
                if iso2022Designations.contains(pendingEscape) {
                    result += decodeText(pendingEscape)
                } else {
                    result += pendingEscape
                }
                if pendingEscape.count == 2, byte == 91 {
                    escapeState = .csi
                } else if pendingEscape.count == 2, [UInt8(80), 88, 93, 94, 95].contains(byte) {
                    escapeState = .controlString
                } else {
                    escapeState = .text
                }
                pendingEscape.removeAll(keepingCapacity: true)
            case .csi:
                result.append(byte)
                if byte == 27 {
                    result.removeLast()
                    pendingEscape = [byte]
                    escapeState = .escape
                } else if (0x40...0x7E).contains(byte) || byte == 24 || byte == 26 {
                    escapeState = .text
                }
            case .controlString, .stringEscape:
                result.append(byte)
                if byte == 7 || byte == 24 || byte == 26 || (escapeState == .stringEscape && byte == 92) {
                    escapeState = .text
                } else {
                    escapeState = byte == 27 ? .stringEscape : .controlString
                }
            }
        }
        if !text.isEmpty { result += decodeText(text) }
        return result
    }

    private func finishEncodingShift() -> [UInt8] {
        // Reset to ASCII before the next write, which may be an unencoded control.
        var buffer = [CChar](repeating: 0, count: 16)
        let count = buffer.withUnsafeMutableBufferPointer { destination in
            var target = destination.baseAddress
            var available = destination.count
            iconv(encoder, nil, nil, &target, &available)
            return destination.count - available
        }
        return buffer.prefix(count).map { UInt8(bitPattern: $0) }
    }

    private func convertTCVN(_ bytes: ArraySlice<UInt8>, decoding: Bool) -> [UInt8] {
        // Darwin iconv decodes some TCVN ASCII letters as NUL. Keep the ASCII
        // bytes and let SwiftTerm combine the decoded Unicode diacritics.
        let handle = decoding ? decoder : encoder
        var output: [UInt8] = []
        var runStart = bytes.startIndex
        for index in bytes.indices {
            let byte = bytes[index]
            guard byte < 128, !decoding || !Self.tcvnLetters.contains(byte) else { continue }
            if runStart < index {
                output += convert(Array(bytes[runStart..<index]), with: handle, decoding: decoding)
            }
            output.append(byte)
            runStart = index + 1
        }
        if runStart < bytes.endIndex {
            output += convert(Array(bytes[runStart...]), with: handle, decoding: decoding)
        }
        return output
    }

    private func convert(_ bytes: [UInt8], with handle: iconv_t, decoding: Bool) -> [UInt8] {
        guard !bytes.isEmpty else { return [] }
        var input = bytes.map { CChar(bitPattern: $0) }
        var output: [UInt8] = []
        var buffer = [CChar](repeating: 0, count: 4096)
        input.withUnsafeMutableBufferPointer { source in
            var pointer = source.baseAddress
            var remaining = source.count
            while remaining > 0 {
                let (written, error) = buffer.withUnsafeMutableBufferPointer { destination in
                    var target = destination.baseAddress
                    var available = destination.count
                    let result = iconv(handle, &pointer, &remaining, &target, &available)
                    return (destination.count - available, result == -1 ? errno : 0)
                }
                output.append(contentsOf: buffer.prefix(written).map { UInt8(bitPattern: $0) })
                if error == E2BIG { continue }
                if error == EINVAL && decoding {
                    if let pointer { tail = UnsafeBufferPointer(start: pointer, count: remaining).map { UInt8(bitPattern: $0) } }
                    break
                }
                guard error != 0, let invalid = pointer else { break }
                if passesThroughDelete && invalid.pointee == 0x7F {
                    // These single-byte Mac codecs reject DEL, which is terminal input.
                    output.append(0x7F)
                    pointer = invalid + 1
                    remaining -= 1
                } else if decoding {
                    output.append(contentsOf: "�".utf8)
                    pointer = invalid + 1
                    remaining -= 1
                } else {
                    if !iso2022Designations.isEmpty && !isISO2022KR { output += finishEncodingShift() }
                    output.append(63)
                    var skipped = 1
                    while skipped < remaining && (UInt8(bitPattern: invalid[skipped]) & 0xC0) == 0x80 { skipped += 1 }
                    pointer = invalid + skipped
                    remaining -= skipped
                }
            }
        }
        return output
    }
}
