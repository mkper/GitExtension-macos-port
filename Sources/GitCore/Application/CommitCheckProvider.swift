public protocol CommitCheckProvider: Sendable {
    func checks(for revision: String) async throws -> [CommitCheck]
}
