import Foundation
import Testing
@testable import GitCore

@Test func initialCommitAndRenameWithWhitespace() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    let firstPath = "before\nname.txt"
    let nextPath = "after name.txt"
    try fixture.write(firstPath, "first line\n")
    let initial = try await fixture.repository.status()
    #expect(initial.branch == "main")
    #expect(!initial.hasHead)
    #expect(initial.changes.first?.path == firstPath)
    #expect(try await fixture.repository.history(HistoryFilter(), limit: 20).isEmpty)
    try await fixture.repository.changeStage(initial.changes, stage: true)
    let staged = try await fixture.repository.status().changes
    #expect(staged.first?.isStaged == true)
    try await fixture.repository.changeStage(staged, stage: false)
    #expect(try await fixture.repository.status().changes.first?.isUntracked == true)
    try await fixture.run("add", "--", firstPath)
    try await fixture.run("commit", "-m", "Initial")
    let root = try await fixture.git.verifyRevision("HEAD")
    #expect(try await fixture.repository.detail(root).files.map(\.path) == [firstPath])
    try await fixture.run("mv", "--", firstPath, nextPath)
    let renamed = try await fixture.repository.status().changes
    #expect(renamed.first?.originalPath == firstPath)
    #expect(renamed.first?.path == nextPath)
    try await fixture.run("commit", "-m", "Rename")
    let next = try await fixture.git.verifyRevision("HEAD")
    let newFile = try #require(try await fixture.repository.detail(next).files.first)
    #expect(newFile.originalPath == firstPath)
    #expect(newFile.path == nextPath)
}

@Test func partialStageAndUnstagePreserveWorkingTree() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    let path = "[literal].txt"
    let original = "head\na\nmiddle\nb\ntail\n"
    let revised = "head\nA\nmiddle\nB\ntail\n"
    try fixture.write(path, original)
    try await fixture.run("add", "--", path)
    try await fixture.run("commit", "-m", "Initial")
    try fixture.write(path, revised)
    let change = try #require(try await fixture.repository.status().changes.first)
    let diff = try await fixture.repository.workingDiff(change, staged: false)
    let hunk = try #require(DiffPatch(diff).hunks.first)
    let lines = Set(hunk.lines.indices.filter { ["-a", "+A"].contains(hunk.lines[$0]) })
    try await fixture.repository.applySelection(diff, hunk: hunk.id, lines: lines)
    #expect(try await fixture.git.text(["show", ":" + path]) == "head\nA\nmiddle\nb\ntail\n")
    let stagedDiff = try await fixture.repository.workingDiff(change, staged: true)
    try await fixture.repository.applySelection(stagedDiff, hunk: 0, unstage: true)
    #expect(try await fixture.git.text(["show", ":" + path]) == original)
    #expect(try String(contentsOf: fixture.folder.appending(path: path), encoding: .utf8) == revised)
}

@Test func mergeGraphAndParents() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("root", "initial\n")
    try await fixture.run("add", "root")
    try await fixture.run("commit", "-m", "Root")
    try await fixture.run("switch", "-c", "feature")
    try fixture.write("feature", "branch\n")
    try await fixture.run("add", "feature")
    try await fixture.run("commit", "-m", "Feature")
    try await fixture.run("switch", "main")
    try fixture.write("main", "trunk\n")
    try await fixture.run("add", "main")
    try await fixture.run("commit", "-m", "Main")
    try await fixture.run("merge", "--no-edit", "feature")
    let commits = try await fixture.repository.history(HistoryFilter(), limit: 10)
    let merger = try #require(commits.first)
    #expect(commits.count == 4)
    #expect(merger.parents.count == 2)
    #expect(try await fixture.repository.detail(merger.id).files.map(\.path) == ["feature"])
    #expect(try await fixture.repository.detail(merger.id, compareWith: merger.parents[1]).files.map(\.path) == ["main"])
    let graph = RevisionGraph.rows(commits)
    #expect(graph[0].after.count == 2)
    #expect(graph[0].width == 2)
    #expect(graph.last?.after.isEmpty == true)
}

@Test func emptyBareRepositoryAndWorktree() async throws {
    let fixture = try await Fixture.create(bare: true)
    defer { fixture.clean() }
    let status = try await fixture.repository.status()
    #expect(status.isBare)
    #expect(!status.hasHead)
    #expect(status.worktrees.first?.isBare == true)
    #expect(status.changes.isEmpty)
}

@Test func remoteStashAndLinkedWorktree() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("file", "base\n")
    try await fixture.run("add", "file")
    try await fixture.run("commit", "-m", "Base")
    try fixture.write("file", "updated\n")
    try await fixture.run("stash", "push", "-m", "Sample stash")
    try await fixture.run("remote", "add", "origin", "https://example.test/fixture.git")
    let linked = fixture.folder.appending(path: "linked worktree")
    try await fixture.run("worktree", "add", "-b", "linked", "--", linked.path)
    let status = try await fixture.repository.status()
    #expect(status.remotes.map(\.name) == ["origin"])
    #expect(status.stashes.first?.subject.contains("Sample stash") == true)
    #expect(status.worktrees.contains { $0.path == linked.path && $0.branch == "refs/heads/linked" })
    let opened = try await Repository.open(linked, executable: fixture.git.executable)
    #expect(opened.root.path == linked.path)
    #expect(try await opened.status().branch == "linked")
}

@Test func conflictsStayUnmergedUntilResolved() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("file", "base\n")
    try await fixture.run("add", "file")
    try await fixture.run("commit", "-m", "Base")
    try await fixture.run("switch", "-c", "other")
    try fixture.write("file", "other\n")
    try await fixture.run("commit", "-am", "Other")
    try await fixture.run("switch", "main")
    try fixture.write("file", "main\n")
    try await fixture.run("commit", "-am", "Main")
    let merge = try await fixture.git.run(["merge", "other"], accepting: [0, 1])
    #expect(merge.status == 1)
    let status = try await fixture.repository.status()
    #expect(status.operation == .merge)
    #expect(status.changes.first?.isConflict == true)
    try await fixture.run("checkout", "--ours", "--", "file")
    try await fixture.repository.changeStage(status.changes, stage: true)
    _ = try await fixture.git.run(["merge", "--continue"], environment: ["GIT_EDITOR": "true"])
    #expect(try await fixture.repository.status().operation == nil)
}

@Test func syncViaLocalRemote() async throws {
    let source = try await Fixture.create()
    defer { source.clean() }
    let remote = try await Fixture.create(bare: true)
    defer { remote.clean() }
    let peer = try await Fixture.create()
    defer { peer.clean() }

    try source.write("file", "upstream contents\n")
    try await source.run("add", "file")
    try await source.run("commit", "-m", "Upstream")
    try await source.run("remote", "add", "--", "origin", remote.folder.path)
    try await source.run("push", "--set-upstream", "--", "origin", "HEAD:refs/heads/main")

    try await peer.run("remote", "add", "--", "origin", remote.folder.path)
    try await peer.run("fetch", "--all", "--prune")
    try await peer.run("pull", "--ff-only", "--", "origin", "main")
    #expect(try await peer.git.verifyRevision("HEAD") == source.git.verifyRevision("HEAD"))

    try peer.write("file", "peer update\n")
    try await peer.run("commit", "-am", "Peer update")
    try await peer.run("push", "--", "origin", "HEAD:refs/heads/main")
    try await source.run("pull", "--ff-only")
    #expect(try await source.git.verifyRevision("HEAD") == peer.git.verifyRevision("HEAD"))
}

@Test func statisticsHandleBinaryFilesAndTrackHistoricalObjects() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("file.txt", "one\ntwo\n")
    try Data([0, 1, 2, 3]).write(to: fixture.folder.appending(path: "binary.bin"))
    try await fixture.run("add", "--", "file.txt", "binary.bin")
    try await fixture.run("commit", "-m", "Base")
    try fixture.write("file.txt", "one\nthree\n")
    try await fixture.run("commit", "-am", "Edit")
    let impact = try #require(try await fixture.repository.impact().first)
    #expect(impact.commits == 2)
    #expect(impact.additions == 3)
    #expect(impact.deletions == 1)
    let blobs = try await fixture.repository.largestBlobs(limit: 10)
    #expect(blobs.count == 3)
    #expect(blobs.first?.path == "file.txt")
    #expect(blobs.last?.path == "binary.bin")
}

@Test(arguments: ["merge", "diff3", "zdiff3"])
func resolveMultiBlockMerge(style: String) async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try await fixture.run("config", "merge.conflictStyle", style)
    let path = "conflict [with spaces].txt"
    let gap = (1...10).map { "unchanged \($0)\n" }.joined()
    try fixture.write(".gitattributes", "* conflict-marker-size=12\n")
    try fixture.write(path, "base first\n" + gap + "base last\n")
    try await fixture.run("add", "--", ".gitattributes", path)
    try await fixture.run("commit", "-m", "Base")
    try await fixture.run("switch", "-c", "other")
    try fixture.write(path, "other first\n" + gap + "other last\n")
    try await fixture.run("commit", "-am", "Incoming")
    try await fixture.run("switch", "main")
    try fixture.write(path, "main first\n" + gap + "main last\n")
    try await fixture.run("commit", "-am", "Current")
    let merge = try await fixture.git.run(["merge", "other"], accepting: [0, 1])
    try #require(merge.status == 1)

    let conflict = try await fixture.repository.conflictFile(at: path)
    let document = try #require(conflict.document)
    #expect(conflict.context == .merge)
    #expect(conflict.markerSize == 12)
    #expect(document.blocks.count == 2)
    #expect(document.blocks.first?.ancestor == (style == "merge" ? nil : "base first\n"))
    #expect(try await fixture.repository.conflictVersion(.ancestor, in: conflict) == "base first\n" + gap + "base last\n")
    await #expect(throws: GitError.self) {
        try await fixture.repository.resolveConflict(conflict, with: document.render([0: .current]))
    }
    #expect(try await fixture.repository.status().changes.contains(where: \.isConflict))
    let result = document.render([0: .current, 1: .incoming])
    #expect(result == "main first\n" + gap + "other last\n")
    try await fixture.repository.resolveConflict(conflict, with: result)
    #expect(try await fixture.git.text(["show", ":" + path]) == result)
    #expect(try await fixture.repository.status().changes.allSatisfy { !$0.isConflict })
    _ = try await fixture.git.run(["merge", "--continue"], environment: ["GIT_EDITOR": "true"])
    #expect(try await fixture.git.text(["show", "HEAD:" + path]) == result)
}

@Test func rebaseResolutionKeepsStageRolesAndRejectsStaleEdits() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    let path = "file.txt"
    try fixture.write(path, "base\n")
    try await fixture.run("add", path)
    try await fixture.run("commit", "-m", "Base")
    try await fixture.run("switch", "-c", "topic")
    try fixture.write(path, "topic\n")
    try await fixture.run("commit", "-am", "Replay me")
    try fixture.write("next", "next\n")
    try await fixture.run("add", "next")
    try await fixture.run("commit", "-m", "Next")
    try await fixture.run("switch", "main")
    try fixture.write(path, "upstream\n")
    try await fixture.run("commit", "-am", "Upstream")
    try await fixture.run("switch", "topic")
    let rebase = try await fixture.git.run(["rebase", "main"], accepting: [0, 1])
    try #require(rebase.status == 1)

    let conflict = try await fixture.repository.conflictFile(at: path)
    let document = try #require(conflict.document)
    #expect(conflict.context == .rebase)
    #expect(document.blocks.first?.current == "upstream\n")
    #expect(document.blocks.first?.incoming == "topic\n")
    #expect(try await fixture.repository.conflictVersion(.current, in: conflict) == "upstream\n")
    #expect(try await fixture.repository.conflictVersion(.incoming, in: conflict) == "topic\n")
    let original = try #require(conflict.text)
    try fixture.write(path, "external edit\n")
    await #expect(throws: GitError.self) {
        try await fixture.repository.resolveConflict(conflict, with: "stale result\n")
    }
    #expect(try String(contentsOf: fixture.folder.appending(path: path), encoding: .utf8) == "external edit\n")
    #expect(try await fixture.repository.status().changes.contains(where: \.isConflict))
    try fixture.write(path, original)
    try await fixture.repository.resolveConflict(conflict, with: document.render([0: .currentThenIncoming]))
    await #expect(throws: GitError.self) {
        try await fixture.repository.resolveConflict(conflict, taking: .incoming)
    }
    _ = try await fixture.git.run(["rebase", "--continue"], environment: ["GIT_EDITOR": "true"])
    #expect(try await fixture.repository.status().operation == nil)
    #expect(try await fixture.git.text(["show", "HEAD:" + path]) == "upstream\ntopic\n")
    #expect(try await fixture.git.text(["show", "HEAD:next"]) == "next\n")
}

@Test func sideDeletionResolvesModifyDeleteConflict() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("file", "base\n")
    try await fixture.run("add", "file")
    try await fixture.run("commit", "-m", "Base")
    try await fixture.run("switch", "-c", "remove-file")
    try await fixture.run("rm", "file")
    try await fixture.run("commit", "-m", "Remove")
    try await fixture.run("switch", "main")
    try fixture.write("file", "current\n")
    try await fixture.run("commit", "-am", "Edit")
    let merge = try await fixture.git.run(["merge", "remove-file"], accepting: [0, 1])
    try #require(merge.status == 1)

    let conflict = try await fixture.repository.conflictFile(at: "file")
    #expect(conflict.document?.blocks.isEmpty == true)
    #expect(conflict.versions[.incoming] == nil)
    try await fixture.repository.resolveConflict(conflict, taking: .incoming)
    #expect(!FileManager.default.fileExists(atPath: fixture.folder.appending(path: "file").path))
    #expect(try await fixture.repository.status().changes.allSatisfy { !$0.isConflict })
    _ = try await fixture.git.run(["merge", "--continue"], environment: ["GIT_EDITOR": "true"])
    #expect(try await fixture.git.text(["ls-files", "--", "file"]).isEmpty)
}

@Test func retainsConflictContextWhileRebaseRecreatesMerge() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try await fixture.run("config", "rerere.enabled", "false")
    try fixture.write("file", "base\n")
    try await fixture.run("add", "file")
    try await fixture.run("commit", "-m", "Base")
    try await fixture.run("switch", "-c", "incoming")
    try fixture.write("file", "incoming\n")
    try await fixture.run("commit", "-am", "Incoming")
    try await fixture.run("switch", "-c", "topic", "main")
    try fixture.write("file", "current\n")
    try await fixture.run("commit", "-am", "Current")
    _ = try await fixture.git.run(["merge", "incoming"], accepting: [0, 1])
    try fixture.write("file", "resolved\n")
    try await fixture.run("add", "file")
    _ = try await fixture.git.run(["merge", "--continue"], environment: ["GIT_EDITOR": "true"])
    try await fixture.run("switch", "main")
    try fixture.write("unrelated", "upstream\n")
    try await fixture.run("add", "unrelated")
    try await fixture.run("commit", "-m", "Upstream")
    try await fixture.run("switch", "topic")
    let rebase = try await fixture.git.run(["rebase", "--rebase-merges", "main"], accepting: [0, 1])
    try #require(rebase.status == 1)

    let conflict = try await fixture.repository.conflictFile(at: "file")
    #expect(conflict.context == .mergeDuringRebase)
    try await fixture.repository.resolveConflict(conflict, with: "resolved during rebase\n")
    _ = try await fixture.git.run(["rebase", "--continue"], environment: ["GIT_EDITOR": "true"])
    #expect(try await fixture.git.text(["show", "HEAD:file"]) == "resolved during rebase\n")
    let parents = try await fixture.git.text(["show", "-s", "--format=%P", "HEAD"])
    #expect(parents.removingFinalNewline.split(separator: " ").count == 2)
}

@Test func binaryConflictTakesFullVersionWithoutDecoding() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    let file = fixture.folder.appending(path: "asset")
    try Data([0, 1, 2]).write(to: file)
    try await fixture.run("add", "asset")
    try await fixture.run("commit", "-m", "Base asset")
    try await fixture.run("switch", "-c", "other")
    let incoming = Data([0, 3, 4])
    try incoming.write(to: file)
    try await fixture.run("commit", "-am", "Incoming asset")
    try await fixture.run("switch", "main")
    try Data([0, 5, 6]).write(to: file)
    try await fixture.run("commit", "-am", "Current asset")
    let merge = try await fixture.git.run(["merge", "other"], accepting: [0, 1])
    try #require(merge.status == 1)

    let conflict = try await fixture.repository.conflictFile(at: "asset")
    #expect(conflict.document == nil)
    #expect(try await fixture.repository.conflictVersion(.incoming, in: conflict) == nil)
    try await fixture.repository.resolveConflict(conflict, taking: .incoming)
    #expect(try Data(contentsOf: file) == incoming)
    #expect(try await fixture.git.run(["show", ":asset"]).data == incoming)
    #expect(try await fixture.repository.status().changes.allSatisfy { !$0.isConflict })
}

@Test func writesLiteralIgnoreRulesForFilesAndDirectories() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    let path = "report [local].txt"
    let folder = fixture.folder.appending(path: "output logs")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try fixture.write(path, "temporary\n")
    try fixture.write("output logs/nested.txt", "temporary\n")
    try fixture.write("output logs copy.txt", "keep\n")
    let store = IgnoreFileStore()
    let entries = try await store.entries(for: [fixture.folder.appending(path: path), folder], in: fixture.folder)
    let rules = try entries.map { try $0.pattern() }

    try await store.add(rules, in: fixture.folder)
    try await store.add(rules, in: fixture.folder)
    let gitignore = try String(contentsOf: fixture.folder.appending(path: ".gitignore"), encoding: .utf8)
    #expect(gitignore == "/report\\ \\[local\\].txt\n/output\\ logs/\n")
    let ignored = try await fixture.git.text(["--no-literal-pathspecs", "check-ignore", "--", path, "output logs/nested.txt"])
    #expect(ignored.contains("output logs/nested.txt"))
    #expect(try await fixture.git.run(["--no-literal-pathspecs", "check-ignore", "--", "output logs copy.txt"], accepting: [0, 1]).status == 1)
}

@Test func rejectsAnIgnoreFileThatIsASymlink() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("actual.txt", "original\n")
    try FileManager.default.createSymbolicLink(atPath: fixture.folder.appending(path: ".gitignore").path,
                                                 withDestinationPath: "actual.txt")
    await #expect(throws: GitError.self) { try await IgnoreFileStore().add(["/cache/"], in: fixture.folder) }
    #expect(try String(contentsOf: fixture.folder.appending(path: "actual.txt"), encoding: .utf8) == "original\n")
}
