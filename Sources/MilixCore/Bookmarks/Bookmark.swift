import Foundation

package struct Bookmark: Codable, Equatable {
    package enum Kind: String, Codable, CaseIterable {
        case folder = "FOLDER", path = "PATH", remote = "REMOTE", command = "COMMAND"
    }

    package enum RemoteProtocol: String, Codable, CaseIterable {
        case ssh = "SSH", telnet = "TELNET", ftp = "FTP", sftp = "SFTP"
    }

    package var type: Kind
    package var name: String
    package var list: [Bookmark]?
    package var path: String?
    package var host: String?
    package var port: Int?
    package var user: String?
    package var params: String?
    package var protocolType: RemoteProtocol?
    package var command: String?

    package init(type: Kind, name: String, list: [Bookmark]? = nil, path: String? = nil, host: String? = nil,
                 port: Int? = nil, user: String? = nil, params: String? = nil, protocolType: RemoteProtocol? = nil,
                 command: String? = nil) {
        self.type = type
        self.name = name
        self.list = list
        self.path = path
        self.host = host
        self.port = port
        self.user = user
        self.params = params
        self.protocolType = protocolType
        self.command = command
    }

    package var terminalCommand: String? {
        switch type {
        case .folder: return nil
        case .path: return path.flatMap { $0.isEmpty ? nil : "cd -- " + Self.quote($0) }
        case .command: return command.flatMap { $0.isEmpty ? nil : $0 }
        case .remote:
            guard let host, !host.isEmpty else { return nil }
            let transport = protocolType ?? .ssh
            var words = [transport.rawValue.lowercased()]
            if let params, !params.isEmpty { words.append(params) }
            let endpoint = transport == .telnet || user?.isEmpty != false ? host : (user ?? "") + "@" + host
            let port = (1...65535).contains(port ?? 0) ? port : nil
            switch transport {
            case .ssh, .sftp:
                if let port { words += [transport == .ssh ? "-p" : "-P", String(port)] }
                words += ["--", Self.quote(endpoint)]
                if transport == .ssh, let command, !command.isEmpty { words.append(Self.quote(command)) }
            case .telnet, .ftp:
                words.append(Self.quote(endpoint))
                if let port { words.append(String(port)) }
            }
            return words.joined(separator: " ")
        }
    }

    package static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
