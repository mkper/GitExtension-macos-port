import Foundation
import Testing
@testable import GitCore

struct Fixture {
    let folder: URL
    let git: Git
    let repository: Repository

    static func create(bare: Bool = false) async throws -> Fixture {
        let folder = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
            .appending(path: ".tmp/test-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let git = Git(directory: folder)
        _ = try await git.run(["init", "--initial-branch=main"] + (bare ? ["--bare"] : []))
        _ = try await git.run(["config", "user.name", "Fixture"])
        _ = try await git.run(["config", "user.email", "fixture@example.test"])
        _ = try await git.run(["config", "commit.gpgsign", "false"])
        _ = try await git.run(["config", "core.hooksPath", "/dev/null"])
        return try await Fixture(folder: folder, git: git,
                                 repository: Repository.open(folder, executable: git.executable))
    }

    func write(_ file: String, _ text: String) throws {
        try Data(text.utf8).write(to: folder.appending(path: file), options: .atomic)
    }

    func run(_ args: String...) async throws {
        _ = try await git.run(args)
    }

    func clean() { try? FileManager.default.removeItem(at: folder) }
}
