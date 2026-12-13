import Foundation
import GitCore

struct IgnoreRequest: Identifiable {
    let id = UUID()
    let path: String?
}

extension Workspace {
    func ignore(_ path: String? = nil) {
        guard repository?.isBare == false else { return }
        ignoreRequest = IgnoreRequest(path: path)
    }

    func addIgnoreRules(_ patterns: [String], destination: IgnoreDestination, onSuccess: @escaping @MainActor () -> Void,
                        onError: @escaping @MainActor (String) -> Void) {
        guard let repository else { return }
        let directory = destination == .local ? repository.commonGitDir : repository.root
        perform("Обновление правил игнорирования") {
            do {
                try await self.dependencies.writeIgnoreRules(patterns, destination, directory)
                onSuccess()
            } catch {
                onError(self.language.message(error))
            }
        }
    }
}
