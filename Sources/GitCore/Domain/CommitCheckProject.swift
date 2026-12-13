import Foundation

public enum CommitCheckProject: Hashable, Sendable {
    case github(GitHubRepository)
    case gitlab(String)
    case azure(organization: String, project: String, repository: String)

    public init?(remote: String) {
        let url: URL
        if remote.contains("://"), let parsed = URL(string: remote) {
            url = parsed
        } else if remote.hasPrefix("git@"), let separator = remote.firstIndex(of: ":"),
                  let parsed = URL(string: "ssh://" + remote[..<separator] + "/" + remote[remote.index(after: separator)...]) {
            url = parsed
        } else { return nil }
        guard ["https", "http", "ssh", "git"].contains(url.scheme ?? ""), let host = url.host?.lowercased() else { return nil }
        var parts = url.path(percentEncoded: true).split(separator: "/").compactMap { $0.removingPercentEncoding }
        guard parts.count >= 2, parts.allSatisfy({ !$0.isEmpty && $0 != ".." && $0 != "." && !$0.contains("/") }) else { return nil }
        if parts[parts.count - 1].hasSuffix(".git") { parts[parts.count - 1].removeLast(4) }
        guard parts.last?.isEmpty == false else { return nil }
        switch host {
        case "github.com":
            guard let repository = GitHubRepository(parts.joined(separator: "/")) else { return nil }
            self = .github(repository)
        case "gitlab.com":
            self = .gitlab(parts.joined(separator: "/"))
        case "dev.azure.com" where parts.count == 4 && parts[2] == "_git":
            self = .azure(organization: parts[0], project: parts[1], repository: parts[3])
        case "ssh.dev.azure.com" where parts.count == 4 && parts[0] == "v3":
            self = .azure(organization: parts[1], project: parts[2], repository: parts[3])
        default: return nil
        }
    }

    public var host: String {
        switch self {
        case .github: "api.github.com"
        case .gitlab: "gitlab.com"
        case .azure: "dev.azure.com"
        }
    }

    public var authenticationAccount: String {
        if case .azure(let organization, _, _) = self { return host + "/" + organization.lowercased() }
        return host
    }
}
