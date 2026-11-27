import AppKit
import MilixCore

final class QuakeController {
    let windowController: AppWindowController
    private let settings: AppSettings
    private let preferredScreen: NSScreen?
    private var observers: [NSObjectProtocol] = []
    private var scheduledHide: DispatchWorkItem?

    init(windowController: AppWindowController, settings: AppSettings, preferredScreen: NSScreen?) {
        self.windowController = windowController
        self.settings = settings
        self.preferredScreen = preferredScreen
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: windowController.window, queue: .main) {
            [weak self] _ in self?.lostFocus()
        })
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: windowController.window, queue: .main) {
            [weak self] _ in self?.cancelHide()
        })
        observers.append(center.addObserver(forName: .tilixSettingsChanged, object: settings, queue: .main) {
            [weak self] note in
            guard let self, (note.userInfo?["key"] as? String)?.hasPrefix("quake-") == true else { return }
            if windowController.window?.isVisible == true { applyGeometry() }
        })
    }

    deinit {
        cancelHide()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func toggle() {
        if windowController.window?.isVisible == true { hide() } else { show() }
    }

    func show() {
        guard let panel = windowController.window else { return }
        cancelHide()
        applyGeometry()
        NSApp.activate(ignoringOtherApps: true)
        windowController.launch()
        panel.makeKeyAndOrderFront(nil)
        if let session = windowController.activeSession, let uuid = session.activeTerminalUUID() {
            session.focus(uuid: uuid)
        }
    }

    func hide() {
        cancelHide()
        windowController.window?.orderOut(nil)
    }

    private func cancelHide() {
        scheduledHide?.cancel()
        scheduledHide = nil
    }

    private func lostFocus() {
        cancelHide()
        guard settings.quakeHideLoseFocus, windowController.window?.isVisible == true else { return }
        let delay = TimeInterval(max(0, min(60_000, settings.quakeHideLoseFocusDelay))) / 1_000
        let task = DispatchWorkItem { [weak self] in
            guard let self, settings.quakeHideLoseFocus, windowController.window?.isKeyWindow != true, windowController.window?.attachedSheet == nil else { return }
            hide()
        }
        scheduledHide = task
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }

    private func applyGeometry() {
        guard let panel = windowController.window, let screen = chosenScreen() else { return }
        panel.level = settings.quakeKeepOnTop ? .floating : .normal
        panel.collectionBehavior = settings.quakeShowOnAllWorkspaces
            ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.animationBehavior = settings.quakeDisableAnimation ? .none : .utilityWindow
        panel.setFrame(Self.frame(in: screen.visibleFrame, widthPercent: settings.quakeWidthPercent,
                                 heightPercent: settings.quakeHeightPercent, alignment: settings.quakeAlignment,
                                 position: settings.quakeWindowPosition), display: true)
    }

    private func chosenScreen() -> NSScreen? {
        if let preferredScreen { return preferredScreen }
        let screens = NSScreen.screens
        if settings.quakeActiveMonitor {
            return screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? screens.first
        }
        let index = settings.quakeSpecificMonitor
        return screens.indices.contains(index) ? screens[index] : NSScreen.main ?? screens.first
    }

    static func frame(in area: NSRect, widthPercent: Int, heightPercent: Int,
                      alignment: MilixCore.Alignment, position: QuakePosition) -> NSRect {
        let width = floor(area.width * CGFloat(min(100, max(10, widthPercent))) / 100)
        let height = floor(area.height * CGFloat(min(100, max(10, heightPercent))) / 100)
        let x: CGFloat
        switch alignment {
        case .left: x = area.minX
        case .center: x = area.midX - width / 2
        case .right: x = area.maxX - width
        }
        return NSRect(x: x, y: position == .top ? area.maxY - height : area.minY, width: width, height: height)
    }
}
