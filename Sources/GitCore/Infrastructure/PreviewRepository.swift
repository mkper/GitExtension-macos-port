#if DEBUG
import Foundation

public struct PreviewRepository: RepositoryAccess, GitCommands, RepositoryWatching {
    public init() {}
    public let root = URL(filePath: "/preview/Example", directoryHint: .isDirectory)
    public var gitDir: URL { root.appending(path: ".git") }
    public var commonGitDir: URL { gitDir }
    public var isBare: Bool { false }
    public var commands: any GitCommands { self }
    public var executable: URL { root.appending(path: "git") }

    public static let commit = Commit(id: String(repeating: "1", count: 40),
                                     parents: [String(repeating: "2", count: 40)],
                                     author: "Taylor", email: "taylor@example.com",
                                     date: Date(timeIntervalSince1970: 1_750_000_000),
                                     subject: "Update README", decorations: ["HEAD -> main"])
    public static let parent = Commit(id: String(repeating: "2", count: 40), parents: [],
                                     author: "Taylor", email: "taylor@example.com",
                                     date: Date(timeIntervalSince1970: 1_749_950_000),
                                     subject: "Initial commit", decorations: ["tag: v1.0"])
    public static let reference = GitRef(id: "refs/heads/main", object: commit.id, upstream: "", tracking: "", isCurrent: true)
    public static let change = Change(path: "README.md", originalPath: nil, index: " ", working: "M")
    public static let conflictChange = Change(path: "README.md", originalPath: nil, index: "U", working: "U")
    public static let diff = """
        diff --git a/README.md b/README.md
        index 5812fe1..037af66 100644
        --- a/README.md
        +++ b/README.md
        @@ -1,2 +1,2 @@
         # Example
        -Old description
        +New description
        """ + "\n"
    public static let conflict: ConflictFile = {
        let text = """
            # Example
            <<<<<<< HEAD
            Updated documentation
            ||||||| base
            Initial description
            =======
            Revised documentation
            >>>>>>> topic
            """ + "\n"
        let contents = ConflictFile.Version(object: String(repeating: "1", count: 40), mode: "100644")
        return ConflictFile(path: "README.md", versions: [.ancestor: contents, .current: contents, .incoming: contents],
                            context: .merge, markerSize: 7, text: text, document: ConflictDocument(text: text),
                            workingFileIssue: nil, workingCopy: .text(Data(text.utf8)))
    }()

    public static let snapshot = RepositoryStatus(branch: "main", hasHead: true, isBare: false, changes: [change],
                                                  operation: nil, references: [reference], stashes: [], worktrees: [], remotes: [])
    public func status() async throws -> RepositoryStatus { Self.snapshot }

    public func history(_ filter: HistoryFilter, limit: Int) async throws -> [Commit] { [Self.commit, Self.parent] }

    public func detail(_ commit: String, compareWith base: String?) async throws -> CommitDetail {
        CommitDetail(message: "Update README", files: [ChangedFile(status: "M", path: "README.md", originalPath: nil)])
    }

    public func commitDiff(_ commit: String, base: String?, file: ChangedFile, ignoreSpace: Bool) async throws -> String { Self.diff }
    public func workingDiff(_ change: Change, staged: Bool, ignoreSpace: Bool) async throws -> String { Self.diff }
    public func changeStage(_ changes: [Change], stage: Bool) async throws {}
    public func applySelection(_ diff: String, hunk: Int, lines: Set<Int>?, unstage: Bool) async throws {}
    public func conflictContext() -> ConflictContext { .merge }
    public func conflictFile(at path: String) async throws -> ConflictFile { Self.conflict }
    public func conflictVersion(_ stage: ConflictStage, in conflict: ConflictFile) async throws -> String? {
        let resolution: ConflictDocument.Resolution = switch stage {
        case .ancestor: .ancestor
        case .current: .current
        case .incoming: .incoming
        }
        return conflict.document?.blocks.first?.text(for: resolution)
    }
    public func resolveConflict(_ conflict: ConflictFile, with text: String) async throws {}
    public func resolveConflict(_ conflict: ConflictFile, taking stage: ConflictStage) async throws {}
    public func impact() async throws -> [AuthorImpact] { [] }
    public func largestBlobs(limit: Int) async throws -> [LargeObject] { [] }
    public func changes(at location: RepositoryWatchLocation) -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    public func execute(_ arguments: [String], input: Data?, environment: [String: String],
                        accepting codes: Set<Int32>) async throws -> GitResult {
        GitResult(status: 0, data: Data(try await text(arguments, accepting: codes).utf8), errorData: Data())
    }

    public func text(_ arguments: [String], accepting codes: Set<Int32>) async throws -> String {
        switch arguments.first {
        case "ls-tree": "README.md\0Sources/main.swift\0"
        case "show": "# Example\nNew description\n"
        default: ""
        }
    }

    public func verifyRevision(_ revision: String) async throws -> String { Self.commit.id }
}
#endif
