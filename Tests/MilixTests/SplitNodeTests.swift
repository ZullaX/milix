import AppKit
import XCTest
@testable import MilixCore
@testable import Milix

final class SplitNodeTests: XCTestCase {
    func testSplitOrderRemoveAndCollapse() {
        let a = SplitNode.leaf(terminalUUID: "a")
        let pair = a.splitting("a", with: "b", orientation: .horizontal, side: .after)
        let triplet = pair.splitting("b", with: "c", orientation: .vertical, side: .before)
        XCTAssertEqual(triplet.terminalUUIDs, ["a", "c", "b"])
        XCTAssertEqual(triplet.removing("c"), pair)
        XCTAssertEqual(triplet.removing("a")?.terminalUUIDs, ["c", "b"])
        XCTAssertNil(a.removing("a"))
        XCTAssertEqual(triplet.removing("unknown"), triplet)
        XCTAssertEqual(pair.splitting("a", with: "b", orientation: .vertical, side: .after), pair)
    }

    func testDividerPrefersClosestMatchingAncestorAndClampsRatios() throws {
        let tree = SplitNode.leaf(terminalUUID: "a")
            .splitting("a", with: "b", orientation: .horizontal, side: .after)
            .splitting("b", with: "c", orientation: .vertical, side: .after)
        let inner = try XCTUnwrap(tree.divider(for: "b", orientation: .vertical, side: .after))
        XCTAssertEqual(inner.path, [.after])
        let updated = tree.withRatio(1, at: inner.path).withRatio(-1, at: [])
        XCTAssertEqual(updated.divider(for: "b", orientation: .vertical, side: .after)?.ratio, 0.95)
        XCTAssertEqual(updated.divider(for: "b", orientation: .horizontal, side: .before)?.ratio, 0.05)
        XCTAssertEqual(SplitNode.clampedRatio(.nan), 0.5)
    }

    @MainActor
    func testSessionFactoryClosesLastPaneWithoutPTY() throws {
        let savedPaths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = savedPaths; try? FileManager.default.removeItem(at: folder) }
        let profiles = ProfileStore()
        let settings = AppSettings()
        let session = SessionController(profileID: profiles.defaultProfileID, workingDirectory: nil,
                                        factory: FakeFactory(profiles: profiles, settings: settings), settings: settings)
        let recorder = Recorder()
        session.delegate = recorder
        let a = try XCTUnwrap(session.activeTerminalUUID())
        session.addTerminal(relativeTo: a, orientation: .horizontal, side: .after)
        let b = try XCTUnwrap(session.activeTerminalUUID())
        session.maximizeTerminal(uuid: b)
        XCTAssertEqual(session.maximizedUUID, b)
        XCTAssertEqual(session.serialize()?.terminals[b]?.maximized, true)
        session.maximizeTerminal(uuid: nil)
        XCTAssertEqual(session.terminalUUIDs(), [a, b])
        session.closeTerminal(uuid: b)
        XCTAssertEqual(session.root, .leaf(terminalUUID: a))
        session.closeTerminal(uuid: a)
        XCTAssertNil(session.root)
        XCTAssertEqual(recorder.closes, 1)
    }

    @MainActor
    func testRawSyncDoesNotEchoAndHonorsReadOnlyAndOverrides() throws {
        let paths = PathConfiguration.current
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PathConfiguration.current = PathConfiguration(applicationSupport: folder)
        defer { PathConfiguration.current = paths; try? FileManager.default.removeItem(at: folder) }
        let profiles = ProfileStore()
        let settings = AppSettings()
        let factory = FakeFactory(profiles: profiles, settings: settings)
        let session = SessionController(profileID: profiles.defaultProfileID, workingDirectory: nil, factory: factory, settings: settings)
        let first = try XCTUnwrap(session.activeTerminalUUID())
        session.addTerminal(relativeTo: first, orientation: .horizontal, side: .after)
        let second = try XCTUnwrap(session.activeTerminalUUID())
        let source = try XCTUnwrap(factory.engines[first])
        let target = try XCTUnwrap(factory.engines[second])
        let recipient = try XCTUnwrap(session.terminal(uuid: second))
        let raw = Data([0x1b, 0x5b, 0x41, 0xff])
        source.onRawInput?(raw)
        XCTAssertTrue(target.receivedInput.isEmpty)
        session.synchronizeInput = true
        source.onRawInput?(raw)
        XCTAssertEqual(target.receivedInput, [raw])
        XCTAssertTrue(source.receivedInput.isEmpty)
        recipient.isReadOnly = true
        source.onRawInput?(raw)
        recipient.isReadOnly = false
        recipient.synchronizeInputOverride = false
        source.onRawInput?(raw)
        XCTAssertEqual(target.receivedInput, [raw])
    }

    private final class FakeFactory: TerminalFactory {
        var profiles: ProfileStore
        var settings: AppSettings
        var engines: [String: MockTerminalEngine] = [:]

        init(profiles: ProfileStore, settings: AppSettings) {
            self.profiles = profiles
            self.settings = settings
        }

        func makeTerminal(state: TerminalState) -> TerminalViewController {
            let engine = MockTerminalEngine(uuid: state.uuid ?? UUID().uuidString)
            engines[engine.uuid] = engine
            return TerminalViewController(engine: engine, profiles: profiles, state: state, settings: settings)
        }
    }

    private final class Recorder: SessionDelegate {
        var closes = 0
        func sessionRequestClose(_ session: SessionController) { closes += 1 }
        func sessionDidChangeState(_ session: SessionController) {}
    }
}

extension MockTerminalEngine: TerminalWidgetEngine {
    var onResize: (() -> Void)? { get { nil } set {} }
    var onPasteRequest: (() -> Void)? { get { nil } set {} }
    func setReadOnly(_ readOnly: Bool) {}
    func setBackgroundOpacity(_ opacity: Double) {}
    func configureDisplay(showScrollbar: Bool, boldIsBright: Bool, scrollOnInput: Bool, scrollOnOutput: Bool) {}
    func unselectAll() {}
    func reset(clear: Bool) {}
    func scroll(lines: Int) {}
    func scrollPage(up: Bool) {}
}
