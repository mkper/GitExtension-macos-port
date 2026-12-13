import Foundation

public enum RebaseTodo {
    public static func validate(_ lines: [String]) throws {
        var labels: Set<String> = []
        var includesCommands = false
        for (offset, line) in lines.enumerated() {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard let command = fields.first, !command.hasPrefix("#") else { continue }
            let arguments = Array(fields.dropFirst().prefix { !$0.hasPrefix("#") })
            func invalid(_ message: String.LocalizationValue) -> GitError { GitError(localized: message, line: offset + 1) }
            includesCommands = true
            switch command {
            case "label":
                guard let label = arguments.first, arguments.count == 1,
                      !label.hasPrefix("-"),
                      !label.contains(".."), !label.contains("@{"),
                      label.allSatisfy({ $0.isLetter || $0.isNumber || "-_./".contains($0) }),
                      label.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({
                          !$0.isEmpty && !$0.hasPrefix(".") && !$0.hasSuffix(".") && !$0.hasSuffix(".lock")
                      }), labels.insert(String(label)).inserted else {
                    throw invalid("Укажите уникальную допустимую метку.")
                }
            case "reset":
                if arguments.map(String.init) == ["[new", "root]"] { continue }
                guard arguments.count == 1, let target = arguments.first, labels.contains(String(target)) else {
                    throw invalid("Команда reset должна ссылаться на предыдущую метку.")
                }
            case "merge":
                let targets: [Substring]
                if let option = arguments.first, option == "-C" || option == "-c" {
                    guard arguments.count >= 3, isObjectID(arguments[1]) else {
                        throw invalid("После -C или -c укажите хеш исходного слияния и метку.")
                    }
                    targets = Array(arguments.dropFirst(2))
                } else {
                    targets = arguments
                }
                guard !targets.isEmpty, targets.allSatisfy({ labels.contains(String($0)) }) else {
                    throw invalid("Команда merge должна ссылаться на предыдущие метки.")
                }
            case "pick", "edit", "reword", "squash", "fixup", "drop":
                let commit = arguments.first.map { ["-C", "-c"].contains($0) } == true && command == "fixup"
                    ? arguments.dropFirst().first : arguments.first
                guard let commit, isObjectID(commit) else { throw invalid("Укажите хеш коммита.") }
            case "break":
                guard arguments.isEmpty else { throw invalid("Команда break не принимает аргументы.") }
            default:
                throw invalid("Команда \(String(command)) недоступна в редакторе плана слияний.")
            }
        }
        guard includesCommands else { throw GitError(localized: "Добавьте хотя бы одну команду rebase.") }
    }

    private static func isObjectID(_ token: Substring) -> Bool {
        (4...64).contains(token.count) && token.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
