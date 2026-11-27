import AppKit
import MilixCore
import UniformTypeIdentifiers

final class AppWindowController: NSWindowController, NSWindowDelegate, SessionDelegate {
    private static let sessionContentType = UTType(exportedAs: "com.gexperts.tilix-session", conformingTo: .json)
    private static let fullscreenState = 1 << 4 // GDK_WINDOW_STATE_FULLSCREEN
    private static let maximizedState = 1 << 2  // GDK_WINDOW_STATE_MAXIMIZED

    private final class SidebarDismissalView: NSView {
        var dismiss: (() -> Void)?

        override func mouseDown(with event: NSEvent) { dismiss?() }
        override func rightMouseDown(with event: NSEvent) { dismiss?() }
    }

    private final class SidebarButton: NSButton {
        var onScroll: ((Bool) -> Void)?

        override func scrollWheel(with event: NSEvent) {
            guard event.momentumPhase.isEmpty, event.scrollingDeltaY != 0 else { return }
            onScroll?(event.scrollingDeltaY > 0)
        }
    }

    private final class ContentView: NSView {
        override var isFlipped: Bool { true }
        let sidebar: NSView
        let sidebarDismissal = SidebarDismissalView()
        let tabs: SessionTabBarView
        let host = NSView()
        let terminalBackground = TerminalBackgroundView()
        let toolbar = NSStackView(frame: NSRect(x: 0, y: 0, width: 800, height: 37))
        let toolbarSeparator = NSBox()
        var sidebarOnRight = false
        var position = Position.top

        init(sidebar: NSView, tabs: SessionTabBarView) {
            self.sidebar = sidebar
            self.tabs = tabs
            super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
            toolbar.orientation = .horizontal
            toolbar.alignment = .centerY
            toolbar.edgeInsets = NSEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
            toolbar.spacing = 5
            toolbarSeparator.boxType = .separator
            [toolbar, toolbarSeparator, tabs, terminalBackground, host, sidebarDismissal, sidebar].forEach(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            let header = bounds.divided(atDistance: toolbar.isHidden ? 0 : min(37, bounds.height), from: .minYEdge)
            let separator = header.remainder.divided(atDistance: min(1, header.remainder.height), from: .minYEdge)
            toolbar.frame = header.slice
            toolbarSeparator.frame = separator.slice
            var area = separator.remainder
            let sidebarWidth: CGFloat = min(210, area.width / 3)
            sidebar.frame = NSRect(x: sidebarOnRight ? area.maxX - sidebarWidth : area.minX,
                                   y: area.minY, width: sidebarWidth, height: area.height)
            sidebarDismissal.frame = area
            if !tabs.isHidden {
                let vertical = position == .left || position == .right
                let edge: CGRectEdge
                switch position {
                case .left: edge = .minXEdge
                case .right: edge = .maxXEdge
                case .top: edge = .minYEdge
                case .bottom: edge = .maxYEdge
                }
                let span = vertical ? min(155, area.width / 3) : min(34, area.height)
                let pieces = area.divided(atDistance: span, from: edge)
                tabs.frame = pieces.slice
                area = pieces.remainder
            }
            terminalBackground.frame = area
            host.frame = area
        }
    }

    private(set) var sessions: [SessionController] = []
    private(set) var activeSessionIndex: Int?
    var activeSession: SessionController? {
        guard let index = activeSessionIndex, sessions.indices.contains(index) else { return nil }
        return sessions[index]
    }
    var activeTerminalUUID: String? { activeSession?.activeTerminalUUID() }
    private(set) var isQuake = false
    var onToggleQuake: (() -> Void)?
    var findWindowForTabs: ((SessionTabBarView) -> AppWindowController?)?
    var onDetachTerminal: ((SessionController, TerminalViewController, NSPoint?) -> Void)?
    var onDetachSession: ((SessionController, NSPoint?) -> Void)?
    var onPullTabOut: ((SessionController, NSPoint) -> Void)?
    var onNewWindow: (() -> Void)?
    var onBecomeKey: ((AppWindowController) -> Void)?
    var onClose: ((AppWindowController) -> Void)?
    private let factory: TerminalFactory
    private let profiles: ProfileStore
    private let settings: AppSettings
    private var sessionFiles: SessionFileService { SessionFileService(settings: settings) }
    private let postNotification: (String, String, String) -> Void
    private let confirm: ClosePrompt.Presenter
    private let preferredScreen: NSScreen?
    let tabs = SessionTabBarView(frame: NSRect(x: 0, y: 0, width: 800, height: 34))
    private let sidebar = SidebarViewController()
    private var content: ContentView!
    private var sidebarRequested = false
    private var sidebarButton: SidebarButton?
    private var notifications: Set<String> = []
    private var attachedSession: SessionController?
    private var pendingSidebarThumbnails: Set<String> = []
    private var settingsObserver: NSObjectProtocol?
    private var promptPending = false
    private var launched = false
    private var windowStyleOverride: String?
    private var preferences: PreferencesWindowController?
    lazy var terminalMenuItem = NSMenuItem()
    private weak var menuTerminal: TerminalViewController?

    var tabsVisible: Bool { !tabs.isHidden }
    var sidebarVisible: Bool { !sidebar.view.isHidden }

    init(profiles: ProfileStore, settings: AppSettings, factory: TerminalFactory? = nil, preferredScreen: NSScreen? = nil, quake: Bool = false,
         postNotification: @escaping (String, String, String) -> Void = {
             UserNotificationsGateway.shared.post(identifier: $0, title: $1, body: $2)
         }, confirm: @escaping ClosePrompt.Presenter = ClosePrompt.present) {
        self.profiles = profiles
        self.settings = settings
        self.factory = factory ?? DefaultTerminalFactory(profiles: profiles, settings: settings)
        self.confirm = confirm
        self.postNotification = postNotification
        self.preferredScreen = preferredScreen
        let frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        let window = quake ? QuakePanel(frame: frame) : NSWindow(contentRect: frame,
                              styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        super.init(window: window)
        isQuake = quake
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        if !quake { window.collectionBehavior.formUnion([.fullScreenPrimary, .moveToActiveSpace]) }
        content = ContentView(sidebar: sidebar.view, tabs: tabs)
        window.contentView = content
        configureToolbar()
        if !quake { window.minSize = NSSize(width: 350, height: 200) }
        window.center()
        if !quake { restoreFrame() }
        if let preferredScreen { window.keepOnScreen(preferredScreen) }
        tabs.prepareDrag = { [weak self] in self?.activateSession(uuid: $0) }
        tabs.onSelect = { [weak self] in self?.activateSession(uuid: $0) }
        tabs.onRename = { [weak self] in self?.renameSession(uuid: $0) }
        tabs.onClose = { [weak self] in self?.closeSession(uuid: $0) }
        tabs.onSessionDrop = { [weak self] uuid, source, target in self?.dropSession(uuid, from: source, beside: target) ?? false }
        tabs.onTerminalDrop = { [weak self] terminal, uuid in self?.dropTerminal(terminal, into: uuid) ?? false }
        tabs.onDetach = { [weak self] uuid, point in
            guard let self, let session = sessions.first(where: { $0.uuid == uuid }) else { return }
            onPullTabOut?(session, point)
        }
        sidebar.pairedTabs = tabs
        sidebar.thumbnailForSession = { [weak self] id in
            self?.sessions.first(where: { $0.uuid == id })?.thumbnail
        }
        sidebar.onDetach = { [weak self] uuid, point in
            guard let self, let session = sessions.first(where: { $0.uuid == uuid }) else { return }
            onDetachSession?(session, point)
        }
        sidebar.onSessionDrop = { [weak self] uuid, source, target in self?.dropSession(uuid, from: source, beside: target) ?? false }
        sidebar.onTerminalDrop = { [weak self] terminal, uuid in self?.dropTerminal(terminal, into: uuid) ?? false }
        sidebar.onSelect = { [weak self] id in
            self?.setSidebarVisible(false, restoreFocus: false)
            self?.activateSession(uuid: id)
        }
        sidebar.onDismiss = { [weak self] in self?.setSidebarVisible(false) }
        content.sidebarDismissal.dismiss = { [weak self] in self?.setSidebarVisible(false) }
        sidebar.onClose = { [weak self] in self?.closeSession(uuid: $0) }
        settingsObserver = NotificationCenter.default.addObserver(forName: .tilixSettingsChanged, object: settings, queue: .main) {
            [weak self] notification in
            switch notification.userInfo?["key"] as? String {
            case "use-tabs":
                self?.setSidebarVisible(false)
            case "tab-position", "sidebar-on-right", "middle-click-close", "app-title", "session-name":
                self?.refresh()
                self?.scheduleSidebarPreview()
            case "background-image", "background-image-mode", "background-image-scale": self?.updateBackgroundImage()
            case "window-style", "quake-hide-headerbar": self?.applyWindowStyle()
            case "quake-tab-position": self?.refresh()
            case "recent-session-files": self?.refreshRecentMenu()
            default: break
            }
        }
        updateBackgroundImage()
        refresh()
        applyWindowStyle()
    }

    private func updateBackgroundImage() {
        content.terminalBackground.display(path: settings.backgroundImage, mode: settings.backgroundImageMode,
                                           scale: settings.backgroundImageScale)
    }

    required init?(coder: NSCoder) { nil }
    deinit { if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) } }

    func launch(createDefaultSession: Bool = true) {
        guard !launched else { return }
        launched = true
        if createDefaultSession && sessions.isEmpty { createSession(profileID: profiles.defaultProfileID, workingDirectory: nil) }
        else if let activeSessionIndex { activateSession(index: activeSessionIndex) }
        content.layoutSubtreeIfNeeded()
        showWindow(nil)
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.invalidateShadow()
        if let session = activeSession, let terminal = session.activeTerminalUUID() { session.focus(uuid: terminal) }
        if !isQuake, settings.windowSaveState, let window {
            if settings.windowState & Self.fullscreenState != 0 { window.toggleFullScreen(nil) }
            else if settings.windowState & Self.maximizedState != 0, !window.isZoomed { window.zoom(nil) }
        }
    }

    @discardableResult
    func createSession(profileID: String, workingDirectory: String?, title: String? = nil,
                       command: String? = nil) -> SessionController {
        let session = SessionController(profileID: profileID, workingDirectory: workingDirectory, factory: factory, settings: settings)
        session.activeTerminal?.overrideTitle = title
        session.activeTerminal?.overrideCommand = command
        insertSession(session)
        return session
    }

    private func dropSession(_ uuid: String, from sourceTabs: SessionTabBarView, beside target: String?) -> Bool {
        guard let source = sourceTabs === tabs ? self : findWindowForTabs?(sourceTabs),
              let index = source.sessions.firstIndex(where: { $0.uuid == uuid }) else { return false }
        let insertion = target.flatMap { target in sessions.firstIndex { $0.uuid == target } } ?? sessions.count
        if source === self {
            let destination = SessionDragCoordinator.reorderedIndex(from: index, before: insertion, count: sessions.count)
            reorderSession(from: index, to: destination)
        } else {
            guard acceptSession(source.sessions[index], from: source) else { return false }
            reorderSession(from: sessions.count - 1, to: min(insertion, sessions.count - 1))
        }
        window?.makeKeyAndOrderFront(nil)
        return true
    }

    private func dropTerminal(_ terminal: TerminalViewController, into uuid: String) -> Bool {
        guard let session = sessions.first(where: { $0.uuid == uuid }), let anchor = session.activeTerminalUUID(),
              session.moveTerminal(terminal, beside: anchor, quadrant: .right) else { return false }
        activateSession(uuid: uuid)
        window?.makeKeyAndOrderFront(nil)
        return true
    }

    @discardableResult
    func acceptSession(_ session: SessionController, from source: AppWindowController) -> Bool {
        guard source !== self, !sessions.contains(where: { $0.uuid == session.uuid }),
              let moved = source.removeSession(uuid: session.uuid, terminate: false) else { return false }
        insertSession(moved)
        return true
    }

    func acceptTerminal(_ terminal: TerminalViewController, from source: SessionController) {
        guard let moved = source.takeTerminal(uuid: terminal.uuid) else { return }
        let session = SessionController(transferred: moved, factory: factory, settings: settings)
        insertSession(session)
        source.didTransferTerminal()
    }

    func openSession(_ document: SessionDocument, fileURL: URL? = nil) throws {
        var document = document
        if sessions.contains(where: { $0.uuid == document.uuid }) { document.uuid = UUID().uuidString }
        let session = try SessionController(from: document, factory: factory, settings: settings)
        session.fileURL = fileURL
        insertSession(session)
    }

    func openSession(from url: URL) throws {
        let file = url.standardizedFileURL
        if let opened = sessions.first(where: { $0.fileURL == file }) {
            activateSession(uuid: opened.uuid)
        } else {
            try openSession(sessionFiles.load(from: file), fileURL: file)
        }
        sessionFiles.remember(url)
    }

    func saveSession(_ session: SessionController, to url: URL) throws {
        guard let document = session.serialize() else { return }
        try sessionFiles.save(document, to: url)
        session.fileURL = url.standardizedFileURL
    }

    private func chooseSessionFiles() {
        guard let window, window.attachedSheet == nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [Self.sessionContentType, .json]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK else { return }
            for url in panel.urls {
                do { try openSession(from: url) }
                catch { DispatchQueue.main.async { [weak self] in self?.reportLaunchError(error) } }
            }
        }
    }

    private func saveActiveSession(asCopy: Bool) {
        guard let session = activeSession, let window, window.attachedSheet == nil else { return }
        if !asCopy, let url = session.fileURL {
            do { try saveSession(session, to: url) } catch { reportLaunchError(error) }
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.sessionContentType, .json]
        panel.nameFieldStringValue = session.fileURL?.lastPathComponent
            ?? (session.name.isEmpty ? "Milix Session.tilix" : session.name.replacingOccurrences(of: "/", with: "-") + ".tilix")
        panel.directoryURL = session.fileURL?.deletingLastPathComponent()
        panel.beginSheetModal(for: window) { [weak self, weak session] response in
            guard let self, let session, sessions.contains(where: { $0 === session }), response == .OK, let url = panel.url else { return }
            do { try saveSession(session, to: url) }
            catch { DispatchQueue.main.async { [weak self] in self?.reportLaunchError(error) } }
        }
    }

    func recentSessionsMenu() -> NSMenu {
        let menu = NSMenu(title: UIStrings.text("Open Recent"))
        for url in sessionFiles.recentFiles {
            let item = menu.addItem(withTitle: url.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            item.toolTip = url.path
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        menu.addItem(withTitle: UIStrings.text("Clear Menu"), action: #selector(clearRecent), keyEquivalent: "").target = self
        return menu
    }

    @objc private func openRecent(_ item: NSMenuItem) {
        guard let url = item.representedObject as? URL else { return }
        do { try openSession(from: url) } catch { reportLaunchError(error) }
    }

    @objc private func clearRecent() { sessionFiles.clearRecent() }

    private func refreshRecentMenu() {
        guard window?.isKeyWindow == true else { return }
        let file = NSApp.mainMenu?.items.first { $0.submenu?.title == "File" }?.submenu
        file?.items.first { $0.submenu?.title == "Open Recent" }?.submenu = recentSessionsMenu()
    }

    private func insertSession(_ session: SessionController) {
        session.delegate = self
        sessions.append(session)
        activateSession(index: sessions.count - 1)
    }

    func applyWindowOptions(_ options: CommandLineParams) {
        guard let window else { return }
        if let style = options.windowStyle {
            windowStyleOverride = style
            applyWindowStyle()
        }
        if let geometry = options.geometry, let terminal = activeSession?.activeTerminal {
            let frame = terminal.terminalView.frame
            let cellWidth = frame.width / CGFloat(max(1, terminal.columns))
            let cellHeight = frame.height / CGFloat(max(1, terminal.rows))
            let body = window.contentRect(forFrameRect: window.frame)
            window.setContentSize(NSSize(width: max(350, body.width - frame.width + CGFloat(geometry.columns) * cellWidth),
                                         height: max(200, body.height - frame.height + CGFloat(geometry.rows) * cellHeight)))
            if let x = geometry.x, let y = geometry.y, let screen = window.screen ?? NSScreen.main {
                let area = screen.visibleFrame
                let horizontal = x < 0 ? area.maxX - window.frame.width + CGFloat(x) : area.minX + CGFloat(x)
                let vertical = y < 0 ? area.minY - CGFloat(y) : area.maxY - window.frame.height - CGFloat(y)
                window.setFrameOrigin(NSPoint(x: horizontal, y: vertical))
            }
        }
        if options.fullscreen { window.toggleFullScreen(nil) }
        else if options.maximize && !window.isZoomed { window.zoom(nil) }
        if options.minimize { window.miniaturize(nil) }
    }

    private func applyWindowStyle() {
        guard let window else { return }
        if isQuake {
            content.toolbar.isHidden = settings.quakeHideHeaderbar
            content.needsLayout = true
            return
        }
        let style = windowStyleOverride ?? settings.windowStyle.rawValue
        if style == "borderless" { window.styleMask.remove(.titled) }
        else { window.styleMask.insert(.titled) }
        content.toolbar.isHidden = style == "disable-csd-hide-toolbar"
        content.needsLayout = true
    }

    func reportLaunchError(_ error: Error) {
        guard let window, window.attachedSheet == nil else { return }
        NSAlert(error: error).beginSheetModal(for: window)
    }

    func activateSession(uuid: String) {
        if let index = sessions.firstIndex(where: { $0.uuid == uuid }) { activateSession(index: index) }
    }

    func activateSession(index: Int) {
        guard sessions.indices.contains(index) else { return }
        activeSessionIndex = index
        let session = sessions[index]
        notifications.remove(session.uuid)
        if attachedSession !== session {
            if let previous = attachedSession {
                previous.captureThumbnail()
                sidebar.updateThumbnail(for: previous.uuid)
                previous.view.removeFromSuperview()
            }
            attachedSession = session
            let pane = session.view
            pane.frame = content.host.bounds
            pane.autoresizingMask = [.width, .height]
            content.host.addSubview(pane)
        }
        refresh()
        content.layoutSubtreeIfNeeded()
        if launched { session.start() }
        if sidebarVisible { sidebar.focus() }
        else if let id = session.activeTerminalUUID() { session.focus(uuid: id) }
        scheduleSidebarPreview()
    }

    func nextSession() { shiftSession(1) }
    func previousSession() { shiftSession(-1) }

    private func shiftSession(_ delta: Int) {
        guard let index = activeSessionIndex, !sessions.isEmpty else { return }
        activateSession(index: (index + delta + sessions.count) % sessions.count)
    }

    func reorderSession(from: Int, to: Int) {
        guard sessions.indices.contains(from), sessions.indices.contains(to), from != to else { return }
        let selected = activeSession?.uuid
        let moved = sessions.remove(at: from)
        sessions.insert(moved, at: to)
        if let selected { activateSession(uuid: selected) }
    }

    func closeSession(uuid: String) {
        guard let session = sessions.first(where: { $0.uuid == uuid }) else { return }
        if settings.promptOnCloseProcess && session.hasBusyProcesses {
            askClose(title: UIStrings.text("Close Session?"), message: UIStrings.text("A process is still running in this session.")) { [weak self] in
                self?.removeSession(uuid: uuid)
            }
        } else {
            removeSession(uuid: uuid)
        }
    }

    @discardableResult
    private func removeSession(uuid: String, terminate: Bool = true) -> SessionController? {
        guard let index = sessions.firstIndex(where: { $0.uuid == uuid }) else { return nil }
        let selected = activeSession?.uuid
        let session = sessions.remove(at: index)
        notifications.remove(uuid)
        if terminate { session.terminate() }
        if attachedSession === session {
            session.view.removeFromSuperview()
            attachedSession = nil
        }
        if sessions.isEmpty {
            activeSessionIndex = nil
            refresh()
            if settings.closeWithLastSession {
                if terminate { window?.close() }
                else {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, sessions.isEmpty else { return }
                        window?.close()
                    }
                }
            }
            else { createSession(profileID: profiles.defaultProfileID, workingDirectory: nil) }
        } else if let selected, selected != uuid {
            activateSession(uuid: selected)
        } else {
            activateSession(index: min(index, sessions.count - 1))
        }
        return session
    }

    func toggleSidebar() {
        guard !settings.useTabs, activeSession != nil else { return }
        setSidebarVisible(!sidebarVisible)
    }

    private func setSidebarVisible(_ visible: Bool, restoreFocus: Bool = true) {
        let wasVisible = sidebarVisible
        sidebarRequested = visible
        refresh()
        if visible {
            content.layoutSubtreeIfNeeded()
            sidebar.focus()
            for session in sessions { scheduleSidebarPreview(for: session) }
        } else if wasVisible, restoreFocus, let session = activeSession, let id = session.activeTerminalUUID() {
            session.focus(uuid: id)
        }
    }

    func toggleFullscreen() { window?.toggleFullScreen(nil) }

    private func refresh() {
        updateWindowOpacity()
        let selected = activeSession?.uuid
        let items = sessions.map {
            SessionListItem(uuid: $0.uuid, name: WindowTitleController.sessionName($0, settings: settings),
                            hasNotification: notifications.contains($0.uuid))
        }
        let tabPosition = isQuake ? settings.quakeTabPosition : settings.tabPosition
        tabs.vertical = tabPosition == .left || tabPosition == .right
        tabs.middleClickCloses = settings.middleClickClose
        sidebar.middleClickCloses = settings.middleClickClose
        tabs.display(items, selected: selected)
        sidebar.display(items, selected: selected)
        tabs.isHidden = !settings.useTabs
        sidebar.view.isHidden = settings.useTabs || !sidebarRequested || sessions.isEmpty
        content.sidebarDismissal.isHidden = !sidebarVisible
        sidebarButton?.isHidden = settings.useTabs
        sidebarButton?.isEnabled = !sessions.isEmpty
        sidebarButton?.state = sidebarVisible ? .on : .off
        sidebarButton?.title = "\(activeSessionIndex.map { $0 + 1 } ?? 0) / \(sessions.count)"
        if let sidebarButton {
            let symbol = sidebarVisible ? "chevron.up" : "chevron.down"
            sidebarButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        content.sidebarOnRight = settings.sidebarOnRight
        content.position = tabPosition
        content.needsLayout = true
        window?.title = WindowTitleController.windowTitle(activeSession, settings: settings)
        let terminal = activeSession?.activeTerminal
        let synchronizeItem = NSApp.mainMenu?.items.compactMap(\.submenu).lazy
            .compactMap { $0.items.first { $0.representedObject as? String == "session-synchronize-input" } }.first
        synchronizeItem?.state =
            activeSession?.synchronizeInput == true ? .on : .off
        if menuTerminal !== terminal {
            terminalMenuItem.submenu = terminal?.makeActionsMenu()
            menuTerminal = terminal
        }
    }

    func sessionRequestClose(_ session: SessionController) { removeSession(uuid: session.uuid) }
    func sessionDidChangeState(_ session: SessionController) {
        refresh()
        scheduleSidebarPreview(for: session)
    }

    private func updateWindowOpacity() {
        guard let window else { return }
        let opaque = activeSession?.hasVisibleTranslucentTerminal != true
        if window.isOpaque != opaque {
            window.backgroundColor = opaque ? .windowBackgroundColor : .clear
            window.isOpaque = opaque
            window.invalidateShadow()
        }
    }

    func sessionDidChangeOpacity(_ session: SessionController) {
        if session === activeSession { updateWindowOpacity() }
    }

    func sessionDidRenderOutput(_ session: SessionController) {
        scheduleSidebarPreview(for: session)
    }

    private func scheduleSidebarPreview(for session: SessionController? = nil) {
        guard sidebarVisible, let session = session ?? activeSession else { return }
        let shouldSchedule = pendingSidebarThumbnails.isEmpty
        pendingSidebarThumbnails.insert(session.uuid)
        guard shouldSchedule else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            let pending = pendingSidebarThumbnails
            pendingSidebarThumbnails.removeAll()
            guard sidebarVisible, window?.isVisible == true else { return }
            for session in sessions where pending.contains(session.uuid) {
                session.captureThumbnail()
                sidebar.updateThumbnail(for: session.uuid)
            }
        }
    }

    func sessionDidReceiveNotification(_ session: SessionController, terminal: TerminalViewController,
                                       title: String, body: String, silence: Bool) {
        let focused = activeSession === session && session.activeTerminal === terminal && window?.isKeyWindow == true
        guard silence || (settings.notifyOnProcessComplete && !focused) else { return }
        if session !== activeSession { notifications.insert(session.uuid); refresh() }
        postNotification(terminal.uuid + (silence ? ".silence" : ".completed"), title,
                         WindowTitleController.sessionName(session, settings: settings) + " — " + body)
    }

    @objc func testNotification() {
        UserNotificationsGateway.shared.post(identifier: "tilix.test", title: Constants.applicationName, body: UIStrings.text("Test notification")) {
            [weak self] delivered in
            guard !delivered, let self else { return }
            let error = NSError(domain: "Milix.Notifications", code: 1,
                                userInfo: [NSLocalizedDescriptionKey: "Allow Milix notifications in System Settings to see banners."])
            reportLaunchError(error)
        }
    }

    private func askClose(title: String, message: String, action: @escaping () -> Void,
                          canceled: @escaping () -> Void = {}) {
        guard !promptPending, let window, window.attachedSheet == nil else { canceled(); return }
        promptPending = true
        confirm(window, title, message) { [weak self] allowed in
            guard let self else { return }
            promptPending = false
            if allowed { action() } else { canceled() }
        }
    }

    private var closeReason: String? {
        if settings.promptOnCloseProcess && sessions.contains(where: { $0.hasBusyProcesses }) {
            return "A process is still running in this window."
        }
        if settings.promptOnClose && sessions.count > 1 {
            return "There are multiple sessions open in this window."
        }
        return nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let reason = closeReason else { return true }
        askClose(title: UIStrings.text("Close Window?"), message: reason) { [weak sender] in sender?.close() }
        return false
    }

    func confirmQuit(_ completion: @escaping (Bool) -> Void) -> Bool {
        guard let reason = closeReason, window?.isVisible == true else { return false }
        askClose(title: UIStrings.text("Quit Milix?"), message: reason, action: { completion(true) }, canceled: { completion(false) })
        return true
    }

    func terminate() {
        saveFrame()
        sessions.forEach { $0.terminate() }
    }

    func windowWillClose(_ notification: Notification) {
        terminate()
        onClose?(self)
    }

    func windowDidResize(_ notification: Notification) { scheduleSidebarPreview() }

    func windowDidBecomeKey(_ notification: Notification) { onBecomeKey?(self) }
    func windowWillEnterFullScreen(_ notification: Notification) {
        if settings.windowSaveState, let window, !window.isZoomed {
            settings.savedWindowFrame = NSStringFromRect(window.frame)
        }
    }

    func windowDidEnterFullScreen(_ notification: Notification) { saveFrame() }
    func windowDidExitFullScreen(_ notification: Notification) { saveFrame() }

    private func restoreFrame() {
        guard settings.windowSaveState, let window, let saved = settings.savedWindowFrame else { return }
        let frame = NSRectFromString(saved)
        if frame.width >= 350, frame.height >= 200, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
            window.setFrame(frame, display: false)
        }
    }

    private func saveFrame() {
        guard !isQuake, settings.windowSaveState, let window else { return }
        let fullscreen = window.styleMask.contains(.fullScreen)
        let zoomed = window.isZoomed
        if !fullscreen && !zoomed { settings.savedWindowFrame = NSStringFromRect(window.frame) }
        settings.windowState = fullscreen ? Self.fullscreenState : (zoomed ? Self.maximizedState : 0)
    }

    private func newSession() {
        if sidebarVisible { setSidebarVisible(false) }
        let directory = activeSession?.activeTerminal?.localWorkingDirectory
        guard settings.promptOnNewSession, let window, window.attachedSheet == nil else {
            if !settings.promptOnNewSession { createSession(profileID: profiles.defaultProfileID, workingDirectory: directory) }
            return
        }
        let ids = profiles.allProfileIDs()
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 240, height: 28))
        picker.addItems(withTitles: ids.map { profiles.profile(id: $0).name })
        if let index = ids.firstIndex(of: profiles.defaultProfileID) { picker.selectItem(at: index) }
        let alert = NSAlert()
        alert.messageText = UIStrings.text("New Session")
        alert.accessoryView = picker
        alert.addButton(withTitle: UIStrings.text("Create"))
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let index = picker.indexOfSelectedItem
            createSession(profileID: ids.indices.contains(index) ? ids[index] : profiles.defaultProfileID,
                          workingDirectory: directory)
        }
    }

    private func renameSession(uuid: String? = nil) {
        let session = uuid.flatMap { id in sessions.first { $0.uuid == id } } ?? activeSession
        guard let window, window.attachedSheet == nil, let session else { return }
        let initial = session.name.isEmpty ? WindowTitleController.sessionName(session, settings: settings) : session.name
        RenameSheet.show(title: UIStrings.text("Rename Session"), initial: initial, in: window) { [weak session] name in
            session?.name = name
        }
    }

    @discardableResult
    func performAction(_ id: String) -> Bool {
        let session = activeSession
        let terminal = activeTerminalUUID
        switch id {
        case "app-new-window": onNewWindow?()
        case "app-preferences": showPreferences()
        case "app-shortcuts": showShortcutList()
        case "app-about": showAbout()
        case "app-toggle-quake": onToggleQuake?()
        case "win-new-session": newSession()
        case "win-view-sidebar": toggleSidebar()
        case "win-toggle-tabs": settings.useTabs.toggle()
        case "win-fullscreen": toggleFullscreen()
        case "win-switch-to-next-session": nextSession()
        case "win-switch-to-previous-session": previousSession()
        case "win-reorder-previous-session", "win-reorder-next-session":
            if let index = activeSessionIndex {
                reorderSession(from: index, to: index + (id == "win-reorder-previous-session" ? -1 : 1))
            }
        case "session-open": chooseSessionFiles()
        case "session-save": saveActiveSession(asCopy: false)
        case "session-save-as": saveActiveSession(asCopy: true)
        case "session-detach": if let session { onDetachSession?(session, nil) }
        case "session-close": if let session { closeSession(uuid: session.uuid) }
        case "session-name": renameSession()
        case "session-synchronize-input": session?.synchronizeInput.toggle()
        case "session-add-right", "session-add-down":
            if let terminal {
                session?.addTerminal(relativeTo: terminal, orientation: id == "session-add-right" ? .horizontal : .vertical, side: .after)
            }
        case "session-add-auto": if let terminal { session?.addAuto(relativeTo: terminal) }
        case "session-switch-to-next-terminal": session?.focusNext()
        case "session-switch-to-previous-terminal": session?.focusPrevious()
        case "terminal-profile-preference": showPreferences(profileID: session?.activeTerminal?.profileID)
        case "session-maximize": session?.maximizeTerminal(uuid: session?.maximizedUUID == nil ? terminal : nil)
        default:
            if let action = ActionRouter.terminalActions[id], let terminal = session?.activeTerminal { terminal.perform(action) }
            else if let index = actionIndex(id, prefix: "win-switch-to-session-") { activateSession(index: index) }
            else if let index = actionIndex(id, prefix: "session-switch-to-terminal-"), let session {
                let terminals = session.terminalUUIDs()
                if terminals.indices.contains(index) { session.focus(uuid: terminals[index]) }
            } else if let direction = direction(id, prefix: "session-switch-to-terminal-") { session?.focusDirection(direction) }
            else if let direction = direction(id, prefix: "session-resize-terminal-"), let terminal {
                session?.resize(uuid: terminal, direction: direction, delta: 24)
            } else { return false }
        }
        return true
    }

    private func actionIndex(_ id: String, prefix: String) -> Int? {
        guard id.hasPrefix(prefix), let index = Int(id.dropFirst(prefix.count)), (0...9).contains(index) else { return nil }
        return index
    }

    private func direction(_ id: String, prefix: String) -> FocusDirection? {
        guard id.hasPrefix(prefix) else { return nil }
        switch id.dropFirst(prefix.count) {
        case "left": return .left
        case "right": return .right
        case "up": return .up
        case "down": return .down
        default: return nil
        }
    }

    private static let toolbarItems: [(id: String, title: String, symbol: String)] = [
        ("win-new-session", "New Session", "plus"),
        ("win-view-sidebar", "Session Sidebar", "sidebar.left"),
        ("session-add-right", "Split Right", "rectangle.split.2x1"),
        ("session-add-down", "Split Down", "rectangle.split.1x2"),
        ("terminal-find", "Find", "magnifyingglass"),
        ("actions", "Session Actions", "ellipsis.circle")
    ]

    private func configureToolbar() {
        for definition in Self.toolbarItems {
            let image = NSImage(systemSymbolName: definition.symbol, accessibilityDescription: UIStrings.text(definition.title)) ?? NSImage()
            let button: NSButton
            if definition.id == "win-view-sidebar" {
                let toggle = SidebarButton()
                toggle.target = self
                toggle.action = #selector(toolbarButton(_:))
                toggle.imagePosition = .imageTrailing
                toggle.setButtonType(.pushOnPushOff)
                toggle.setAccessibilityLabel(UIStrings.text(definition.title))
                toggle.onScroll = { [weak self] previous in
                    if previous { self?.previousSession() } else { self?.nextSession() }
                }
                sidebarButton = toggle
                button = toggle
            } else {
                button = NSButton(image: image, target: self, action: #selector(toolbarButton(_:)))
            }
            button.identifier = NSUserInterfaceItemIdentifier(definition.id)
            button.bezelStyle = .texturedRounded
            button.refusesFirstResponder = true
            button.toolTip = UIStrings.text(definition.title)
            if definition.id == "terminal-find" {
                let spacer = NSView()
                spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
                content.toolbar.addArrangedSubview(spacer)
            }
            content.toolbar.addArrangedSubview(button)
        }
    }

    @objc private func toolbarButton(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        if sidebarVisible && id != "win-view-sidebar" { setSidebarVisible(false) }
        if id == "actions" {
            let edge = sender.isFlipped ? sender.bounds.maxY : sender.bounds.minY
            toolbarActionsMenu().popUp(positioning: nil, at: NSPoint(x: sender.bounds.minX, y: edge), in: sender)
        } else {
            performAction(id)
        }
    }

    func toolbarActionsMenu() -> NSMenu {
        makeMenu(title: "Session Actions", groups: [
            [("New Window", "app-new-window")],
            [("Open…", "session-open"), ("Save", "session-save"), ("Save As…", "session-save-as")],
            [("Name…", "session-name"), ("Synchronize Input", "session-synchronize-input")],
            [("Preferences", "app-preferences"), ("Keyboard Shortcuts", "app-shortcuts"), ("About Milix", "app-about")]
        ])
    }

    func sessionMenu() -> NSMenu {
        makeMenu(title: "Session", groups: [
            [("New Session", "win-new-session"), ("Rename Session…", "session-name"), ("Close Session", "session-close"), ("Detach Session", "session-detach"),
             ("Synchronize Input", "session-synchronize-input"), ("Show or Hide Sidebar", "win-view-sidebar"), ("Show or Hide Tabs", "win-toggle-tabs"),
             ("Toggle Full Screen", "win-fullscreen")],
            [("Split Right", "session-add-right"), ("Split Down", "session-add-down"), ("Auto Split", "session-add-auto"),
             ("Maximize or Restore Pane", "session-maximize")],
            [("Next Session", "win-switch-to-next-session"), ("Previous Session", "win-switch-to-previous-session"),
             ("Move Session Left", "win-reorder-previous-session"), ("Move Session Right", "win-reorder-next-session"),
             ("Next Terminal", "session-switch-to-next-terminal"), ("Previous Terminal", "session-switch-to-previous-terminal")],
            ["Left", "Right", "Up", "Down"].flatMap { direction in
                [("Focus " + direction, "session-switch-to-terminal-" + direction.lowercased()),
                 ("Resize " + direction, "session-resize-terminal-" + direction.lowercased())]
            }
        ])
    }

    private func makeMenu(title: String, groups: [[(String, String)]]) -> NSMenu {
        let menu = NSMenu(title: UIStrings.text(title))
        for group in groups {
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            for (title, id) in group {
                let item = menu.addItem(withTitle: UIStrings.text(title), action: #selector(menuAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = id
                if id == "session-synchronize-input" { item.state = activeSession?.synchronizeInput == true ? .on : .off }
            }
        }
        return menu
    }

    @objc func showPreferences() { showPreferences(profileID: nil) }

    private func showPreferences(profileID: String?) {
        if preferences == nil {
            preferences = PreferencesWindowController(settings: settings, profiles: profiles, preferredScreen: preferredScreen)
        }
        preferences?.show(profileID: profileID)
    }

    func installMainMenu() {
        MainMenuBuilder.install(for: self)
    }

    @objc func showShortcutList() { ShortcutsWindowController.show(in: window) }

    @objc func showAbout() {
        let version = Constants.applicationVersion
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: Constants.applicationName, .applicationVersion: version,
            .applicationIcon: NSApp.applicationIconImage as Any,
            .credits: NSAttributedString(string: "macOS port by \(Constants.applicationAuthor).\nOriginal Tilix by Gerald Nunn and contributors.\nMilix is an independent macOS reimplementation using SwiftTerm.\nMilix is licensed under MPL-2.0.\nhttps://github.com/ZullaX/milix")
        ])
    }

    @objc func menuAction(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { performAction(id) }
    }
}
