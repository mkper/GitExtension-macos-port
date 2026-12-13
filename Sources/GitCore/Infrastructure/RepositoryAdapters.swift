import Foundation

extension Git: GitCommands {
    public func execute(_ arguments: [String], input: Data?, environment: [String: String],
                        accepting codes: Set<Int32>) async throws -> GitResult {
        try await run(arguments, input: input, environment: environment, accepting: codes)
    }
}
extension Repository: RepositoryAccess {
    public var commands: any GitCommands { git }
}
