import XCTest
@testable import Milix

final class TerminalEnvironmentTests: XCTestCase {
    func testLoginPathReadsZshStartupFilesAndIgnoresBanners() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }

        try """

        print -r -- 'Login banner'
        export PATH='/example/login bin:/usr/bin:/bin'

        """.write(to: folder.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
        try """

        print -r -- 'Interactive banner'
        export PATH="/example/interactive/bin:$PATH"

        """.write(to: folder.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        let environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "ZDOTDIR": folder.path]
        XCTAssertEqual(TerminalEnvironment.loginPath(shell: "/bin/zsh", environment: environment),
                       "/example/interactive/bin:/example/login bin:/usr/bin:/bin")
    }

    func testMissingAndUnresponsiveShellsDoNotBlockTerminalStartup() throws {
        XCTAssertNil(TerminalEnvironment.loginPath(shell: "/milix-missing-shell", environment: [:]))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shell = folder.appendingPathComponent("slow-shell")
        try "#!/bin/sh\nexec /bin/sleep 5\n".write(to: shell, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: shell.path)

        let start = ProcessInfo.processInfo.systemUptime
        XCTAssertNil(TerminalEnvironment.loginPath(shell: shell.path, environment: [:], timeout: 0.05))
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - start, 1)
    }
}
