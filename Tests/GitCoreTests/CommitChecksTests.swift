import Foundation
import GitCore
import Testing

@Test func loadsGitLabAndAzureCommitChecks() async throws {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [CommitChecksStub.self]
    let session = URLSession(configuration: configuration)
    defer { session.finishTasksAndInvalidate() }
    let revision = String(repeating: "c", count: 40)

    let gitLab = try #require(CommitCheckProject(remote: "git@gitlab.com:team/sample.git"))
    let azure = try #require(CommitCheckProject(remote: "https://dev.azure.com/team/My%20Project/_git/sample"))
    #expect(azure.authenticationAccount == "dev.azure.com/team")
    #expect(azure == CommitCheckProject(remote: "git@ssh.dev.azure.com:v3/team/My%20Project/sample"))
    #expect(CommitCheckProject(remote: "https://gitlab.com.example.net/team/sample") == nil)
    let gitLabResult = try await RemoteCommitChecks(project: gitLab, token: "fixture", session: session).checks(for: revision)
    let azureResult = try await RemoteCommitChecks(project: azure, token: "fixture", session: session).checks(for: revision)
    #expect(gitLabResult.first?.name == "unit-test")
    #expect(azureResult.first?.state == "failed")
}
