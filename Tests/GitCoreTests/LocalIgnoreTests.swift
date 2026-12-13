import Foundation
import Testing
@testable import GitCore

@Test func excludesCustomPatternsAcrossLinkedWorktrees() async throws {
    let fixture = try await Fixture.create()
    defer { fixture.clean() }
    try fixture.write("tracked.txt", "content")
    try await fixture.run("add", "tracked.txt")
    try await fixture.run("commit", "-m", "Initial")
    let sibling = fixture.folder.appending(path: "sibling")
    try await fixture.run("worktree", "add", "-b", "linked", sibling.path)
    let linked = try await Repository.open(sibling, executable: fixture.git.executable)
    try await IgnoreFileStore().addLocal(["*.cache", "!keep.cache"], in: linked.commonGitDir)
    try Data([1]).write(to: sibling.appending(path: "sample.cache"))
    try Data([1]).write(to: sibling.appending(path: "keep.cache"))
    #expect(try await linked.git.text(["--no-literal-pathspecs", "check-ignore", "sample.cache"]) == "sample.cache\n")
    #expect(try await linked.git.run(["--no-literal-pathspecs", "check-ignore", "keep.cache"], accepting: [0, 1]).status == 1)
    #expect(!FileManager.default.fileExists(atPath: sibling.appending(path: ".gitignore").path))
    #expect(!FileManager.default.fileExists(atPath: fixture.folder.appending(path: ".gitignore").path))
}
