import AppKit
import MilixCore

@main
final class MilixApp: NSObject, NSApplicationDelegate {
    private let profiles: ProfileStore
    private let settings: AppSettings
    private(set) var appWindow: AppWindowController?
    private var windows: [AppWindowController] = []
    private var shortcuts: ShortcutManager?
    private var routers: [ObjectIdentifier: ActionRouter] = [:]
    private var themeObserver: NSObjectProtocol?
    private var quakeController: QuakeController?
    private var globalHotKey: GlobalHotKey?
    private let enableGlobalHotKey: Bool
    private var instanceTimer: Timer?
    private var hasLaunched = false
    private var pendingSessionFiles: [String] = []
    private var pendingDirectories: [URL] = []
    private var pendingNotificationTargets: [TerminalNotificationTarget] = []
    private let notifications: UserNotificationsGateway
    private let startup: CommandLineParams
    private let preferredScreen: NSScreen?
    private let coordinator: SingleInstanceCoordinator?

    init(profiles: ProfileStore = ProfileStore(), settings: AppSettings = .shared,
         startup: CommandLineParams = CommandLineParams(), coordinator: SingleInstanceCoordinator? = nil,
         preferredScreen: NSScreen? = nil, enableGlobalHotKey: Bool = false,
         notifications: UserNotificationsGateway = .shared) {
        self.profiles = profiles
        self.settings = settings
        self.startup = startup
        self.coordinator = coordinator
        self.preferredScreen = preferredScreen
        self.enableGlobalHotKey = enableGlobalHotKey
        self.notifications = notifications
        super.init()
    }

    static func main() {
        do {
            let params = try CommandLineParams(arguments: Array(CommandLine.arguments.dropFirst()))
            if params.help { print(CommandLineParams.usage); return }
            if params.version {
                print(Constants.applicationName + " " + Constants.applicationVersion)
                return
            }
            var owner: SingleInstanceCoordinator?
            if !params.newProcess {
                let coordinator = try SingleInstanceCoordinator(namespace: Bundle.main.bundleIdentifier ?? Constants.applicationID,
                                                                group: params.group)
                guard try coordinator.claimPrimary() else {
                    if params.action != nil {
                        let reply = try coordinator.forwardAndWait(params)
                        if let diagnostic = reply.diagnostic {
                            FileHandle.standardError.write(Data(("milix: " + diagnostic + "\n").utf8))
                        }
                        if reply.status != 0 { exit(reply.status) }
                    } else {
                        try coordinator.forward(params)
                    }
                    return
                }
                owner = coordinator
            }
            if params.action != nil {
                throw CommandLineParams.Invalid.incompatibility("--action requires a running Milix instance.")
            }
            AppSettings.importLegacyPreferences()
            let application = NSApplication.shared
            let delegate = MilixApp(startup: params, coordinator: owner, enableGlobalHotKey: owner != nil)
            application.delegate = delegate
            withExtendedLifetime(delegate) { application.run() }
        } catch {
            FileHandle.standardError.write(Data(("milix: " + error.localizedDescription + "\n").utf8))
            exit((error as? CommandLineParams.Invalid)?.exitStatus ?? 2)
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = FinderDirectoryService { [weak self] in self?.openFinderDirectories($0) }
        notifications.onActivate = { [weak self] in self?.openNotificationTarget($0) }
        notifications.installResponseHandler()
    }

    func openFinderDirectories(_ directories: [URL]) {
        guard hasLaunched else {
            pendingDirectories.append(contentsOf: directories)
            return
        }
        for directory in directories {
            var request = CommandLineParams()
            request.workingDirectory = directory.path
            handleLaunch(request)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings.registerDefaults()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        applyTheme()
        themeObserver = NotificationCenter.default.addObserver(forName: .tilixSettingsChanged, object: settings, queue: .main) {
            [weak self] notification in
            switch notification.userInfo?["key"] as? String {
            case "theme-variant": self?.applyTheme()
            case "quake-global-hotkey": self?.applyGlobalHotKey()
            default: break
            }
        }
        shortcuts = ShortcutManager(settings: settings, profiles: profiles) { [weak self] in
            guard let self, let appWindow else { return nil }
            return routers[ObjectIdentifier(appWindow)]
        }
        applyGlobalHotKey()
        var launch = startup
        launch.sessionFiles.append(contentsOf: pendingSessionFiles)
        pendingSessionFiles.removeAll()
        hasLaunched = true
        let directories = pendingDirectories
        pendingDirectories.removeAll()
        if directories.isEmpty || launch != CommandLineParams() { handleLaunch(launch) }
        openFinderDirectories(directories)
        let noticeTargets = pendingNotificationTargets
        pendingNotificationTargets.removeAll()
        noticeTargets.forEach(openNotificationTarget)
        if let coordinator {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self else { return }
                coordinator.processPendingRequests { request in
                    if let action = request.action { return self.runCommandLineAction(action, params: request) }
                    self.handleLaunch(request)
                    return .init()
                }
            }
            instanceTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        NSApp.activate(ignoringOtherApps: true)
        if let window = appWindow?.window { InstallerCleanup.offer(in: window) }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL).map { $0.standardizedFileURL.path }
        guard !files.isEmpty else { return }
        guard hasLaunched else {
            pendingSessionFiles.append(contentsOf: files)
            return
        }
        var request = CommandLineParams()
        request.sessionFiles = files
        handleLaunch(request)
    }

    deinit {
        instanceTimer?.invalidate()
        if let themeObserver { NotificationCenter.default.removeObserver(themeObserver) }
    }

    private func applyGlobalHotKey() {
        guard enableGlobalHotKey else { return }
        if globalHotKey == nil { globalHotKey = GlobalHotKey { [weak self] in self?.toggleQuake() } }
        do {
            try globalHotKey?.register(settings.quakeGlobalHotkey)
            settings.quakeHotkeyError = nil
        } catch { settings.quakeHotkeyError = error.localizedDescription }
    }

    func toggleQuake(_ options: CommandLineParams = CommandLineParams()) {
        if let quakeController { quakeController.toggle(); return }
        let window = createWindow(createDefaultSession: false, quake: true, present: false)
        let profileID = options.profile.flatMap { name in
            profiles.allProfileIDs().first { $0 == name || profiles.profile(id: $0).name == name }
        } ?? profiles.defaultProfileID
        if let file = options.sessionFiles.first {
            do { try window.openSession(from: URL(fileURLWithPath: file)) }
            catch { window.reportLaunchError(error) }
        }
        if window.sessions.isEmpty {
            window.createSession(profileID: profileID, workingDirectory: launchDirectory(options.workingDirectory),
                                 title: options.title, command: options.command)
        }
        let controller = QuakeController(windowController: window, settings: settings, preferredScreen: preferredScreen)
        quakeController = controller
        window.installMainMenu()
        controller.show()
    }

    private func handleLaunch(_ params: CommandLineParams) {
        if params.quake { toggleQuake(params); return }
        let source = appWindow?.activeSession?.activeTerminal
        let target = NewInstanceModeHandler.destination(for: params, mode: settings.newInstanceMode, hasWindow: appWindow != nil)
        let window = target == .window ? createWindow(createDefaultSession: false, present: false) : appWindow
        guard let window else { return }
        let profileID = launchProfile(params.profile, inheriting: source)
        let directory = launchDirectory(params.workingDirectory, inheriting: source)
        if !params.sessionFiles.isEmpty {
            for path in params.sessionFiles {
                do {
                    try window.openSession(from: URL(fileURLWithPath: path))
                } catch { window.reportLaunchError(error) }
            }
        } else {
            switch target {
            case .window, .session:
                window.createSession(profileID: profileID, workingDirectory: directory,
                                     title: params.title, command: params.command)
            case .splitRight, .splitDown:
                if let session = window.activeSession, let active = session.activeTerminal {
                    let state = TerminalState(profileID: profileID, directory: directory ?? "",
                                              overrideTitle: params.title, overrideCommand: params.command)
                    session.addTerminal(relativeTo: active.uuid, orientation: target == .splitRight ? .horizontal : .vertical,
                                        side: .after, state: state)
                }
            case .focus: break
            }
        }
        if window.sessions.isEmpty { window.createSession(profileID: profileID, workingDirectory: nil) }
        window.installMainMenu()
        NSApp.activate(ignoringOtherApps: true)
        window.launch(createDefaultSession: false, options: params)
        window.window?.makeKeyAndOrderFront(nil)
        window.applyWindowOptions(params)
        if params.preferences { window.showPreferences() }
    }

    private func terminalLocation(_ uuid: String, sessionUUID: String? = nil) -> (AppWindowController, SessionController)? {
        for window in windows {
            if let session = window.sessions.first(where: {
                (sessionUUID == nil || $0.uuid == sessionUUID) && $0.terminal(uuid: uuid) != nil
            }) {
                return (window, session)
            }
        }
        return nil
    }

    private func openNotificationTarget(_ target: TerminalNotificationTarget) {
        guard hasLaunched else {
            pendingNotificationTargets.append(target)
            return
        }
        if !activateTerminal(uuid: target.terminalUUID, preferredSessionUUID: target.sessionUUID) {
            activateSession(uuid: target.sessionUUID)
        }
    }

    @discardableResult
    private func activateSession(uuid: String) -> Bool {
        for window in windows {
            if let session = window.sessions.first(where: { $0.uuid == uuid }) {
                window.revealSession(session)
                raiseWindow(window)
                return true
            }
        }
        return false
    }

    private func activateTerminal(uuid: String, preferredSessionUUID: String? = nil) -> Bool {
        let preferred = preferredSessionUUID.flatMap { terminalLocation(uuid, sessionUUID: $0) }
        guard let (window, session) = preferred ?? terminalLocation(uuid) else { return false }
        window.revealSession(session, terminalUUID: uuid)
        raiseWindow(window)
        return true
    }

    private func raiseWindow(_ controller: AppWindowController) {
        if let quakeController, quakeController.windowController === controller {
            quakeController.show()
            return
        }
        guard let window = controller.window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func runCommandLineAction(_ action: String, params: CommandLineParams) -> SingleInstanceCoordinator.Reply {
        let terminalUUID = params.terminalUUID
        let location = terminalUUID.flatMap { terminalLocation($0) }
        let target = terminalUUID == nil ? appWindow : location?.0
        let focusUUID = terminalUUID ?? target?.activeSession?.activeTerminalUUID()
        guard let target, routers[ObjectIdentifier(target)]?.execute(
            actionId: action, session: location?.1, terminalUUID: terminalUUID, launch: params) == true else {
            let detail = params.terminalUUID.map { " for terminal \($0)" } ?? ""
            return .init(status: 1, diagnostic: "Could not execute action \(action)" + detail)
        }
        if params.focusWindow {
            // A terminal action can move its target into another window before activation.
            let focused = focusUUID == nil ? target : focusUUID.flatMap { terminalLocation($0) }?.0
            if let focused, windows.contains(where: { $0 === focused }) { raiseWindow(focused) }
        }
        return .init()
    }

    private func applyTheme() {
        switch settings.themeVariant {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func launchProfile(_ requested: String?, inheriting source: TerminalViewController?) -> String {
        guard let requested else { return source?.selectedProfileID ?? profiles.defaultProfileID }
        return profiles.allProfileIDs().first { $0 == requested || profiles.profile(id: $0).name == requested }
            ?? profiles.defaultProfileID
    }

    private func launchDirectory(_ requested: String?, inheriting source: TerminalViewController? = nil) -> String? {
        if let requested {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: requested, isDirectory: &isDirectory), isDirectory.boolValue {
                return requested
            }
        }
        return source?.localWorkingDirectory
    }

    private func createWindow(inheriting source: TerminalViewController?, launch: CommandLineParams? = nil) {
        let window = createWindow(createDefaultSession: false, present: false)
        window.createSession(profileID: launchProfile(launch?.profile, inheriting: source),
                             workingDirectory: launchDirectory(launch?.workingDirectory, inheriting: source),
                             title: launch?.title, command: launch?.command)
        window.installMainMenu()
        window.launch(createDefaultSession: false)
    }

    @discardableResult
    func createWindow(createDefaultSession: Bool = true, quake: Bool = false, present: Bool = true) -> AppWindowController {
        let window = AppWindowController(profiles: profiles, settings: settings, preferredScreen: preferredScreen, quake: quake,
                                         postNotification: { [notifications] id, title, body, target in
            notifications.post(identifier: id, title: title, body: body, target: target)
        })
        if !quake, let position = appWindow?.window?.frame.origin, let native = window.window {
            native.setFrameOrigin(NSPoint(x: position.x + 32, y: position.y - 32))
            if let preferredScreen { native.keepOnScreen(preferredScreen) }
        }
        let router = ActionRouter(window: window)
        router.applicationAction = { [weak self, weak window] id, source, launch, parameter in
            guard let self, let window else { return false }
            switch id {
            case "app-activate-terminal":
                guard let uuid = parameter ?? source?.uuid else { return false }
                return activateTerminal(uuid: uuid)
            case "app-activate-session":
                let sourceSession = source.flatMap { self.terminalLocation($0.uuid)?.1 }
                guard let uuid = parameter ?? sourceSession?.uuid else { return false }
                return activateSession(uuid: uuid)
            case "app-new-window": createWindow(inheriting: source, launch: launch)
            case "app-toggle-quake": toggleQuake()
            case "app-new-session":
                window.newSession(profileID: launchProfile(launch?.profile, inheriting: source),
                                  workingDirectory: launchDirectory(launch?.workingDirectory, inheriting: source),
                                  title: launch?.title, command: launch?.command)
            case "app-quit":
                // Return the IPC reply before allowing AppKit to terminate the process.
                DispatchQueue.main.async { NSApp.terminate(nil) }
            case "app-preferences": window.showPreferences()
            case "app-shortcuts": window.showShortcutList()
            default: return false
            }
            return true
        }
        routers[ObjectIdentifier(window)] = router
        windows.append(window)
        appWindow = window
        window.tabs.stripAtPoint = { [weak self] point in
            let hitWindow = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
            guard let target = self?.windows.first(where: { $0.window?.windowNumber == hitWindow }),
                  target.tabs.containsScreenPoint(point) else { return nil }
            return target.tabs
        }
        window.findWindowForTabs = { [weak self] tabs in self?.windows.first(where: { $0.tabs === tabs }) }
        window.onDetachTerminal = { [weak self, weak window] session, terminal, point in
            guard let self, let window else { return }
            if let point, windows.contains(where: { $0.window?.isVisible == true && $0.window?.frame.contains(point) == true }) { return }
            let target = createWindow(createDefaultSession: false, present: false)
            if let point { target.window?.placeNearDrop(point, preferredScreen: preferredScreen) }
            if session.terminalUUIDs().count == 1 { target.acceptSession(session, from: window) }
            else { target.acceptTerminal(terminal, from: session) }
            target.launch(createDefaultSession: false)
        }
        window.onPullTabOut = { [weak self, weak window] session, point in
            guard let self, let window else { return }
            let target = createWindow(createDefaultSession: false, present: false)
            if let frame = window.window?.frame { target.window?.setFrame(frame, display: false) }
            let topLeft = LiveSessionDragWindow.topLeft(at: point)
            target.window?.placeNearDrop(topLeft, preferredScreen: preferredScreen)
            if target.acceptSession(session, from: window) {
                target.launch(createDefaultSession: false, restoreSavedState: false)
            } else {
                target.window?.close()
            }
        }
        window.onDetachSession = { [weak self, weak window] session, point in
            guard let self, let window else { return }
            if let point, windows.contains(where: { $0.window?.isVisible == true && $0.window?.frame.contains(point) == true }) { return }
            let target = createWindow(createDefaultSession: false, present: false)
            if let point { target.window?.placeNearDrop(point, preferredScreen: preferredScreen) }
            target.acceptSession(session, from: window)
            target.launch(createDefaultSession: false)
        }
        window.onNewWindow = { [weak self] source in self?.createWindow(inheriting: source) }
        window.onToggleQuake = { [weak self] in self?.toggleQuake() }
        window.onBecomeKey = { [weak self] current in
            guard let self, appWindow !== current else { return }
            appWindow = current
            current.installMainMenu()
        }
        window.onClose = { [weak self] closing in
            guard let self else { return }
            if quakeController?.windowController === closing { quakeController = nil }
            windows.removeAll { $0 === closing }
            routers.removeValue(forKey: ObjectIdentifier(closing))
            if appWindow === closing {
                appWindow = windows.last
                appWindow?.installMainMenu()
            }
        }
        if present {
            window.installMainMenu()
            window.launch(createDefaultSession: createDefaultSession)
        }
        return window
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let controller = windows.last(where: { !$0.isQuake }) ?? appWindow else {
            createWindow()
            return false
        }
        if controller.isQuake, let quakeController { quakeController.show() }
        else if let window = controller.window {
            sender.activate(ignoringOtherApps: true)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
        }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        confirmQuit { allowed in
            DispatchQueue.main.async { sender.reply(toApplicationShouldTerminate: allowed) }
        } ? .terminateLater : .terminateNow
    }

    func confirmQuit(_ completion: @escaping (Bool) -> Void) -> Bool {
        let visible = appWindow?.canPresentQuitConfirmation == true
            ? appWindow : windows.first(where: \.canPresentQuitConfirmation)
        if let appWindow, appWindow.confirmQuit(fallback: visible, completion) { return true }
        return windows.contains { $0 !== appWindow && $0.confirmQuit(fallback: visible, completion) }
    }

    func applicationWillTerminate(_ notification: Notification) { windows.forEach { $0.terminate() } }
}
