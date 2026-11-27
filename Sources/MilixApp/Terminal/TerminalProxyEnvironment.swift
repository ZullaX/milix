import CFNetwork
import Foundation

enum TerminalProxyEnvironment {
    static func systemVariables(inherited: [String: String]) -> [String: String] {
        let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] ?? [:]
        return variables(from: settings, inherited: inherited)
    }

    static func variables(from settings: [String: Any], inherited: [String: String]) -> [String: String] {
        let endpoints: [(flag: CFString, host: CFString, port: CFString, scheme: String, variable: String)] = [
            (kCFNetworkProxiesHTTPEnable, kCFNetworkProxiesHTTPProxy, kCFNetworkProxiesHTTPPort, "http", "http_proxy"),
            (kCFNetworkProxiesHTTPSEnable, kCFNetworkProxiesHTTPSProxy, kCFNetworkProxiesHTTPSPort, "http", "https_proxy"),
            (kCFNetworkProxiesFTPEnable, kCFNetworkProxiesFTPProxy, kCFNetworkProxiesFTPPort, "http", "ftp_proxy"),
            (kCFNetworkProxiesSOCKSEnable, kCFNetworkProxiesSOCKSProxy, kCFNetworkProxiesSOCKSPort, "socks5", "all_proxy")
        ]
        func isUnset(_ key: String) -> Bool { inherited[key] == nil && inherited[key.uppercased()] == nil }
        var result: [String: String] = [:]
        var hasManualProxy = false
        for endpoint in endpoints {
            guard let enabled = settings[endpoint.flag as String] as? NSNumber, enabled.boolValue,
                  let host = settings[endpoint.host as String] as? String, !host.isEmpty,
                  let port = settings[endpoint.port as String] as? Int, (1...65535).contains(port),
                  let url = proxyURL(scheme: endpoint.scheme, host: host, port: port) else { continue }
            hasManualProxy = true
            if isUnset(endpoint.variable) { result[endpoint.variable] = url }
        }
        if hasManualProxy, isUnset("no_proxy"), let exceptions = settings[kCFNetworkProxiesExceptionsList as String] as? [String] {
            let entries = exceptions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !entries.isEmpty { result["no_proxy"] = entries.joined(separator: ",") }
        }
        return result
    }

    private static func proxyURL(scheme: String, host: String, port: Int) -> String? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        components.port = port
        components.path = "/"
        return components.url?.absoluteString
    }
}
