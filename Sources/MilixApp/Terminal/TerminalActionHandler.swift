import AppKit

enum TerminalAction: Int {
    case copy, paste, pastePrimary, selectAll, unselectAll
    case zoomIn, zoomOut, zoomNormal, reset, resetAndClear
    case readOnly, close, detach, maximize, titleStyle, copyAsHTML
    case editOverrides, scrollUp, scrollDown, pageUp, pageDown, toggleMargin
    case find, findNext, findPrevious, bookmark, addBookmark, password, insertNumber, saveScrollback, advancedPaste, fileBrowser
    case nextPrompt, previousPrompt, monitorSilence, syncInputOverride
}

extension TerminalViewController: NSMenuDelegate {
    @objc func showActions(_ sender: NSButton) {
        makeActionsMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
    }

    func makeActionsMenu() -> NSMenu {
        let menu = NSMenu(title: UIStrings.text("Terminal"))
        menu.delegate = self
        menu.autoenablesItems = false
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let groups: [[(String, TerminalAction)]] = [
            [("Copy", .copy), ("Paste", .paste), ("Advanced Paste…", .advancedPaste), ("Find…", .find),
             ("Bookmarks…", .bookmark), ("Add Bookmark…", .addBookmark), ("Insert Password…", .password), ("Paste Primary", .pastePrimary),
             ("Select All", .selectAll), ("Clear Selection", .unselectAll)],
            [("Zoom In", .zoomIn), ("Zoom Out", .zoomOut), ("Actual Size", .zoomNormal),
             ("Reset", .reset), ("Reset and Clear", .resetAndClear), ("Save Scrollback…", .saveScrollback)],
            [("Scroll Up", .scrollUp), ("Scroll Down", .scrollDown), ("Page Up", .pageUp), ("Page Down", .pageDown)],
            [("Read Only", .readOnly), ("Participate in Synchronized Input", .syncInputOverride), ("Monitor Silence", .monitorSilence), ("Cycle Title Style", .titleStyle), ("Show Column Guide", .toggleMargin),
             ("Maximize Terminal", .maximize), ("Edit Overrides…", .editOverrides), ("Detach Terminal", .detach), ("Close Terminal", .close)]
        ]

        for (index, group) in groups.enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for (title, action) in group {
                let item = menu.addItem(withTitle: UIStrings.text(title), action: #selector(performMenuAction(_:)), keyEquivalent: "")
                item.target = self
                item.tag = action.rawValue
                item.isEnabled = action != .maximize || !isSingleTerminal
                if action == .readOnly { item.state = isReadOnly ? .on : .off }
                if action == .monitorSilence { item.state = monitorsSilence ? .on : .off }
                if action == .syncInputOverride { item.state = synchronizeInputOverride ? .on : .off }
                if action == .toggleMargin { item.state = marginEnabled ? .on : .off }
            }
        }
        let encodingTitle = UIStrings.text("Encoding")
        let encodingMenu = NSMenu(title: encodingTitle)
        let otherTitle = UIStrings.text("Other Encodings")
        let othersMenu = NSMenu(title: otherTitle)
        let preferred = preferredEncodings
        for (encodings, submenu) in [(preferred, encodingMenu), (TerminalCharset.supported.filter { !preferred.contains($0) }, othersMenu)] {
            submenu.autoenablesItems = false
            for name in encodings {
                let item = submenu.addItem(withTitle: name, action: #selector(selectEncodingFromMenu(_:)), keyEquivalent: "")
                item.target = self
                item.state = name == terminalEncoding ? .on : .off
            }
        }
        if !othersMenu.items.isEmpty {
            let item = NSMenuItem(title: otherTitle, action: nil, keyEquivalent: "")
            item.submenu = othersMenu
            encodingMenu.addItem(item)
        }
        let encodingItem = NSMenuItem(title: encodingTitle, action: nil, keyEquivalent: "")
        encodingItem.submenu = encodingMenu
        menu.addItem(encodingItem)

        let profileMenu = NSMenu(title: UIStrings.text("Profile"))
        for (id, name) in availableProfiles {
            let item = profileMenu.addItem(withTitle: name, action: #selector(selectProfile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = id == profileID ? .on : .off
        }
        if !profileMenu.items.isEmpty {
            let profileItem = NSMenuItem(title: UIStrings.text("Profile"), action: nil, keyEquivalent: "")
            profileItem.submenu = profileMenu
            menu.insertItem(profileItem, at: 0)
            menu.insertItem(.separator(), at: 1)
        }
    }

    @objc private func selectEncodingFromMenu(_ item: NSMenuItem) {
        selectEncoding(item.title)
    }

    @objc private func performMenuAction(_ sender: NSMenuItem) {
        if let action = TerminalAction(rawValue: sender.tag) { perform(action) }
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { selectProfile(id: id) }
    }
}
