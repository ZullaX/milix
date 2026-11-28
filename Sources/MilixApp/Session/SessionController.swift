import AppKit
import class SwiftTerm.TerminalView
import MilixCore

enum FocusDirection {
    case left, right, up, down

    var axis: SplitOrientation { self == .left || self == .right ? .horizontal : .vertical }
    var side: SplitSide { self == .left || self == .up ? .before : .after }
}

typealias ResizeDirection = FocusDirection

protocol TerminalFactory {
    func makeTerminal(state: TerminalState) -> TerminalViewController
}

struct DefaultTerminalFactory: TerminalFactory {
    let profiles: ProfileStore
    let settings: AppSettings

    func makeTerminal(state: TerminalState) -> TerminalViewController {
        TerminalViewController(state: state, profiles: profiles, settings: settings)
    }
}

enum TerminalNotificationKind: String {
    case application
    case completed
    case silence
}

protocol SessionDelegate: AnyObject {
    func sessionRequestClose(_ session: SessionController)
    func sessionDidChangeOpacity(_ session: SessionController)
    func sessionDidRenderOutput(_ session: SessionController)
    func sessionDidChangeState(_ session: SessionController)
    func sessionDidReceiveNotification(_ session: SessionController, terminal: TerminalViewController,
                                       title: String, body: String, kind: TerminalNotificationKind)
    func sessionRequestDetach(_ session: SessionController)
}

extension SessionDelegate {
    func sessionDidChangeOpacity(_ session: SessionController) {}
    func sessionDidRenderOutput(_ session: SessionController) {}
    func sessionDidReceiveNotification(_ session: SessionController, terminal: TerminalViewController,
                                       title: String, body: String, kind: TerminalNotificationKind) {}
    func sessionRequestDetach(_ session: SessionController) {} // M10
}

final class SessionController: NSViewController, TerminalDelegate {
    enum InvalidDocument: Error { case inconsistentTerminals, multipleMaximizedTerminals }

    let uuid: String
    private(set) var thumbnail: NSImage?
    var fileURL: URL?
    var name: String { didSet { if name != oldValue { delegate?.sessionDidChangeState(self) } } }
    var synchronizeInput: Bool {
        didSet {
            terminals.values.forEach { $0.synchronizeInput = synchronizeInput }
            if synchronizeInput != oldValue { delegate?.sessionDidChangeState(self) }
        }
    }
    private(set) var root: SplitNode?
    private(set) var maximizedUUID: String?
    weak var delegate: SessionDelegate?
    private let factory: TerminalFactory
    private let settings: AppSettings
    private var terminals: [String: TerminalViewController] = [:]
    private var focusedUUID: String?
    private var observers: [NSObjectProtocol] = []
    private var started = false
    private let initialSize: NSSize

    var hasBusyProcesses: Bool { terminals.values.contains { $0.isBusy } }
    var activeTerminal: TerminalViewController? { focusedUUID.flatMap { terminals[$0] } }
    var layoutView: SessionLayoutView { view as! SessionLayoutView }

    init(profileID: String, workingDirectory: String?, factory: TerminalFactory, settings: AppSettings) {
        self.factory = factory
        self.settings = settings
        self.uuid = UUID().uuidString
        self.name = ""
        self.synchronizeInput = false
        self.initialSize = NSSize(width: 800, height: 600)
        super.init(nibName: nil, bundle: nil)
        let terminal = makeTerminal(TerminalState(profileID: profileID, directory: workingDirectory ?? ""))
        root = .leaf(terminalUUID: terminal.uuid)
        focusedUUID = terminal.uuid
        observe()
    }

    init(from document: SessionDocument, initialSize: NSSize, factory: TerminalFactory, settings: AppSettings) throws {
        self.factory = factory
        self.settings = settings
        self.uuid = document.uuid
        self.name = document.name
        self.synchronizeInput = document.synchronizeInput
        self.initialSize = initialSize
        super.init(nibName: nil, bundle: nil)
        let ids = document.root.terminalUUIDs
        guard ids.count == Set(ids).count, Set(ids) == Set(document.terminals.keys) else {
            throw InvalidDocument.inconsistentTerminals
        }
        let maximized = document.terminals.filter { $0.value.maximized }.keys
        guard maximized.count <= 1 else { throw InvalidDocument.multipleMaximizedTerminals }
        for id in ids {
            guard var state = document.terminals[id] else { throw InvalidDocument.inconsistentTerminals }
            state.uuid = id
            var directory: ObjCBool = false
            if !FileManager.default.fileExists(atPath: state.directory, isDirectory: &directory) || !directory.boolValue {
                state.directory = ""
            }
            guard makeTerminal(state).uuid == id else { throw InvalidDocument.inconsistentTerminals }
        }
        root = document.root
        maximizedUUID = maximized.first
        focusedUUID = maximizedUUID ?? ids.first
        observe()
    }

    init(transferred terminal: TerminalViewController, factory: TerminalFactory, settings: AppSettings) {
        self.factory = factory
        self.settings = settings
        self.uuid = UUID().uuidString
        self.name = ""
        self.synchronizeInput = false
        self.initialSize = NSSize(width: 800, height: 600)
        super.init(nibName: nil, bundle: nil)
        insertTransferredTerminal(terminal)
        observe()
    }

    required init?(coder: NSCoder) { nil }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    override func loadView() {
        let layout = SessionLayoutView(frame: NSRect(origin: .zero, size: initialSize))
        layout.handleWidth = settings.enableWideHandle ? 10 : 5
        layout.onRatioChange = { [weak self] path, ratio in self?.setRatio(ratio, at: path) }
        view = layout
        render()
    }

    private func observe() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didUpdateNotification, object: nil, queue: .main) {
            [weak self] notification in
            guard let self, isViewLoaded, let window = notification.object as? NSWindow, window === view.window else { return }
            if let id = terminals.first(where: { $0.value.terminalView === window.firstResponder })?.key {
                setActive(id)
            }
        })
        observers.append(center.addObserver(forName: .tilixSettingsChanged, object: settings, queue: .main) {
            [weak self] notification in
            guard let self, isViewLoaded, notification.userInfo?["key"] as? String == "enable-wide-handle" else { return }
            layoutView.handleWidth = settings.enableWideHandle ? 10 : 5
        })
    }

    private func makeTerminal(_ state: TerminalState) -> TerminalViewController {
        let terminal = factory.makeTerminal(state: state)
        terminal.delegate = self
        terminal.synchronizeInput = synchronizeInput
        terminals[terminal.uuid] = terminal
        addChild(terminal)
        return terminal
    }

    func start() {
        guard !started else { return }
        started = true
        _ = view
        for id in terminalUUIDs() { if let terminal = terminals[id] { try? terminal.start() } }
        if let focusedUUID { focus(uuid: focusedUUID) }
    }

    func terminate() {
        for terminal in terminals.values { terminal.terminate() }
    }

    func addTerminal(relativeTo refUUID: String, orientation: SplitOrientation, side: SplitSide, state: TerminalState? = nil) {
        guard let lookup = terminals[refUUID], let root else { return }
        let source = lookup.snapshot()
        let terminal = makeTerminal(state ?? TerminalState(profileID: source.profileID, directory: source.directory))
        self.root = root.splitting(refUUID, with: terminal.uuid, orientation: orientation, side: side)
        maximizedUUID = nil
        render()
        if started { try? terminal.start() }
        focus(uuid: terminal.uuid)
        delegate?.sessionDidChangeState(self)
    }

    func addAuto(relativeTo refUUID: String, state: TerminalState? = nil) {
        _ = view
        layoutView.layoutSubtreeIfNeeded()
        let rect = layoutView.paneFrames[refUUID] ?? layoutView.bounds
        addTerminal(relativeTo: refUUID, orientation: rect.width > rect.height ? .horizontal : .vertical, side: .after, state: state)
    }

    @discardableResult
    func moveTerminal(_ terminal: TerminalViewController, beside destination: String, quadrant: DragQuadrant) -> Bool {
        guard let source = terminal.delegate as? SessionController, terminal.uuid != destination,
              terminals[destination] != nil, source.terminals[terminal.uuid] === terminal,
              source === self || terminals[terminal.uuid] == nil else { return false }
        let axis: SplitOrientation = quadrant == .left || quadrant == .right ? .horizontal : .vertical
        let side: SplitSide = quadrant == .left || quadrant == .top ? .before : .after
        if source === self {
            guard let remaining = root?.removing(terminal.uuid) else { return false }
            root = remaining.splitting(destination, with: terminal.uuid, orientation: axis, side: side)
        } else {
            guard let root else { return false }
            guard source.takeTerminal(uuid: terminal.uuid) != nil else { return false }
            attachTerminal(terminal)
            self.root = root.splitting(destination, with: terminal.uuid, orientation: axis, side: side)
            source.didTransferTerminal()
        }
        maximizedUUID = nil
        render()
        focus(uuid: terminal.uuid)
        delegate?.sessionDidChangeState(self)
        return true
    }

    func takeTerminal(uuid: String) -> TerminalViewController? {
        guard let terminal = terminals.removeValue(forKey: uuid) else { return nil }
        root = root?.removing(uuid)
        if maximizedUUID == uuid { maximizedUUID = nil }
        if focusedUUID == uuid { focusedUUID = terminalUUIDs().first }
        render()
        terminal.view.removeFromSuperview()
        terminal.removeFromParent()
        terminal.delegate = nil
        return terminal
    }

    private func attachTerminal(_ terminal: TerminalViewController) {
        terminal.delegate = self
        terminal.synchronizeInput = synchronizeInput
        terminals[terminal.uuid] = terminal
        addChild(terminal)
    }

    func insertTransferredTerminal(_ terminal: TerminalViewController) {
        guard root == nil else { return }
        attachTerminal(terminal)
        root = .leaf(terminalUUID: terminal.uuid)
        focusedUUID = terminal.uuid
        started = true
        render()
    }

    func didTransferTerminal() {
        if root == nil { delegate?.sessionRequestClose(self) }
        else {
            if let focusedUUID, view.window?.isKeyWindow == true { focus(uuid: focusedUUID) }
            delegate?.sessionDidChangeState(self)
        }
    }

    func detachTerminal(_ terminal: TerminalViewController, at point: NSPoint? = nil) {
        if let window = delegate as? AppWindowController {
            window.onDetachTerminal?(self, terminal, point)
        }
    }

    func closeTerminal(uuid: String) {
        let previous = terminalUUIDs()
        guard let index = previous.firstIndex(of: uuid), let terminal = terminals.removeValue(forKey: uuid) else { return }
        terminal.terminate()
        terminal.removeFromParent()
        root = root?.removing(uuid)
        if maximizedUUID == uuid { maximizedUUID = nil }
        if focusedUUID == uuid { focusedUUID = nil }
        render()
        let remaining = terminalUUIDs()
        guard !remaining.isEmpty else {
            delegate?.sessionRequestClose(self)
            return
        }
        focus(uuid: focusedUUID ?? remaining[min(index, remaining.count - 1)])
        delegate?.sessionDidChangeState(self)
    }

    func maximizeTerminal(uuid: String?) {
        guard maximizedUUID != uuid else { return }
        if let uuid, terminals[uuid] == nil { return }
        maximizedUUID = uuid
        render()
        if let id = uuid ?? focusedUUID { focus(uuid: id) }
        delegate?.sessionDidChangeState(self)
    }

    func focus(uuid: String) {
        guard let terminal = terminals[uuid] else { return }
        if let maximizedUUID, maximizedUUID != uuid {
            self.maximizedUUID = uuid
            render()
        }
        _ = view
        if let window = layoutView.window { window.makeFirstResponder(terminal.terminalView) }
        setActive(uuid)
    }

    private func setActive(_ id: String) {
        guard focusedUUID != id else { return }
        focusedUUID = id
        delegate?.sessionDidChangeState(self)
    }

    func focusDirection(_ direction: FocusDirection) {
        guard maximizedUUID == nil, let focusedUUID else { return }
        _ = view
        layoutView.layoutSubtreeIfNeeded()
        guard let current = layoutView.paneFrames[focusedUUID] else { return }
        let horizontal = direction.axis == .horizontal
        let sign: CGFloat = direction.side == .before ? -1 : 1
        let candidates = terminalUUIDs().compactMap { id -> (String, Bool, CGFloat, CGFloat)? in
            guard id != focusedUUID, let candidate = layoutView.paneFrames[id] else { return nil }
            let axial = sign * (horizontal ? candidate.midX - current.midX : candidate.midY - current.midY)
            guard axial > 0 else { return nil }
            let overlap = horizontal
                ? min(current.maxY, candidate.maxY) > max(current.minY, candidate.minY)
                : min(current.maxX, candidate.maxX) > max(current.minX, candidate.minX)
            let cross = abs(horizontal ? candidate.midY - current.midY : candidate.midX - current.midX)
            return (id, overlap, axial, cross)
        }
        if let best = candidates.min(by: { ($0.1 ? 0 : 1, $0.2, $0.3) < ($1.1 ? 0 : 1, $1.2, $1.3) }) { focus(uuid: best.0) }
    }

    func focusNext() { focusRelative(1) }
    func focusPrevious() { focusRelative(-1) }

    private func focusRelative(_ step: Int) {
        let ids = terminalUUIDs()
        guard !ids.isEmpty else { return }
        let current = focusedUUID.flatMap { ids.firstIndex(of: $0) } ?? 0
        focus(uuid: ids[(current + step + ids.count) % ids.count])
    }

    func resize(uuid: String, direction: ResizeDirection, delta: CGFloat) {
        guard maximizedUUID == nil, let root else { return }
        _ = view
        layoutView.layoutSubtreeIfNeeded()
        let divider = root.divider(for: uuid, orientation: direction.axis, side: direction.side)
            ?? root.divider(for: uuid, orientation: direction.axis, side: direction.side == .before ? .after : .before)
        guard let divider else { return }
        let span = layoutView.dividerLength(at: divider.path, axis: direction.axis)
        guard span > 0 else { return }
        let signed = direction.side == .before ? -delta : delta
        setRatio(divider.ratio + Double(signed / span), at: divider.path)
    }

    private func setRatio(_ ratio: Double, at path: [SplitSide]) {
        guard let root else { return }
        let updated = root.withRatio(ratio, at: path)
        guard root != updated else { return }
        self.root = updated
        if isViewLoaded { layoutView.updateRatios(updated) }
        delegate?.sessionDidChangeState(self)
    }

    private func render() {
        let ids = terminalUUIDs()
        for (index, id) in ids.enumerated() {
            terminals[id]?.terminalID = index + 1
            terminals[id]?.isSingleTerminal = ids.count == 1
            terminals[id]?.isMaximized = id == maximizedUUID
        }
        guard isViewLoaded else { return }
        let tree = maximizedUUID.map { SplitNode.leaf(terminalUUID: $0) } ?? root
        let views = (tree?.terminalUUIDs ?? []).reduce(into: [String: NSView]()) { result, id in
            result[id] = terminals[id]?.view
        }
        layoutView.display(tree, views: views)
        layoutView.layoutSubtreeIfNeeded()
    }

    func terminal(uuid: String) -> TerminalViewController? { terminals[uuid] }

    func terminalUUIDs() -> [String] { root?.terminalUUIDs ?? [] }
    func activeTerminalUUID() -> String? { focusedUUID }

    func serialize() -> SessionDocument? {
        guard let root else { return nil }
        let size = isViewLoaded ? view.bounds.size : initialSize
        return SessionDocument(uuid: uuid, name: name, width: Int(size.width), height: Int(size.height),
                               synchronizeInput: synchronizeInput, root: root, terminals: terminals.mapValues { $0.snapshot() })
    }

    func terminalRequestClose(_ terminal: TerminalViewController) { closeTerminal(uuid: terminal.uuid) }

    func terminalRequestMaximize(_ terminal: TerminalViewController) {
        maximizeTerminal(uuid: maximizedUUID == terminal.uuid ? nil : terminal.uuid)
    }

    func captureThumbnail() {
        guard isViewLoaded, !view.bounds.isEmpty else { return }
        view.layoutSubtreeIfNeeded()
        guard let snapshot = SessionDragCoordinator.tabImage(of: view) else { return }
        let size = NSSize(width: 192, height: 108)
        let scale = min(size.width / snapshot.size.width, size.height / snapshot.size.height)
        let width = snapshot.size.width * scale
        let height = snapshot.size.height * scale
        let target = NSRect(x: (size.width - width) / 2, y: (size.height - height) / 2,
                            width: width, height: height)
        let image = NSImage(size: size)
        image.lockFocus()
        snapshot.draw(in: target)
        for id in layoutView.paneFrames.keys {
            guard let terminal = terminals[id]?.terminalView as? TerminalView,
                  let surface = thumbnailSurface(for: terminal) else { continue }
            let pane = terminal.convert(terminal.bounds, to: view)
            let background = NSRect(x: target.minX + (pane.minX - view.bounds.minX) * scale,
                                    y: target.minY + (view.bounds.maxY - pane.maxY) * scale,
                                    width: pane.width * scale, height: pane.height * scale)
            terminal.nativeBackgroundColor.withAlphaComponent(1).setFill()
            background.fill()
            surface.draw(in: background)
        }
        image.unlockFocus()
        thumbnail = image
    }

    private func thumbnailSurface(for terminal: TerminalView) -> NSImage? {
        let bounds = terminal.bounds
        let width = Int(ceil(bounds.width))
        let height = Int(ceil(bounds.height))
        guard width > 0, height > 0,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        // Use the terminal's own renderer and composite its bitmap before reducing the image.
        // AppKit's subtree cache can omit CoreText glyphs even when ANSI backgrounds are present.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let smoothing = terminal.fontSmoothing
        terminal.fontSmoothing = false
        terminal.draw(bounds)
        terminal.fontSmoothing = smoothing
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        return image
    }

    var hasVisibleTranslucentTerminal: Bool {
        if let maximizedUUID { return terminals[maximizedUUID].map { $0.backgroundOpacity < 1 } ?? false }
        return terminals.values.contains { $0.backgroundOpacity < 1 }
    }

    func terminalDidChangeOpacity(_ terminal: TerminalViewController) {
        delegate?.sessionDidChangeOpacity(self)
    }

    func terminalDidRenderOutput(_ terminal: TerminalViewController) {
        delegate?.sessionDidRenderOutput(self)
    }

    func terminalDidChangeSearchVisibility(_ terminal: TerminalViewController) {
        if terminal.uuid == focusedUUID { delegate?.sessionDidChangeState(self) }
    }

    func terminalDidChangeTitle(_ terminal: TerminalViewController) {
        if terminal.uuid == focusedUUID { delegate?.sessionDidChangeState(self) }
    }

    func terminalNotifyApplication(_ terminal: TerminalViewController, summary: String, body: String) {
        delegate?.sessionDidReceiveNotification(self, terminal: terminal, title: summary, body: body, kind: .application)
    }

    func terminalNotifyProcessComplete(_ terminal: TerminalViewController, summary: String, body: String) {
        delegate?.sessionDidReceiveNotification(self, terminal: terminal, title: summary, body: body, kind: .completed)
    }

    func terminalNotifySilence(_ terminal: TerminalViewController, seconds: TimeInterval, body: String?) {
        delegate?.sessionDidReceiveNotification(self, terminal: terminal, title: UIStrings.text("Terminal Activity"),
                                                body: body ?? UIStrings.silenceMessage(seconds: Int(seconds)), kind: .silence)
    }

    func terminalSyncInput(_ terminal: TerminalViewController, event: SyncInputEvent) {
        guard synchronizeInput else { return }
        for (id, other) in terminals where id != terminal.uuid { other.receiveSynchronizedInput(event) }
    }
}
