import Foundation
import XCTest
@testable import Milix

final class TerminalShellTests: XCTestCase {
    func testExplicitShellAndLoginArguments() throws {
        XCTAssertEqual(try TerminalShell.command(path: "/bin/bash", login: true, environment: ["SHELL": "/bin/zsh"]),
                       ["/bin/bash", "-l"])
        XCTAssertThrowsError(try TerminalShell.command(path: "bash", login: false, environment: [:]))
        XCTAssertThrowsError(try TerminalShell.command(path: "/bin", login: false, environment: [:]))
    }

    func testSystemShellIsAvailableWithoutAnInheritedEnvironment() throws {
        let command = try TerminalShell.command(path: nil, login: false, environment: [:])
        let shell = try XCTUnwrap(command.first)
        XCTAssertEqual(command.count, 1)
        XCTAssertTrue(TerminalShell.availablePaths.contains(shell))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: shell))
    }
}
