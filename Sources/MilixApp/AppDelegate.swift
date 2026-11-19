import AppKit

@main
final class MilixApp: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screenFrame = NSScreen.main?.frame ?? .init(x: 0, y: 0, width: 800, height: 600)
        let windowRect = CGRect(x: (screenFrame.width - 800) / 2,
                                y: (screenFrame.height - 600) / 2,
                                width: 800,
                                height: 600)

        let window = NSWindow(contentRect: windowRect,
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered,
                              defer: false)
        window.title = "Milix"

        let label = NSTextField(labelWithString: "Milix for Mac — scaffold (M01)")
        label.isEditable = false
        label.isSelectable = false
        label.isBordered = false
        label.alignment = .center
        label.frame = CGRect(x: 0, y: 0, width: 800, height: 600)

        window.contentView = NSView(frame: windowRect)
        window.contentView?.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: window.contentView!.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: window.contentView!.centerYAnchor)
        ])

        window.makeKeyAndOrderFront(nil)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
