import Foundation

public struct GitHubRepository: Hashable, Sendable {
    public let owner: String
    public let name: String
    public var slug: String { owner + "/" + name }

    public init?(_ remote: String) {
        let path: String
        if remote.lowercased().hasPrefix("git@github.com:") {
            path = String(remote.dropFirst("git@github.com:".count))
        } else if let url = URL(string: remote), url.host?.lowercased() == "github.com",
                  ["https", "http", "ssh", "git"].contains(url.scheme ?? "") {
            path = url.path
        } else {
            path = remote
        }
        let parts = path.split(separator: "/")
        guard parts.count == 2 else { return nil }
        let name = parts[1].hasSuffix(".git") ? parts[1].dropLast(4) : parts[1][...]
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
        let result = [String(parts[0]), String(name)]
        guard result.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." &&
            $0.unicodeScalars.allSatisfy(allowed.contains) }) else { return nil }
        owner = result[0]
        self.name = result[1]
    }

    public var webURL: URL { URL(string: "https://github.com/" + slug)! }
    public var cloneURL: String { webURL.absoluteString + ".git" }
}
