import Foundation
import GitCore
import Testing

@Test func escapesLiteralGitignorePathsAndAddsDirectoryMarker() throws {
    #expect(try IgnoreEntry(path: "logs [local]/! report?.txt", isDirectory: false).pattern() ==
            "/logs\\ \\[local\\]/!\\ report\\?.txt")
    #expect(try IgnoreEntry(path: "# artefacts", isDirectory: true).pattern() == "/#\\ artefacts/")
}

@Test(arguments: ["", "../secret", "nested/../file", "/absolute", ".git/config", "line\r\nbreak"])
func rejectsInvalidIgnorePaths(_ path: String) {
    #expect(throws: GitError.self) { _ = try IgnoreEntry(path: path, isDirectory: false).pattern() }
}

@Test func preservesCRLFAndAppendsAfterNegation() throws {
    let original = Data("# settings\r\n/logs/\r\n!/logs/".utf8)
    let updated = try IgnoreRules.appending(["/logs/", "/logs/", "/cache"], to: original)
    #expect(String(decoding: updated, as: UTF8.self) == "# settings\r\n/logs/\r\n!/logs/\r\n/logs/\r\n/cache\r\n")
    #expect(try IgnoreRules.appending(["/logs/", "/cache"], to: updated) == updated)
}

@Test func preservesExistingNonUTF8Bytes() throws {
    let original = Data([35, 255])
    #expect(try IgnoreRules.appending(["/docs"], to: original) == original + Data("\n/docs\n".utf8))
}
