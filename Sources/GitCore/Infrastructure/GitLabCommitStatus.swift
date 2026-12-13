import Foundation

struct GitLabCommitStatus: Decodable {
    let name: String
    let status: String
    let targetUrl: URL?
}
