import Foundation
import GitCore
import Testing

@Test func gitHubRemoteAddresses() {
    let project = GitHubRepository("owner/sample")
    #expect(project?.slug == "owner/sample")
    #expect(GitHubRepository("https://github.com/owner/sample.git") == project)
    #expect(GitHubRepository("git@github.com:owner/sample.git") == project)
    #expect(GitHubRepository("ssh://git@github.com/owner/sample.git") == project)
    #expect(GitHubRepository("https://example.test/owner/sample") == nil)
    #expect(GitHubRepository("https://github.com/owner/%2E%2E") == nil)
}

@Test func derivesTheWebAndCloneURLs() throws {
    let repository = try #require(GitHubRepository("git@github.com:Example/Repo.git"))

    #expect(repository.owner == "Example")
    #expect(repository.name == "Repo")
    #expect(repository.webURL.absoluteString == "https://github.com/Example/Repo")
    #expect(repository.cloneURL == "https://github.com/Example/Repo.git")
}

@Test(arguments: ["owner", "owner/../repo", "../repo", "owner/repo/extra", "owner/.git", "owner/re po"])
func rejectsMalformedGitHubAddresses(_ address: String) {
    #expect(GitHubRepository(address) == nil)
}
