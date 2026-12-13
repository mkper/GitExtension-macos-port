import Foundation
import Testing
@testable import GitCore

@Suite struct RepositoryOutputTests {
    @Test func readsStatusFlagsAndLiteralPaths() throws {
        let raw = [
            "M  staged.swift",
            " M file with spaces.swift",
            "MM dir/file\twith\nwhitespace.txt",
            "?? новый.txt",
            "R  new name.swift",
            "old name.swift",
            "C  copy.swift",
            "source.swift"
        ].joined(separator: "\0") + "\0"

        let changes = Repository.parseStatus(raw)

        #expect(changes.map(\.path) == [
            "staged.swift", "file with spaces.swift", "dir/file\twith\nwhitespace.txt",
            "новый.txt", "new name.swift", "copy.swift"
        ])
        #expect(changes.filter(\.isStaged).map(\.path) == [
            "staged.swift", "dir/file\twith\nwhitespace.txt", "new name.swift", "copy.swift"
        ])
        #expect(changes.filter(\.isUnstaged).map(\.path) == [
            "file with spaces.swift", "dir/file\twith\nwhitespace.txt", "новый.txt"
        ])
        #expect(changes.filter(\.isUntracked).map(\.path) == ["новый.txt"])
        #expect(changes.first { $0.path == "new name.swift" }?.paths == ["new name.swift", "old name.swift"])
        #expect(changes.first { $0.path == "copy.swift" }?.originalPath == "source.swift")
    }

    @Test(arguments: ["DD", "AU", "UD", "UA", "DU", "AA", "UU"])
    func classifiesUnmergedStatuses(_ flags: String) throws {
        let changes = Repository.parseStatus(flags + " conflict.txt\0")
        let change = try #require(changes.first)

        #expect(changes.count == 1)
        #expect(change.path == "conflict.txt")
        #expect(change.isConflict)
        #expect(change.isUnstaged)
        #expect(!change.isStaged)
        #expect(!change.isUntracked)
    }

    @Test func returnsNoChangesForEmptyStatus() {
        #expect(Repository.parseStatus("").isEmpty)
    }

    @Test func readsNameStatusRecordsWithTheirRenameAndCopySources() {
        let raw = [
            "M", "modified\nfile",
            "R098", "old\tname", "new name",
            "C100", "source", "copy",
            "D", "removed"
        ].joined(separator: "\0") + "\0"

        let files = Repository.parseFiles(raw)

        #expect(files.map(\.status) == ["M", "R098", "C100", "D"])
        #expect(files.map(\.path) == ["modified\nfile", "new name", "copy", "removed"])
        #expect(files.map(\.originalPath) == [nil, "old\tname", "source", nil])
    }

    @Test func retainsEmptyCommitFieldsBetweenRecords() throws {
        let records = [
            ["merge001ab", "current incoming", "Первый автор", "one@example.test",
             "1700000000", "Merge", "HEAD -> main, tag: v1.0"],
            ["root0000ab", "", "Second author", "two@example.test", "0", "", ""]
        ]
        let raw = records.flatMap { $0 }.joined(separator: "\0") + "\0"

        let commits = Repository.parseCommits(raw)
        let merge = try #require(commits.first)
        let root = try #require(commits.last)

        #expect(commits.count == 2)
        #expect(merge.shortID == "merge001")
        #expect(merge.parents == ["current", "incoming"])
        #expect(merge.author == "Первый автор")
        #expect(merge.email == "one@example.test")
        #expect(merge.date.timeIntervalSince1970 == 1_700_000_000)
        #expect(merge.decorations == ["HEAD -> main", "tag: v1.0"])
        #expect(root.parents.isEmpty)
        #expect(root.subject.isEmpty)
        #expect(root.decorations.isEmpty)
    }

    @Test func retainsBranchTrackingAndIgnoresRemoteHEAD() {
        let records = [
            ["refs/heads/main", "head", "origin/main", "[ahead 2, behind 1]", "*"],
            ["refs/remotes/origin/HEAD", "head", "", "", " "],
            ["refs/remotes/origin/develop", "develop", "", "", " "],
            ["refs/tags/release/v1.0", "tag", "", "", " "]
        ]
        let refs = Repository.parseReferences(records.map { $0.joined(separator: "\0") }.joined(separator: "\n"))

        #expect(refs.map(\.name) == ["main", "origin/develop", "release/v1.0"])
        #expect(refs.filter(\.isCurrent).map(\.upstream) == ["origin/main"])
        #expect(refs.filter(\.isLocal).map(\.tracking) == ["[ahead 2, behind 1]"])
        #expect(refs.filter(\.isRemote).map(\.object) == ["develop"])
        #expect(refs.filter(\.isTag).map(\.object) == ["tag"])
    }

    @Test func keepsDetachedWorktreePathsAndLockState() {
        let records = [
            ["worktree /project/main", "HEAD head", "branch refs/heads/main"],
            ["worktree /project/with space\nand a tab\t", "HEAD detached", "detached", "locked test lock"],
            ["worktree /project/bare", "bare"]
        ]
        let raw = records.map { $0.joined(separator: "\0") }.joined(separator: "\0\0") + "\0\0"
        let worktrees = Repository.parseWorktrees(raw)

        #expect(worktrees.map(\.path) == ["/project/main", "/project/with space\nand a tab\t", "/project/bare"])
        #expect(worktrees.map(\.revision) == ["head", "detached", ""])
        #expect(worktrees.map(\.branch) == ["refs/heads/main", "", ""])
        #expect(worktrees.filter(\.locked).map(\.revision) == ["detached"])
        #expect(worktrees.filter(\.isBare).map(\.path) == ["/project/bare"])
    }

    @Test func keepsSeparatePushAndFetchURLs() throws {
        let raw = """
        upstream\thttps://example.test/team/source.git (fetch)
        upstream\tgit@example.test:team/source.git (push)
        origin\t/project/local mirror (fetch)
        origin\t/project/local mirror (push)
        """
        let remotes = Repository.parseRemotes(raw)
        let upstream = try #require(remotes.first { $0.name == "upstream" })

        #expect(remotes.map(\.name) == ["origin", "upstream"])
        #expect(remotes.first?.fetchURL == "/project/local mirror")
        #expect(upstream.fetchURL == "https://example.test/team/source.git")
        #expect(upstream.pushURL == "git@example.test:team/source.git")
    }
}
