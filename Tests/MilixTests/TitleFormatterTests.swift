// Port of: ../tilix/source/gx/tilix/customtitle.d
// License: MPL-2.0

import XCTest
@testable import MilixCore

final class TitleFormatterTests: XCTestCase {

    // MARK: - Variable Substitution

    func testExpandTitle() {
        let template = "Terminal: ${title}"
        let values: [String: String] = ["title": "My Terminal"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Terminal: My Terminal")
    }

    func testExpandDirectory() {
        let template = "Working: ${directory}"
        let values: [String: String] = ["directory": "/usr/local/bin"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Working: /usr/local/bin")
    }

    func testExpandHostname() {
        let template = "${hostname} - Milix"
        let values: [String: String] = ["hostname": "macbook"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "macbook - Milix")
    }

    func testExpandUsername() {
        let template = "${username}@${hostname}"
        let values: [String: String] = ["username": "alice", "hostname": "server"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "alice@server")
    }

    func testExpandMultipleVariables() {
        let template = "${title} | ${directory} | ${hostname}"
        let values: [String: String] = [
            "title": "bash",
            "directory": "/home/user",
            "hostname": "workstation"
        ]
        XCTAssertEqual(
            TitleFormatter.expand(template, values: values),
            "bash | /home/user | workstation"
        )
    }

    func testExpandStatusReadonly() {
        let template = "RO: ${status.readonly}"
        let values: [String: String] = ["status.readonly": "true"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "RO: true")
    }

    func testExpandTerminalCount() {
        let template = "Terminals: ${terminalCount}"
        let values: [String: String] = ["terminalCount": "3"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Terminals: 3")
    }

    func testExpandAppName() {
        let template = "${appName} — ${sessionName}"
        let values: [String: String] = ["appName": "Milix", "sessionName": "Dev"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Milix — Dev")
    }

    // MARK: - Unknown Variables Preserved

    func testUnknownVariableLeftUntouched() {
        let template = "Unknown: ${foo}"
        let values: [String: String] = ["title": "bash"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Unknown: ${foo}")
    }

    func testMixedKnownAndUnknownVariables() {
        let template = "${title} and ${unknown}"
        let values: [String: String] = ["title": "bash"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "bash and ${unknown}")
    }

    // MARK: - Empty / No Variables

    func testNoVariablesReturnsTemplateAsIs() {
        let template = "Hello world"
        let values: [String: String] = [:]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Hello world")
    }

    func testNoVariablesWithEmptyDictionary() {
        let template = "${title}"
        let values: [String: String] = [:]
        // Unknown key — template name not in values, so left as-is
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "${title}")
    }

    func testEmptyTemplate() {
        let template = ""
        let values: [String: String] = ["title": "test"]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "")
    }

    // MARK: - Empty Replacement Values

    func testEmptyReplacementValue() {
        let template = "Name: ${title}"
        let values: [String: String] = ["title": ""]
        XCTAssertEqual(TitleFormatter.expand(template, values: values), "Name: ")
    }

    // MARK: - TitleVariable Enum Coverage

    func testAllTerminalTitleVariablesAreExpandable() {
        // Verify every TerminalTitleVariable case can be expanded
        for variable in TerminalTitleVariable.allCases {
            let template = "\(variable.rawValue)}"
            let result = TitleFormatter.expand(template + "}", values: [variable.rawValue: "val"])
            XCTAssertEqual(result, "val", "Should expand \(variable.rawValue)")
        }
    }

    func testAllSessionTitleVariablesAreExpandable() {
        for variable in SessionTitleVariable.allCases {
            let template = "\(variable.rawValue)}"
            let result = TitleFormatter.expand(template + "}", values: [variable.rawValue: "val"])
            XCTAssertEqual(result, "val", "Should expand \(variable.rawValue)")
        }
    }

    func testAllWindowsTitleVariablesAreExpandable() {
        for variable in WindowTitleVariable.allCases {
            let template = "\(variable.rawValue)}"
            let result = TitleFormatter.expand(template + "}", values: [variable.rawValue: "val"])
            XCTAssertEqual(result, "val", "Should expand \(variable.rawValue)")
        }
    }
}
