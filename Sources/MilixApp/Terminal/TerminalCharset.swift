import Darwin

/// Bridges a terminal wire encoding to the UTF-8 consumed by SwiftTerm.
final class TerminalCharset {
    static let utf8 = "UTF-8"
    private static let candidates = [
        "ISO-8859-1", "ISO-8859-2", "ISO-8859-3", "ISO-8859-4", "ISO-8859-5", "ISO-8859-6",
        "ISO-8859-7", "ISO-8859-8", "ISO-8859-8-I", "ISO-8859-9", "ISO-8859-10", "ISO-8859-13",
        "ISO-8859-14", "ISO-8859-15", "ISO-8859-16", "ARMSCII-8", "BIG5", "BIG5-HKSCS", "CP866",
        "EUC-JP", "EUC-KR", "EUC-TW", "GB18030", "GB2312", "GBK", "GEORGIAN-PS", "IBM850", "IBM852",
        "IBM855", "IBM857", "IBM862", "IBM864", "ISO-IR-111", "KOI8-R", "KOI8-U", "MAC_CE",
        "MAC_CROATIAN", "MAC-CYRILLIC", "MAC_GREEK", "MAC_ICELANDIC", "MAC_ROMAN", "MAC_ROMANIAN",
        "MAC_TURKISH", "MAC_UKRAINIAN", "SHIFT_JIS", "TIS-620", "UHC", "WINDOWS-1250", "WINDOWS-1251",
        "WINDOWS-1252", "WINDOWS-1253", "WINDOWS-1254", "WINDOWS-1255", "WINDOWS-1256", "WINDOWS-1257",
        "WINDOWS-1258"
    ]

    static let supported = [utf8] + candidates.filter {
        guard let charset = TerminalCharset($0) else { return false }
        let ascii = Array(UInt8(0)...127)
        return charset.decode(ascii[...]) == ascii && charset.encode(ascii[...]) == ascii
    }

    private let decoder: iconv_t
    private let encoder: iconv_t
    private var tail: [UInt8] = []

    init?(_ name: String) {
        // The CP932 variant preserves ASCII backslash and tilde on Darwin.
        let wireName = name == "SHIFT_JIS" ? "CP932" : name
        guard let decoder = Self.open(to: Self.utf8, from: wireName) else { return nil }
        guard let encoder = Self.open(to: wireName, from: Self.utf8) else {
            iconv_close(decoder)
            return nil
        }
        self.decoder = decoder
        self.encoder = encoder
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
        let input = tail + bytes
        tail.removeAll(keepingCapacity: true)
        return convert(input, with: decoder, decoding: true)
    }

    func encode(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
        convert(Array(bytes), with: encoder, decoding: false)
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
                if decoding {
                    output.append(contentsOf: "�".utf8)
                    pointer = invalid + 1
                    remaining -= 1
                } else {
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
