import Foundation
import GitCore

enum SSHKeyGenerator {
    @concurrent static func makeKey(_ output: URL, helper: String, passphrase: String, comment: String) async throws -> String {
        let files = FileManager.default
        let publicPart = output.appendingPathExtension("pub")
        guard !files.fileExists(atPath: output.path), !files.fileExists(atPath: publicPart.path) else {
            throw GitError(localized: "Выбранный файл или его открытая часть уже существуют.")
        }
        let working = output.deletingLastPathComponent().appending(path: ".git-key-" + UUID().uuidString)
        try files.createDirectory(at: working, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: working) }
        let privateKey = working.appending(path: "key")
        let publicKey = privateKey.appendingPathExtension("pub")
        _ = try await Git.launch(URL(filePath: "/usr/bin/ssh-keygen"),
                                 arguments: ["-q", "-t", "ed25519", "-C", comment, "-f", privateKey.path],
                                 environment: ["SSH_ASKPASS": helper, "SSH_ASKPASS_REQUIRE": "force",
                                               "MAC_GIT_SSH_PASSPHRASE": passphrase])
        let result = try String(contentsOf: publicKey, encoding: .utf8)
        try files.moveItem(at: publicKey, to: publicPart)
        do {
            try files.moveItem(at: privateKey, to: output)
        } catch {
            try? files.removeItem(at: publicPart)
            throw error
        }
        return result
    }
}
