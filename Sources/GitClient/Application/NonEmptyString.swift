import Foundation
import GitCore
import Observation

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
