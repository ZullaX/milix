import XCTest
@testable import Milix

final class TerminalProxyEnvironmentTests: XCTestCase {
    func testManualProxyEnvironmentPreservesInheritedAndFormatsIPv6() {
        let settings: [String: Any] = [
            "HTTPEnable": 1, "HTTPProxy": "proxy.example.test", "HTTPPort": 8080,
            "HTTPSEnable": 1, "HTTPSProxy": "2001:db8::1", "HTTPSPort": 3128,
            "SOCKSEnable": 1, "SOCKSProxy": "socks.example.test", "SOCKSPort": 1080,
            "FTPEnable": 0, "FTPProxy": "proxy.example.test", "FTPPort": 2121,
            "ExceptionsList": ["localhost", "  .example.test", ""]
        ]
        XCTAssertEqual(TerminalProxyEnvironment.variables(from: settings, inherited: ["HTTP_PROXY": "existing"]), [
            "https_proxy": "http://[2001:db8::1]:3128/",
            "all_proxy": "socks5://socks.example.test:1080/",
            "no_proxy": "localhost,.example.test"
        ])
    }

    func testInvalidEndpointsAndAutomaticConfigurationDoNotProduceVariables() {
        let settings: [String: Any] = [
            "ProxyAutoConfigEnable": 1, "ProxyAutoConfigURLString": "https://example.test/proxy.pac",
            "HTTPEnable": 1, "HTTPProxy": "proxy.example.test", "HTTPPort": 99999,
            "ExceptionsList": ["localhost"]
        ]
        XCTAssertEqual(TerminalProxyEnvironment.variables(from: settings, inherited: [:]), [:])
    }
}
