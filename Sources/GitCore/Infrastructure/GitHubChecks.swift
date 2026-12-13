import Foundation

extension GitHub {
    struct Checks: Decodable { let checkRuns: [GitHubCheck] }
}
