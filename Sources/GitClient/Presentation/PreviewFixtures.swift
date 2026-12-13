#if DEBUG
import GitCore
import SwiftUI

@MainActor
enum PreviewFixtures {
    static let repository = PreviewRepository()
    static let github = GitHubRepository("example/repository")!
    static let mergeTodo = ["label onto", "reset onto", "pick abcd1234 Update README",
                            "label topic", "reset onto", "merge -C fade1234 topic"]

    static func dependencies() -> WorkspaceDependencies {
        WorkspaceDependencies(openRepository: { _, _ in PreviewRepository() },
                              git: { _, _ in PreviewRepository() }, watcher: repository,
                              ignoreEntries: { _, _ in [] }, writeIgnoreRules: { _, _, _ in },
                              defaults: .standard,
                              desktop: DesktopAccess(open: { _, _, _, _, _, _ in [] }, save: { _ in nil },
                                                     chooseApplication: { _ in nil }, reveal: { _ in },
                                                     openTerminal: { _ in }, openInApplication: { _, _ in },
                                                     openURL: { _ in }, copy: { _ in }))
    }

    static func workspace(open: Bool = true, page: Page = .history) -> Workspace {
        let workspace = Workspace(dependencies: dependencies())
        workspace.recent = []
        if open {
            workspace.repository = repository
            workspace.status = PreviewRepository.snapshot
            workspace.commits = [PreviewRepository.commit, PreviewRepository.parent]
            workspace.graph = RevisionGraph.rows(workspace.commits)
            workspace.page = page
            workspace.selectedCommit = PreviewRepository.commit.id
        }
        return workspace
    }

    static func root(appearance: String) -> some View {
        WorkspaceRoot(dependencies: dependencies(), options: LaunchOptions(
            arguments: ["--ui-testing", "--repository", repository.root.path],
            environment: ["GITCLIENT_UI_APPEARANCE": appearance]))
            .frame(width: 1160, height: 730)
    }
}
#endif
