import Foundation

struct RepositoryGroup: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var paths: [String] = []
}
