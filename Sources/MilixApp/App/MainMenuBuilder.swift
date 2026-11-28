import AppKit
import MilixUpdater

enum MainMenuBuilder {
    static func keyboardMenu(from source: NSMenu) -> NSMenu {
        let menu = NSMenu(title: UIStrings.text("Milix"))
        for item in source.items {
            guard let submenu = item.submenu else { continue }
            submenu.delegate?.menuNeedsUpdate?(submenu)
            let entry = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            entry.submenu = submenu.copy() as? NSMenu
            menu.addItem(entry)
        }
        return menu
    }

    static func install(for controller: AppWindowController) {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem()
            let menu = NSMenu(title: UIStrings.text(title))
            item.submenu = menu
            main.addItem(item)
            return menu
        }
        func route(_ title: String, _ id: String, key: String = "", in menu: NSMenu) {
            let item = menu.addItem(withTitle: UIStrings.text(title), action: #selector(AppWindowController.menuAction(_:)), keyEquivalent: key)
            item.target = controller
            item.representedObject = id
        }
        let app = submenu("Milix")
        app.addItem(withTitle: UIStrings.text("About Milix"), action: #selector(AppWindowController.showAbout), keyEquivalent: "").target = controller
        if let update = MilixMakeUpdateMenuItem(UIStrings.text("Check for Updates…")) {
            app.addItem(update)
        }
        app.addItem(withTitle: UIStrings.text("Preferences…"), action: #selector(AppWindowController.showPreferences), keyEquivalent: ",").target = controller
        app.addItem(.separator())
        app.addItem(withTitle: UIStrings.text("Hide Milix"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: UIStrings.text("Quit Milix"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu("File")
        route("New Window", "app-new-window", key: "n", in: file)
        route("New Session", "win-new-session", key: "t", in: file)
        file.addItem(.separator())
        route("Open Session…", "session-open", key: "o", in: file)
        let recent = NSMenuItem(title: UIStrings.text("Open Recent"), action: nil, keyEquivalent: "")
        recent.submenu = controller.recentSessionsMenu()
        file.addItem(recent)
        route("Save Session", "session-save", key: "s", in: file)
        route("Save Session As…", "session-save-as", key: "S", in: file)

        let edit = submenu("Edit")
        edit.addItem(withTitle: UIStrings.text("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: UIStrings.text("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: UIStrings.text("Select All"), action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a")
        route("Find…", "terminal-find", key: "f", in: edit)
        route("Find Next", "terminal-find-next", key: "g", in: edit)
        route("Find Previous", "terminal-find-previous", in: edit)
        route("Advanced Paste…", "terminal-advanced-paste", in: edit)

        let view = submenu("View")
        route("Show or Hide Sidebar", "win-view-sidebar", in: view)
        route("Show or Hide Tabs", "win-toggle-tabs", in: view)
        route("Toggle Quake", "app-toggle-quake", in: view)
        route("Toggle Full Screen", "win-fullscreen", in: view)
        view.addItem(withTitle: UIStrings.text("Zoom Window"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")

        let terminal = controller.terminalMenuItem
        terminal.menu?.removeItem(terminal)
        main.addItem(terminal)
        let session = NSMenuItem()
        session.submenu = controller.sessionMenu()
        main.addItem(session)
        let windows = submenu("Window")
        route("Rename Window…", "win-rename-window", in: windows)
        windows.addItem(withTitle: UIStrings.text("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let close = windows.addItem(withTitle: UIStrings.text("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        close.target = controller.window
        let help = submenu("Help")
        help.addItem(withTitle: UIStrings.text("Keyboard Shortcuts"), action: #selector(AppWindowController.showShortcutList), keyEquivalent: "").target = controller
        help.addItem(withTitle: UIStrings.text("Send Test Notification"), action: #selector(AppWindowController.testNotification), keyEquivalent: "").target = controller
        NSApp.mainMenu = main
        NSApp.windowsMenu = windows
    }
}
