import Foundation

public protocol GitCommands: Sendable {
    var executable: URL { get }

    func execute(_ arguments: [String], input: Data?, environment: [String: String],
             accepting codes: Set<Int32>) async throws -> GitResult
    func text(_ arguments: [String], accepting codes: Set<Int32>) async throws -> String
    func verifyRevision(_ revision: String) async throws -> String
}

public extension GitCommands {
    func run(_ arguments: [String], input: Data? = nil, environment: [String: String] = [:],
             accepting codes: Set<Int32> = [0]) async throws -> GitResult {
        try await execute(arguments, input: input, environment: environment, accepting: codes)
    }

    func text(_ arguments: [String]) async throws -> String {
        try await text(arguments, accepting: [0])
    }
}
