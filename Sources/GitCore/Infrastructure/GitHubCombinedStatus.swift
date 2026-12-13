import Foundation

extension GitHub {
    struct CombinedStatus: Decodable { let statuses: [GitHubStatus] }
}
