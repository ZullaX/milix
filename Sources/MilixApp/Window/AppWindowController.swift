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

    private final class SidebarViewport: NSView {
        var acceptsSidebarInput = false

        override func hitTest(_ point: NSPoint) -> NSView? {
            acceptsSidebarInput ? super.hitTest(point) : nil
        }
    }

    private final class ContentView: NSView {
        override var isFlipped: Bool { true }
        let sidebar: NSView
        private let sidebarViewport = SidebarViewport()
        private var sidebarRevealed = false
        private var sidebarTransition = 0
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
            sidebarViewport.wantsLayer = true
            sidebarViewport.layer?.masksToBounds = true
            sidebar.wantsLayer = true
            sidebar.isHidden = true
            sidebarViewport.addSubview(sidebar)
            [toolbar, toolbarSeparator, tabs, terminalBackground, host, sidebarDismissal, sidebarViewport].forEach(addSubview)
        }

        required init?(coder: NSCoder) { nil }

        func setSidebarRevealed(_ revealed: Bool, animating: Bool) {
            guard revealed != sidebarRevealed else { return }
            sidebarRevealed = revealed
            sidebarViewport.acceptsSidebarInput = revealed
            sidebarTransition += 1
            let transition = sidebarTransition

            layoutSubtreeIfNeeded()
            let key = "sidebar-slide"
            guard animating, window?.isVisible == true, sidebar.bounds.width > 0,
                  !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                  let layer = sidebar.layer else {
                sidebar.layer?.removeAnimation(forKey: key)
                sidebar.isHidden = !revealed
                return
            }
            let hiddenOffset = sidebar.bounds.width * (sidebarOnRight ? 1 : -1)
            let currentOffset = sidebar.isHidden ? hiddenOffset
                : layer.presentation()?.affineTransform().tx ?? 0
            let animation = CABasicAnimation(keyPath: "transform.translation.x")
            animation.fromValue = currentOffset
            animation.toValue = revealed ? 0 : hiddenOffset
            animation.duration = 0.18
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
            sidebar.isHidden = false

            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, sidebarTransition == transition else { return }
                sidebar.isHidden = !revealed
                sidebar.layer?.removeAnimation(forKey: key)
            }
            layer.add(animation, forKey: key)
            CATransaction.commit()
        }

        override func layout() {
            super.layout()
            let header = bounds.divided(atDistance: toolbar.isHidden ? 0 : min(37, bounds.height), from: .minYEdge)
            let separator = header.remainder.divided(atDistance: min(1, header.remainder.height), from: .minYEdge)
            toolbar.frame = header.slice
            toolbarSeparator.frame = separator.slice
            var area = separator.remainder
            let sidebarWidth: CGFloat = min(210, area.width / 3)
            sidebarViewport.frame = NSRect(x: sidebarOnRight ? area.maxX - sidebarWidth : area.minX,
                                           y: area.minY, width: sidebarWidth, height: area.height)
            sidebar.frame = sidebarViewport.bounds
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
    var onNewWindow: ((TerminalViewController?) -> Void)?
    var onBecomeKey: ((AppWindowController) -> Void)?
    var onClose: ((AppWindowController) -> Void)?
    private let factory: TerminalFactory
    private let profiles: ProfileStore
    private let settings: AppSettings
    private var sessionFiles: SessionFileService { SessionFileService(settings: settings) }
    private let notificationWindowIsKey: (NSWindow?) -> Bool
    private let postNotification: (String, String, String, TerminalNotificationTarget) -> Void
    private let confirm: ClosePrompt.Presenter
    private let preferredScreen: NSScreen?
    let tabs = SessionTabBarView(frame: NSRect(x: 0, y: 0, width: 800, height: 34))
    private let sidebar = SidebarViewController()
    private var content: ContentView!
    private var sidebarRequested = false
    private var sidebarButton: SidebarButton?
    private var notifications: [String: [String]] = [:]
    private var sessionsWithNewOutput: Set<String> = []
    private var attachedSession: SessionController?
    private var pendingSidebarThumbnails: Set<String> = []
    private var settingsObserver: NSObjectProtocol?
    private var promptPending = false
    private var launched = false
    private var useInitialProfileGrid = false
    private var initialDocumentSize: NSSize?
    private var windowTitleOverride: String?
    private var windowStyleOverride: String?
    private var preferences: PreferencesWindowController?
    lazy var terminalMenuItem = NSMenuItem()
    private weak var menuTerminal: TerminalViewController?

    var tabsVisible: Bool { !tabs.isHidden }
    var sidebarVisible: Bool { sidebarRequested && !settings.useTabs && !sessions.isEmpty }

    init(profiles: ProfileStore, settings: AppSettings, factory: TerminalFactory? = nil, preferredScreen: NSScreen? = nil, quake: Bool = false,
         postNotification: @escaping (String, String, String, TerminalNotificationTarget) -> Void = {
             UserNotificationsGateway.shared.post(identifier: $0, title: $1, body: $2, target: $3)
         }, notificationWindowIsKey: @escaping (NSWindow?) -> Bool = { $0?.isKeyWindow == true },
         confirm: @escaping ClosePrompt.Presenter = ClosePrompt.present) {
        self.profiles = profiles
        self.settings = settings
        self.factory = factory ?? DefaultTerminalFactory(profiles: profiles, settings: settings)
        self.confirm = confirm
        self.postNotification = postNotification
        self.notificationWindowIsKey = notificationWindowIsKey
        self.preferredScreen = preferredScreen
        let frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        let window = quake ? QuakePanel(frame: frame) : TitleEditableWindow(contentRect: frame,
                              styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        super.init(window: window)
        isQuake = quake
        window.delegate = self
        if let editable = window as? TitleEditableWindow {
            editable.requiresControlForTitleEdit = { [weak settings] in settings?.controlClickTitlebar ?? false }
            editable.onEditTitle = { [weak self] in self?.renameWindow() }
        }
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
        tabs.prepareDrag = { [weak self] in self?.prepareLiveTabDrag(uuid: $0) }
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
        sidebar.onReorder = { [weak self] from, to in self?.reorderSession(from: from, to: to) }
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

    func launch(createDefaultSession: Bool = true, restoreSavedState: Bool = true,
                options: CommandLineParams? = nil) {
        guard !launched else { return }
        if createDefaultSession && sessions.isEmpty { createSession(profileID: profiles.defaultProfileID, workingDirectory: nil) }
        else if let activeSessionIndex { activateSession(index: activeSessionIndex) }
        if let style = options?.windowStyle { windowStyleOverride = style; applyWindowStyle() }
        if let session = activeSession, let terminal = session.activeTerminal {
            if let geometry = options?.geometry {
                sizeWindow(for: terminal, columns: geometry.columns, rows: geometry.rows)
            } else if let size = initialDocumentSize, let screen = preferredScreen ?? window?.screen ?? NSScreen.main {
                sizeWindow(for: session.view, to: size, within: screen)
            } else if useInitialProfileGrid {
                sizeWindow(for: terminal, columns: terminal.initialColumns, rows: terminal.initialRows)
            }
        }
        launched = true
        content.layoutSubtreeIfNeeded()
        activeSession?.start()
        showWindow(nil)
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.invalidateShadow()
        content.layoutSubtreeIfNeeded()
        if let session = activeSession, let terminal = session.activeTerminalUUID() { session.focus(uuid: terminal) }
        if restoreSavedState, options?.geometry == nil, !isQuake, settings.windowSaveState, let window {
            if settings.windowState & Self.fullscreenState != 0 { window.toggleFullScreen(nil) }
            else if settings.windowState & Self.maximizedState != 0, !window.isZoomed { window.zoom(nil) }
        }
    }

    @discardableResult
    func createSession(profileID: String, workingDirectory: String?, title: String? = nil,
                       command: String? = nil, name: String = "") -> SessionController {
        useInitialProfileGrid = !launched && !isQuake && sessions.isEmpty
        let session = SessionController(profileID: profileID, workingDirectory: workingDirectory, factory: factory, settings: settings)
        session.name = name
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
        content.layoutSubtreeIfNeeded()
        let session = try SessionController(from: document, initialSize: content.host.bounds.size,
                                            factory: factory, settings: settings)
        session.fileURL = fileURL
        if !launched, !isQuake, sessions.isEmpty, document.width > 0, document.height > 0 {
            initialDocumentSize = NSSize(width: document.width, height: document.height)
        }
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

    private func saveSession(_ session: SessionController?, asCopy: Bool) {
        guard let session, let window, window.attachedSheet == nil else { return }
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
        do { try openSession(from: url) }
        catch {
            sessionFiles.forget(url)
            reportLaunchError(error)
        }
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

    private func sizeWindow(for terminal: TerminalViewController, columns: Int, rows: Int) {
        content.layoutSubtreeIfNeeded()
        guard let size = terminal.viewSize(columns: columns, rows: rows) else { return }
        sizeWindow(for: terminal.terminalView, to: size)
    }

    private func sizeWindow(for view: NSView, to size: NSSize, within screen: NSScreen? = nil) {
        guard let window else { return }
        content.layoutSubtreeIfNeeded()
        let contentSize = NSSize(width: content.bounds.width - view.bounds.width + size.width,
                                 height: content.bounds.height - view.bounds.height + size.height)
        let frameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: contentSize)).size
        if let screen {
            let available = screen.visibleFrame.size
            let fittedFrame = NSSize(width: min(available.width, max(window.minSize.width, frameSize.width)),
                                     height: min(available.height, max(window.minSize.height, frameSize.height)))
            window.setContentSize(window.contentRect(forFrameRect: NSRect(origin: .zero, size: fittedFrame)).size)
            window.keepOnScreen(screen)
            content.layoutSubtreeIfNeeded()
            return
        }
        window.minSize = NSSize(width: min(window.minSize.width, frameSize.width),
                                height: min(window.minSize.height, frameSize.height))
        window.setContentSize(contentSize)
        content.layoutSubtreeIfNeeded()
    }

    func applyWindowOptions(_ options: CommandLineParams) {
        guard let window else { return }
        if let style = options.windowStyle {
            windowStyleOverride = style
            applyWindowStyle()
        }
        if let geometry = options.geometry, let terminal = activeSession?.activeTerminal {
            sizeWindow(for: terminal, columns: geometry.columns, rows: geometry.rows)
            if let x = geometry.x, let y = geometry.y, let screen = window.screen ?? NSScreen.main {
                let area = screen.visibleFrame
                let horizontal = geometry.alignsRight ? area.maxX - window.frame.width + CGFloat(x) : area.minX + CGFloat(x)
                let vertical = geometry.alignsBottom ? area.minY - CGFloat(y) : area.maxY - window.frame.height - CGFloat(y)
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

    func revealSession(_ session: SessionController, terminalUUID: String? = nil) {
        if sidebarVisible { setSidebarVisible(false, restoreFocus: false) }
        activateSession(uuid: session.uuid)
        if let terminalUUID { session.focus(uuid: terminalUUID) }
    }

    private func prepareLiveTabDrag(uuid: String) -> LiveSessionDragWindow? {
        activateSession(uuid: uuid)
        guard let session = activeSession, session.uuid == uuid, !session.view.bounds.isEmpty else { return nil }
        return LiveSessionDragWindow(sessionView: session.view,
                                     title: WindowTitleController.sessionName(session, settings: settings)) {
            [weak self, weak session] in
            guard let self, let session, attachedSession === session else { return }
            session.view.frame = content.host.bounds
            session.view.autoresizingMask = [.width, .height]
            content.host.addSubview(session.view)
            if let id = session.activeTerminalUUID() { session.focus(uuid: id) }
        }
    }

    func activateSession(index: Int) {
        guard sessions.indices.contains(index) else { return }
        activeSessionIndex = index
        let session = sessions[index]
        notifications.removeValue(forKey: session.uuid)
        sessionsWithNewOutput.remove(session.uuid)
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

    func confirmTerminalClose(_ terminal: TerminalViewController, close: @escaping () -> Void) {
        guard settings.promptOnCloseProcess, terminal.isBusy else { close(); return }
        askClose(title: UIStrings.text("Close Terminal?"),
                 message: UIStrings.text("A process is still running in this terminal."), action: close)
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
        notifications.removeValue(forKey: uuid)
        sessionsWithNewOutput.remove(uuid)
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

    func handleSidebarNavigationKey(_ event: NSEvent) -> Bool {
        sidebarVisible && sidebar.handleNavigationKey(event)
    }

    func toggleSidebar() {
        guard !settings.useTabs, activeSession != nil else { return }
        setSidebarVisible(!sidebarVisible)
    }

    private func setSidebarVisible(_ visible: Bool, restoreFocus: Bool = true) {
        let wasRequested = sidebarRequested
        sidebarRequested = visible
        refresh(animateSidebar: true)
        if visible {
            content.layoutSubtreeIfNeeded()
            sidebar.focus()
            for session in sessions { scheduleSidebarPreview(for: session) }
        } else if wasRequested, restoreFocus, let session = activeSession, let id = session.activeTerminalUUID() {
            session.focus(uuid: id)
        }
    }

    func toggleFullscreen() { window?.toggleFullScreen(nil) }

    private func refresh(animateSidebar: Bool = false) {
        updateWindowOpacity()
        let activeTerminal = activeSession?.activeTerminal
        findButton?.isEnabled = activeTerminal != nil
        findButton?.state = activeTerminal?.isFindVisible == true ? .on : .off
        let selected = activeSession?.uuid
        let items = sessions.map {
            SessionListItem(uuid: $0.uuid, name: WindowTitleController.sessionName($0, settings: settings),
                            notifications: notifications[$0.uuid] ?? [],
                            hasNewOutput: sessionsWithNewOutput.contains($0.uuid))
        }
        let tabPosition = isQuake ? settings.quakeTabPosition : settings.tabPosition
        tabs.vertical = tabPosition == .left || tabPosition == .right
        tabs.middleClickCloses = settings.middleClickClose
        sidebar.middleClickCloses = settings.middleClickClose
        tabs.display(items, selected: selected)
        sidebar.display(items, selected: selected)
        tabs.isHidden = !settings.useTabs
        content.sidebarDismissal.isHidden = !sidebarVisible
        sidebarButton?.isHidden = settings.useTabs
        sidebarButton?.isEnabled = !sessions.isEmpty
        sidebarButton?.state = sidebarVisible ? .on : .off
        let notificationCount = notifications.values.reduce(0) { $0 + $1.count }
        let sessionCount = "\(activeSessionIndex.map { $0 + 1 } ?? 0) / \(sessions.count)"
        sidebarButton?.title = notificationCount == 0 ? sessionCount : sessionCount + " (\(notificationCount))"
        sidebarButton?.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        content.sidebarOnRight = settings.sidebarOnRight
        content.position = tabPosition
        content.needsLayout = true
        content.setSidebarRevealed(sidebarVisible, animating: animateSidebar && !settings.useTabs)
        window?.title = WindowTitleController.windowTitle(activeSession, settings: settings, template: windowTitleOverride,
                                                           sessionIndex: activeSessionIndex, sessionCount: sessions.count)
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
        if session !== activeSession, sessions.contains(where: { $0 === session }),
           sessionsWithNewOutput.insert(session.uuid).inserted, settings.useTabs {
            refresh()
        }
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
                                       title: String, body: String, kind: TerminalNotificationKind) {
        let windowIsActive = notificationWindowIsKey(window)
        let focused = activeSession === session && session.activeTerminal === terminal && windowIsActive
        guard !focused, kind != .completed || settings.notifyOnProcessComplete else { return }
        if session !== activeSession, sessions.contains(where: { $0 === session }) {
            notifications[session.uuid, default: []].append(body)
            refresh()
        }
        guard settings.notifyOnProcessComplete, !windowIsActive else { return }
        let message = kind == .application ? body : WindowTitleController.sessionName(session, settings: settings) + " — " + body
        postNotification(terminal.uuid + "." + kind.rawValue, title, message,
                         TerminalNotificationTarget(terminalUUID: terminal.uuid, sessionUUID: session.uuid))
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

    private var closeReason: (here: String, elsewhere: String)? {
        if settings.promptOnCloseProcess && sessions.contains(where: { $0.hasBusyProcesses }) {
            return (UIStrings.text("A process is still running in this window."),
                    UIStrings.text("A process is still running in another Milix window."))
        }
        if settings.promptOnClose && sessions.count > 1 {
            return (UIStrings.text("There are multiple sessions open in this window."),
                    UIStrings.text("Another Milix window has multiple open sessions."))
        }
        return nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let reason = closeReason else { return true }
        askClose(title: UIStrings.text("Close Window?"), message: reason.here) { [weak sender] in sender?.close() }
        return false
    }

    var canPresentQuitConfirmation: Bool {
        window?.isVisible == true && window?.isMiniaturized == false
    }

    func confirmQuit(fallback: AppWindowController?, _ completion: @escaping (Bool) -> Void) -> Bool {
        guard let reason = closeReason, let window else { return false }
        let presenter = canPresentQuitConfirmation ? self : fallback ?? self
        if !presenter.canPresentQuitConfirmation {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        }
        presenter.askClose(title: UIStrings.text("Quit Milix?"),
                           message: presenter === self ? reason.here : reason.elsewhere,
                           action: { completion(true) }, canceled: { completion(false) })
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

    func newSession(profileID: String, workingDirectory: String?, title: String? = nil, command: String? = nil) {
        if sidebarVisible { setSidebarVisible(false) }
        guard settings.promptOnNewSession else {
            createSession(profileID: profileID, workingDirectory: workingDirectory, title: title, command: command)
            return
        }
        guard let window, window.attachedSheet == nil else { return }
        let ids = profiles.allProfileIDs()
        let picker = NSPopUpButton()
        picker.addItems(withTitles: ids.map { profiles.profile(id: $0).name })
        if let index = ids.firstIndex(of: profileID) { picker.selectItem(at: index) }

        let nameField = NSTextField(string: settings.sessionName)
        nameField.setAccessibilityLabel(UIStrings.text("Name"))
        nameField.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true
        let fields = NSGridView(views: [
            [NSTextField(labelWithString: UIStrings.text("Name")), nameField],
            [NSTextField(labelWithString: UIStrings.text("Profile")), picker],
        ])
        fields.column(at: 0).xPlacement = .trailing
        fields.column(at: 1).xPlacement = .fill
        fields.rowSpacing = 8
        fields.frame.size = fields.fittingSize

        let alert = NSAlert()
        alert.messageText = UIStrings.text("New Session")
        alert.accessoryView = fields
        alert.addButton(withTitle: UIStrings.text("Create"))
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.window.initialFirstResponder = nameField
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            let name = nameField.stringValue
            let index = picker.indexOfSelectedItem
            let chosenProfile = ids.indices.contains(index) ? ids[index] : profileID
            DispatchQueue.main.async {
                self?.createSession(profileID: chosenProfile, workingDirectory: workingDirectory,
                                    title: title, command: command, name: name)
            }
        }
        nameField.selectText(nil)
    }

    private func renameWindow() {
        guard let window, window.attachedSheet == nil else { return }
        RenameSheet.show(title: UIStrings.text("Rename Window"), initial: windowTitleOverride ?? settings.appTitle,
                         scope: .window, in: window) { [weak self] name in
            self?.windowTitleOverride = name.isEmpty ? nil : name
            self?.refresh()
        }
    }

    private func renameSession(uuid: String? = nil) {
        let session = uuid.flatMap { id in sessions.first { $0.uuid == id } } ?? activeSession
        guard let window, window.attachedSheet == nil, let session else { return }
        let initial = session.name.isEmpty ? settings.sessionName : session.name
        RenameSheet.show(title: UIStrings.text("Rename Session"), initial: initial, scope: .session, in: window) { [weak session] name in
            session?.name = name
        }
    }

    private func splitState(for source: TerminalViewController, launch: CommandLineParams) -> TerminalState? {
        var profile = source.selectedProfileID
        if let requested = launch.profile {
            guard let match = profiles.allProfileIDs().first(where: {
                $0 == requested || profiles.profile(id: $0).name == requested
            }) else { return nil }
            profile = match
        }
        let directory = launch.workingDirectory ?? launch.invocationDirectory ?? source.localWorkingDirectory ?? ""
        if !directory.isEmpty {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory),
                  isDirectory.boolValue else { return nil }
        }
        return TerminalState(profileID: profile, directory: directory, overrideTitle: launch.title,
                             overrideCommand: launch.command)
    }

    @discardableResult
    func performAction(_ id: String, session: SessionController? = nil, terminalUUID: String? = nil,
                       launch: CommandLineParams? = nil) -> Bool {
        let session = session ?? activeSession
        let terminal = terminalUUID ?? session?.activeTerminalUUID()
        switch id {
        case "app-new-window": onNewWindow?(terminal.flatMap { session?.terminal(uuid: $0) })
        case "app-preferences": showPreferences()
        case "app-shortcuts": showShortcutList()
        case "app-about": showAbout()
        case "app-toggle-quake": onToggleQuake?()
        case "win-new-session":
            let source = terminal.flatMap { session?.terminal(uuid: $0) }
            newSession(profileID: source?.selectedProfileID ?? profiles.defaultProfileID,
                       workingDirectory: source?.localWorkingDirectory)
        case "win-view-sidebar": toggleSidebar()
        case "win-toggle-tabs": settings.useTabs.toggle()
        case "win-fullscreen": toggleFullscreen()
        case "win-rename-window": renameWindow()
        case "win-switch-to-next-session": nextSession()
        case "win-switch-to-previous-session": previousSession()
        case "win-reorder-previous-session", "win-reorder-next-session":
            if let index = activeSessionIndex {
                reorderSession(from: index, to: index + (id == "win-reorder-previous-session" ? -1 : 1))
            }
        case "session-open": chooseSessionFiles()
        case "session-save": saveSession(session, asCopy: false)
        case "session-save-as": saveSession(session, asCopy: true)
        case "session-detach": if let session { onDetachSession?(session, nil) }
        case "session-close": if let session { closeSession(uuid: session.uuid) }
        case "session-name": renameSession(uuid: session?.uuid)
        case "session-synchronize-input": session?.synchronizeInput.toggle()
        case "session-add-right", "session-add-down", "session-add-auto":
            guard let session, let terminal, let source = session.terminal(uuid: terminal) else { return false }
            let state = launch.flatMap { splitState(for: source, launch: $0) }
            if launch != nil && state == nil { return false }
            if id == "session-add-auto" {
                session.addAuto(relativeTo: terminal, state: state)
            } else {
                session.addTerminal(relativeTo: terminal, orientation: id == "session-add-right" ? .horizontal : .vertical,
                                    side: .after, state: state)
            }
        case "session-switch-to-next-terminal": session?.focusNext()
        case "session-switch-to-previous-terminal": session?.focusPrevious()
        case "terminal-encoding-preference": showTerminalPreferences(profileID: nil, editingEncodings: true)
        case "terminal-profile-preference":
            showTerminalPreferences(profileID: terminal.flatMap { session?.terminal(uuid: $0)?.profileID })
        case "session-maximize": session?.maximizeTerminal(uuid: session?.maximizedUUID == nil ? terminal : nil)
        default:
            if let action = ActionRouter.terminalActions[id],
               let target = terminal.flatMap({ session?.terminal(uuid: $0) }) { target.perform(action) }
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
        return index == 0 ? 9 : index - 1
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

    private weak var findButton: NSButton?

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
                button.setButtonType(.pushOnPushOff)
                findButton = button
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
        } else if id == "terminal-find" {
            activeSession?.activeTerminal?.toggleFind()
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

    @objc func showPreferences() { showTerminalPreferences(profileID: nil) }

    func showTerminalPreferences(profileID: String?, editingEncodings: Bool = false) {
        if preferences == nil {
            preferences = PreferencesWindowController(settings: settings, profiles: profiles, preferredScreen: preferredScreen)
        }
        preferences?.show(profileID: profileID, editingEncodings: editingEncodings)
    }

    func openKeyboardMenu() -> Bool {
        guard let source = NSApp.mainMenu, let canvas = window?.contentView else { return false }
        let menu = MainMenuBuilder.keyboardMenu(from: source)
        guard !menu.items.isEmpty else { return false }
        let edge = canvas.isFlipped ? canvas.bounds.minY : canvas.bounds.maxY
        menu.popUp(positioning: nil, at: NSPoint(x: canvas.bounds.minX, y: edge), in: canvas)
        return true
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
