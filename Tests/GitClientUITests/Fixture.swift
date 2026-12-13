import CoreGraphics
import Foundation
import ImageIO
import XCTest

struct Fixture {
    let scratch: URL
    let root: URL
    let gitExecutable: URL

    init() throws {
        let environment = ProcessInfo.processInfo.environment
        let developer = environment["DEVELOPER_DIR"] ?? "/Applications/Xcode.app/Contents/Developer"
        let configured = environment["GITCLIENT_TEST_GIT"].map { URL(filePath: $0) }
        let xcodeGit = URL(filePath: developer).appending(path: "usr/bin/git")
        gitExecutable = configured.flatMap { FileManager.default.isExecutableFile(atPath: $0.path) ? $0 : nil } ?? xcodeGit
        let checkout = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        scratch = checkout.appending(path: ".tmp/ui-fixtures/" + UUID().uuidString, directoryHint: .isDirectory)
        root = scratch.appending(path: "repository", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try git("init", "-b", "main")
        try git("config", "user.name", "Fixture")
        try git("config", "user.email", "fixture@example.test")
        try git("config", "commit.gpgsign", "false")
        try git("config", "core.hooksPath", "/dev/null")
        try git("config", "merge.conflictStyle", "diff3")
        try write("file.txt", "base\n")
        try git("add", "file.txt")
        try git("commit", "-m", "Initial revision")
    }

    func write(_ path: String, _ text: String) throws {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    @discardableResult
    func git(_ arguments: String..., exitCode: Int32 = 0) throws -> String {
        let git = Process()
        git.executableURL = gitExecutable
        git.currentDirectoryURL = root
        git.arguments = arguments
        git.environment = ProcessInfo.processInfo.environment.merging([
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_EDITOR": "true"
        ]) { _, fixture in fixture }
        let output = Pipe()
        git.standardOutput = output
        git.standardError = output
        try git.run()
        let result = try output.fileHandleForReading.readToEnd() ?? Data()
        git.waitUntilExit()
        let text = String(decoding: result, as: UTF8.self).trimmingCharacters(in: .newlines)
        guard git.terminationStatus == exitCode else {
            throw NSError(domain: "GitClientUITests", code: Int(git.terminationStatus), userInfo: [NSLocalizedDescriptionKey: text])
        }
        return text
    }

    func remove() { try? FileManager.default.removeItem(at: scratch) }
}
