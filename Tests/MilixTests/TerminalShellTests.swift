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

    func testDiscoveryIncludesInstalledShellsOutsideTheRegistry() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? manager.removeItem(at: directory) }
        let pathBin = directory.appendingPathComponent("path/bin")
        let fallbackBin = directory.appendingPathComponent("package manager/bin")
        for bin in [pathBin, fallbackBin] {
            try manager.createDirectory(at: bin, withIntermediateDirectories: true)
        }

        func executable(_ name: String, in bin: URL) throws -> String {
            let file = bin.appendingPathComponent(name)
            try "#!/bin/sh\n".write(to: file, atomically: true, encoding: .utf8)
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            return file.path
        }

        let fish = try executable("fish", in: fallbackBin)
        let nu = try executable("nu", in: pathBin)
        let registered = try executable("custom-shell", in: pathBin)
        _ = try executable("unrelated-tool", in: pathBin)
        try Data().write(to: pathBin.appendingPathComponent("xonsh"))
        try manager.createDirectory(at: fallbackBin.appendingPathComponent("pwsh"), withIntermediateDirectories: false)

        XCTAssertEqual(
            TerminalShell.installedPaths(registeredShells: "# Login shells\n/bin/zsh\n\(registered)\n\(nu)\n",
                                         systemShell: "/bin/zsh", environment: ["PATH": "\(pathBin.path):relative"],
                                         additionalDirectories: [fallbackBin.path, pathBin.path]),
            ["/bin/zsh", fish, nu, registered].sorted()
        )
        XCTAssertEqual(try TerminalShell.command(path: fish, login: true, environment: [:]), [fish, "-l"])
    }
}
