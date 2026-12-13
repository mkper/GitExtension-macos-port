import Foundation

func amend(_ executable: String, message: String) throws -> Int32 {
    guard let decoded = Data(base64Encoded: message) else { throw EditorError.missingInput }
    let process = Process()
    process.executableURL = URL(filePath: executable)
    process.arguments = ["--no-pager", "commit", "--amend", "-F", "-"]
    let input = Pipe()
    process.standardInput = input
    try process.run()
    let writer = input.fileHandleForWriting
    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
    let text = decoded + Data([10])
    try writer.write(contentsOf: text)
    try writer.close()
    process.waitUntilExit()
    return process.terminationStatus
}

do {
    let environment = ProcessInfo.processInfo.environment
    let args = CommandLine.arguments
    if args.count == 4, args[1] == "--amend" {
        exit(try amend(args[2], message: args[3]))
    } else if args.count == 2, environment["MAC_GIT_EDITOR_CAPTURE_TODO"] == "1" {
        FileHandle.standardOutput.write(Data("GITCLIENT_REBASE_TODO\n".utf8))
        try FileHandle.standardOutput.write(contentsOf: Data(contentsOf: URL(filePath: args[1])))
        exit(1)
    } else if let passphrase = environment["MAC_GIT_SSH_PASSPHRASE"] {
        FileHandle.standardOutput.write(Data((passphrase + "\n").utf8))
    } else {
        guard args.count == 2, let value = environment["MAC_GIT_EDITOR_TEXT"] else { throw EditorError.missingInput }
        try Data((value + "\n").utf8).write(to: URL(filePath: args[1]), options: .atomic)
    }
} catch {
    FileHandle.standardError.write(Data("Git editor: \(error)\n".utf8))
    exit(1)
}
