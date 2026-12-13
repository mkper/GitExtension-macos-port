import AppKit
import SwiftUI

final class ApplicationLifecycle: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let options = LaunchOptions()
        guard options.isUITesting else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            guard !NSApp.windows.contains(where: \.isVisible) else { return }
            showTestWindow(options: options)
        }
    }

    private var testWindow: NSWindow?

    @MainActor
    private func showTestWindow(options: LaunchOptions) {
        let content = WorkspaceRoot(dependencies: Composition.workspaceDependencies(), options: options)
            .frame(minWidth: 940, minHeight: 620)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = (options.language ?? .russian).text("Git для macOS")
        window.isRestorable = false
        window.setContentSize(NSSize(width: 1240, height: 800))
        window.center()
        window.makeKeyAndOrderFront(nil)
        testWindow = window
    }
}
