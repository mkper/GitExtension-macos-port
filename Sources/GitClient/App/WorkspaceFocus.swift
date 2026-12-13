import AppKit
import SwiftUI

struct WorkspaceFocus: FocusedValueKey {
    typealias Value = Workspace
}

extension FocusedValues {
    var workspace: Workspace? {
        get { self[WorkspaceFocus.self] }
        set { self[WorkspaceFocus.self] = newValue }
    }
}
