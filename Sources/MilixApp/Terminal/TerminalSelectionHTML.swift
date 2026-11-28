import AppKit
import struct SwiftTerm.Attribute

enum TerminalSelectionHTML {
    static func render(_ runs: [(text: String, attribute: Attribute?)],
                       attributes: (Attribute) -> [NSAttributedString.Key: Any]?) -> String {
        var html = "<pre>"
        for run in runs {
            let text = run.text.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            guard let cell = run.attribute, let style = attributes(cell) else {
                html += text
                continue
            }
            var css: [String] = []
            if let foreground = hex(style[.foregroundColor]) { css.append("color:" + foreground) }
            if let background = hex(style[.backgroundColor]) { css.append("background-color:" + background) }
            if let font = style[.font] as? NSFont {
                let traits = NSFontManager.shared.traits(of: font)
                if traits.contains(.boldFontMask) { css.append("font-weight:bold") }
                if traits.contains(.italicFontMask) { css.append("font-style:italic") }
            }
            var decoration: [String] = []
            if style[.underlineStyle] != nil { decoration.append("underline") }
            if style[.strikethroughStyle] != nil { decoration.append("line-through") }
            if !decoration.isEmpty { css.append("text-decoration-line:" + decoration.joined(separator: " ")) }
            if let underline = hex(style[.underlineColor]) { css.append("text-decoration-color:" + underline) }
            if cell.style.contains(.invisible) { css.append("visibility:hidden") }
            html += css.isEmpty ? text : "<span style=\"" + css.joined(separator: ";") + "\">" + text + "</span>"
        }
        return html + "</pre>"
    }

    private static func hex(_ value: Any?) -> String? {
        guard let color = (value as? NSColor)?.usingColorSpace(.sRGB) else { return nil }
        func byte(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(color.redComponent), byte(color.greenComponent), byte(color.blueComponent))
    }
}
