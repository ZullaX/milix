import XCTest
@testable import MilixCore
@testable import Milix

final class TerminalSerializationTests: XCTestCase {
    func testOriginalTerminalLeafRoundTrip() throws {
        let fixture = Data("""
        {"type":"Terminal","uuid":"terminal-id","profile":"profile-id","directory":"/tmp",
         "width":800,"height":600,"maximized":true,"title":"${title}","badge":"build",
         "overrideCommand":"/bin/zsh -l","readOnly":true,"synchronizedInput":true}
        """.utf8)
        let decoder = JSONDecoder()
        let leaf = try decoder.decode(TerminalState.self, from: fixture)
        XCTAssertEqual(leaf.uuid, "terminal-id")
        XCTAssertEqual(leaf.profileID, "profile-id")
        XCTAssertEqual(leaf.overrideCommand, "/bin/zsh -l")
        XCTAssertTrue(leaf.isReadOnly)
        XCTAssertTrue(leaf.synchronizeInputOverride)
        let encoded = try JSONEncoder().encode(leaf)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture) as? NSDictionary)
        XCTAssertEqual(try JSONSerialization.jsonObject(with: encoded) as? NSDictionary, original)
    }

    func testLegacyLeafDefaultsAndNodeValidation() throws {
        let decoder = JSONDecoder()
        let legacy = Data(#"{"type":"Terminal","profile":"p","directory":"","title":"","future":2}"#.utf8)
        let leaf = try decoder.decode(TerminalState.self, from: legacy)
        XCTAssertNil(leaf.uuid)
        XCTAssertFalse(leaf.isReadOnly)
        XCTAssertTrue(leaf.synchronizeInputOverride)
        XCTAssertFalse(leaf.maximized)
        let encoded = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(leaf)) as? [String: Any])
        XCTAssertNil(encoded["title"])
        XCTAssertNil(encoded["maximized"])
        XCTAssertEqual(encoded["readOnly"] as? Bool, false)
        XCTAssertThrowsError(try decoder.decode(TerminalState.self, from: Data(#"{"type":"Paned","profile":"p","directory":""}"#.utf8)))
    }

    func testCommandParsingKeepsQuotedArgumentBoundaries() throws {
        XCTAssertEqual(try TerminalCommand.split(#"printf "%s" '' 'two words' a\ b"#),
                       ["printf", "%s", "", "two words", "a b"])
        XCTAssertEqual(try TerminalCommand.resolve("printf '%s' test", environment: ["PATH": "/usr/bin"], directory: "/tmp"),
                       ["/usr/bin/printf", "%s", "test"])
        XCTAssertThrowsError(try TerminalCommand.split("echo 'unfinished"))
    }
}
