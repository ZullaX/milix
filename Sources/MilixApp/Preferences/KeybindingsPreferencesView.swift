import AppKit
import SwiftUI
import MilixCore

struct KeybindingsPreferencesView: View {
    @State private var keys = KeybindingsStore()
    @State private var search = ""
    @State private var error: String?
    @State private var confirmReset = false

    private var matching: [String] {
        keys.allBindings().keys.sorted().filter {
            search.isEmpty || preferenceName($0).localizedCaseInsensitiveContains(search) ||
                keys.shortcut(for: $0).localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack {
            HStack {
                TextField("Filter actions", text: $search)
                Button(UIStrings.text("Import Tilix Shortcuts…"), action: importShortcuts)
                Button(UIStrings.text("Reset Defaults…")) { confirmReset = true }
            }.padding(.horizontal)
            List(matching, id: \.self) { action in
                ShortcutRecorderRow(label: preferenceName(action), value: Binding(
                    get: { keys.shortcut(for: action) },
                    set: { update(action, value: $0) }
                ))
            }
        }
        .alert(UIStrings.text("Reset Keyboard Shortcuts?"), isPresented: $confirmReset) {
            Button(UIStrings.text("Reset"), role: .destructive) {
                var updated = keys
                updated.resetToDefaults()
                keys = updated
            }
            Button(UIStrings.text("Cancel"), role: .cancel) {}
        }
        .alert(UIStrings.text("Could Not Assign Shortcut"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button(UIStrings.text("OK")) { error = nil }
        } message: { Text(error ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: KeybindingsStore.didChange)) { _ in keys = KeybindingsStore() }
    }

    private func importShortcuts() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                var updated = keys
                try ShortcutManager.importTilixBindings(from: url, into: &updated)
                keys = updated
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func update(_ id: String, value: String) {
        if let accelerator = GTKAccelerator(value) {
            if accelerator.isReserved {
                error = "This shortcut is reserved by the macOS menu."
                return
            }
            if let existing = keys.allBindings().first(where: {
                $0.key != id && GTKAccelerator($0.value) == accelerator
            }) {
                error = "Already assigned to " + preferenceName(existing.key) + "."
                return
            }
        }
        var updated = keys
        updated.setShortcut(value, for: id)
        keys = updated
    }
}

struct ShortcutRecorderRow: View {
    let label: String
    @Binding var value: String

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            ShortcutRecorder(value: $value)
                .frame(width: 165, height: 24)
            Button {
                value = "disabled"
            } label: { Image(systemName: "xmark.circle") }
            .help("Disable shortcut")
            .disabled(GTKAccelerator(value) == nil)
        }
    }
}

private struct ShortcutRecorder: NSViewRepresentable {
    @Binding var value: String

    final class Button: NSButton {
        var changed: ((String) -> Void)?
        var value = ""
        private var monitor: Any?
        private var observer: NSObjectProtocol?

        override init(frame: NSRect) {
            super.init(frame: frame)
            bezelStyle = .rounded
            target = self
            action = #selector(begin)
            toolTip = "Click to record a shortcut. Press Escape to cancel."
        }

        required init?(coder: NSCoder) { nil }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { stop() }
            super.viewWillMove(toWindow: newWindow)
        }

        func display(_ value: String) {
            self.value = value
            if monitor == nil { title = GTKAccelerator(value) == nil ? "Record" : value }
        }

        @objc private func begin() {
            stop()
            title = UIStrings.text("Press a shortcut…")
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification,
                                                              object: window, queue: .main) { [weak self] _ in self?.stop() }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
                guard let self else { return event }
                if event.type != .keyDown || event.window !== window { stop(); return event }
                if event.keyCode == 53 { stop(); return nil }
                guard !event.isARepeat, let shortcut = GTKAccelerator(event: event),
                      !shortcut.modifiers.isEmpty || shortcut.key.unicodeScalars.first.map({ $0.value >= 0xF704 }) == true,
                      GTKAccelerator(shortcut.gtkString) != nil else { NSSound.beep(); return nil }
                stop()
                changed?(shortcut.gtkString)
                return nil
            }
        }

        private func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            display(value)
        }
    }

    func makeNSView(context: Context) -> Button { Button(frame: .zero) }
    func updateNSView(_ view: Button, context: Context) {
        view.changed = { value = $0 }
        view.display(value)
    }
}
