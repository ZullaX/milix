import AppKit
import CoreGraphics
import XCTest

enum AppKitSmokeDisplay {
    static func selected() throws -> NSScreen? {
        guard let requested = ProcessInfo.processInfo.environment["TILIX_TEST_DISPLAY"], !requested.isEmpty else { return nil }
        let displays = NSScreen.screens
        let target: NSScreen?
        if requested.caseInsensitiveCompare("builtin") == .orderedSame {
            target = displays.first { screen in id(of: screen).map { CGDisplayIsBuiltin($0) != 0 } ?? false }
        } else if let id = CGDirectDisplayID(requested) {
            target = displays.first { self.id(of: $0) == id }
        } else {
            target = displays.first { $0.localizedName.caseInsensitiveCompare(requested) == .orderedSame }
        }
        let available = displays.map { "\($0.localizedName) [\(id(of: $0) ?? 0)]" }.joined(separator: ", ")
        return try XCTUnwrap(target, "Display '\(requested)' is unavailable. Visible displays: \(available)")
    }

    static func assertPlacement(_ window: NSWindow, file: StaticString = #filePath, line: UInt = #line) throws {
        guard let target = try selected() else { return }
        XCTAssertEqual(window.screen.flatMap(id(of:)), id(of: target), "Window must be on \(target.localizedName)",
                       file: file, line: line)
    }

    private static func id(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
