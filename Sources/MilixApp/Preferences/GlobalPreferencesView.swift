import AppKit
import SwiftUI
import MilixCore

struct GlobalPreferencesView: View {
    enum Page { case behavior, appearance, quake, advanced, encodings }
    let settings: AppSettings
    let page: Page
    @State private var revision = 0
    @State private var importError: String?

    var body: some View {
        Form {
            switch page {
            case .behavior: behavior
            case .appearance: appearance
            case .quake: quake
            case .advanced: advanced
            case .encodings: encodings
            }
        }
        .formStyle(.grouped)
        .alert(UIStrings.text("Could Not Import Tilix Settings"), isPresented: Binding(
            get: { importError != nil }, set: { if !$0 { importError = nil } }
        )) {
            Button(UIStrings.text("OK")) { importError = nil }
        } message: { Text(importError ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: .tilixSettingsChanged, object: settings)) { _ in
            revision &+= 1
        }
    }

    private func importSettings() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        let commands = addTilixImportCommandOption(to: panel)
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do { try TilixConfigurationImport.applyGlobalSettings(from: url, to: settings, includeCommands: commands.state == .on) }
            catch { importError = error.localizedDescription }
        }
    }

    private func binding<Value>(_ key: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        _ = revision
        return Binding(get: { settings[keyPath: key] }, set: { settings[keyPath: key] = $0 })
    }

    private func number(_ name: String, _ key: ReferenceWritableKeyPath<AppSettings, Int>, _ range: ClosedRange<Int>) -> some View {
        preferenceNumber(name, Binding(get: { settings[keyPath: key] }, set: {
            settings[keyPath: key] = min(range.upperBound, max(range.lowerBound, $0))
        }), in: range)
    }

    @ViewBuilder private var behavior: some View {
        Section(UIStrings.text("Sessions")) {
            preferencePicker("On a new invocation", binding(\.newInstanceMode))
            Toggle(UIStrings.text("Close window with last session"), isOn: binding(\.closeWithLastSession))
            Toggle(UIStrings.text("Ask before opening a new session"), isOn: binding(\.promptOnNewSession))
            Toggle(UIStrings.text("Confirm close of multiple sessions"), isOn: binding(\.promptOnClose))
            Toggle(UIStrings.text("Confirm close while processes are running"), isOn: binding(\.promptOnCloseProcess))
            Toggle(UIStrings.text("Confirm profile deletion"), isOn: binding(\.promptOnDeleteProfile))
            Toggle(UIStrings.text("Middle-click closes terminals and sessions"), isOn: binding(\.middleClickClose))
            Toggle(UIStrings.text("Monitor terminal processes"), isOn: binding(\.processMonitor))
            Toggle(UIStrings.text("Notify when processes finish"), isOn: binding(\.notifyOnProcessComplete))
        }
        Section(UIStrings.text("Input and Clipboard")) {
            Toggle(UIStrings.text("Focus follows pointer"), isOn: binding(\.focusFollowMouse))
            Toggle(UIStrings.text("Hide pointer while typing"), isOn: binding(\.autoHideMouse))
            Toggle(UIStrings.text("Control-scroll zooms terminal"), isOn: binding(\.controlScrollZoom))
            Toggle(UIStrings.text("Copy on selection"), isOn: binding(\.copyOnSelect))
            Toggle(UIStrings.text("Warn before unsafe paste"), isOn: binding(\.unsafePasteAlert))
            Toggle(UIStrings.text("Use advanced paste by default"), isOn: binding(\.pasteAdvancedDefault))
            Toggle(UIStrings.text("Remove leading shell prompt marker when pasting"), isOn: binding(\.pasteStripFirstChar))
            Toggle(UIStrings.text("Strip trailing whitespace"), isOn: binding(\.pasteStripTrailingWhitespace))
            Toggle(UIStrings.text("Convert tabs to spaces"), isOn: binding(\.advancedPasteReplaceTabs))
            number(UIStrings.text("Spaces per tab"), \.advancedPasteSpaceCount, 1...32)
            Toggle(UIStrings.text("Normalize CRLF line endings"), isOn: binding(\.advancedPasteReplaceCrlf))
        }
        Section(UIStrings.text("Search Defaults")) {
            Toggle(UIStrings.text("Match case"), isOn: binding(\.searchDefaultMatchCase))
            Toggle(UIStrings.text("Whole words"), isOn: binding(\.searchDefaultMatchEntireWord))
            Toggle(UIStrings.text("Regular expressions"), isOn: binding(\.searchDefaultMatchAsRegex))
            Toggle(UIStrings.text("Always use regular expressions"), isOn: binding(\.alwaysUseRegexInSearch))
            Toggle(UIStrings.text("Wrap search"), isOn: binding(\.searchDefaultWrapAround))
        }
        Section {
            Button(UIStrings.text("Import Tilix Settings…"), action: importSettings)
        }
    }

    @ViewBuilder private var appearance: some View {
        Section {
            Picker(UIStrings.text("Language"), selection: binding(\.interfaceLanguage)) {
                ForEach(UIStrings.languages, id: \.code) { language in
                    Text(language.name).tag(language.code)
                }
            }
            if UIStrings.languages.contains(where: { $0.code == settings.interfaceLanguage }),
               settings.interfaceLanguage != UIStrings.activeLanguage {
                Text(UIStrings.text("Restart Milix to apply the language change."))
                    .foregroundStyle(.secondary)
            }
        }
        Section(UIStrings.text("Window")) {
            preferencePicker("Theme", binding(\.themeVariant))
            preferencePicker("Window style", binding(\.windowStyle))
            Toggle(UIStrings.text("Remember window frame"), isOn: binding(\.windowSaveState))
            TitleTemplateField(label: "Window title template", text: binding(\.appTitle), scope: .window)
            TitleTemplateField(label: "Session title template", text: binding(\.sessionName), scope: .session)
            Toggle(UIStrings.text("Show tabs"), isOn: binding(\.useTabs))
            preferencePicker("Tabs position", binding(\.tabPosition))
            Toggle(UIStrings.text("Sidebar on right"), isOn: binding(\.sidebarOnRight))
        }
        Section(UIStrings.text("Terminal")) {
            preferencePicker("Title style", binding(\.terminalTitleStyle))
            Toggle(UIStrings.text("Show title for a single terminal"), isOn: binding(\.terminalTitleShowWhenSingle))
            Toggle(UIStrings.text("Use wide divider"), isOn: binding(\.enableWideHandle))
            Toggle(UIStrings.text("Use overlay scrollbar"), isOn: binding(\.useOverlayScrollbar))
            Toggle(UIStrings.text("Enable transparency"), isOn: binding(\.enableTransparency))
            TextField(UIStrings.text("Background image path"), text: binding(\.backgroundImage))
            preferencePicker("Image mode", binding(\.backgroundImageMode))
            preferencePicker("Image scaling", binding(\.backgroundImageScale))
        }
    }

    @ViewBuilder private var quake: some View {
        Section(UIStrings.text("Global Shortcut")) {
            ShortcutRecorderRow(label: UIStrings.text("Toggle Quake"), value: binding(\.quakeGlobalHotkey))
            if let error = settings.quakeHotkeyError { Text(error).foregroundStyle(.secondary) }
        }
        Section(UIStrings.text("Size and Position")) {
            number(UIStrings.text("Height (%)"), \.quakeHeightPercent, 10...100)
            number(UIStrings.text("Width (%)"), \.quakeWidthPercent, 10...100)
            preferencePicker("Alignment", binding(\.quakeAlignment))
            preferencePicker("Window position", binding(\.quakeWindowPosition))
            preferencePicker("Tabs position", binding(\.quakeTabPosition))
            Toggle(UIStrings.text("Follow active monitor"), isOn: binding(\.quakeActiveMonitor))
            number("Specific monitor", \.quakeSpecificMonitor, 0...32)
        }
        Section(UIStrings.text("Behavior")) {
            Toggle(UIStrings.text("Show on all workspaces"), isOn: binding(\.quakeShowOnAllWorkspaces))
            Toggle(UIStrings.text("Disable animation"), isOn: binding(\.quakeDisableAnimation))
            Toggle(UIStrings.text("Hide when focus leaves"), isOn: binding(\.quakeHideLoseFocus))
            number("Hide delay (ms)", \.quakeHideLoseFocusDelay, 0...10_000)
            Toggle(UIStrings.text("Hide toolbar"), isOn: binding(\.quakeHideHeaderbar))
            Toggle(UIStrings.text("Keep above other windows"), isOn: binding(\.quakeKeepOnTop))
        }
    }

    private var encodings: some View {
        let selected = binding(\.encodings)
        return Section(UIStrings.text("Encodings")) {
            ForEach(TerminalCharset.supported, id: \.self) { name in
                Toggle(name, isOn: Binding(
                    get: { selected.wrappedValue.contains { $0.uppercased() == name } },
                    set: { enabled in
                        var list = selected.wrappedValue.filter { $0.uppercased() != name }
                        if enabled { list.append(name) }
                        selected.wrappedValue = list
                    }
                ))
            }
        }
    }

    @ViewBuilder private var advanced: some View {
        Section(UIStrings.text("Terminal Configuration")) {
            Toggle(UIStrings.text("Set proxy environment"), isOn: binding(\.setProxyEnv))
            Toggle(UIStrings.text("Open menu with F10"), isOn: binding(\.menuAcceleratorEnabled))
            Toggle(UIStrings.text("Require Control to edit the window title"), isOn: binding(\.controlClickTitlebar))
            Toggle(UIStrings.text("Append Return to passwords"), isOn: binding(\.passwordIncludeReturn))
            Toggle(UIStrings.text("Append Return to bookmarks"), isOn: binding(\.bookmarkIncludeReturn))
            preferenceList("Custom hyperlinks", binding(\.customHyperlinks))
            preferenceList("Triggers", binding(\.triggers))
            Toggle(UIStrings.text("Unlimited trigger lines"), isOn: binding(\.triggerUnlimitLines))
            number("Trigger line limit", \.triggersLines, 1...100_000)
        }
    }
}


func addTilixImportCommandOption(to panel: NSOpenPanel) -> NSButton {
    let checkbox = NSButton(checkboxWithTitle: UIStrings.text("Import commands and input triggers"), target: nil, action: nil)
    checkbox.toolTip = UIStrings.text("Imported rules can run commands, send text, or open the password picker.")
    checkbox.sizeToFit()
    let accessory = NSView(frame: checkbox.frame.insetBy(dx: -12, dy: -6))
    accessory.frame.origin = .zero
    checkbox.frame.origin = NSPoint(x: 12, y: 6)
    accessory.addSubview(checkbox)
    panel.accessoryView = accessory
    panel.isAccessoryViewDisclosed = true
    return checkbox
}
