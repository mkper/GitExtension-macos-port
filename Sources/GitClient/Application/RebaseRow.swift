import Foundation
import GitCore
import Observation

struct RebaseRow: Identifiable {
    let id: String
    let subject: String
    var action = "pick"
    var message = ""
}
