import AppKit
import SwiftTerm
import MilixCore

final class SwiftTermEngine: TerminalWidgetEngine, LocalProcessTerminalViewDelegate {
    private final class ProcessView: LocalProcessTerminalView {
        var allowsCursorBlink = false

        override func cursorStyleChanged(source: Terminal, newStyle: CursorStyle) {
            if !allowsCursorBlink {
                let steady: CursorStyle
                switch newStyle {
                case .blinkBlock: steady = .steadyBlock
                case .blinkUnderline: steady = .steadyUnderline
                case .blinkBar: steady = .steadyBar
                default:
                    super.cursorStyleChanged(source: source, newStyle: newStyle)
                    return
                }
                source.setCursorStyle(steady)
                return
            }
            super.cursorStyleChanged(source: source, newStyle: newStyle)
        }

        var onApplicationNotification: ((String, String) -> Void)?

        override func notify(source: Terminal, title: String, body: String) {
            onApplicationNotification?(title, body)
        }

        var onIconTitleChange: ((String) -> Void)?

        override func setTerminalIconTitle(source: Terminal, title: String) {
            onIconTitleChange?(title)
        }

        var onOutput: (() -> Void)?
        var onRenderedOutput: (() -> Void)?
        var onPendingOutputChange: ((Bool) -> Void)?
        private var pendingOutput = false {
            didSet {
                if pendingOutput != oldValue { onPendingOutputChange?(pendingOutput) }
            }
        }
        var onShellSignal: ((ShellSignalParser.Signal) -> Void)?
        var signalParser = ShellSignalParser()
        var onInput: ((ArraySlice<UInt8>, Bool) -> Void)?
        var onKeyInput: ((NSEvent) -> Void)?
        var onCommittedText: ((String, NSEvent?) -> Void)?
        private var processingKeyEvent = false
        private var printableKey: NSEvent?
        private var committedKeyCodes: Set<UInt16> = []
        var suppressInputBroadcast = false
        var onBell: (() -> Void)?
        var onSelection: (() -> Void)?
        var onPasteRequest: (() -> Void)?
        private var charset: TerminalCharset?
        private var encoding = TerminalCharset.utf8

        func setEncoding(_ name: String, reset: Bool = false) {
            guard reset || name != encoding else { return }
            encoding = name
            getTerminal().usesUTF8ForAmbiguousWidth = name == TerminalCharset.utf8
            charset = name == TerminalCharset.utf8 ? nil : TerminalCharset(name)
        }

        func resetEncoding() { setEncoding(encoding, reset: true) }

        func sendUTF8(_ bytes: ArraySlice<UInt8>) {
            if let charset { process.send(data: charset.encode(bytes)[...]) }
            else { process.send(data: bytes) }
        }

        private var growsHistory = false
        var showsHistoryScroller = true
        var usesAutomaticHistoryScroller = true

        func refreshHistoryScroller() {
            if !isViewingHistory { pendingOutput = false }
            guard let scroller = subviews.first(where: { $0 is NSScroller }) as? NSScroller else { return }
            // The overlay style fades independently of the amount of history. Keep its narrow
            // gutter, but draw a persistent native thumb while scrollback is available.
            if scroller.scrollerStyle != .legacy { scroller.scrollerStyle = .legacy }
            let visible: CGFloat = !usesAutomaticHistoryScroller || canScroll ? 1 : 0
            if scroller.isHidden == showsHistoryScroller { scroller.isHidden = !showsHistoryScroller }
            if scroller.alphaValue != visible { scroller.alphaValue = visible }
        }

        func setHistoryLimit(_ lines: Int) {
            let terminal = getTerminal()
            growsHistory = lines <= 0
            let capacity = growsHistory ? max(1024, terminal.options.scrollback) : lines
            if capacity != terminal.options.scrollback { changeScrollback(capacity) }
            reserveNormalScroll()
            refreshHistoryScroller()
        }

        override func scrolled(source: Terminal, yDisp: Int) {
            reserveNormalScroll(in: source)
            super.scrolled(source: source, yDisp: yDisp)
            refreshHistoryScroller()
        }

        private var isViewingHistory: Bool { canScroll && scrollPosition < 1 }

        override func scrolled(source: TerminalView, position: Double) {
            super.scrolled(source: source, position: position)
            refreshHistoryScroller()
        }

        override func bufferActivated(source: Terminal) {
            super.bufferActivated(source: source)
            refreshHistoryScroller()
        }

        private func reserveNormalScroll(in source: Terminal? = nil) {
            guard growsHistory else { return }
            let terminal = source ?? getTerminal()
            guard !terminal.isCurrentBufferAlternate else { return }
            let capacity = terminal.buffer.getCorrectBufferLength(terminal.rows)
            if terminal.bufferLine(atRow: capacity - 1) != nil {
                expandHistory(in: terminal, to: terminal.options.scrollback + 1)
            }
        }

        private func expandHistory(in terminal: Terminal, to required: Int) {
            let maximum = Int(Int32.max) - terminal.rows
            let current = terminal.options.scrollback
            guard required > current, maximum > current else { return }
            terminal.changeScrollback(min(maximum, max(required, current * 2)))
        }

        func reserveHistoryForResize(columns: Int) {
            guard growsHistory, columns >= 2 else { return }
            let terminal = getTerminal()
            guard terminal.rewrapOnResize, columns < terminal.cols else { return }
            let capacity = terminal.options.scrollback + terminal.rows
            var occupied = capacity
            if !terminal.isCurrentBufferAlternate {
                var lower = 0
                while lower < occupied {
                    let middle = (lower + occupied) / 2
                    if terminal.bufferLine(atRow: middle) != nil { lower = middle + 1 }
                    else { occupied = middle }
                }
            }
            // Wide glyphs may leave the last cell of a wrapped row unused.
            let rowsPerOldRow = (terminal.cols + columns - 2) / (columns - 1)
            expandHistory(in: terminal, to: occupied * rowsPerOldRow)
        }

        private func reserveHistoryForResize(width: CGFloat, cellWidth: CGFloat) {
            guard growsHistory, cellWidth >= 1, width.isFinite else { return }
            let terminal = getTerminal()
            let scrollerWidth = max(0, getOptimalFrameSize().width - CGFloat(terminal.cols) * caretFrame.width)
            let columns = max(2, Int(max(0, width - scrollerWidth) / cellWidth))
            reserveHistoryForResize(columns: columns)
        }

        override func setFrameSize(_ newSize: NSSize) {
            if growsHistory && newSize != .zero { reserveHistoryForResize(width: newSize.width, cellWidth: caretFrame.width) }
            super.setFrameSize(newSize)
            refreshHistoryScroller()
        }

        func setTerminalFont(_ newFont: NSFont) {
            guard newFont != font else { return }
            reserveHistoryForFont(newFont, widthScale: cellWidthScale)
            font = newFont
        }

        func setCellWidthScale(_ scale: CGFloat) {
            guard cellWidthScale != scale else { return }
            reserveHistoryForFont(font, widthScale: scale)
            cellWidthScale = scale
            refreshHistoryScroller()
        }

        private func reserveHistoryForFont(_ font: NSFont, widthScale: CGFloat) {
            guard growsHistory, frame.width > 0, frame.height > 0 else { return }
            let scale = window?.backingScaleFactor ?? 1
            let glyphWidth = font.advancement(forGlyph: font.glyph(withName: "W")).width * widthScale
            let width = max(1, (glyphWidth * scale).rounded() / scale)
            reserveHistoryForResize(width: frame.width, cellWidth: width)
        }

        var readOnly = false
        var scrollOnInput = true
        var scrollOnOutput = false

        var matcher = HyperlinkMatcher(entries: [])
        var onCustomLink: ((HyperlinkMatcher.Match) -> Void)?
        private var mouseOrigin: NSPoint?

        var backspaceBinding = EraseBinding.asciiDelete
        var deleteBinding = EraseBinding.deleteSequence

        func handleEraseKey(_ event: NSEvent) -> Bool {
            let modifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
            guard (event.keyCode == 51 || event.keyCode == 117),
                  event.modifierFlags.intersection(modifiers).isEmpty,
                  getTerminal().keyboardEnhancementFlags.isEmpty, !hasMarkedText() else { return false }
            if readOnly { return true }
            selectNone()
            let backward = event.keyCode == 51
            let bytes = eraseBytes(for: backward ? backspaceBinding : deleteBinding, backward: backward)
            deliverInput(bytes[...], encode: false, broadcastBytes: false)
            if !suppressInputBroadcast { onKeyInput?(event) }
            return true
        }

        private func eraseBytes(for binding: EraseBinding, backward: Bool) -> [UInt8] {
            let deleteSequence: [UInt8] = [27, 91, 51, 126]
            switch binding {
            case .asciiBackspace: return [8]
            case .asciiDelete: return [127]
            case .deleteSequence: return deleteSequence
            case .auto where !backward: return deleteSequence
            case .auto, .tty:
                var attributes = termios()
                if process.childfd >= 0, tcgetattr(process.childfd, &attributes) == 0 {
                    let erase = withUnsafeBytes(of: attributes.c_cc) { $0[Int(VERASE)] }
                    if Int(erase) != fpathconf(process.childfd, _PC_VDISABLE) { return [erase] }
                }
                return backward ? [127] : deleteSequence
            }
        }

        override func mouseDown(with event: NSEvent) {
            mouseOrigin = event.locationInWindow
            super.mouseDown(with: event)
        }

        var onContextMenu: ((TerminalMenuLink?) -> NSMenu?)?

        override func menu(for event: NSEvent) -> NSMenu? {
            if event.type == .rightMouseDown && reportsRightMouseDown(event) { return nil }
            guard let onContextMenu else { return super.menu(for: event) }
            window?.makeFirstResponder(self)
            let point = event.locationInWindow
            if let (line, offset) = lineAndOffset(at: point),
               let match = matcher.find(in: line, utf16Offset: offset), let address = match.groups.first {
                return onContextMenu(TerminalMenuLink(address: address) { [weak self] in self?.onCustomLink?(match) })
            }
            guard let cell = cell(at: point) else { return onContextMenu(nil) }
            let terminal = getTerminal()
            let explicit = terminal.link(at: .screen(cell), mode: .explicitOnly)
            let detected = explicit ?? terminal.link(at: .screen(cell), mode: .explicitAndImplicit)
            if explicit == nil, detected.flatMap({ URL(string: $0)?.scheme }) == nil,
               let (line, offset) = lineAndOffset(at: point),
               let link = HyperlinkCoordinator.supplementalLink(in: line, offset: offset) {
                return onContextMenu(TerminalMenuLink(address: link.address) { _ = HyperlinkCoordinator.open(link.url) })
            }
            guard let link = detected else { return onContextMenu(nil) }
            return onContextMenu(TerminalMenuLink(address: link) { [weak self] in
                guard let self else { return }
                requestOpenLink(source: self, link: link, params: [:])
            })
        }

        override func mouseUp(with event: NSEvent) {
            defer { mouseOrigin = nil }
            let point = event.locationInWindow
            if event.modifierFlags.contains(.command), let origin = mouseOrigin,
               hypot(origin.x - point.x, origin.y - point.y) < 4,
               let (line, offset) = lineAndOffset(at: point) {
                if let match = matcher.find(in: line, utf16Offset: offset), let onCustomLink {
                    onCustomLink(match)
                    return
                }
                if let cell = cell(at: point), let link = HyperlinkCoordinator.supplementalLink(in: line, offset: offset) {
                    let terminal = getTerminal()
                    let detected = terminal.link(at: .screen(cell), mode: .explicitAndImplicit)
                    if terminal.link(at: .screen(cell), mode: .explicitOnly) == nil,
                       detected.flatMap({ URL(string: $0)?.scheme }) == nil {
                        _ = HyperlinkCoordinator.open(link.url)
                        return
                    }
                }
                if HyperlinkCoordinator.openLocalPath(in: line, offset: offset) { return }
            }
            super.mouseUp(with: event)
        }

        override func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
            if let url = URL(string: link), url.isFileURL {
                _ = HyperlinkCoordinator.open(link, in: window)
            } else {
                super.requestOpenLink(source: source, link: link, params: params)
            }
        }

        private func cell(at point: NSPoint) -> SwiftTerm.Position? {
            screenCell(at: convert(point, from: nil))
        }

        private func lineAndOffset(at point: NSPoint) -> (String, Int)? {
            guard let cell = cell(at: point), let line = getTerminal().getLine(row: cell.row) else { return nil }
            let text = line.translateToString(trimRight: true, skipNullCellsFollowingWide: true)
            let prefix = cell.col == 0 ? "" : line.translateToString(endCol: cell.col, skipNullCellsFollowingWide: true)
            return (text, prefix.utf16.count)
        }

        override func paste(_ sender: Any) {
            if let onPasteRequest { onPasteRequest() } else { super.paste(sender) }
        }

        func pasteConfirmed() { super.paste(self) }

        override func send(source: Terminal, data: ArraySlice<UInt8>) {
            process.send(data: data)
        }

        override func dataReceived(slice: ArraySlice<UInt8>) {
            let decoded = charset.map { $0.decode(slice)[...] } ?? slice
            guard !decoded.isEmpty else { return }
            super.dataReceived(slice: decoded)
            onOutput?()
            onRenderedOutput?()
            if let onShellSignal { signalParser.collect(decoded).forEach(onShellSignal) }
            if scrollOnOutput { scrollTo(row: Int.max) }
            else if isViewingHistory { pendingOutput = true }
            refreshHistoryScroller()
        }

        override func keyDown(with event: NSEvent) {
            if !event.isARepeat { committedKeyCodes.remove(event.keyCode) }
            let previous = printableKey
            printableKey = nil
            if !hasMarkedText(), event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
               !isSynchronizableKey(event) {
                printableKey = event
            }
            defer { printableKey = previous }
            handleKeyEvent(event) { super.keyDown(with: event) }
        }

        override func keyUp(with event: NSEvent) {
            if committedKeyCodes.remove(event.keyCode) != nil {
                super.keyUp(with: event)
                if !readOnly, !suppressInputBroadcast { onKeyInput?(event) }
            } else {
                handleKeyEvent(event) { super.keyUp(with: event) }
            }
        }

        override func flagsChanged(with event: NSEvent) {
            let previous = processingKeyEvent
            processingKeyEvent = true
            super.flagsChanged(with: event)
            processingKeyEvent = previous
            if !previous, !hasMarkedText(), !readOnly, !suppressInputBroadcast { onKeyInput?(event) }
        }

        private func isSynchronizableKey(_ event: NSEvent) -> Bool {
            switch event.keyCode {
            case 36, 48, 51, 53, 117: return true // Return, Tab, Backspace, Escape, forward Delete.
            default:
                return event.modifierFlags.contains(.control)
                    || (optionAsMetaKey && event.modifierFlags.contains(.option))
                    || isTerminalFunctionalKey(event)
            }
        }

        private func handleKeyEvent(_ event: NSEvent, perform: () -> Void) {
            // Text composed through AppKit is synchronized after it is committed.
            guard !processingKeyEvent, !hasMarkedText(), !event.modifierFlags.contains(.command),
                  isSynchronizableKey(event) else {
                perform()
                return
            }
            processingKeyEvent = true
            perform()
            processingKeyEvent = false
            if !readOnly, !suppressInputBroadcast { onKeyInput?(event) }
        }

        func replayKeyInput(_ event: NSEvent) {
            let previous = suppressInputBroadcast
            suppressInputBroadcast = true
            defer { suppressInputBroadcast = previous }
            if event.type == .flagsChanged {
                sendModifierKeyEvent(event)
            } else if event.type == .keyUp {
                super.keyUp(with: event)
            } else if !handleEraseKey(event) {
                super.keyDown(with: event)
            }
        }

        override func insertText(_ string: Any, replacementRange: NSRange) {
            guard !processingKeyEvent, !suppressInputBroadcast, !readOnly, let text = string as? String,
                  !text.isEmpty, text.unicodeScalars.allSatisfy({ $0.value >= 32 && !(127...159).contains($0.value) }) else {
                super.insertText(string, replacementRange: replacementRange)
                return
            }
            let key = !hasMarkedText() && text.unicodeScalars.count == 1 && printableKey?.characters == text
                ? printableKey : nil
            if let key { committedKeyCodes.insert(key.keyCode) }
            processingKeyEvent = true
            super.insertText(string, replacementRange: replacementRange)
            processingKeyEvent = false
            onCommittedText?(text, key)
        }

        func replayCommittedText(_ text: String, key: NSEvent?) {
            let previous = suppressInputBroadcast
            suppressInputBroadcast = true
            defer { suppressInputBroadcast = previous }
            sendCommittedText(text, key: key)
        }

        override func send(source: TerminalView, data: ArraySlice<UInt8>) {
            deliverInput(data, encode: true, broadcastBytes: !processingKeyEvent)
        }

        private func deliverInput(_ data: ArraySlice<UInt8>, encode: Bool, broadcastBytes: Bool) {
            guard !readOnly else { return }
            if scrollOnInput { scrollTo(row: Int.max) }
            if encode { sendUTF8(data) } else { process.send(data: data) }
            if !suppressInputBroadcast { onInput?(data, broadcastBytes) }
        }

        override func bell(source: Terminal) {
            onBell?()
        }

        override func selectionChanged(source: Terminal) {
            super.selectionChanged(source: source)
            onSelection?()
        }
    }

    private let terminalView = ProcessView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
    private var cursorShape: CursorShape = .block
    private var blinkMode: CursorBlinkMode = .off
    let uuid: String
    var view: NSView { terminalView }
    var onContextMenu: ((TerminalMenuLink?) -> NSMenu?)? {
        get { terminalView.onContextMenu }
        set { terminalView.onContextMenu = newValue }
    }
    var columns: Int { terminalView.getTerminal().cols }
    var rows: Int { terminalView.getTerminal().rows }
    var isRunning: Bool { terminalView.process.running }
    private static let childReaper = DispatchQueue(label: "io.github.milix.Milix.pty-reaper")
    private var childAwaitingCleanup: pid_t?
    private var launchesShell = true
    var foregroundProcess: (foreground: Int32, shell: Int32)? {
        guard isRunning else { return nil }
        let process = terminalView.process!
        let foreground = tcgetpgrp(process.childfd)
        return (foreground > 0 ? foreground : process.shellPid, process.shellPid)
    }

    private(set) var directoryHost: String?
    private(set) var directoryUser: String?

    var onPendingOutputChange: ((Bool) -> Void)? {
        get { terminalView.onPendingOutputChange }
        set { terminalView.onPendingOutputChange = newValue }
    }

    var onRenderedOutput: (() -> Void)? {
        get { terminalView.onRenderedOutput }
        set { terminalView.onRenderedOutput = newValue }
    }

    var onOutput: (() -> Void)? {
        get { terminalView.onOutput }
        set { terminalView.onOutput = newValue }
    }
    var onApplicationNotification: ((String, String) -> Void)? {
        get { terminalView.onApplicationNotification }
        set { terminalView.onApplicationNotification = newValue }
    }

    var onShellSignal: ((ShellSignalParser.Signal) -> Void)? {
        get { terminalView.onShellSignal }
        set { terminalView.onShellSignal = newValue }
    }

    var isBusy: Bool {
        guard isRunning else { return false }
        let process = terminalView.process!
        let foreground = tcgetpgrp(process.childfd)
        return !launchesShell || (foreground > 0 && foreground != process.shellPid)
    }
    var hasSelection: Bool { terminalView.selectionActive }
    private(set) var windowTitle: String?
    private(set) var iconTitle: String?
    private(set) var currentDirectory: String?
    private(set) var localWorkingDirectory: String?

    var onTitleChange: ((String) -> Void)?
    var onDirectoryChange: ((String) -> Void)?
    var onBell: (() -> Void)?
    var onExit: ((Int32) -> Void)?
    var onCommit: ((String) -> Void)?
    var onSelectionChanged: (() -> Void)?

    var onRawInput: ((Data) -> Void)?
    var onKeyInput: ((NSEvent) -> Void)?
    var onCommittedText: ((String, NSEvent?) -> Void)?
    func replayCommittedText(_ text: String, key: NSEvent?) { terminalView.replayCommittedText(text, key: key) }
    func replayKeyInput(_ event: NSEvent) { terminalView.replayKeyInput(event) }
    var onResize: (() -> Void)?
    var onPasteRequest: (() -> Void)?

    init(uuid: String = UUID().uuidString) {
        self.uuid = uuid
        terminalView.processDelegate = self
        terminalView.onIconTitleChange = { [weak self] title in
            guard let self else { return }
            iconTitle = title
            onTitleChange?(windowTitle ?? "")
        }
        terminalView.onCommittedText = { [weak self] text, key in self?.onCommittedText?(text, key) }
        terminalView.onKeyInput = { [weak self] event in self?.onKeyInput?(event) }
        terminalView.onInput = { [weak self] bytes, broadcastBytes in
            guard let self else { return }
            if broadcastBytes { onRawInput?(Data(bytes)) }
            if let onCommit, let text = String(bytes: bytes, encoding: .utf8) { onCommit(text) }
        }
        terminalView.onBell = { [weak self] in self?.onBell?() }
        terminalView.onSelection = { [weak self] in self?.onSelectionChanged?() }
        terminalView.onPasteRequest = { [weak self] in
            guard let self else { return }
            if let onPasteRequest { onPasteRequest() } else { terminalView.pasteConfirmed() }
        }
    }

    enum LaunchError: LocalizedError {
        case alreadyRunning
        case invalidExecutable
        case failedToStart

        var errorDescription: String? {
            switch self {
            case .alreadyRunning: return "A terminal process is already running."
            case .invalidExecutable: return "The terminal command is not executable."
            case .failedToStart: return "The terminal process could not start."
            }
        }
    }

    func spawn(command: [String], workingDirectory: String?, environment: [String: String]) throws {
        guard !isRunning else { throw LaunchError.alreadyRunning }
        guard let executable = command.first, FileManager.default.isExecutableFile(atPath: executable) else {
            throw LaunchError.invalidExecutable
        }

        var variables = ProcessInfo.processInfo.environment
        variables["TERM"] = "xterm-256color"
        variables["COLORTERM"] = "truecolor"
        // The launcher may suppress colors for its own output. A new PTY advertises color.
        // An explicit child override or the shell's startup files can still set NO_COLOR.
        variables.removeValue(forKey: "NO_COLOR")
        variables["LANG"] = variables["LANG"] ?? "en_US.UTF-8"
        variables["TILIX_ID"] = uuid
        variables.merge(environment) { _, override in override }

        let directory = workingDirectory ?? FileManager.default.homeDirectoryForCurrentUser.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: directory])
        }
        let shell = URL(fileURLWithPath: executable).lastPathComponent
        launchesShell = TerminalShell.isKnownExecutableName(shell)
            && !command.dropFirst().contains(where: { $0 == "-c" || !$0.hasPrefix("-") })
        windowTitle = nil
        iconTitle = nil
        terminalView.signalParser = ShellSignalParser()
        terminalView.resetEncoding()
        terminalView.getTerminal().applyAmbiguousCharacterWidth()
        terminalView.startProcess(
            executable: executable,
            args: Array(command.dropFirst()),
            environment: variables.map { "\($0.key)=\($0.value)" },
            currentDirectory: directory
        )
        guard isRunning else { throw LaunchError.failedToStart }
        childAwaitingCleanup = terminalView.process.shellPid
        currentDirectory = directory
        localWorkingDirectory = directory
        directoryHost = nil
        directoryUser = nil
    }

    func terminate() {
        if isRunning { terminalView.terminate() }
        reapUnreportedChild(sendHangup: true)
    }

    deinit { reapUnreportedChild(sendHangup: false) }

    private func reapUnreportedChild(sendHangup: Bool) {
        guard let pid = childAwaitingCleanup, pid > 0 else { return }
        childAwaitingCleanup = nil
        guard Self.reap(pid: pid, options: WNOHANG) == 0 else { return }
        if sendHangup {
            // Interactive shells may ignore SIGTERM, but handle a terminal hangup.
            kill(pid, SIGHUP)
        }
        let monitor = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: Self.childReaper)
        monitor.setEventHandler {
            _ = Self.reap(pid: pid, options: 0)
            monitor.cancel()
        }
        monitor.activate()
        Self.childReaper.async {
            // The child may already have exited before the monitor was installed.
            if Self.reap(pid: pid, options: WNOHANG) != 0 { monitor.cancel() }
        }
    }

    private static func reap(pid: pid_t, options: Int32) -> pid_t {
        var result: pid_t
        repeat { result = waitpid(pid, nil, options) } while result == -1 && errno == EINTR
        return result
    }
    func setTextBlinkMode(_ mode: TextBlinkMode) {
        switch mode {
        case .never: terminalView.textBlinkPolicy = .never
        case .focused: terminalView.textBlinkPolicy = .focused
        case .unfocused: terminalView.textBlinkPolicy = .unfocused
        case .always: terminalView.textBlinkPolicy = .always
        }
    }

    func setAllowsBoldText(_ allowed: Bool) { terminalView.allowsBoldText = allowed }

    func setWordCharacterExceptions(_ exceptions: String) {
        terminalView.getTerminal().setWordCharacterExceptions(exceptions)
    }

    func setAmbiguousWidth(_ width: CjkWidth) {
        terminalView.getTerminal().prefersWideAmbiguousCharacters = width == .wide
    }

    func setEncoding(_ name: String) { terminalView.setEncoding(name) }
    func feed(_ text: String) { feed(Data(text.utf8)) }
    func feed(_ data: Data) {
        guard !terminalView.readOnly else { return }
        if terminalView.scrollOnInput { terminalView.scrollTo(row: Int.max) }
        terminalView.sendUTF8(Array(data)[...])
    }

    func feedWireBytes(_ data: Data) {
        guard !terminalView.readOnly else { return }
        terminalView.process.send(data: Array(data)[...])
    }

    static func handleEraseKey(_ event: NSEvent) -> Bool {
        guard let window = event.window, window.attachedSheet == nil,
              let terminal = window.firstResponder as? ProcessView else { return false }
        return terminal.handleEraseKey(event)
    }

    func setEraseBindings(backspace: EraseBinding, delete: EraseBinding) {
        terminalView.backspaceBinding = backspace
        terminalView.deleteBinding = delete
    }

    func setReadOnly(_ readOnly: Bool) { terminalView.readOnly = readOnly }
    func setOverlayScrollbar(_ enabled: Bool) {
        terminalView.usesAutomaticHistoryScroller = enabled
        terminalView.scrollerStyle = enabled ? .overlay : .legacy
        terminalView.refreshHistoryScroller()
        terminalView.setFrameSize(terminalView.frame.size)
    }

    func setCellWidthScale(_ scale: Double) {
        terminalView.setCellWidthScale(scale.isFinite ? min(2, max(1, scale)) : 1)
    }

    var cellWidth: CGFloat? {
        let width = terminalView.caretFrame.width
        return width > 0 ? width : nil
    }

    func setCellHeightScale(_ scale: Double) {
        let spacing = scale.isFinite ? min(2, max(1, scale)) : 1
        if terminalView.lineSpacing != spacing { terminalView.lineSpacing = spacing }
    }

    func setBackgroundOpacity(_ opacity: Double) { terminalView.backgroundOpacity = opacity }

    func setRewrapOnResize(_ enabled: Bool) {
        terminalView.getTerminal().rewrapOnResize = enabled
    }

    func viewSize(columns: Int, rows: Int) -> NSSize? {
        terminalView.viewSize(columns: columns, rows: rows)
    }

    func configureDisplay(showScrollbar: Bool, boldIsBright: Bool, scrollOnInput: Bool, scrollOnOutput: Bool) {
        terminalView.useBrightColors = boldIsBright
        terminalView.scrollOnInput = scrollOnInput
        terminalView.scrollOnOutput = scrollOnOutput
        terminalView.showsHistoryScroller = showScrollbar
        terminalView.refreshHistoryScroller()
        terminalView.setFrameSize(terminalView.frame.size)
    }

    func unselectAll() { terminalView.selectNone() }

    func reset(clear: Bool) {
        if clear {
            terminalView.feed(text: "\u{1B}c")
        } else {
            terminalView.feed(text: "\u{1B}[!p")
        }
        terminalView.refreshHistoryScroller()
    }

    func scroll(lines: Int) {
        if lines < 0 { terminalView.scrollUp(lines: -lines) }
        else { terminalView.scrollDown(lines: lines) }
    }

    func scrollPage(up: Bool) {
        if up { terminalView.pageUp() } else { terminalView.pageDown() }
    }

    func setSize(columns: Int, rows: Int) {
        guard (1...Int(UInt16.max)).contains(columns), (1...Int(UInt16.max)).contains(rows) else { return }
        terminalView.reserveHistoryForResize(columns: max(2, columns))
        terminalView.resize(cols: columns, rows: rows)
    }

    func applyPalette(_ palette: TerminalColorPalette) {
        func nativeColor(_ color: TerminalColor) -> NSColor {
            NSColor(srgbRed: color.r, green: color.g, blue: color.b, alpha: color.a)
        }
        terminalView.nativeForegroundColor = nativeColor(palette.foreground)
        terminalView.nativeBackgroundColor = nativeColor(palette.background)
        terminalView.caretColor = nativeColor(palette.cursor)
        terminalView.caretTextColor = palette.cursorText.map(nativeColor)
        terminalView.selectedTextBackgroundColor = palette.highlight.map(nativeColor) ?? .selectedTextBackgroundColor
        terminalView.selectedTextForegroundColor = palette.highlightText.map(nativeColor) ?? .selectedTextColor

        let colors = Array((palette.palette + TerminalColorPalette().palette.dropFirst(palette.palette.count)).prefix(16))
        terminalView.installColors(colors.map {
            Color(red: component($0.r), green: component($0.g), blue: component($0.b))
        })
        terminalView.nativeBoldColor = palette.boldOverride.map(nativeColor)
    }

    private func component(_ value: Double) -> UInt16 {
        guard value.isFinite else { return 0 }
        return UInt16((min(1, max(0, value)) * Double(UInt16.max)).rounded())
    }

    func setFont(_ font: NSFont) { terminalView.setTerminalFont(font) }

    func setCursorShape(_ shape: CursorShape) {
        cursorShape = shape
        updateCursorStyle()
    }

    func setCursorBlink(_ mode: CursorBlinkMode) {
        blinkMode = mode
        terminalView.allowsCursorBlink = mode == .on
        updateCursorStyle()
    }

    private func updateCursorStyle() {
        let blinking = blinkMode == .on
        let style: CursorStyle
        switch cursorShape {
        case .block: style = blinking ? .blinkBlock : .steadyBlock
        case .ibeam: style = blinking ? .blinkBar : .steadyBar
        case .underline: style = blinking ? .blinkUnderline : .steadyUnderline
        }
        terminalView.getTerminal().setCursorStyle(style)
    }

    func setScrollbackLines(_ lines: Int) { terminalView.setHistoryLimit(lines) }
    func scrollToBottom() { terminalView.scrollTo(row: Int.max) }
    func copySelectionToPasteboard() { terminalView.copy(self) }
    func pasteFromPasteboard() { terminalView.pasteConfirmed() }
    func selectAll() { terminalView.selectAll() }
    var onPrimaryPasteRequest: (() -> Void)? {
        get { terminalView.onPrimaryPasteRequest }
        set { terminalView.onPrimaryPasteRequest = newValue }
    }

    func getSelectedHTML() -> String? {
        guard terminalView.selection.active else { return nil }
        let runs = terminalView.selection.getSelectedRuns()
        guard !runs.isEmpty else { return nil }
        return TerminalSelectionHTML.render(runs, attributes: terminalView.renderedAttributes(for:))
    }

    func getSelectedText() -> String? { terminalView.getSelection() }
    private var activeSearch: (text: String, options: SearchOptions)?

    func clearSearch() {
        activeSearch = nil
        terminalView.clearSearch()
    }

    func findNext(_ query: TerminalSearchQuery) -> Bool { find(query, forward: true) }
    func findPrevious(_ query: TerminalSearchQuery) -> Bool { find(query, forward: false) }

    private func find(_ query: TerminalSearchQuery, forward: Bool) -> Bool {
        guard !query.text.isEmpty else { return false }
        let options = searchOptions(query)
        if activeSearch?.text != query.text || activeSearch?.options != options {
            terminalView.clearSearch()
            activeSearch = (query.text, options)
        }
        return forward ? terminalView.findNext(query.text, options: options, wrapAround: query.wrapAround)
            : terminalView.findPrevious(query.text, options: options, wrapAround: query.wrapAround)
    }

    var onCustomLink: ((HyperlinkMatcher.Match) -> Void)? {
        get { terminalView.onCustomLink }
        set { terminalView.onCustomLink = newValue }
    }

    func configureHyperlinks(_ entries: [String]) { terminalView.matcher = HyperlinkMatcher(entries: entries) }
    func scrollbackData() -> Data { terminalView.getTerminal().getBufferAsData() }

    private weak var triggerBuffer: Buffer?
    private var triggerCursor = Position(col: 0, row: 0)

    func resetTriggerCursor() {
        let terminal = terminalView.getTerminal()
        guard !terminal.isCurrentBufferAlternate else {
            triggerBuffer = nil
            return
        }
        let cursor = terminal.getCursorBufferPosition()
        triggerBuffer = terminal.buffer
        triggerCursor = Position(col: cursor.col, row: cursor.row + terminal.buffer.totalLinesTrimmed)
    }

    func recentOutputPosition() -> TerminalOutputPosition? {
        let terminal = terminalView.getTerminal()
        let cursor = terminal.getCursorBufferPosition()
        let row = max(0, cursor.row - (cursor.col == 0 ? 1 : 0))
        let line = terminal.getText(start: Position(col: 0, row: row),
                                    end: Position(col: min(terminal.cols, 128), row: row))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return TerminalOutputPosition(row: terminal.buffer.totalLinesTrimmed + cursor.row,
                                      column: cursor.col, line: line.isEmpty ? nil : line)
    }

    func takeTriggerText(maximumLines: Int?) -> (text: String, previousEnd: Int)? {
        let terminal = terminalView.getTerminal()
        guard !terminal.isCurrentBufferAlternate else { return nil }
        let cursor = terminal.getCursorBufferPosition()
        let trimmed = terminal.buffer.totalLinesTrimmed
        let absoluteRow = cursor.row + trimmed
        let previous = triggerBuffer === terminal.buffer ? triggerCursor : Position(col: 0, row: trimmed)
        guard (absoluteRow, cursor.col) > (previous.row, previous.col) else { return nil }
        resetTriggerCursor()

        // Include previous rows as regex context while clipping the output to the trigger limit.
        let lastContentRow = max(0, cursor.row - (cursor.col == 0 ? 1 : 0))
        let previousRow = previous.row - trimmed
        let firstRow = maximumLines.map { lastContentRow - $0 + 1 } ?? (previousRow - 255)
        let start = Position(col: 0, row: max(0, firstRow))
        let text = terminal.getText(start: start, end: cursor)
        guard !text.isEmpty else { return nil }
        let previousEnd = previousRow >= start.row
            ? terminal.getText(start: start, end: Position(col: previous.col, row: previousRow)).utf16.count
            : 0
        return (text, previousEnd)
    }

    func navigatePrompt(forward: Bool) -> Bool {
        let state = terminalView.getTerminal()
        let current = state.getTopVisibleRow()
        var row = current + (forward ? 1 : -1)
        while row >= 0, state.bufferLine(atRow: row) != nil {
            if state.semanticRowKind(at: row) == .initial {
                terminalView.scrollTo(row: row)
                return true
            }
            row += forward ? 1 : -1
        }
        return false
    }

    func pasteText(_ text: String) {
        guard !terminalView.readOnly, isRunning, !text.isEmpty else { return }
        let bracketed = terminalView.getTerminal().bracketedPasteMode
        terminalView.suppressInputBroadcast = true
        defer { terminalView.suppressInputBroadcast = false }
        terminalView.send(txt: bracketed ? "\u{1B}[200~" + text + "\u{1B}[201~" : text)
    }

    private func searchOptions(_ query: TerminalSearchQuery) -> SearchOptions {
        SearchOptions(
            caseSensitive: query.matchMode.contains(.caseSensitive),
            regex: query.matchMode.contains(.regularExpression),
            wholeWord: query.matchMode.contains(.wholeWord)
        )
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        resetTriggerCursor()
        onResize?()
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        windowTitle = title
        onTitleChange?(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory, let url = URL(string: directory), url.isFileURL, url.path.hasPrefix("/") else { return }
        let host = url.host?.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let isLocalHost = host?.isEmpty != false || host?.caseInsensitiveCompare("localhost") == .orderedSame
            || host?.caseInsensitiveCompare(LocalHost.name.trimmingCharacters(in: CharacterSet(charactersIn: "."))) == .orderedSame
        directoryHost = isLocalHost ? nil : host
        directoryUser = url.user
        currentDirectory = url.path
        if isLocalHost {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                localWorkingDirectory = url.path
            }
        }
        onDirectoryChange?(url.path)
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        let pid = terminalView.process.shellPid
        childAwaitingCleanup = nil
        // SwiftTerm 1.19 reports zero even when its nonblocking wait has not reaped the process.
        DispatchQueue.main.async { [callback = onExit] in
            if exitCode == 0, pid > 0 {
                Self.confirmZeroExit(pid: pid) { callback?($0) }
            } else {
                callback?(exitCode.map(Self.decodeWaitStatus) ?? -1)
            }
        }
    }

    static func confirmZeroExit(pid: pid_t, remainingAttempts: Int = 20, observedUnreaped: Bool = false,
                                        callback: @escaping (Int32) -> Void) {
        var status: Int32 = 0
        let result = waitpid(pid, &status, WNOHANG)
        if result == pid {
            callback(decodeWaitStatus(status))
        } else if (result == 0 || errno == EINTR), remainingAttempts > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(5)) {
                confirmZeroExit(pid: pid, remainingAttempts: remainingAttempts - 1,
                                observedUnreaped: observedUnreaped || result == 0, callback: callback)
            }
        } else {
            // ECHILD on the first attempt means SwiftTerm already collected the reported status.
            callback(result == -1 && errno == ECHILD && !observedUnreaped ? 0 : -1)
        }
    }

    private static func decodeWaitStatus(_ status: Int32) -> Int32 {
        let signal = status & 0x7f
        return signal == 0 ? (status >> 8) & 0xff : 128 + signal
    }
}
