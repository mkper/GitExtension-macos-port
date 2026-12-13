import Foundation

@MainActor
struct DesktopAccess {
    var open: (String, String?, URL?, Bool, Bool, Bool) -> [URL]
    var save: (String) -> URL?
    var chooseApplication: (String) -> URL?
    var reveal: (URL) -> Void
    var openTerminal: (URL) -> Void
    var openInApplication: (URL, URL) -> Void
    var openURL: (URL) -> Void
    var copy: (String) -> Void
}
