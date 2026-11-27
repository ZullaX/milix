import AppKit
import MilixCore

final class ShortcutManager {
    private let settings: AppSettings
    private let profiles: ProfileStore
    private let bindings: () -> KeybindingsStore
    private let activeRouter: () -> ActionRouter?
    private var monitor: Any?
    private var actions: [GTKAccelerator: String] = [:]
    private var profileActions: [GTKAccelerator: String] = [:]
    private var observers: [NSObjectProtocol] = []

    init(settings: AppSettings, profiles: ProfileStore, bindings: @escaping () -> KeybindingsStore = { KeybindingsStore() },
         activeRouter: @escaping () -> ActionRouter?) {
        self.settings = settings
        self.profiles = profiles
        self.bindings = bindings
        self.activeRouter = activeRouter
        reload()
        for name in [ProfileStore.didChange, KeybindingsStore.didChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in self?.reload()
            })
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { [weak self] event in
            guard let self else { return event }
            if event.type == .scrollWheel {
                guard settings.controlScrollZoom, let window = event.window else { return event }
                return TerminalChromeView.routeZoomScroll(event, in: window, at: event.locationInWindow) ? nil : event
            }
            return handleKeyEvent(event)
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func reload() {
        actions.removeAll()
        profileActions.removeAll()
        for (id, value) in bindings().allBindings().sorted(by: { $0.key < $1.key }) {
            guard let shortcut = GTKAccelerator(value), !shortcut.isReserved, actions[shortcut] == nil else { continue }
            actions[shortcut] = id
        }
        for id in profiles.allProfileIDs() {
            guard let shortcut = GTKAccelerator(profiles.profile(id: id).shortcut),
                  !shortcut.isReserved, actions[shortcut] == nil, profileActions[shortcut] == nil else { continue }
            profileActions[shortcut] = id
        }
    }

    func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        handle(event) || SwiftTermEngine.handleEraseKey(event) ? nil : event
    }

    @discardableResult
    func handle(_ event: NSEvent) -> Bool {
        guard settings.acceleratorsEnabled, let router = activeRouter(),
              let window = router.window?.window, event.window === window,
              window.attachedSheet == nil,
              let shortcut = GTKAccelerator(event: event)?.unshiftedSymbol else { return false }
        if window.firstResponder is NSTextView {
            guard router.window?.activeSession?.activeTerminal?.searchHasFocus == true,
                  let id = actions[shortcut], id.hasPrefix("terminal-find") else { return false }
            return router.execute(actionId: id)
        }
        if let id = actions[shortcut] { return router.execute(actionId: id) }
        if let profileID = profileActions[shortcut], let terminal = router.window?.activeSession?.activeTerminal {
            terminal.selectProfile(id: profileID)
            return true
        }
        return false
    }
}
