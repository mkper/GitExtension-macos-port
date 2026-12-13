import Foundation

public actor IgnoreFileStore {
    public init() {}

    public func entries(for urls: [URL], in root: URL) throws -> [IgnoreEntry] {
        let rootPath = root.resolvingSymlinksInPath().path
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return try urls.map { url in
            let name = url.lastPathComponent
            let parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
            guard parent.path == rootPath || parent.path.hasPrefix(prefix) else {
                throw GitError(localized: "Выберите файл или папку внутри открытого репозитория.")
            }
            let directory = parent.path == rootPath ? "" : String(parent.path.dropFirst(prefix.count)) + "/"
            let type = try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
            let entry = IgnoreEntry(path: directory + name, isDirectory: type == .typeDirectory)
            _ = try entry.pattern()
            return entry
        }
    }

    public func add(_ patterns: [String], in root: URL) throws {
        try add(patterns, to: root.appending(path: ".gitignore"))
    }

    public func addLocal(_ patterns: [String], in commonGitDir: URL) throws {
        let info = commonGitDir.appending(path: "info", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: info, withIntermediateDirectories: false)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            let type = try FileManager.default.attributesOfItem(atPath: info.path)[.type] as? FileAttributeType
            guard type == .typeDirectory else { throw error }
        }
        try add(patterns, to: info.appending(path: "exclude"))
    }

    private func add(_ patterns: [String], to file: URL) throws {
        let before = try read(file)
        let after = try IgnoreRules.appending(patterns, to: before ?? Data())
        guard after != (before ?? Data()) else { return }
        guard try read(file) == before else {
            throw GitError(localized: "Файл правил изменился во время редактирования. Повторите добавление.")
        }
        try after.write(to: file, options: .atomic)
    }

    private func read(_ file: URL) throws -> Data? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw GitError(localized: "Файл правил должен быть обычным файлом.")
            }
            return try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return nil
        }
    }
}
