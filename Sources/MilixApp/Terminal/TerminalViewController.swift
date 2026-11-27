import AppKit
import MilixCore

protocol TerminalDelegate: AnyObject {
    func terminalRequestClose(_ terminal: TerminalViewController)
    func terminalRequestMaximize(_ terminal: TerminalViewController)
    func terminalDidChangeOpacity(_ terminal: TerminalViewController)
    func terminalDidRenderOutput(_ terminal: TerminalViewController)
    func terminalDidChangeTitle(_ terminal: TerminalViewController)
    func terminalNotifySilence(_ terminal: TerminalViewController, seconds: TimeInterval)
    func terminalNotifyProcessComplete(_ terminal: TerminalViewController, summary: String, body: String)
    func terminalSyncInput(_ terminal: TerminalViewController, event: SyncInputEvent)
}

extension TerminalDelegate {
    func terminalDidChangeOpacity(_ terminal: TerminalViewController) {}
    func terminalDidRenderOutput(_ terminal: TerminalViewController) {}
    func terminalNotifySilence(_ terminal: TerminalViewController, seconds: TimeInterval) {}
    func terminalRequestMaximize(_ terminal: TerminalViewController) {}
    func terminalNotifyProcessComplete(_ terminal: TerminalViewController, summary: String, body: String) {}
    func terminalSyncInput(_ terminal: TerminalViewController, event: SyncInputEvent) {}
}

final class TerminalViewController: NSViewController {
    private static weak var pointerHidingTerminal: TerminalViewController?

    struct ReportedLocation: Equatable {
        let directory: String
        let hostname: String
        let username: String
    }

    private var lastTitleLocation: ReportedLocation?

    private enum Phase { case idle, running, waiting, held, closed }

    private let engine: TerminalWidgetEngine
    var hasSelection: Bool { engine.hasSelection }
    private let profiles: ProfileStore
    private let settings: AppSettings
    private var encodingOverride: String?
    var terminalEncoding: String {
        let name = (encodingOverride ?? profile.encoding).uppercased()
        return TerminalCharset.supported.contains(name) ? name : TerminalCharset.utf8
    }
    var preferredEncodings: [String] {
        var seen = Set<String>()
        return ([terminalEncoding] + settings.encodings.map { $0.uppercased() }).filter {
            TerminalCharset.supported.contains($0) && seen.insert($0).inserted
        }
    }

    func selectEncoding(_ name: String) {
        guard TerminalCharset.supported.contains(name) else { return }
        encodingOverride = name
        engine.setEncoding(terminalEncoding)
    }
    private var observers: [NSObjectProtocol] = []
    private var restart: DispatchWorkItem?
    private var phase = Phase.idle
    private var launchGeneration = 0
    private var initialDirectory: String?
    private var restoredSize: NSSize?
    private var profile: Profile
    private var appliedThemeAppearance: NSAppearance?
    private var baseFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    private var silenceOverride: Bool?
    var monitorsSilence: Bool { silenceOverride ?? profile.notifySilenceEnabled }
    private var activeProcess = ""
    private var triggerState: [String: String] = [:]
    private var triggers = TriggerEngine(entries: [])
    private var pendingTriggerFlush: DispatchWorkItem?
    private var triggerDefinitions: [String] = []
    private lazy var activity = TerminalActivityMonitor(engine: engine)
    private var fontScale: CGFloat = 1
    private var dimOpacity: Double = 0
    private var hadFocus = false

    weak var delegate: TerminalDelegate?
    var uuid: String { engine.uuid }
    var terminalView: NSView { engine.view }
    var columns: Int { engine.columns }
    var rows: Int { engine.rows }
    var searchHasFocus: Bool { chrome?.searchBar.ownsFieldEditor == true }
    var isRunning: Bool { engine.isRunning }
    var isBusy: Bool { engine.isBusy }
    var currentDirectory: String? { triggerState["directory"] ?? engine.currentDirectory ?? initialDirectory }
    var reportedLocation: ReportedLocation {
        ReportedLocation(directory: currentDirectory ?? "",
                         hostname: triggerState["hostname"] ?? engine.directoryHost ?? LocalHost.name,
                         username: triggerState["username"] ?? engine.directoryUser ?? NSUserName())
    }
    var localWorkingDirectory: String? {
        for directory in [engine.localWorkingDirectory, initialDirectory].compactMap({ $0 }) {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue {
                return directory
            }
        }
        return nil
    }

    var backgroundOpacity: Double { settings.enableTransparency ? 1 - fraction(profile.backgroundTransparencyPercent) : 1 }
    private(set) var profileID: String
    private(set) var terminalTitle = "Terminal"
    private(set) var marginEnabled = false
    private(set) var exitMessage: String?
    private var selectedProfileID: String
    var overrideTitle: String? { didSet { updateTitle() } }
    var overrideCommand: String?
    var overrideBadge: String? { didSet { updateTitle() } }
    var synchronizeInput = false { didSet { updateSynchronizationButton() } }
    var synchronizeInputOverride = true { didSet { updateSynchronizationButton() } }
    var isMaximized = false
    var terminalID = 1 { didSet { updateTitle() } }
    var isSingleTerminal = true { didSet { updateHeader() } }
    var isReadOnly = false { didSet { engine.setReadOnly(isReadOnly) } }

    private var chrome: TerminalChromeView? { isViewLoaded ? view as? TerminalChromeView : nil }
    var availableProfiles: [(String, String)] {
        profiles.allProfileIDs().map { ($0, profiles.profile(id: $0).name) }
    }

    init(engine: TerminalWidgetEngine, profiles: ProfileStore, profileID: String? = nil,
         state: TerminalState? = nil, settings: AppSettings = .shared) {
        self.engine = engine
        self.profiles = profiles
        self.settings = settings
        let requestedProfile = state?.profileID ?? profileID ?? profiles.defaultProfileID
        let validProfile = profiles.allProfileIDs().contains(requestedProfile) ? requestedProfile : profiles.defaultProfileID
        self.profileID = validProfile
        self.selectedProfileID = validProfile
        self.profile = profiles.profile(id: validProfile)
        self.initialDirectory = Self.nonEmpty(state?.directory)
        if let width = state?.width, let height = state?.height, width > 0, height > 0 {
            self.restoredSize = NSSize(width: width, height: height)
        }
        self.overrideTitle = state?.overrideTitle
        self.overrideCommand = state?.overrideCommand
        self.overrideBadge = state?.overrideBadge
        self.isReadOnly = state?.isReadOnly ?? false
        self.synchronizeInputOverride = state?.synchronizeInputOverride ?? true
        self.isMaximized = state?.maximized ?? false
        super.init(nibName: nil, bundle: nil)
        engine.setReadOnly(isReadOnly)
        installEngineCallbacks()
        activity.onProcess = { [weak self] name in
            guard let self, activeProcess != name else { return }
            activeProcess = name
            updateTitle()
        }
        activity.onCompletion = { [weak self] body in
            guard let self else { return }
            delegate?.terminalNotifyProcessComplete(self, summary: UIStrings.text("Command completed"), body: body)
        }
        activity.onSilence = { [weak self] seconds in
            guard let self else { return }
            delegate?.terminalNotifySilence(self, seconds: seconds)
        }
        configureActivity()

        observeChanges()
    }

    convenience init(state: TerminalState, profiles: ProfileStore, settings: AppSettings = .shared) {
        let engine = SwiftTermEngine(uuid: Self.nonEmpty(state.uuid) ?? UUID().uuidString)
        self.init(engine: engine, profiles: profiles, state: state, settings: settings)
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        restart?.cancel()
        engine.onExit = nil
        if engine.isRunning { engine.terminate() }
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    override func loadView() {
        let chrome = TerminalChromeView(terminalView: engine.view)
        chrome.terminal = self
        (engine as? SwiftTermEngine)?.onContextMenu = { [weak self] link in self?.makeContextMenu(link: link) }
        chrome.onAppearanceChange = { [weak self] appearance in self?.updateThemeColors(appearance) }
        chrome.onDrop = { [weak self] terminal, quadrant in
            guard let self, let session = delegate as? SessionController else { return false }
            return session.moveTerminal(terminal, beside: uuid, quadrant: quadrant)
        }
        chrome.searchBar.onSearch = { [weak self] query in
            guard let self else { return false }
            return query.direction == .forward ? engine.findNext(query) : engine.findPrevious(query)
        }
        chrome.searchBar.onDismiss = { [weak self] in
            guard let self else { return }
            engine.clearSearch()
            engine.view.window?.makeFirstResponder(engine.view)
        }
        chrome.dragHeader.onRename = { [weak self] in self?.renameTerminal() }
        chrome.synchronizeInputButton.target = self
        chrome.synchronizeInputButton.action = #selector(toggleSynchronizationParticipation)
        chrome.menuButton.target = self
        chrome.menuButton.action = #selector(showActions(_:))
        chrome.closeButton.target = self
        chrome.closeButton.action = #selector(requestClose)
        chrome.relaunchButton.target = self
        chrome.relaunchButton.action = #selector(relaunch)
        chrome.onPointerEnter = { [weak self] in
            guard let self, settings.focusFollowMouse else { return }
            engine.view.window?.makeFirstResponder(engine.view)
        }
        if let restoredSize { chrome.setFrameSize(restoredSize) }
        view = chrome
        updateScrollZoom()
        updateHeader()
        updateSynchronizationButton()
        updateTitle()
        chrome.setStatus(exitMessage)
    }

    private func installEngineCallbacks() {
        engine.onTitleChange = { [weak self] _ in self?.updateTitle() }
        engine.onDirectoryChange = { [weak self] _ in
            self?.triggerState.removeAll()
            self?.updateAutomaticProfile()
        }
        engine.onOutputBytes = { [weak self] bytes in
            guard let self else { return }
            handleTriggerOutput(bytes)
            delegate?.terminalDidRenderOutput(self)
        }
        engine.onResize = { [weak self] in self?.updateTitle() }
        engine.onSelectionChanged = { [weak self] in
            guard let self, settings.copyOnSelect, engine.hasSelection else { return }
            engine.copySelectionToPasteboard()
        }
        engine.onCustomLink = { [weak self] match in
            guard let self, let window = engine.view.window else { return }
            HyperlinkCoordinator.run(match, in: window, directory: localWorkingDirectory, variables: titleVariables)
        }
        engine.onBell = { [weak self] in self?.ringBell() }
        engine.onPasteRequest = { [weak self] in self?.perform(.paste) }
        engine.onRawInput = { [weak self] bytes in
            guard let self else { return }
            hidePointerWhileTyping()
            broadcast(.raw(bytes))
        }
    }

    private func observeChanges() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .tilixSettingsChanged, object: settings, queue: .main) {
            [weak self] notification in
            switch notification.userInfo?["key"] as? String {
            case "process-monitor", "notify-on-process-complete": self?.configureActivity()
            case "enable-transparency": self?.updateTransparency()
            case "control-scroll-zoom": self?.updateScrollZoom()
            case "auto-hide-mouse":
                if let self, !settings.autoHideMouse { revealPointerIfHidden() }
            case "custom-hyperlinks": self?.configureHyperlinks()
            case "triggers": self?.configureTriggers()
            case "use-overlay-scrollbar":
                if let self { engine.setOverlayScrollbar(settings.useOverlayScrollbar) }
            case "terminal-title-style", "terminal-title-show-when-single": self?.updateHeader()
            default: break
            }
        })
        observers.append(center.addObserver(forName: ProfileStore.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.updateAutomaticProfile(reload: true)
        })
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didUpdateNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let self, let window = notification.object as? NSWindow else { return }
                if window === engine.view.window { updateFocus() }
                else if engine.view.window == nil { revealPointerIfHidden() }
            })
        }
    }

    func selectProfile(id: String) {
        selectedProfileID = profiles.allProfileIDs().contains(id) ? id : profiles.defaultProfileID
        encodingOverride = nil
        applyProfile(id: selectedProfileID)
    }

    private func updateAutomaticProfile(reload: Bool = false) {
        if !profiles.allProfileIDs().contains(selectedProfileID) { selectedProfileID = profiles.defaultProfileID }
        let location = reportedLocation
        let automatic = profiles.findProfileID(username: location.username, hostname: location.hostname, directory: location.directory)
        let active = automatic ?? selectedProfileID
        if reload || profileID != active { applyProfile(id: active) } else { updateTitle() }
    }

    private func applyProfile(id: String) {
        if profileID != id { encodingOverride = nil }
        profileID = id
        profile = profiles.profile(id: id)
        engine.setEncoding(terminalEncoding)
        let parts = profile.font.split(separator: " ")
        let points = parts.last.flatMap { Double($0) }.flatMap { (1...200).contains($0) ? $0 : nil }
        let family = (points == nil ? parts[...] : parts.dropLast()).joined(separator: " ")
        let size = points ?? 13
        baseFont = profile.useSystemFont
            ? .monospacedSystemFont(ofSize: 13, weight: .regular)
            : NSFont(name: family, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        updateFont()

        applyColors()
        engine.setEraseBindings(backspace: profile.backspaceBinding, delete: profile.deleteBinding)
        engine.setCursorShape(profile.cursorShape)
        engine.setCursorBlink(profile.cursorBlinkMode)
        engine.setScrollbackLines(profile.scrollbackUnlimited ? 0 : max(1, profile.scrollbackLines))
        configureHyperlinks()
        configureTriggers()
        configureActivity()
        engine.setOverlayScrollbar(settings.useOverlayScrollbar)
        engine.configureDisplay(showScrollbar: profile.showScrollbar, boldIsBright: profile.boldIsBright,
                                scrollOnInput: profile.scrollOnKeystroke, scrollOnOutput: profile.scrollOnOutput)
        dimOpacity = fraction(profile.dimTransparencyPercent)
        updateTransparency()
        updateFocus()
        updateTitle()
    }

    private func configureActivity() {
        activity.tracksProcesses = settings.processMonitor
        activity.tracksCompletions = settings.notifyOnProcessComplete
        activity.silenceInterval = monitorsSilence
            ? TimeInterval(max(1, profile.notifySilenceThreshold)) : nil
        if !settings.processMonitor, !activeProcess.isEmpty {
            activeProcess = ""
            updateTitle()
        }
    }

    private func configureTriggers() {
        let definitions = settings.triggers + profile.triggers
        guard definitions != triggerDefinitions else { return }
        pendingTriggerFlush?.cancel()
        triggerDefinitions = definitions
        triggers = TriggerEngine(entries: definitions)
    }

    private func handleTriggerOutput(_ bytes: ArraySlice<UInt8>) {
        guard phase == .running, !triggers.isEmpty else { return }
        pendingTriggerFlush?.cancel()
        let matches = triggers.receive(bytes, maximumLines: triggerLineLimit)
        if triggers.hasPendingLine {
            let generation = launchGeneration
            let flush = DispatchWorkItem { [weak self] in
                guard let self, phase == .running, launchGeneration == generation else { return }
                let matches = triggers.flushPendingLine(maximumLines: triggerLineLimit)
                applyTriggerMatches(matches)
            }
            pendingTriggerFlush = flush
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: flush)
        }
        applyTriggerMatches(matches)
    }

    private var triggerLineLimit: Int? {
        settings.triggerUnlimitLines ? nil : max(1, settings.triggersLines)
    }

    private func applyTriggerMatches(_ matches: [TriggerEngine.Match]) {
        for match in matches {
            let template = TitleFormatter.expand(match.template, values: titleVariables)
            let value = match.substitute(template)
            func parameters() -> [String: String] {
                value.split(separator: ";").reduce(into: [:]) { fields, part in
                    let pair = part.split(separator: "=", maxSplits: 1)
                    if pair.count == 2 { fields[String(pair[0]).trimmingCharacters(in: .whitespaces)] =
                        String(pair[1]).trimmingCharacters(in: .whitespaces) }
                }
            }
            switch match.action {
            case .updateState:
                for (key, value) in parameters() where ["hostname", "username", "directory"].contains(key) {
                    triggerState[key] = value
                }
                updateAutomaticProfile()
            case .title: overrideTitle = Self.nonEmpty(value)
            case .badge: overrideBadge = Self.nonEmpty(value)
            case .notification:
                let options = parameters()
                delegate?.terminalNotifyProcessComplete(self, summary: options["title"] ?? "Milix",
                                                         body: options["body"] ?? value)
            case .bell: ringBell()
            case .sendText: if !isReadOnly { engine.feed(value) }
            case .password: perform(.password)
            case .execute, .runProcess: runTrigger(match, template: template, returnOutput: match.action == .runProcess)
            }
        }
    }

    private func runTrigger(_ match: TriggerEngine.Match, template: String, returnOutput: Bool) {
        do {
            let args = try TerminalCommand.split(template).map(match.substitute)
            let command = try TerminalCommand.resolve(args.map(Bookmark.quote).joined(separator: " "),
                                                       environment: ProcessInfo.processInfo.environment, directory: localWorkingDirectory)
            guard let executable = command.first else { return }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = Array(command.dropFirst())
            if let localWorkingDirectory {
                process.currentDirectoryURL = URL(fileURLWithPath: localWorkingDirectory, isDirectory: true)
            }
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let pipe = returnOutput ? Pipe() : nil
            if let pipe { process.standardOutput = pipe } else { process.standardOutput = FileHandle.nullDevice }
            try process.run()
            guard let pipe else { return }
            let generation = launchGeneration
            DispatchQueue.global(qos: .utility).async { [weak self] in
                var captured = Data()
                while let data = try? pipe.fileHandleForReading.read(upToCount: 8192), !data.isEmpty {
                    if captured.count < 1_048_576 { captured.append(data.prefix(1_048_576 - captured.count)) }
                }
                let output = captured
                DispatchQueue.main.async { [weak self] in
                    guard let self, launchGeneration == generation, isRunning, !isReadOnly else { return }
                    engine.feedWireBytes(output)
                }
            }
        } catch { NSSound.beep() }
    }

    private func configureHyperlinks() {
        engine.configureHyperlinks(settings.customHyperlinks + profile.customHyperlinks)
    }

    private var terminalAppearance: NSAppearance {
        if let chrome, chrome.window != nil { return chrome.effectiveAppearance }
        return NSApplication.shared.effectiveAppearance
    }

    private func updateThemeColors(_ appearance: NSAppearance) {
        guard profile.useThemeColors, appearance != appliedThemeAppearance else { return }
        applyColors(appearance: appearance)
        engine.setBackgroundOpacity(backgroundOpacity)
    }

    private func applyColors(appearance: NSAppearance? = nil) {
        let appearance = appearance ?? terminalAppearance
        appliedThemeAppearance = profile.useThemeColors ? appearance : nil
        var foreground = TerminalColor(hex: profile.foregroundColor)
        var background = TerminalColor(hex: profile.backgroundColor)
        if profile.useThemeColors {
            appearance.performAsCurrentDrawingAppearance {
                foreground = themeColor(.textColor)
                background = themeColor(.textBackgroundColor)
            }
        }
        let fallbackPalette = TerminalColorPalette()
        let fallbackColors = fallbackPalette.palette
        let cursor = profile.cursorColorsSet ? TerminalColor(hex: profile.cursorBackgroundColor) : nil
        let cursorText = profile.cursorColorsSet ? TerminalColor(hex: profile.cursorForegroundColor) : nil
        engine.applyPalette(TerminalColorPalette(
            foreground: foreground,
            background: background,
            cursor: cursor ?? foreground,
            cursorText: cursorText ?? background ?? fallbackPalette.background,
            bold: profile.boldColorSet ? TerminalColor(hex: profile.boldColor) : nil,
            palette: profile.palette.prefix(fallbackColors.count).enumerated().map { index, value in
                TerminalColor(hex: value) ?? fallbackColors[index]
            },
            highlight: profile.highlightColorsSet ? TerminalColor(hex: profile.highlightBackgroundColor) : nil,
            highlightText: profile.highlightColorsSet ? TerminalColor(hex: profile.highlightForegroundColor) : nil
        ))
    }

    private func themeColor(_ color: NSColor) -> TerminalColor? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return TerminalColor(r: rgb.redComponent, g: rgb.greenComponent, b: rgb.blueComponent, a: rgb.alphaComponent)
    }

    private func updateScrollZoom() {
        chrome?.onZoomScroll = settings.controlScrollZoom ? { [weak self] increase in
            self?.perform(increase ? .zoomIn : .zoomOut)
        } : nil
    }

    private func updateFont() {
        let points = min(200, max(1, baseFont.pointSize * fontScale))
        let font = NSFont(descriptor: baseFont.fontDescriptor, size: points) ?? baseFont
        engine.setFont(font)
        engine.setCellHeightScale(profile.cellHeightScale)
        let width = ("M" as NSString).size(withAttributes: [.font: font]).width
        chrome?.setMargin(marginEnabled && profile.drawMargin > 0 ? ceil(width) * CGFloat(profile.drawMargin) : nil)
    }

    private func updateTransparency() {
        engine.setBackgroundOpacity(backgroundOpacity)
        delegate?.terminalDidChangeOpacity(self)
    }

    var showsTerminalHeader: Bool {
        let style = settings.terminalTitleStyle
        return style != .none && (!isSingleTerminal || settings.terminalTitleShowWhenSingle)
    }

    private func updateHeader() {
        chrome?.setHeader(visible: showsTerminalHeader, small: settings.terminalTitleStyle == .small)
    }

    private func updateSynchronizationButton() {
        guard let button = chrome?.synchronizeInputButton else { return }
        button.isHidden = !synchronizeInput
        button.state = synchronizeInputOverride ? .on : .off
        button.contentTintColor = synchronizeInputOverride ? .controlAccentColor : .secondaryLabelColor
        let label = UIStrings.text(synchronizeInputOverride
            ? "Disable input synchronization for this terminal"
            : "Enable input synchronization for this terminal")
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    @objc private func toggleSynchronizationParticipation() {
        perform(.syncInputOverride)
    }

    private func updateFocus() {
        let focused = engine.view.window?.isKeyWindow == true && engine.view.window?.firstResponder === engine.view
        if focused && !hadFocus {
            chrome?.bellIndicator.isHidden = true
        }
        if !focused { revealPointerIfHidden() }
        hadFocus = focused
        chrome?.setDimOpacity(focused ? 0 : dimOpacity)
    }

    private func hidePointerWhileTyping() {
        let terminal = engine.view
        guard settings.autoHideMouse, let window = terminal.window, window.isKeyWindow,
              window.firstResponder === terminal, let event = NSApp.currentEvent,
              event.type == .keyDown, event.window === window,
              !event.modifierFlags.contains(.command),
              terminal.visibleRect.contains(terminal.convert(window.mouseLocationOutsideOfEventStream, from: nil)) else { return }
        Self.pointerHidingTerminal = self
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    private func revealPointerIfHidden() {
        guard Self.pointerHidingTerminal === self else { return }
        Self.pointerHidingTerminal = nil
        NSCursor.setHiddenUntilMouseMoves(false)
    }

    private func ringBell() {
        if profile.terminalBell == .sound || profile.terminalBell == .iconSound { NSSound.beep() }
        if profile.terminalBell == .icon || profile.terminalBell == .iconSound {
            chrome?.bellIndicator.isHidden = false
        }
    }

    private var titleVariables: [String: String] {
        let title = Self.nonEmpty(engine.windowTitle) ?? "Terminal"
        let location = reportedLocation
        return [
            "title": title, "iconTitle": title, "id": String(terminalID), "terminalID": String(terminalID),
            "directory": location.directory, "hostname": location.hostname, "username": location.username,
            "activeProcess": activeProcess, "columns": String(engine.columns), "rows": String(engine.rows), "appName": "Milix"
        ]
    }

    private func updateTitle() {
        let values = titleVariables
        let updated = TitleFormatter.expand(Self.nonEmpty(overrideTitle) ?? profile.terminalTitle, values: values)
        let badgeText = TitleFormatter.expand(Self.nonEmpty(overrideBadge) ?? profile.badgeText, values: values)
        chrome?.badgeOverlay.display(BadgeRendererModel(text: badgeText, profile: profile))
        chrome?.titleField.stringValue = updated
        let location = reportedLocation
        if terminalTitle != updated || lastTitleLocation != location {
            terminalTitle = updated
            lastTitleLocation = location
            delegate?.terminalDidChangeTitle(self)
        }
    }

    func start(workingDirectory: String? = nil) throws {
        guard phase == .idle else { return }
        initialDirectory = workingDirectory ?? initialDirectory
        _ = view
        applyProfile(id: profileID)
        try launch()
    }

    private func launch() throws {
        let environment = ProcessInfo.processInfo.environment
        let custom = Self.nonEmpty(overrideCommand) ?? (profile.useCustomCommand ? Self.nonEmpty(profile.customCommand) : nil)
        do {
            let command = try custom.map { try TerminalCommand.resolve($0, environment: environment, directory: initialDirectory) }
                ?? TerminalShell.command(path: profile.shellPath, login: profile.loginShell, environment: environment)
            triggerState.removeAll()
            triggers = TriggerEngine(entries: triggerDefinitions)
            launchGeneration += 1
            let generation = launchGeneration
            engine.onExit = { [weak self] status in
                guard let self, launchGeneration == generation else { return }
                processExited(status)
            }
            phase = .running
            var launchEnvironment = settings.setProxyEnv ? TerminalProxyEnvironment.systemVariables(inherited: environment) : [:]
            if custom == nil { launchEnvironment["SHELL"] = command[0] }
            try engine.spawn(command: command, workingDirectory: initialDirectory, environment: launchEnvironment)
            activity.start()
            showStatus(nil)
            updateTitle()
        } catch {
            phase = .held
            engine.onExit = nil
            showStatus(error.localizedDescription)
            throw error
        }
    }

    private func processExited(_ status: Int32) {
        guard phase == .running else { return }
        revealPointerIfHidden()
        activity.stop()
        delegate?.terminalNotifyProcessComplete(self, summary: UIStrings.text("Terminal process exited"), body: String(status))
        guard phase == .running else { return }
        switch profile.exitAction {
        case .close:
            requestClose()
        case .restart:
            phase = .waiting
            let task = DispatchWorkItem { [weak self] in
                guard let self, phase == .waiting else { return }
                restart = nil
                try? launch()
            }
            restart = task
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(150), execute: task)
        case .hold:
            phase = .held
            showStatus(UIStrings.format("Process exited with status %d", status))
        }
    }

    @objc func relaunch() {
        guard phase == .held else { return }
        try? launch()
        engine.view.window?.makeFirstResponder(engine.view)
    }

    private func showStatus(_ message: String?) {
        exitMessage = message
        chrome?.setStatus(message)
    }

    func terminate() {
        revealPointerIfHidden()
        phase = .closed
        activity.stop()
        restart?.cancel()
        restart = nil
        engine.onExit = nil
        if engine.isRunning { engine.terminate() }
    }

    @objc private func requestClose() {
        terminate()
        delegate?.terminalRequestClose(self)
    }

    private func broadcast(_ event: SyncInputEvent) {
        guard synchronizeInput, synchronizeInputOverride, !isReadOnly else { return }
        delegate?.terminalSyncInput(self, event: event)
    }

    func receiveSynchronizedInput(_ event: SyncInputEvent) {
        guard !isReadOnly, synchronizeInputOverride else { return }
        switch event {
        case let .raw(data): engine.feed(data)
        case let .paste(text): engine.pasteText(text)
        case let .reset(clear): engine.reset(clear: clear)
        case .terminalNumber: engine.feed(String(terminalID))
        }
    }

    private func insertPaste(_ text: String) {
        guard !text.isEmpty, !isReadOnly, isRunning else { return }
        engine.pasteText(text)
        broadcast(.paste(text))
    }

    func snapshot() -> TerminalState {
        TerminalState(
            uuid: uuid, profileID: selectedProfileID, directory: localWorkingDirectory ?? "",
            width: (isViewLoaded ? view.bounds.size : restoredSize).map { Int($0.width) },
            height: (isViewLoaded ? view.bounds.size : restoredSize).map { Int($0.height) },
            maximized: isMaximized, overrideTitle: overrideTitle, overrideCommand: overrideCommand,
            overrideBadge: overrideBadge, isReadOnly: isReadOnly, synchronizeInputOverride: synchronizeInputOverride
        )
    }

    func perform(_ action: TerminalAction) {
        switch action {
        case .copy: if engine.hasSelection { engine.copySelectionToPasteboard() }
        case .paste, .pastePrimary: paste()
        case .selectAll: engine.selectAll()
        case .unselectAll: engine.unselectAll()
        case .zoomIn: fontScale = min(5, fontScale + 0.1); updateFont()
        case .zoomOut: fontScale = max(0.1, fontScale - 0.1); updateFont()
        case .zoomNormal: fontScale = 1; updateFont()
        case .reset: engine.reset(clear: false); broadcast(.reset(clear: false))
        case .resetAndClear: engine.reset(clear: true); broadcast(.reset(clear: true))
        case .readOnly: isReadOnly.toggle()
        case .splitRight, .splitDown:
            guard !isMaximized, let session = delegate as? SessionController else { return }
            session.addTerminal(relativeTo: uuid, orientation: action == .splitRight ? .horizontal : .vertical, side: .after)
        case .close: requestClose()
        case .detach: (delegate as? SessionController)?.detachTerminal(self)
        case .maximize: if !isSingleTerminal { delegate?.terminalRequestMaximize(self) }
        case .titleStyle:
            switch settings.terminalTitleStyle {
            case .normal: settings.terminalTitleStyle = .small
            case .small: settings.terminalTitleStyle = .none
            case .none: settings.terminalTitleStyle = .normal
            }
            updateHeader()
        case .scrollUp: engine.scroll(lines: -1)
        case .scrollDown: engine.scroll(lines: 1)
        case .pageUp: engine.scrollPage(up: true)
        case .pageDown: engine.scrollPage(up: false)
        case .editOverrides: editOverrides()
        case .toggleMargin: marginEnabled.toggle(); updateFont()
        case .find: chrome?.searchBar.show(settings: settings)
        case .findNext: search(.forward)
        case .findPrevious: search(.backward)
        case .advancedPaste: paste(advanced: true)
        case .bookmark:
            if let window = engine.view.window {
                BookmarkChooser.present(in: window) { [weak self] in
                    guard let self, !isReadOnly, isRunning else { return }
                    let command = $0 + (settings.bookmarkIncludeReturn ? "\r" : "")
                    engine.feed(command)
                    broadcast(.raw(Data(command.utf8)))
                }
            }
        case .addBookmark:
            if let window = engine.view.window { BookmarkEditor.add(in: window, directory: localWorkingDirectory) }
        case .password:
            if let window = engine.view.window, !isReadOnly, isRunning {
                PasswordPicker.present(in: window) { [weak self] in self?.insertPassword($0) }
            }
        case .insertNumber:
            if !isReadOnly {
                engine.feed(String(terminalID))
                broadcast(.terminalNumber)
            }
        case .saveScrollback: saveScrollback()
        case .fileBrowser:
            if let localWorkingDirectory { NSWorkspace.shared.open(URL(fileURLWithPath: localWorkingDirectory, isDirectory: true)) }
        case .monitorSilence:
            silenceOverride = !monitorsSilence
            activity.recordOutput()
            configureActivity()
        case .nextPrompt: if !engine.navigatePrompt(forward: true) { NSSound.beep() }
        case .previousPrompt: if !engine.navigatePrompt(forward: false) { NSSound.beep() }
        case .copyAsHTML:
            if let text = engine.getSelectedText() {
                let escaped = text.replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
                let board = NSPasteboard.general
                board.clearContents()
                board.setString(text, forType: .string)
                board.setString("<pre>" + escaped + "</pre>", forType: .html)
            }
        case .syncInputOverride: synchronizeInputOverride.toggle()
        }
    }

    func insertPassword(_ text: String) {
        guard !isReadOnly, isRunning else { return }
        // Direct feed avoids clipboard and synchronization of credentials.
        engine.feed(text + (settings.passwordIncludeReturn ? "\r" : ""))
    }

    private func saveScrollback() {
        guard let window = engine.view.window, window.attachedSheet == nil else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "terminal.txt"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do { try engine.scrollbackData().write(to: url, options: .atomic) }
            catch { DispatchQueue.main.async { NSAlert(error: error).beginSheetModal(for: window) } }
        }
    }

    private func renameTerminal() {
        guard let window = engine.view.window, window.attachedSheet == nil else { return }
        RenameSheet.show(title: UIStrings.text("Rename Terminal"), initial: overrideTitle ?? terminalTitle, in: window) { [weak self] name in
            guard let self else { return }
            overrideTitle = Self.nonEmpty(name)
            engine.view.window?.makeFirstResponder(engine.view)
        }
    }

    private func editOverrides() {
        guard let window = engine.view.window, window.attachedSheet == nil else { return }
        let title = NSTextField(string: overrideTitle ?? "")
        let command = NSTextField(string: overrideCommand ?? "")
        let badge = NSTextField(string: overrideBadge ?? "")
        let fields = NSGridView(views: [
            [NSTextField(labelWithString: UIStrings.text("Title")), title],
            [NSTextField(labelWithString: UIStrings.text("Command")), command],
            [NSTextField(labelWithString: UIStrings.text("Badge")), badge]
        ])
        title.widthAnchor.constraint(greaterThanOrEqualToConstant: 275).isActive = true
        let alert = NSAlert()
        alert.messageText = UIStrings.text("Terminal Overrides")
        alert.accessoryView = fields
        alert.addButton(withTitle: UIStrings.text("Save"))
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            overrideTitle = Self.nonEmpty(title.stringValue)
            overrideCommand = Self.nonEmpty(command.stringValue)
            overrideBadge = Self.nonEmpty(badge.stringValue)
        }
    }

    private func search(_ direction: SearchDirection) {
        guard let bar = chrome?.searchBar else { return }
        if bar.isHidden { bar.show(settings: settings) }
        bar.perform(direction)
    }

    private func paste(advanced: Bool = false) {
        let board = NSPasteboard.general
        guard !isReadOnly, let source = Self.nonEmpty(board.string(forType: .string)) else { return }
        let window = engine.view.window
        if let window, advanced || settings.pasteAdvancedDefault {
            AdvancedPasteViewController.present(text: source, settings: settings, in: window) { [weak self] in
                guard let self, !isReadOnly, phase != .closed else { return }
                insertPaste($0)
            }
            return
        }
        let transform = AdvancedPasteTransformer(stripFirstCharacter: settings.pasteStripFirstChar,
                                                 stripTrailingWhitespace: settings.pasteStripTrailingWhitespace)
        let text = transform.transform(source)
        guard settings.unsafePasteAlert, text.contains(where: { $0.isNewline }), let window else {
            insertPaste(text)
            return
        }
        guard window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = UIStrings.text("Paste multiple lines into the terminal?")
        alert.informativeText = UIStrings.text("The pasted text may execute commands.")
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.addButton(withTitle: UIStrings.text("Paste"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, !isReadOnly, phase != .closed, response == .alertSecondButtonReturn else { return }
            insertPaste(text)
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        value.flatMap { $0.isEmpty ? nil : $0 }
    }

    private func fraction(_ percent: Int) -> Double {
        Double(max(0, min(100, percent))) / 100
    }
}
