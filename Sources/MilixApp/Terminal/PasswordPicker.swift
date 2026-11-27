import AppKit
import MilixCore

enum PasswordPicker {
    static func present(in window: NSWindow, store: PasswordStore = PasswordStore(), insert: @escaping (String) -> Void) {
        guard window.attachedSheet == nil else { return }
        do {
            let accounts = try store.listAccounts()
            if accounts.isEmpty {
                save(in: window, store: store, insert: insert)
                return
            }
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 28))
            picker.addItems(withTitles: accounts)
            let alert = NSAlert()
            alert.messageText = UIStrings.text("Insert Password")
            alert.accessoryView = picker
            alert.addButton(withTitle: UIStrings.text("Insert"))
            alert.addButton(withTitle: UIStrings.text("Cancel"))
            alert.addButton(withTitle: UIStrings.text("Manage…"))
            alert.beginSheetModal(for: window) { response in
                guard accounts.indices.contains(picker.indexOfSelectedItem) else { return }
                let account = accounts[picker.indexOfSelectedItem]
                if response == .alertThirdButtonReturn {
                    DispatchQueue.main.async { manage(account, in: window, store: store, insert: insert) }
                } else if response == .alertFirstButtonReturn {
                    do { if let secret = try store.load(account: account) { insert(secret) } }
                    catch { report(error, in: window) }
                }
            }
        } catch { report(error, in: window) }
    }

    private static func manage(_ account: String, in window: NSWindow, store: PasswordStore, insert: @escaping (String) -> Void) {
        let alert = NSAlert()
        alert.messageText = UIStrings.text("Manage Keychain Passwords")
        alert.informativeText = account
        alert.addButton(withTitle: UIStrings.text("Add…"))
        alert.addButton(withTitle: UIStrings.text("Replace…"))
        alert.addButton(withTitle: UIStrings.text("Delete…"))
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.beginSheetModal(for: window) { response in
            DispatchQueue.main.async {
                switch response {
                case .alertFirstButtonReturn: save(in: window, store: store, insert: insert)
                case .alertSecondButtonReturn: save(in: window, store: store, account: account, insert: insert)
                case .alertThirdButtonReturn:
                    let confirmation = NSAlert()
                    confirmation.messageText = UIStrings.text("Delete Password?")
                    confirmation.informativeText = account
                    confirmation.addButton(withTitle: UIStrings.text("Cancel"))
                    confirmation.addButton(withTitle: UIStrings.text("Delete"))
                    confirmation.beginSheetModal(for: window) { action in
                        guard action == .alertSecondButtonReturn else { return }
                        do { try store.delete(account: account) } catch { report(error, in: window) }
                    }
                default: break
                }
            }
        }
    }

    private static func save(in window: NSWindow, store: PasswordStore, account existing: String? = nil,
                             insert: @escaping (String) -> Void) {
        let account = NSTextField(string: existing ?? "")
        account.isEditable = existing == nil
        let secret = NSSecureTextField(frame: .zero)
        let grid = NSGridView(views: [[NSTextField(labelWithString: UIStrings.text("Account")), account],
                                      [NSTextField(labelWithString: UIStrings.text("Password")), secret]])
        for input in [account, secret] { input.widthAnchor.constraint(greaterThanOrEqualToConstant: 235).isActive = true }
        grid.frame.size = grid.fittingSize
        let alert = NSAlert()
        alert.messageText = existing == nil ? UIStrings.text("Save Password to Keychain") : UIStrings.text("Replace Keychain Password")
        alert.accessoryView = grid
        alert.addButton(withTitle: UIStrings.text("Save"))
        alert.addButton(withTitle: UIStrings.text("Cancel"))
        alert.beginSheetModal(for: window) { response in
            defer { secret.stringValue = "" }
            guard response == .alertFirstButtonReturn, !account.stringValue.isEmpty, !secret.stringValue.isEmpty else { return }
            do {
                try store.save(account: account.stringValue, password: secret.stringValue)
                DispatchQueue.main.async { present(in: window, store: store, insert: insert) }
            } catch { report(error, in: window) }
        }
    }

    private static func report(_ error: Error, in window: NSWindow) {
        DispatchQueue.main.async { NSAlert(error: error).beginSheetModal(for: window) }
    }
}
