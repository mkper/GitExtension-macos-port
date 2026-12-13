import Foundation
import Synchronization

public struct Git: Sendable {
    public let directory: URL?
    public let executable: URL
    private static let launchQueue = DispatchQueue(label: "GitCore.process.launch", qos: .utility)

    public init(directory: URL? = nil, executable: URL = URL(filePath: "/usr/bin/git")) {
        self.directory = directory
        self.executable = executable
    }

    @concurrent
    public func run(
        _ arguments: [String],
        input: Data? = nil,
        environment: [String: String] = [:],
        accepting codes: Set<Int32> = [0]
    ) async throws -> GitResult {
        let prefix = ["--no-pager", "--literal-pathspecs", "-c", "color.ui=false", "-c", "core.quotepath=false"]
        let defaults = ["GIT_TERMINAL_PROMPT": "0", "GCM_INTERACTIVE": "never", "GIT_EDITOR": "false",
                        "GIT_SEQUENCE_EDITOR": "false", "GIT_MERGE_AUTOEDIT": "no", "LC_ALL": "C"]
        return try await Self.launch(executable, arguments: prefix + arguments, directory: directory, input: input,
                                     environment: defaults.merging(environment) { _, override in override }, accepting: codes)
    }

    @concurrent public static func launch(
        _ executable: URL, arguments: [String], directory: URL? = nil, input: Data? = nil,
        environment: [String: String] = [:], accepting codes: Set<Int32> = [0]
    ) async throws -> GitResult {
        try Task.checkCancellation()
        let process = Process()
        process.currentDirectoryURL = directory
        process.executableURL = executable
        process.arguments = arguments
        var variables = ProcessInfo.processInfo.environment
        variables.merge(environment) { _, override in override }
        process.environment = variables

        let stdout = Pipe()
        let stderr = Pipe()
        let stdin = input.map { _ in Pipe() }
        process.standardOutput = stdout
        process.standardError = stderr
        if let stdin { process.standardInput = stdin }
        else { process.standardInput = FileHandle.nullDevice }

        let cancelled = Mutex(false)
        let result: GitResult = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                Self.launchQueue.async {
                    guard !cancelled.withLock({ $0 }) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let group = DispatchGroup()
                    let collected = Mutex((status: Int32(-1), output: Data(), errors: Data()))
                    group.enter()
                    process.terminationHandler = { child in
                        collected.withLock { $0.status = child.terminationStatus }
                        group.leave()
                    }
                    do {
                        try process.run()
                    } catch {
                        process.terminationHandler = nil
                        continuation.resume(throwing: error)
                        return
                    }
                    if cancelled.withLock({ $0 }), process.isRunning { process.terminate() }

                    // The child already holds its ends of the pipes.
                    try? stdout.fileHandleForWriting.close()
                    try? stderr.fileHandleForWriting.close()
                    try? stdin?.fileHandleForReading.close()

                    // Drain both streams independently while the child is running.
                    let io = DispatchQueue.global(qos: .utility)
                    group.enter()
                    io.async {
                        let data = (try? stdout.fileHandleForReading.readToEnd()) ?? Data()
                        collected.withLock { $0.output = data }
                        group.leave()
                    }
                    group.enter()
                    io.async {
                        let data = (try? stderr.fileHandleForReading.readToEnd()) ?? Data()
                        collected.withLock { $0.errors = data }
                        group.leave()
                    }
                    if let stdin, let input {
                        let writer = stdin.fileHandleForWriting
                        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
                        io.async {
                            try? writer.write(contentsOf: input)
                            try? writer.close()
                        }
                    }

                    group.notify(queue: io) {
                        let result = collected.withLock {
                            GitResult(status: $0.status, data: $0.output, errorData: $0.errors)
                        }
                        if codes.contains(result.status) {
                            continuation.resume(returning: result)
                        } else {
                            let diagnosis = [result.errors, result.output]
                                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                .filter { !$0.isEmpty }
                                .joined(separator: "\n")
                            let error = if diagnosis.isEmpty {
                                GitError(localized: "\(executable.lastPathComponent) завершился с кодом \(String(result.status)).")
                            } else {
                                GitError(diagnosis)
                            }
                            continuation.resume(throwing: error)
                        }
                    }
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
            Self.launchQueue.async {
                if process.isRunning { process.terminate() }
            }
        }
        try Task.checkCancellation()
        return result
    }

    public func text(
        _ arguments: [String],
        accepting codes: Set<Int32> = [0]
    ) async throws -> String {
        try await run(arguments, accepting: codes).output
    }

    public func verifyRevision(_ revision: String) async throws -> String {
        try await text(["rev-parse", "--verify", "--end-of-options", revision + "^{commit}"])
            .trimmingCharacters(in: .newlines)
    }
}
