import Foundation

extension ConflictWorkingCopy {
    static func read(_ file: URL) throws -> Self {
        let manager = FileManager.default
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try manager.attributesOfItem(atPath: file.path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return .missing
        }
        if attributes[.type] as? FileAttributeType == .typeSymbolicLink {
            return .symlink(try manager.destinationOfSymbolicLink(atPath: file.path))
        }
        if attributes[.type] as? FileAttributeType == .typeDirectory { return .submodule }
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw GitError(localized: "Не удалось открыть файл этого типа.")
        }
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        if size > sizeLimit {
            return .large(size: size, modification: attributes[.modificationDate] as? Date ?? .distantPast,
                          inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0)
        }
        let data = try Data(contentsOf: file)
        return data.contains(0) || String(data: data, encoding: .utf8) == nil ? .other(data) : .text(data)
    }
}

extension Repository {
    public func conflictContext() -> ConflictContext {
        switch operation() {
        case .merge: .merge
        case .rebase:
            FileManager.default.fileExists(atPath: gitDir.appending(path: "MERGE_HEAD").path) ? .mergeDuringRebase : .rebase
        default: .other
        }
    }

    @concurrent
    public func conflictFile(at path: String) async throws -> ConflictFile {
        let file = try conflictURL(at: path)
        async let staged = unmergedVersions(at: path)
        async let attributes = git.text(["check-attr", "-z", "conflict-marker-size", "--", path])
        let versions = try await staged
        guard !versions.isEmpty else { throw GitError(localized: "Для этого файла больше нет конфликта в индексе.") }
        let value = try await attributes.split(separator: "\0").last.flatMap { Int($0) } ?? 7
        let markerSize = value > 0 ? value : 7
        let workingCopy = try ConflictWorkingCopy.read(file)
        let text: String?
        let issue: String?
        switch workingCopy {
        case .text(let data): (text, issue) = (String(decoding: data, as: UTF8.self), nil)
        case .other: (text, issue) = (nil, "Рабочая копия двоичная или использует кодировку, отличную от UTF-8.")
        case .missing: (text, issue) = (nil, "В рабочем дереве файла нет.")
        case .symlink: (text, issue) = (nil, "Рабочая копия является символической ссылкой.")
        case .submodule: (text, issue) = (nil, "Рабочая копия является каталогом.")
        case .large: (text, issue) = (nil, "Текстовый редактор поддерживает файлы размером до 5 МБ.")
        }
        return ConflictFile(path: path, versions: versions, context: conflictContext(), markerSize: markerSize,
                            text: text, document: text.map { ConflictDocument(text: $0, markerSize: markerSize) },
                            workingFileIssue: issue, workingCopy: workingCopy)
    }

    public func conflictVersion(_ stage: ConflictStage, in conflict: ConflictFile) async throws -> String? {
        guard let version = conflict.versions[stage], version.isRegularFile else { return nil }
        let count = try await git.text(["cat-file", "-s", version.object]).removingFinalNewline
        guard let size = Int(count), size <= ConflictWorkingCopy.sizeLimit else { return nil }
        let data = try await git.run(["cat-file", "blob", version.object]).data
        return data.contains(0) ? nil : String(data: data, encoding: .utf8)
    }

    @concurrent
    public func resolveConflict(_ conflict: ConflictFile, with text: String) async throws {
        let file = try await validate(conflict)
        guard let original = conflict.text, !text.utf8.contains(0),
              !ConflictDocument.containsMarkers(in: text, markerSize: conflict.markerSize) else {
            throw GitError(localized: "Уберите маркеры конфликта перед добавлением в индекс.")
        }
        if !text.utf8.elementsEqual(original.utf8) {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            try Data(text.utf8).write(to: file, options: .atomic)
            if let permissions = attributes[.posixPermissions] {
                try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
            }
        }
        do {
            _ = try await git.run(["add", "--", conflict.path])
        } catch {
            throw GitError(localized: "Текст сохранён в рабочем дереве. Git не добавил файл в индекс. \(error.localizedDescription)")
        }
    }

    public func resolveConflict(_ conflict: ConflictFile, taking stage: ConflictStage) async throws {
        _ = try await validate(conflict)
        guard stage == .current || stage == .incoming else {
            throw GitError(localized: "Выберите одну из сторон конфликта.")
        }
        guard let version = conflict.versions[stage] else {
            _ = try await git.run(["rm", "-f", "--", conflict.path])
            return
        }
        if version.mode == "160000" {
            _ = try await git.run(["update-index", "--cacheinfo", "\(version.mode),\(version.object),\(conflict.path)"])
        } else {
            _ = try await git.run(["checkout", stage == .current ? "--ours" : "--theirs", "--", conflict.path])
            _ = try await git.run(["add", "--", conflict.path])
        }
    }

    private func unmergedVersions(at path: String) async throws -> [ConflictStage: ConflictFile.Version] {
        let raw = try await git.text(["ls-files", "--unmerged", "-z", "--", path])
        var versions: [ConflictStage: ConflictFile.Version] = [:]
        for entry in raw.split(separator: "\0") {
            let fields = entry.split(separator: "\t", maxSplits: 1)
            guard fields.count == 2, fields[1].utf8.elementsEqual(path.utf8) else { continue }
            let metadata = fields[0].split(separator: " ")
            guard metadata.count == 3, let number = Int(metadata[2]), let stage = ConflictStage(rawValue: number) else { continue }
            versions[stage] = ConflictFile.Version(object: String(metadata[1]), mode: String(metadata[0]))
        }
        return versions
    }

    @concurrent
    private func validate(_ conflict: ConflictFile) async throws -> URL {
        let file = try conflictURL(at: conflict.path)
        guard try await unmergedVersions(at: conflict.path) == conflict.versions, conflictContext() == conflict.context else {
            throw GitError(localized: "Операция Git или индекс изменились. Откройте конфликт заново.")
        }
        guard try ConflictWorkingCopy.read(file) == conflict.workingCopy else {
            throw GitError(localized: "Рабочая копия изменилась после открытия. Обновите редактор, чтобы увидеть новый текст.")
        }
        return file
    }

    private func conflictURL(at path: String) throws -> URL {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.isEmpty, components.allSatisfy({ !$0.isEmpty && $0 != ".." && $0 != "." }) else {
            throw GitError(localized: "Некорректный путь конфликтующего файла.")
        }
        let file = root.appending(path: path)
        let parent = file.deletingLastPathComponent().resolvingSymlinksInPath()
        let rootPath = root.resolvingSymlinksInPath().path
        let rootPrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard parent.path == rootPath || parent.path.hasPrefix(rootPrefix) else {
            throw GitError(localized: "Конфликтующий файл находится за пределами репозитория.")
        }
        return file
    }
}
