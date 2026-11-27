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
    private let startup: CommandLineParams
    private let preferredScreen: NSScreen?
    private let coordinator: SingleInstanceCoordinator?

    init(profiles: ProfileStore = ProfileStore(), settings: AppSettings = .shared,
         startup: CommandLineParams = CommandLineParams(), coordinator: SingleInstanceCoordinator? = nil,
         preferredScreen: NSScreen? = nil, enableGlobalHotKey: Bool = false) {
        self.profiles = profiles
        self.settings = settings
        self.startup = startup
        self.coordinator = coordinator
        self.preferredScreen = preferredScreen
        self.enableGlobalHotKey = enableGlobalHotKey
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
                guard try coordinator.claimPrimary() else { try coordinator.forward(params); return }
                owner = coordinator
            }
            AppSettings.importLegacyPreferences()
            let application = NSApplication.shared
            let delegate = MilixApp(startup: params, coordinator: owner, enableGlobalHotKey: owner != nil)
            application.delegate = delegate
            withExtendedLifetime(delegate) { application.run() }
        } catch {
            FileHandle.standardError.write(Data(("milix: " + error.localizedDescription + "\n").utf8))
            exit(2)
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = FinderDirectoryService { [weak self] in self?.openFinderDirectories($0) }
    }

    func openFinderDirectories(_ directories: [URL]) {
        guard hasLaunched else {
            pendingDirectories.append(contentsOf: directories)
            return
        }
        for directory in directories {
            var request = CommandLineParams()
            request.workingDirectory = directory.path
            handleLaunch(request, destination: appWindow == nil ? .window : .session)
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
        if let coordinator {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                for request in coordinator.pendingRequests() { self?.handleLaunch(request) }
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
            window.createSession(profileID: profileID, workingDirectory: options.workingDirectory,
                                 title: options.title, command: options.command)
        }
        let controller = QuakeController(windowController: window, settings: settings, preferredScreen: preferredScreen)
        quakeController = controller
        window.installMainMenu()
        controller.show()
    }

    private func handleLaunch(_ params: CommandLineParams, destination: NewInstanceModeHandler.Destination? = nil) {
        if params.quake { toggleQuake(params); return }
        let target = destination ?? NewInstanceModeHandler.destination(for: params, mode: settings.newInstanceMode, hasWindow: appWindow != nil)
        let window = target == .window ? createWindow(createDefaultSession: false, present: false) : appWindow
        guard let window else { return }
        let profileID = params.profile.flatMap { name in
            profiles.allProfileIDs().first { $0 == name || profiles.profile(id: $0).name == name }
        } ?? profiles.defaultProfileID
        if !params.sessionFiles.isEmpty {
            for path in params.sessionFiles {
                do {
                    try window.openSession(from: URL(fileURLWithPath: path))
                } catch { window.reportLaunchError(error) }
            }
        } else {
            switch target {
            case .window, .session:
                window.createSession(profileID: profileID, workingDirectory: params.workingDirectory,
                                     title: params.title, command: params.command)
            case .splitRight, .splitDown:
                if let session = window.activeSession, let active = session.activeTerminal {
                    let source = active.snapshot()
                    let state = TerminalState(profileID: params.profile == nil ? source.profileID : profileID,
                                              directory: params.workingDirectory ?? source.directory,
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
        window.launch(createDefaultSession: false)
        window.window?.makeKeyAndOrderFront(nil)
        window.applyWindowOptions(params)
        if params.preferences { window.showPreferences() }
        if let action = params.action, routers[ObjectIdentifier(window)]?.execute(
            actionId: action, targetTerminalUUID: params.terminalUUID) != true {
            window.reportLaunchError(CommandLineParams.Invalid.argument(action))
        }
    }

    private func applyTheme() {
        switch settings.themeVariant {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    @discardableResult
    func createWindow(createDefaultSession: Bool = true, quake: Bool = false, present: Bool = true) -> AppWindowController {
        let window = AppWindowController(profiles: profiles, settings: settings, preferredScreen: preferredScreen, quake: quake)
        if !quake, let position = appWindow?.window?.frame.origin, let native = window.window {
            native.setFrameOrigin(NSPoint(x: position.x + 32, y: position.y - 32))
            if let preferredScreen { native.keepOnScreen(preferredScreen) }
        }
        let router = ActionRouter(window: window)
        router.applicationAction = { [weak self, weak window] id, _ in
            guard let self, let window else { return false }
            switch id {
            case "app-new-window": createWindow()
            case "app-toggle-quake": toggleQuake()
            case "app-new-session": window.performAction("win-new-session")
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
            self?.windows.reversed().first { $0.tabs.containsScreenPoint(point) }?.tabs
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
            target.window?.placeNearDrop(point, preferredScreen: preferredScreen)
            if target.acceptSession(session, from: window) { target.launch(createDefaultSession: false) }
        }
        window.onDetachSession = { [weak self, weak window] session, point in
            guard let self, let window else { return }
            if let point, windows.contains(where: { $0.window?.isVisible == true && $0.window?.frame.contains(point) == true }) { return }
            let target = createWindow(createDefaultSession: false, present: false)
            if let point { target.window?.placeNearDrop(point, preferredScreen: preferredScreen) }
            target.acceptSession(session, from: window)
            target.launch(createDefaultSession: false)
        }
        window.onNewWindow = { [weak self] in self?.createWindow() }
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
        guard appWindow?.confirmQuit({ allowed in
            DispatchQueue.main.async { sender.reply(toApplicationShouldTerminate: allowed) }
        }) == true else { return .terminateNow }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) { windows.forEach { $0.terminate() } }
}
