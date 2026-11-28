import AppKit

enum TerminalAction: Int {
    case copy, paste, pastePrimary, selectAll, unselectAll
    case zoomIn, zoomOut, zoomNormal, reset, resetAndClear
    case readOnly, close, detach, maximize, titleStyle, copyAsHTML
    case editOverrides, scrollUp, scrollDown, pageUp, pageDown, toggleMargin
    case find, findNext, findPrevious, bookmark, addBookmark, password, insertNumber, saveScrollback, advancedPaste, fileBrowser
    case nextPrompt, previousPrompt, monitorSilence, syncInputOverride
    case splitRight, splitDown, editProfile, editEncodings, fixSize
}

struct TerminalMenuLink {
    let address: String
    let open: () -> Void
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

    func makeContextMenu(link: TerminalMenuLink?) -> NSMenu {
        let menu = NSMenu(title: UIStrings.text("Terminal"))
        menu.autoenablesItems = false
        if let link {
            for (title, action) in [("Open Link", #selector(openContextLink(_:))),
                                    ("Copy Link Address", #selector(copyContextLink(_:)))] {
                let item = menu.addItem(withTitle: UIStrings.text(title), action: action, keyEquivalent: "")
                item.target = self
                item.representedObject = link
            }
            menu.addItem(.separator())
        }

        for (title, action, symbol) in [("Split Right", TerminalAction.splitRight, "rectangle.split.2x1"),
                                        ("Split Down", .splitDown, "rectangle.split.1x2")] {
            let item = appendAction(action, title: title, to: menu)
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.isEnabled = !isMaximized && delegate is SessionController
        }

        menu.addItem(.separator())
        appendAction(.copy, title: "Copy", to: menu).isEnabled = hasSelection
        appendAction(.copyAsHTML, title: "Copy as HTML", to: menu).isEnabled = hasSelection
        appendAction(.paste, title: "Paste", to: menu).isEnabled =
            !isReadOnly && NSPasteboard.general.canReadObject(forClasses: [NSString.self], options: nil)
        appendAction(.pastePrimary, title: "Paste Primary", to: menu).isEnabled = !isReadOnly && Self.primarySelection != nil
        appendAction(.selectAll, title: "Select All", to: menu)

        if !showsTerminalHeader {
            menu.addItem(.separator())
            appendAction(.maximize, title: isMaximized ? "Restore Terminal" : "Maximize Terminal", to: menu)
                .isEnabled = !isSingleTerminal
            appendAction(.close, title: "Close Terminal", to: menu)
            if synchronizeInput {
                appendAction(.syncInputOverride, title: "Participate in Synchronized Input", to: menu)
                    .state = synchronizeInputOverride ? .on : .off
            }
            menu.addItem(.separator())
            appendTerminalSections(to: menu, encodingInOther: false)
        } else {
            menu.addItem(.separator())
            menu.addItem(makeProfileMenuItem())
        }
        menu.addItem(makeEncodingMenuItem())
        return menu
    }

    @discardableResult
    private func appendAction(_ action: TerminalAction, title: String, to menu: NSMenu) -> NSMenuItem {
        let item = menu.addItem(withTitle: UIStrings.text(title), action: #selector(performMenuAction(_:)), keyEquivalent: "")
        item.target = self
        item.tag = action.rawValue
        return item
    }

    @objc private func openContextLink(_ item: NSMenuItem) {
        (item.representedObject as? TerminalMenuLink)?.open()
    }

    @objc private func copyContextLink(_ item: NSMenuItem) {
        guard let link = item.representedObject as? TerminalMenuLink else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.address, forType: .string)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        appendTerminalSections(to: menu, encodingInOther: true)
    }

    private func appendTerminalSections(to menu: NSMenu, encodingInOther: Bool) {
        appendAction(.find, title: "Find…", to: menu)
        appendAction(.readOnly, title: "Read Only", to: menu).state = isReadOnly ? .on : .off
        appendAction(.fixSize, title: "Fix terminal grid", to: menu).state = isGridFixed ? .on : .off
        menu.addItem(.separator())

        let assistants = submenu("Assistants", in: menu)
        appendAction(.password, title: "Insert Password…", to: assistants)
        appendAction(.bookmark, title: "Bookmarks…", to: assistants)
        appendAction(.addBookmark, title: "Add Bookmark…", to: assistants)
        menu.addItem(makeProfileMenuItem())

        let other = submenu("Other", in: menu)
        appendAction(.fileBrowser, title: "Show File Browser…", to: other).isEnabled = fileBrowserDirectory != nil
        other.addItem(.separator())
        appendAction(.saveScrollback, title: "Save Scrollback…", to: other)
        appendAction(.reset, title: "Reset", to: other)
        appendAction(.resetAndClear, title: "Reset and Clear", to: other)
        other.addItem(.separator())
        if encodingInOther { other.addItem(makeEncodingMenuItem()) }
        appendAction(.editOverrides, title: "Edit Overrides…", to: other)
        appendAction(.monitorSilence, title: "Monitor Silence", to: other).state = monitorsSilence ? .on : .off
        appendAction(.toggleMargin, title: "Show Column Guide", to: other).state = marginEnabled ? .on : .off
        other.addItem(.separator())
        appendAction(.zoomIn, title: "Zoom In", to: other)
        appendAction(.zoomOut, title: "Zoom Out", to: other)
        appendAction(.zoomNormal, title: "Actual Size", to: other)
        appendAction(.scrollUp, title: "Scroll Up", to: other)
        appendAction(.scrollDown, title: "Scroll Down", to: other)
        appendAction(.pageUp, title: "Page Up", to: other)
        appendAction(.pageDown, title: "Page Down", to: other)
        appendAction(.titleStyle, title: "Cycle Title Style", to: other)
        appendAction(.detach, title: "Detach Terminal", to: other)
        if encodingInOther {
            let clipboard = submenu("Clipboard", in: other)
            appendAction(.copy, title: "Copy", to: clipboard).isEnabled = hasSelection
            appendAction(.copyAsHTML, title: "Copy as HTML", to: clipboard).isEnabled = hasSelection
            appendAction(.paste, title: "Paste", to: clipboard).isEnabled = !isReadOnly
            appendAction(.pastePrimary, title: "Paste Primary", to: clipboard).isEnabled = !isReadOnly && Self.primarySelection != nil
            appendAction(.advancedPaste, title: "Advanced Paste…", to: clipboard).isEnabled = !isReadOnly
            appendAction(.selectAll, title: "Select All", to: clipboard)
            appendAction(.unselectAll, title: "Clear Selection", to: clipboard)
            appendAction(.maximize, title: isMaximized ? "Restore Terminal" : "Maximize Terminal", to: other).isEnabled = !isSingleTerminal
            appendAction(.close, title: "Close Terminal", to: other)
        } else {
            appendAction(.advancedPaste, title: "Advanced Paste…", to: other).isEnabled = !isReadOnly
            appendAction(.unselectAll, title: "Clear Selection", to: other)
        }
    }

    private func submenu(_ title: String, in parent: NSMenu) -> NSMenu {
        let item = parent.addItem(withTitle: UIStrings.text(title), action: nil, keyEquivalent: "")
        let menu = NSMenu(title: item.title)
        menu.autoenablesItems = false
        item.submenu = menu
        return menu
    }

    private func makeEncodingMenuItem() -> NSMenuItem {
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
        encodingMenu.addItem(.separator())
        appendAction(.editEncodings, title: "Edit Encodings", to: encodingMenu)
        let encodingItem = NSMenuItem(title: encodingTitle, action: nil, keyEquivalent: "")
        encodingItem.submenu = encodingMenu
        return encodingItem
    }

    private func makeProfileMenuItem() -> NSMenuItem {
        let profileMenu = NSMenu(title: UIStrings.text("Profile"))
        for (id, name) in availableProfiles {
            let item = profileMenu.addItem(withTitle: name, action: #selector(selectProfile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = id == profileID ? .on : .off
        }
        let profileItem = NSMenuItem(title: UIStrings.text("Profile"), action: nil, keyEquivalent: "")
        profileItem.submenu = profileMenu
        profileMenu.addItem(.separator())
        appendAction(.editProfile, title: "Edit Profile", to: profileMenu)
        return profileItem
    }

    @objc private func selectEncodingFromMenu(_ item: NSMenuItem) {
        chooseEncoding(item.title)
    }

    @objc private func performMenuAction(_ sender: NSMenuItem) {
        if let action = TerminalAction(rawValue: sender.tag) { perform(action) }
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { chooseProfile(id) }
    }
}
