import AppKit
import SwiftUI

@main
struct GitClientApp: App {
    private let options = LaunchOptions()

    @NSApplicationDelegateAdaptor private var lifecycle: ApplicationLifecycle
    @AppStorage("interfaceLanguage") private var preferredLanguage = InterfaceLanguage.russian

    var body: some Scene {
        WindowGroup(language.text("Git для macOS")) {
            workspaceRoot
        }
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(options.isUITesting ? .disabled : .automatic)
        .defaultSize(width: 1240, height: 800)
        .commands { WorkspaceCommands(language: language) }

        Settings { SettingsView(languageOverride: options.language) }
            .defaultSize(width: 560, height: 500)
    }

    private var language: InterfaceLanguage { options.language ?? preferredLanguage }

    private var workspaceRoot: some View {
        WorkspaceRoot(dependencies: Composition.workspaceDependencies(), options: options)
            .frame(minWidth: 940, minHeight: 620)
    }
}
