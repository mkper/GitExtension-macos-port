import Foundation
import GitCore

@MainActor
struct WorkspaceDependencies {
    let openRepository: @Sendable (URL, URL) async throws -> any RepositoryAccess
    let git: @Sendable (URL, URL) -> any GitCommands
    let watcher: any RepositoryWatching
    let ignoreEntries: @Sendable ([URL], URL) async throws -> [IgnoreEntry]
    let writeIgnoreRules: @Sendable ([String], IgnoreDestination, URL) async throws -> Void
    let defaults: UserDefaults
    let desktop: DesktopAccess
}
