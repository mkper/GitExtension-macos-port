import Foundation

struct LaunchOptions {
    var repository: URL?
    var isolated: Bool
    var isUITesting: Bool
    var appearance: String?
    var language: InterfaceLanguage?
    var gitExecutable: URL?
    var layoutFile: URL?

    init(arguments: [String] = CommandLine.arguments, environment: [String: String] = ProcessInfo.processInfo.environment) {
        isUITesting = arguments.contains("--ui-testing") || environment["GITCLIENT_UI_TEST"] == "1"
        isolated = isUITesting || arguments.contains("--no-recent") || environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        if let index = arguments.firstIndex(of: "--repository"), arguments.indices.contains(index + 1) {
            repository = URL(filePath: arguments[index + 1], directoryHint: .isDirectory)
        } else if isolated, let path = environment["GITCLIENT_UI_REPOSITORY"] {
            repository = URL(filePath: path, directoryHint: .isDirectory)
        }
        if isolated {
            language = environment["GITCLIENT_UI_LANGUAGE"].flatMap(InterfaceLanguage.init(rawValue:))
            appearance = environment["GITCLIENT_UI_APPEARANCE"]
            layoutFile = environment["GITCLIENT_UI_LAYOUT_FILE"].map { URL(filePath: $0) }
            gitExecutable = environment["GITCLIENT_UI_GIT"].map { URL(filePath: $0) }
        }
    }
}
