import Foundation
import GitCore
import Testing

@Test func gitHubPullRequestsAndHTTPFailure() async throws {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [GitHubStub.self]
    let session = URLSession(configuration: configuration)
    defer { session.finishTasksAndInvalidate() }
    let api = GitHub(token: "fixture", session: session)
    let repo = try #require(GitHubRepository("owner/sample"))
    let list = try await api.pulls(repo, state: "open", page: 1)
    #expect(list.first?.number == 15)
    #expect(list.first?.head.label == "owner:feature")
    #expect(list.first?.htmlUrl.path == "/owner/sample/pull/15")
    let created = try await api.createPull(repo, title: "Fixture title", body: "", base: "main", head: "feature", draft: true)
    #expect(created == list.first)
    await #expect(throws: GitError.self) { _ = try await api.project(repo) }
}
