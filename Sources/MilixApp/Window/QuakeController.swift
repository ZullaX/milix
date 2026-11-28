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
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            guard let self, windowController.window?.isVisible == true else { return }
            applyGeometry()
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
        panel.collectionBehavior = Self.collectionBehavior(allWorkspaces: settings.quakeShowOnAllWorkspaces)
        panel.animationBehavior = settings.quakeDisableAnimation ? .none : .utilityWindow
        panel.setFrame(Self.frame(in: screen.visibleFrame, widthPercent: settings.quakeWidthPercent,
                                 heightPercent: settings.quakeHeightPercent, alignment: settings.quakeAlignment,
                                 position: settings.quakeWindowPosition), display: true)
    }

    private func chosenScreen() -> NSScreen? {
        let screens = NSScreen.screens
        let screenKey = NSDeviceDescriptionKey("NSScreenNumber")
        if let preferredID = preferredScreen?.deviceDescription[screenKey] as? NSNumber,
           let preferred = screens.first(where: { $0.deviceDescription[screenKey] as? NSNumber == preferredID }) {
            return preferred
        }
        let pointer = settings.quakeActiveMonitor ? NSEvent.mouseLocation : nil
        guard let index = Self.displayIndex(frames: screens.map(\.frame), pointer: pointer,
                                            configuredIndex: settings.quakeSpecificMonitor) else { return nil }
        return screens[index]
    }

    static func collectionBehavior(allWorkspaces: Bool) -> NSWindow.CollectionBehavior {
        let spaces: NSWindow.CollectionBehavior = allWorkspaces ? .canJoinAllSpaces : .moveToActiveSpace
        return [spaces, .fullScreenAuxiliary, .canJoinAllApplications]
    }

    static func displayIndex(frames: [NSRect], pointer: NSPoint?, configuredIndex: Int) -> Int? {
        guard !frames.isEmpty else { return nil }
        if let pointer {
            if let exact = frames.firstIndex(where: { $0.contains(pointer) }) { return exact }
            func distance(to frame: NSRect) -> CGFloat {
                let x = max(frame.minX - pointer.x, 0, pointer.x - frame.maxX)
                let y = max(frame.minY - pointer.y, 0, pointer.y - frame.maxY)
                return x * x + y * y
            }
            return frames.indices.min { distance(to: frames[$0]) < distance(to: frames[$1]) }
        }
        return frames.indices.contains(configuredIndex) ? configuredIndex : 0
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
