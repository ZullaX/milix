// Sources/MilixCore/Terminal/TerminalColorPalette.swift
// License: MPL-2.0

import Foundation

// MARK: - TerminalColor

/// A color with RGBA components stored as `Double` in the range 0.0…1.0.
public struct TerminalColor: Sendable {

    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    // MARK: - Hex Parsing

    /// Parses a hex color string.
    ///
    /// Supported formats:
    /// - `"#RRGGBB"`  — 6 hex digits, alpha defaults to 1.0
    /// - `"#RRGGBBAA"` — 8 hex digits
    ///
    /// Returns `nil` for invalid formats.
    public init?(hex: String) {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmed.hasPrefix("#"), trimmed.count == 7 || trimmed.count == 9 else {
            return nil
        }

        let hexString = String(trimmed.dropFirst())
        guard let value = UInt32(hexString, radix: 16) else {
            return nil
        }

        switch trimmed.count {
        case 7:
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self.init(r: r, g: g, b: b, a: 1.0)
        case 9:
            let r = Double((value >> 24) & 0xFF) / 255.0
            let g = Double((value >> 16) & 0xFF) / 255.0
            let b = Double((value >> 8) & 0xFF) / 255.0
            let a = Double(value & 0xFF) / 255.0
            self.init(r: r, g: g, b: b, a: a)
        default:
            return nil
        }
    }
}

// MARK: - TerminalColorPalette

/// A terminal color palette with standard foreground, background, cursor,
/// bold, 16 ANSI palette entries, and optional selection colors.
///
/// Default ANSI palette matches the ECMA-40 / VTE palette.
public struct TerminalColorPalette: Sendable {

    public var foreground: TerminalColor
    public var background: TerminalColor
    public var cursorText: TerminalColor?
    public var cursor: TerminalColor
    public var boldOverride: TerminalColor?
    public var bold: TerminalColor {
        get { boldOverride ?? TerminalColor(r: 1, g: 1, b: 1) }
        set { boldOverride = newValue }
    }
    public var palette: [TerminalColor]
    public var highlight: TerminalColor?
    public var highlightText: TerminalColor?

    // MARK: - Default Palette

    /// Standard VTE / ECMA-40 16-color palette.
    private static let defaultPalette: [TerminalColor] = [
        // ANSI colors 0-7
        TerminalColor(r: 0.00, g: 0.00, b: 0.00),    // black
        TerminalColor(r: 0.63, g: 0.00, b: 0.00),    // red
        TerminalColor(r: 0.00, g: 0.53, b: 0.00),    // green
        TerminalColor(r: 0.63, g: 0.53, b: 0.00),    // yellow
        TerminalColor(r: 0.00, g: 0.00, b: 0.63),    // blue
        TerminalColor(r: 0.63, g: 0.00, b: 0.63),    // magenta
        TerminalColor(r: 0.00, g: 0.53, b: 0.53),    // cyan
        TerminalColor(r: 0.67, g: 0.67, b: 0.67),    // white
        // Bright colors 8-15
        TerminalColor(r: 0.33, g: 0.33, b: 0.33),    // bright black
        TerminalColor(r: 1.00, g: 0.00, b: 0.00),    // bright red
        TerminalColor(r: 0.00, g: 1.00, b: 0.00),    // bright green
        TerminalColor(r: 1.00, g: 1.00, b: 0.00),    // bright yellow
        TerminalColor(r: 0.00, g: 0.00, b: 1.00),    // bright blue
        TerminalColor(r: 1.00, g: 0.00, b: 1.00),    // bright magenta
        TerminalColor(r: 0.00, g: 1.00, b: 1.00),    // bright cyan
        TerminalColor(r: 1.00, g: 1.00, b: 1.00),    // bright white
    ]

    // MARK: - Init

    /// Creates a palette with custom colors, falling back to the default
    /// 16-color ANSI palette for any entry not explicitly set.
    public init(
        foreground: TerminalColor? = nil,
        background: TerminalColor? = nil,
        cursor: TerminalColor? = nil,
        cursorText: TerminalColor? = nil,
        bold: TerminalColor? = nil,
        palette: [TerminalColor]? = nil,
        highlight: TerminalColor? = nil,
        highlightText: TerminalColor? = nil
    ) {
        self.foreground = foreground ?? TerminalColor(r: 1.0, g: 1.0, b: 1.0)
        self.background = background ?? TerminalColor(r: 0.0, g: 0.0, b: 0.0)
        self.cursorText = cursorText
        self.cursor = cursor ?? TerminalColor(r: 1.0, g: 1.0, b: 1.0)
        self.boldOverride = bold
        self.palette = palette ?? Self.defaultPalette
        self.highlight = highlight
        self.highlightText = highlightText
    }

    /// Creates a palette entirely from hex strings.
    ///
    /// Any hex that fails to parse falls back to the default value for that slot.
    public init(fromHex foreground: String?,
                background: String? = nil,
                cursor: String? = nil,
                bold: String? = nil,
                palette: [String]? = nil,
                highlight: String? = nil,
                highlightText: String? = nil)
    {
        self.init(
            foreground: foreground.flatMap { TerminalColor(hex: $0) },
            background: background.flatMap { TerminalColor(hex: $0) },
            cursor: cursor.flatMap { TerminalColor(hex: $0) },
            bold: bold.flatMap { TerminalColor(hex: $0) },
            palette: palette?.compactMap { TerminalColor(hex: $0) },
            highlight: highlight.flatMap { TerminalColor(hex: $0) },
            highlightText: highlightText.flatMap { TerminalColor(hex: $0) }
        )
    }
}
