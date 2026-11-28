import Foundation

package enum TilixConfigurationImport {
    private static let keys: [Profile.CodingKeys] = [
        .name, .shortcut, .defaultSizeColumns, .defaultSizeRows, .cellHeightScale, .cellWidthScale,
        .cursorBlinkMode, .cursorShape, .textBlinkMode, .terminalBell, .allowBold, .boldIsBright,
        .rewrapOnResize, .useSystemFont, .font, .drawMargin, .backgroundTransparencyPercent,
        .dimTransparencyPercent, .foregroundColor, .backgroundColor, .cursorColorsSet,
        .cursorBackgroundColor, .cursorForegroundColor, .highlightColorsSet, .highlightBackgroundColor,
        .highlightForegroundColor, .palette, .useThemeColors, .showScrollbar, .scrollbackLines,
        .scrollbackUnlimited, .scrollOnKeystroke, .scrollOnOutput, .backspaceBinding, .deleteBinding,
        .cjkUtf8AmbiguousWidth, .terminalTitle, .selectByWordChars, .exitAction, .loginShell, .encoding,
        .automaticSwitch, .badgeText, .badgeColor, .badgeColorSet, .badgePosition, .badgeUseSystemFont,
        .badgeFont, .customHyperlinks, .triggers, .notifySilenceEnabled, .notifySilenceThreshold, .boldColor, .boldColorSet
    ]

    private static let colorKeys = Set([
        Profile.CodingKeys.foregroundColor, .backgroundColor, .cursorBackgroundColor, .cursorForegroundColor,
        .highlightBackgroundColor, .highlightForegroundColor, .badgeColor, .boldColor
    ].map(\.rawValue))

    private static let jsonKeys = Dictionary(uniqueKeysWithValues: keys.map { key in
        let name = key.rawValue.map { character in
            character.isUppercase ? "-" + character.lowercased() : String(character)
        }.joined()
        return (name, key.rawValue)
    })

    private static let commandKeys = [
        "use-custom-command": Profile.CodingKeys.useCustomCommand.rawValue,
        "custom-command": Profile.CodingKeys.customCommand.rawValue
    ]

    static func decode(_ text: String, includeCommands: Bool = false) throws -> [Profile] {
        var sections: [String: [String: Any]] = [:]
        var sectionOrder: [String] = []
        var listedProfiles: [String] = []
        var readsProfileList = false
        var section: String?
        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                let header = line.dropFirst().dropLast()
                let path = header.split(separator: "/")
                readsProfileList = header == "profiles" || header == "/"
                section = nil
                if (path.count == 1 || (path.count == 2 && path.first == "profiles")),
                   let last = path.last, UUID(uuidString: String(last)) != nil {
                    let id = last.lowercased()
                    if sections[id] == nil {
                        sections[id] = [:]
                        sectionOrder.append(id)
                    }
                    section = id
                }
                continue
            }
            guard let equal = line.firstIndex(of: "=") else { continue }
            let keyName = line[..<equal].trimmingCharacters(in: .whitespaces)
            let raw = line[line.index(after: equal)...].trimmingCharacters(in: .whitespaces)
            if readsProfileList, keyName == "list" {
                guard let ids = parseValue(raw) as? [String],
                      ids.allSatisfy({ UUID(uuidString: $0) != nil }) else { throw CocoaError(.fileReadCorruptFile) }
                listedProfiles = ids.map { $0.lowercased() }
                continue
            }
            guard let section else { continue }
            let key = jsonKeys[keyName] ?? (includeCommands ? commandKeys[keyName] : nil)
            guard let key else { continue }
            guard let value = parseValue(raw) else { throw CocoaError(.fileReadCorruptFile) }
            if colorKeys.contains(key), let color = value as? String {
                sections[section, default: [:]][key] = normalizeColor(color)
            } else if key == Profile.CodingKeys.palette.rawValue, let palette = value as? [String] {
                sections[section, default: [:]][key] = palette.map(normalizeColor)
            } else if key == Profile.CodingKeys.triggers.rawValue, let entries = value as? [String] {
                sections[section, default: [:]][key] = includeCommands ? entries : importableTriggers(entries)
            } else {
                sections[section, default: [:]][key] = value
            }
        }

        var sourceDefaults = Profile.defaultProfile()
        sourceDefaults.cursorBlinkMode = .system
        sourceDefaults.palette[0] = "#2e3436"
        let defaults = try JSONEncoder().encode(sourceDefaults)
        guard let baseline = try JSONSerialization.jsonObject(with: defaults) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var seen: Set<String> = []
        let ids = (listedProfiles + sectionOrder).filter { seen.insert($0).inserted }
        let profiles = try ids.map { id in
            var fields = baseline
            fields["id"] = id
            fields["visible-name"] = id == ProfileStore.defaultProfileUUID ? "Default" : "Unnamed"
            fields.merge(sections[id] ?? [:]) { _, imported in imported }
            let data = try JSONSerialization.data(withJSONObject: fields)
            return try JSONDecoder().decode(Profile.self, from: data)
        }
        guard !profiles.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return profiles
    }

    package static func keybindings(from url: URL) throws -> [String: String] {
        let text = try String(contentsOf: url, encoding: .utf8)
        var values: [String: String] = [:]
        var readsBindings = false
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                readsBindings = line == "[keybindings]" || line == "[/]"
                continue
            }
            guard readsBindings, let equal = line.firstIndex(of: "=") else { continue }
            let key = line[..<equal].trimmingCharacters(in: .whitespaces)
            guard KeybindingKey(rawValue: key) != nil else { continue }
            let raw = line[line.index(after: equal)...].trimmingCharacters(in: .whitespaces)
            guard let shortcut = parseString(raw) else { throw CocoaError(.fileReadCorruptFile) }
            // GTK resolves Primary to Control on Linux and Command on macOS.
            values[key] = shortcut.replacingOccurrences(of: "<Primary>", with: "<Ctrl>", options: .caseInsensitive)
        }
        guard !values.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return values
    }

    package static func applyGlobalSettings(from url: URL, to settings: AppSettings, includeCommands: Bool = false) throws {
        let text = try String(contentsOf: url, encoding: .utf8)
        let flags: [String: ReferenceWritableKeyPath<AppSettings, Bool>] = [
            "use-tabs": \.useTabs, "sidebar-on-right": \.sidebarOnRight,
            "close-with-last-session": \.closeWithLastSession, "prompt-on-new-session": \.promptOnNewSession,
            "prompt-on-close": \.promptOnClose, "prompt-on-close-process": \.promptOnCloseProcess,
            "prompt-on-delete-profile": \.promptOnDeleteProfile, "middle-click-close": \.middleClickClose,
            "focus-follow-mouse": \.focusFollowMouse, "auto-hide-mouse": \.autoHideMouse,
            "notify-on-process-complete": \.notifyOnProcessComplete,
            "search-default-match-case": \.searchDefaultMatchCase,
            "search-default-match-entire-word": \.searchDefaultMatchEntireWord,
            "search-default-match-as-regex": \.searchDefaultMatchAsRegex,
            "always-use-regex-in-search": \.alwaysUseRegexInSearch,
            "search-default-wrap-around": \.searchDefaultWrapAround,
            "terminal-title-show-when-single": \.terminalTitleShowWhenSingle,
            "enable-wide-handle": \.enableWideHandle, "enable-transparency": \.enableTransparency,
            "use-overlay-scrollbar": \.useOverlayScrollbar, "trigger-unlimit-lines": \.triggerUnlimitLines,
            "window-save-state": \.windowSaveState, "menu-accelerator-enabled": \.menuAcceleratorEnabled,
            "accelerators-enabled": \.acceleratorsEnabled, "control-scroll-zoom": \.controlScrollZoom,
            "control-click-titlebar": \.controlClickTitlebar, "process-monitor": \.processMonitor,
            "unsafe-paste-alert": \.unsafePasteAlert, "copy-on-select": \.copyOnSelect,
            "paste-strip-first-char": \.pasteStripFirstChar, "paste-strip-trailing-whitespace": \.pasteStripTrailingWhitespace,
            "paste-advanced-default": \.pasteAdvancedDefault, "advanced-paste-replace-tabs": \.advancedPasteReplaceTabs,
            "advanced-paste-replace-crlf": \.advancedPasteReplaceCrlf,
            "password-include-return": \.passwordIncludeReturn, "bookmark-include-return": \.bookmarkIncludeReturn,
            "quake-active-monitor": \.quakeActiveMonitor, "quake-show-on-all-workspaces": \.quakeShowOnAllWorkspaces,
            "quake-hide-lose-focus": \.quakeHideLoseFocus, "quake-hide-headerbar": \.quakeHideHeaderbar,
            "quake-keep-on-top": \.quakeKeepOnTop
        ]
        let numbers: [String: ReferenceWritableKeyPath<AppSettings, Int>] = [
            "triggers-lines": \.triggersLines, "advanced-paste-space-count": \.advancedPasteSpaceCount,
            "quake-height-percent": \.quakeHeightPercent, "quake-width-percent": \.quakeWidthPercent,
            "quake-hide-lose-focus-delay": \.quakeHideLoseFocusDelay
        ]
        let titles: [String: ReferenceWritableKeyPath<AppSettings, String>] = [
            "app-title": \.appTitle, "session-name": \.sessionName
        ]
        let lists: [String: ReferenceWritableKeyPath<AppSettings, [String]>] = [
            "custom-hyperlinks": \.customHyperlinks, "encodings": \.encodings,
            "recent-session-files": \.recentSessionFiles
        ]
        let choices: [String: (String) -> ((AppSettings) -> Void)?] = [
            "theme-variant": settingChoice(\.themeVariant),
            "terminal-title-style": settingChoice(\.terminalTitleStyle),
            "new-instance-mode": settingChoice(\.newInstanceMode),
            "tab-position": settingChoice(\.tabPosition), "window-style": settingChoice(\.windowStyle),
            "quake-alignment": settingChoice(\.quakeAlignment), "quake-tab-position": settingChoice(\.quakeTabPosition),
            "quake-window-position": settingChoice(\.quakeWindowPosition),
            "background-image-mode": settingChoice(\.backgroundImageMode),
            "background-image-scale": settingChoice(\.backgroundImageScale)
        ]

        var readsRoot = false
        var apply: [(AppSettings) -> Void] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                readsRoot = line == "[/]"
                continue
            }
            guard readsRoot, let equal = line.firstIndex(of: "=") else { continue }
            let key = line[..<equal].trimmingCharacters(in: .whitespaces)
            let raw = line[line.index(after: equal)...].trimmingCharacters(in: .whitespaces)
            if let path = flags[key] {
                guard raw == "true" || raw == "false" else { throw CocoaError(.fileReadCorruptFile) }
                apply.append { $0[keyPath: path] = raw == "true" }
            } else if let path = titles[key] {
                guard let title = parseString(raw) else { throw CocoaError(.fileReadCorruptFile) }
                apply.append { $0[keyPath: path] = title }
            } else if key == "background-image" {
                guard let value = parseString(raw) else { throw CocoaError(.fileReadCorruptFile) }
                let path = (value as NSString).expandingTildeInPath
                apply.append {
                    var directory: ObjCBool = false
                    if path.isEmpty || (path.hasPrefix("/") && FileManager.default.fileExists(atPath: path, isDirectory: &directory)
                        && !directory.boolValue && FileManager.default.isReadableFile(atPath: path)) {
                        $0.backgroundImage = path
                    }
                }
            } else if let path = lists[key] {
                guard let values = parseValue(raw) as? [String] else { throw CocoaError(.fileReadCorruptFile) }
                apply.append { $0[keyPath: path] = values }
            } else if key == "triggers" {
                guard let entries = parseValue(raw) as? [String] else { throw CocoaError(.fileReadCorruptFile) }
                let triggers = includeCommands ? entries : importableTriggers(entries)
                apply.append { $0.triggers = triggers }
            } else if let path = numbers[key] {
                let value = raw.hasPrefix("int32 ") ? String(raw.dropFirst(6)) : raw
                guard let number = Int32(value) else { throw CocoaError(.fileReadCorruptFile) }
                if key == "quake-height-percent" || key == "quake-width-percent" {
                    guard (10...100).contains(number) else { throw CocoaError(.fileReadCorruptFile) }
                }
                apply.append { $0[keyPath: path] = Int(number) }
            } else if let choice = choices[key] {
                guard let value = parseString(raw), let update = choice(value) else { throw CocoaError(.fileReadCorruptFile) }
                apply.append(update)
            }
        }
        guard !apply.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        for update in apply { update(settings) }
    }

    private static func settingChoice<Value: RawRepresentable>(
        _ path: ReferenceWritableKeyPath<AppSettings, Value>
    ) -> (String) -> ((AppSettings) -> Void)? where Value.RawValue == String {
        { raw in
            guard let value = Value(rawValue: raw) else { return nil }
            return { $0[keyPath: path] = value }
        }
    }

    private static let quotedValue = try! NSRegularExpression(pattern: #"'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*""#)

    private static func importableTriggers(_ entries: [String]) -> [String] {
        entries.filter { entry in
            let rows = HyperlinkMatcher.csv(entry)
            guard !rows.isEmpty else { return false }
            return rows.allSatisfy { fields in
                guard fields.count == 3, let action = TriggerEngine.Action(rawValue: fields[1]) else { return false }
                switch action {
                case .updateState, .notification, .title, .bell, .badge: return true
                case .execute, .runProcess, .sendText, .password: return false
                }
            }
        }
    }

    private static func parseValue(_ raw: String) -> Any? {
        var value = raw
        for prefix in ["@as ", "int32 ", "uint32 ", "int64 ", "uint64 "] where value.hasPrefix(prefix) {
            value.removeFirst(prefix.count)
            break
        }
        if value == "true" { return true }
        if value == "false" { return false }
        if let integer = Int(value) { return integer }
        if let number = Double(value), number.isFinite { return number }
        if value.hasPrefix("["), value.hasSuffix("]") {
            let body = String(value.dropFirst().dropLast())
            let range = NSRange(body.startIndex..., in: body)
            let matches = quotedValue.matches(in: body, range: range)
            var cursor = body.startIndex
            var strings: [String] = []
            for match in matches {
                guard let token = Range(match.range, in: body),
                      body[cursor..<token.lowerBound].trimmingCharacters(in: .whitespaces) == (strings.isEmpty ? "" : ","),
                      let string = parseString(String(body[token])) else { return nil }
                strings.append(string)
                cursor = token.upperBound
            }
            return body[cursor...].trimmingCharacters(in: .whitespaces).isEmpty ? strings : nil
        }
        return parseString(value)
    }

    private static let namedColors: [String: String] = {
        guard let url = Paths.coreResources.url(forResource: "colors", withExtension: "txt", subdirectory: "x11-colors"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        return contents.split(whereSeparator: \.isNewline).reduce(into: [:]) { colors, line in
            guard !line.hasPrefix("!") else { return }
            let fields = line.split(separator: " ")
            if fields.count == 2 { colors[String(fields[0])] = String(fields[1]) }
        }
    }()

    private static func normalizeColor(_ value: String) -> String {
        if value.hasPrefix("#"), [4, 10, 13].contains(value.count) {
            let digits = Array(value.dropFirst())
            let width = digits.count / 3
            let maximum = (1 << (width * 4)) - 1
            let channels = stride(from: 0, to: digits.count, by: width).compactMap {
                Int(String(digits[$0..<$0 + width]), radix: 16)
            }
            if channels.count == 3, channels.allSatisfy({ (0...maximum).contains($0) }) {
                return "#" + channels.map { String(format: "%02x", ($0 * 255 + maximum / 2) / maximum) }.joined()
            }
        }
        if value.first?.isLetter == true, value.last?.isWhitespace == false,
           let color = namedColors[value.lowercased().replacingOccurrences(of: " ", with: "")] {
            return color
        }
        let hasAlpha = value.hasPrefix("rgba(")
        guard hasAlpha || value.hasPrefix("rgb("), value.hasSuffix(")") else { return value }
        let parts = value.dropFirst(hasAlpha ? 5 : 4).dropLast().split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == (hasAlpha ? 4 : 3) else { return value }
        var channels: [Int] = []
        for (index, part) in parts.enumerated() {
            let text = part.trimmingCharacters(in: .whitespaces)
            let percentage = index < 3 && text.hasSuffix("%")
            let maximum: Double = index == 3 ? 1 : (percentage ? 100 : 255)
            guard let number = Double(percentage ? String(text.dropLast()) : text),
                  (0...maximum).contains(number) else { return value }
            channels.append(Int((number * 255 / maximum).rounded()))
        }
        return "#" + channels.map { String(format: "%02x", $0) }.joined()
    }

    private static func parseString(_ value: String) -> String? {
        let scalars = value.unicodeScalars
        guard let quote = scalars.first, quote == "'" || quote == "\"",
              scalars.count >= 2, scalars.last == quote else { return nil }
        var input = scalars.dropFirst().dropLast().makeIterator()
        var result = String.UnicodeScalarView()
        while let character = input.next() {
            guard character != quote, character.value != 0 else { return nil }
            guard character == "\\" else {
                result.append(character)
                continue
            }
            guard let escaped = input.next() else { return nil }
            switch escaped {
            case "a": result.append("\u{7}")
            case "b": result.append("\u{8}")
            case "f": result.append("\u{C}")
            case "n": result.append("\n")
            case "r": result.append("\r")
            case "t": result.append("\t")
            case "v": result.append("\u{B}")
            case "u", "U":
                var codePoint: UInt32 = 0
                for _ in 0..<(escaped == "u" ? 4 : 8) {
                    guard let digit = input.next(), let hex = UInt32(String(digit), radix: 16) else { return nil }
                    codePoint = codePoint * 16 + hex
                }
                guard codePoint != 0, let scalar = Unicode.Scalar(codePoint) else { return nil }
                result.append(scalar)
            default:
                guard escaped.value != 0 else { return nil }
                result.append(escaped)
            }
        }
        return String(result)
    }
}
