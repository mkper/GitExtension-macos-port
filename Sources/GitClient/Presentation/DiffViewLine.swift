import GitCore
import SwiftUI

extension DiffView {
    struct Line {
        let index: Int
        let old: Int?
        let new: Int?
        let text: String
    }
}
