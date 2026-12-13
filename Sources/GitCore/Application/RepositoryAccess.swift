import Foundation

public protocol RepositoryAccess: Sendable {
    var commands: any GitCommands { get }
    var root: URL { get }
    var gitDir: URL { get }
    var commonGitDir: URL { get }
    var isBare: Bool { get }

    func status() async throws -> RepositoryStatus
    func history(_ filter: HistoryFilter, limit: Int) async throws -> [Commit]
    func detail(_ commit: String, compareWith base: String?) async throws -> CommitDetail
    func commitDiff(_ commit: String, base: String?, file: ChangedFile, ignoreSpace: Bool) async throws -> String
    func workingDiff(_ change: Change, staged: Bool, ignoreSpace: Bool) async throws -> String
    func changeStage(_ changes: [Change], stage: Bool) async throws
    func applySelection(_ diff: String, hunk: Int, lines: Set<Int>?, unstage: Bool) async throws
    func conflictContext() -> ConflictContext
    func conflictFile(at path: String) async throws -> ConflictFile
    func conflictVersion(_ stage: ConflictStage, in conflict: ConflictFile) async throws -> String?
    func resolveConflict(_ conflict: ConflictFile, with text: String) async throws
    func resolveConflict(_ conflict: ConflictFile, taking stage: ConflictStage) async throws
    func impact() async throws -> [AuthorImpact]
    func largestBlobs(limit: Int) async throws -> [LargeObject]
}
