import Foundation

public struct RepositoryWatchLocation: Hashable, Sendable {
    public let root: URL
    public let gitDir: URL
    public let commonGitDir: URL

    public init(root: URL, gitDir: URL, commonGitDir: URL) {
        self.root = root
        self.gitDir = gitDir
        self.commonGitDir = commonGitDir
    }
}
