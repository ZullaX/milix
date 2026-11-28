import AppKit
import Carbon.HIToolbox
import MilixCore

final class ShortcutManager {
    static func importTilixBindings(from url: URL, into store: inout KeybindingsStore) throws {
        let imported = try TilixConfigurationImport.keybindings(from: url)
        let combined = store.allBindings().merging(imported) { _, value in value }
        for (action, value) in imported.sorted(by: { $0.key < $1.key }) {
            if value == "disabled" { continue }
            guard let shortcut = GTKAccelerator(value), !shortcut.isReserved,
                  !combined.contains(where: { $0.key != action && GTKAccelerator($0.value) == shortcut }) else {
                throw NSError(domain: "Milix.ShortcutImport", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: UIStrings.format("Cannot assign the imported shortcut for %@.", action)
                ])
            }
        }
        store.setShortcuts(imported)
    }

    private let settings: AppSettings
    private let profiles: ProfileStore
    private let bindings: () -> KeybindingsStore
    private let openMenu: (AppWindowController) -> Bool
    private let activeRouter: () -> ActionRouter?
    private var monitor: Any?
    private var actions: [GTKAccelerator: String] = [:]
    private var profileActions: [GTKAccelerator: String] = [:]
    private var observers: [NSObjectProtocol] = []

    init(settings: AppSettings, profiles: ProfileStore, bindings: @escaping () -> KeybindingsStore = { KeybindingsStore() },
         openMenu: @escaping (AppWindowController) -> Bool = { $0.openKeyboardMenu() },
         activeRouter: @escaping () -> ActionRouter?) {
        self.settings = settings
        self.profiles = profiles
        self.bindings = bindings
        self.activeRouter = activeRouter
        self.openMenu = openMenu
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
        guard let router = activeRouter(), let controller = router.window,
              let window = controller.window, event.window === window,
              window.attachedSheet == nil else { return false }
        if controller.handleSidebarNavigationKey(event) { return true }
        if settings.menuAcceleratorEnabled, event.keyCode == UInt16(kVK_F10),
           event.modifierFlags.intersection([.command, .shift, .control, .option]).isEmpty {
            if event.isARepeat || openMenu(controller) { return true }
        }
        guard settings.acceleratorsEnabled,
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
