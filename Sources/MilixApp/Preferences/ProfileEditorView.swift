import AppKit
import SwiftUI
import MilixCore

struct ProfileEditorView: View {
    let profiles: ProfileStore
    let id: String
    let onError: (Error) -> Void
    @State private var revision = 0

    @State private var section = "Text"
    private let sections = ["Text", "Colors", "Scrolling", "Command", "Badge", "Advanced"]

    var body: some View {
        VStack(spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 4)], spacing: 4) {
                ForEach(sections, id: \.self) { item in
                    Button { section = item } label: {
                        Text(UIStrings.text(item))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(section == item ? Color.accentColor.opacity(0.18) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(section == item ? .isSelected : [])
                }
            }
            page {
                switch section {
                case "Colors": colors
                case "Scrolling": scrolling
                case "Command": command
                case "Badge": badge
                case "Advanced": advanced
                default: text
                }
            }
        }
        .padding(.leading, 8)
        .onReceive(NotificationCenter.default.publisher(for: ProfileStore.didChange)) { _ in revision &+= 1 }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        Form(content: content).formStyle(.grouped)
    }

    private func binding<Value>(_ path: WritableKeyPath<Profile, Value>) -> Binding<Value> {
        _ = revision
        return Binding(get: { profiles.profile(id: id)[keyPath: path] },
                       set: { value in edit { $0[keyPath: path] = value } })
    }

    private func edit(_ operation: (inout Profile) -> Void) {
        var profile = profiles.profile(id: id)
        operation(&profile)
        do {
            try profiles.update(profile, id: id)
            revision &+= 1
        } catch { onError(error) }
    }

    private func number(_ label: String, _ path: WritableKeyPath<Profile, Int>, _ range: ClosedRange<Int>) -> some View {
        let base = binding(path)
        return preferenceNumber(label, Binding(get: { base.wrappedValue }, set: {
            base.wrappedValue = min(range.upperBound, max(range.lowerBound, $0))
        }), in: range)
    }

    private func scale(_ title: String, _ path: WritableKeyPath<Profile, Double>) -> some View {
        let value = binding(path)
        return Stepper(value: value, in: 1...2, step: 0.05) {
            Text("\(UIStrings.text(title)) \(value.wrappedValue, specifier: "%.2f")")
        }
    }

    @ViewBuilder private var text: some View {
        Toggle(UIStrings.text("Use system monospace font"), isOn: binding(\.useSystemFont))
        TextField(UIStrings.text("Font (family and size)"), text: binding(\.font))
        Toggle(UIStrings.text("Allow bold text"), isOn: binding(\.allowBold))
        Toggle(UIStrings.text("Bold uses bright palette colors"), isOn: binding(\.boldIsBright))
        preferencePicker("Text blink", binding(\.textBlinkMode))
        preferencePicker("Cursor shape", binding(\.cursorShape))
        preferencePicker("Cursor blink", binding(\.cursorBlinkMode))
        scale("Cell height", \.cellHeightScale)
        scale("Cell width", \.cellWidthScale)
        number("Column guide", \.drawMargin, 0...511)
        number("Initial columns", \.defaultSizeColumns, 16...511)
        number("Initial rows", \.defaultSizeRows, 4...511)
        TitleTemplateField(label: "Terminal title template", text: binding(\.terminalTitle), scope: .terminal)
        ShortcutRecorderRow(label: UIStrings.text("Select this profile"), value: binding(\.shortcut))
    }

    @ViewBuilder private var colors: some View {
        let _ = revision
        ColorSchemePicker(
            profile: profiles.profile(id: id),
            apply: { scheme in edit { ColorSchemeStore.apply(scheme, to: &$0) } },
            onError: onError
        )
        Toggle(UIStrings.text("Use system theme colors"), isOn: binding(\.useThemeColors))
        color("Foreground", \.foregroundColor)
        color("Background", \.backgroundColor)
        Toggle(UIStrings.text("Custom cursor colors"), isOn: binding(\.cursorColorsSet))
        color("Cursor foreground", \.cursorForegroundColor)
        color("Cursor background", \.cursorBackgroundColor)
        Toggle(UIStrings.text("Custom selection colors"), isOn: binding(\.highlightColorsSet))
        color("Selection foreground", \.highlightForegroundColor)
        color("Selection background", \.highlightBackgroundColor)
        Toggle(UIStrings.text("Custom bold color"), isOn: binding(\.boldColorSet))
        color("Bold", \.boldColor)
        number("Background transparency (%)", \.backgroundTransparencyPercent, 0...100)
        number("Dim inactive (%)", \.dimTransparencyPercent, 0...100)
        Section(UIStrings.text("ANSI Palette")) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8)) {
                ForEach(0..<16) { index in
                    ColorPicker("ANSI \(index)", selection: paletteColor(index), supportsOpacity: false)
                        .labelsHidden()
                        .accessibilityLabel("ANSI \(index)")
                }
            }
        }
    }

    @ViewBuilder private var scrolling: some View {
        Toggle(UIStrings.text("Show scrollbar"), isOn: binding(\.showScrollbar))
        Toggle(UIStrings.text("Unlimited scrollback"), isOn: binding(\.scrollbackUnlimited))
        number("Scrollback lines", \.scrollbackLines, 1...1_000_000)
        Toggle(UIStrings.text("Scroll on keystroke"), isOn: binding(\.scrollOnKeystroke))
        Toggle(UIStrings.text("Scroll on output"), isOn: binding(\.scrollOnOutput))
        Toggle(UIStrings.text("Rewrap when resized"), isOn: binding(\.rewrapOnResize))
    }

    @ViewBuilder private var command: some View {
        let shell = binding(\.shellPath)
        let availableShells = TerminalShell.availablePaths
        let custom = binding(\.useCustomCommand)
        Picker(UIStrings.text("Shell"), selection: shell) {
            Text(UIStrings.text("System default shell")).tag(nil as String?)
            if let path = shell.wrappedValue, !availableShells.contains(path) {
                Text(path).tag(Optional(path))
            }
            ForEach(availableShells, id: \.self) { path in
                Text(path).tag(Optional(path))
            }
        }
        .disabled(custom.wrappedValue)
        Toggle(UIStrings.text("Run as login shell"), isOn: binding(\.loginShell))
            .disabled(custom.wrappedValue)
        Toggle(UIStrings.text("Use custom command"), isOn: custom)
        TextField(UIStrings.text("Custom command"), text: binding(\.customCommand))
        preferencePicker("When the command exits", binding(\.exitAction))
    }

    @ViewBuilder private var badge: some View {
        TitleTemplateField(label: "Badge text", text: binding(\.badgeText), scope: .terminal)
        Toggle(UIStrings.text("Custom badge color"), isOn: binding(\.badgeColorSet))
        color("Badge color", \.badgeColor)
        preferencePicker("Badge position", binding(\.badgePosition))
        Toggle(UIStrings.text("Use system badge font"), isOn: binding(\.badgeUseSystemFont))
        TextField(UIStrings.text("Badge font"), text: binding(\.badgeFont))
    }

    @ViewBuilder private var advanced: some View {
        preferencePicker("Bell", binding(\.terminalBell))
        let encoding = binding(\.encoding)
        Picker(UIStrings.text("Encoding"), selection: encoding) {
            if !TerminalCharset.supported.contains(encoding.wrappedValue) {
                Text(encoding.wrappedValue).tag(encoding.wrappedValue)
            }
            ForEach(TerminalCharset.supported, id: \.self) { Text($0).tag($0) }
        }
        preferencePicker("Backspace binding", binding(\.backspaceBinding))
        preferencePicker("Delete binding", binding(\.deleteBinding))
        preferencePicker("Ambiguous character width", binding(\.cjkUtf8AmbiguousWidth))
        TextField(UIStrings.text("Additional word characters"), text: binding(\.selectByWordChars))
        preferenceList("Automatic profile switching", binding(\.automaticSwitch))
        preferenceList("Hyperlinks", binding(\.customHyperlinks))
        preferenceList("Triggers", binding(\.triggers))
        Toggle(UIStrings.text("Notify on silence"), isOn: binding(\.notifySilenceEnabled))
        number("Silence threshold (seconds)", \.notifySilenceThreshold, 1...3600)
    }

    private func color(_ title: String, _ field: WritableKeyPath<Profile, String>) -> some View {
        let hex = binding(field)
        return ColorPicker(UIStrings.text(title), selection: Binding(get: { Self.colorValue(hex.wrappedValue) },
                                                      set: { if let value = Self.hexValue($0) { hex.wrappedValue = value } }),
                           supportsOpacity: false)
    }

    private func paletteColor(_ index: Int) -> Binding<Color> {
        Binding(get: {
            let palette = profiles.profile(id: id).palette
            return Self.colorValue(palette.indices.contains(index) ? palette[index] : "")
        }, set: { color in
            guard let hex = Self.hexValue(color) else { return }
            edit {
                $0.palette = Array(($0.palette + Array(repeating: "", count: 16)).prefix(16))
                $0.palette[index] = hex
            }
        })
    }

    private static func colorValue(_ hex: String) -> Color {
        guard let value = TerminalColor(hex: hex) else { return .black }
        return Color(red: value.r, green: value.g, blue: value.b, opacity: value.a)
    }

    private static func hexValue(_ color: Color) -> String? {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map {
            Int((min(1, max(0, $0)) * 255).rounded())
        }
        return String(format: "#%02X%02X%02X", components[0], components[1], components[2])
    }
}
