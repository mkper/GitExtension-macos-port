import AppKit
import UniformTypeIdentifiers

extension DesktopAccess {
    static let macOS = Self(open: { title, button, directory, files, folders, multiple in
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = button
        panel.directoryURL = directory
        panel.canChooseFiles = files
        panel.canChooseDirectories = folders
        panel.allowsMultipleSelection = multiple
        panel.showsHiddenFiles = multiple
        panel.canCreateDirectories = folders && !multiple
        return panel.runModal() == .OK ? panel.urls : []
    }, save: { name in
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        return panel.runModal() == .OK ? panel.url : nil
    }, chooseApplication: { title in
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = [.application]
        return panel.runModal() == .OK ? panel.url : nil
    }, reveal: { url in
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }, openTerminal: { url in
        if let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            NSWorkspace.shared.open([url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
        }
    }, openInApplication: { url, application in
        NSWorkspace.shared.open([url], withApplicationAt: application, configuration: NSWorkspace.OpenConfiguration())
    }, openURL: { url in
        NSWorkspace.shared.open(url)
    }, copy: { text in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    })
}
