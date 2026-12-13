import Foundation

public struct RepositoryStatus: Sendable {
    public let branch: String
    public let hasHead: Bool
    public let isBare: Bool
    public let changes: [Change]
    public let operation: InProgress?
    public let references: [GitRef]
    public let stashes: [GitStash]
    public let worktrees: [GitWorktree]
    public let remotes: [GitRemote]
}
