import Foundation

package enum AutomaticProfileSwitcher {
    package static func matches(_ rule: String, username: String, hostname: String, directory: String) -> Bool {
        guard !rule.isEmpty else { return false }
        let state = rule.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let identity = state[0].split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
        let user = identity.count == 2 ? String(identity[0]) : ""
        let host = String(identity.last ?? "")
        guard user.isEmpty || user == username, host.isEmpty || host == hostname else { return false }
        if state.count == 1 || state[1].isEmpty { return true }
        guard !directory.isEmpty else { return false }
        let parent = URL(fileURLWithPath: (String(state[1]) as NSString).expandingTildeInPath).standardizedFileURL.pathComponents
        let child = URL(fileURLWithPath: directory).standardizedFileURL.pathComponents
        return child.starts(with: parent)
    }
}
