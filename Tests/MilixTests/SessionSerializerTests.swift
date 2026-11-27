import XCTest
@testable import MilixCore

final class SessionSerializerTests: XCTestCase {
    func testOriginalNestedSessionKeepsLegacyPositionAndRoundTrips() throws {
        let data = Data("""
        {"type":"Session","version":"1.0","uuid":"session","name":"Dev","width":900,"height":600,
         "synchronizedInput":true,"child":{
           "type":"Paned","orientation":0,"position":40,"ratio":0.4,
           "child1":{"type":"Terminal","uuid":"a","profile":"p","directory":"/tmp"},
           "child2":{"type":"Paned","orientation":0,"position":30,
             "child1":{"type":"Terminal","uuid":"b","profile":"p","directory":"/tmp"},
             "child2":{"type":"Terminal","uuid":"c","profile":"p","directory":"/tmp","maximized":true}}}}
        """.utf8)
        let document = try SessionSerializer.decode(data)
        XCTAssertEqual(document.root.terminalUUIDs, ["a", "b", "c"])
        XCTAssertEqual(document.root.divider(for: "b", orientation: .horizontal, side: .after)?.ratio, 0.5)
        XCTAssertEqual(document.terminals["c"]?.maximized, true)
        XCTAssertEqual(document.terminals["a"]?.synchronizeInputOverride, true)
        let encoded = try SessionSerializer.encode(document)
        XCTAssertEqual(try SessionSerializer.decode(encoded), document)
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let child = try XCTUnwrap(root["child"] as? [String: Any])
        let nested = try XCTUnwrap(child["child2"] as? [String: Any])
        XCTAssertEqual(nested["position"] as? Int, 30)
    }

    func testRejectsDuplicateUUIDAndGeneratesMissingLegacyID() throws {
        let duplicate = Data("""
        {"type":"Session","name":"","width":300,"height":200,"child":{"type":"Paned","orientation":1,
        "child1":{"type":"Terminal","uuid":"a","profile":"p","directory":""},
        "child2":{"type":"Terminal","uuid":"a","profile":"p","directory":""}}}
        """.utf8)
        XCTAssertThrowsError(try SessionSerializer.decode(duplicate))
        let legacy = Data("""
        {"type":"Session","name":"","width":300,"height":200,"child":{"type":"Terminal","profile":"p","directory":""}}
        """.utf8)
        let document = try SessionSerializer.decode(legacy)
        let id = try XCTUnwrap(document.root.terminalUUIDs.first)
        XCTAssertEqual(document.terminals[id]?.uuid, id)
        XCTAssertEqual(try SessionSerializer.decode(SessionSerializer.encode(document)), document)
    }
}
