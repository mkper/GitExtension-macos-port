import Foundation

struct AzureCommitStatus: Decodable {
    let description: String?
    let state: String
    let context: AzureCheckContext
    let targetUrl: URL?
}
