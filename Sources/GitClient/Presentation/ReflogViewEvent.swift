import GitCore
import SwiftUI

extension ReflogView {
    struct Event: Identifiable {
        let id: Int
        let hash: String
        let ref: String
        let message: String
        let date: Date
    }
}
