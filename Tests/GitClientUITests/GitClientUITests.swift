import Carbon
import CoreGraphics
import Foundation
import ImageIO
import XCTest

final class GitClientUITests: XCTestCase {
    @MainActor
    func testWelcomeRendersInLightAndDarkAppearance() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let app = testApplication()
        launch(app, fixture: fixture, openRepository: false, appearance: "light")
        XCTAssertTrue(app.buttons["Открыть репозиторий…"].firstMatch.waitForExistence(timeout: 8))
        let light = try snapshot(app, named: "welcome-light")
        app.terminate()

        launch(app, fixture: fixture, openRepository: false, appearance: "dark")
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["Открыть репозиторий…"].firstMatch.waitForExistence(timeout: 8))
        let dark = try snapshot(app, named: "welcome-dark")
        XCTAssertGreaterThan(light - dark, 0.15, "The rendered window should change with the appearance.")
        app.terminate()

        launch(app, fixture: fixture, openRepository: false, language: "en")
        XCTAssertTrue(app.buttons["Open Repository…"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Git for macOS"].exists)
        XCTAssertTrue(app.staticTexts["Open a working folder to browse history and make changes."].exists)
        XCTAssertTrue(app.staticTexts["Repositories"].exists)
        _ = try snapshot(app, named: "welcome-english")
    }

    @MainActor
    func testStagesAndCommitsThroughTheWorkingTree() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.write("file.txt", "staged from UI\n")
        let app = testApplication()
        launch(app, fixture: fixture)
        defer { app.terminate() }
        openWorkingTree(app)

        let stage = app.buttons["Всё в индекс"]
        XCTAssertTrue(stage.waitForExistence(timeout: 8))
        stage.click()
        let message = app.textViews["working.message"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        enter("UI commit", in: message, app: app)
        let commit = app.buttons["working.commit"].firstMatch
        waitUntilEnabled(commit)
        _ = try snapshot(app, named: "staged-commit")
        commit.click()
        XCTAssertTrue(app.staticTexts["Рабочее дерево чистое"].waitForExistence(timeout: 8))
        XCTAssertEqual(try fixture.git("log", "-1", "--format=%s"), "UI commit")
        XCTAssertEqual(try fixture.git("show", "HEAD:file.txt"), "staged from UI")
    }

    @MainActor
    func testExternalFileAndCommitRefreshWithoutLosingTheOpenWindow() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let app = testApplication()
        launch(app, fixture: fixture, storeLayout: true)
        defer { app.terminate() }
        openWorkingTree(app)

        let externalItem = workingFile("external.txt", in: app)
        XCTAssertFalse(externalItem.exists)
        try fixture.write("external.txt", "external\n")
        XCTAssertTrue(externalItem.waitForExistence(timeout: 8), "FSEvents should update the working tree in place.")
        try fixture.git("add", "external.txt")
        try fixture.git("commit", "-m", "External revision")
        XCTAssertTrue(app.staticTexts["Рабочее дерево чистое"].waitForExistence(timeout: 8))

        app.descendants(matching: .any).matching(identifier: "repository.page.history").firstMatch.click()
        let workspaceWindows = app.windows.containing(.textField, identifier: "history.search")
        let window = workspaceWindows.firstMatch
        let search = window.textFields["history.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(workspaceWindows.count, 1)
        let sidebarDivider = window.descendants(matching: .any).matching(identifier: "repository.sidebar.split").firstMatch
        let historyDivider = window.descendants(matching: .any).matching(identifier: "history.split").firstMatch
        let filesDivider = window.descendants(matching: .any).matching(identifier: "history.files.split").firstMatch
        for divider in [sidebarDivider, historyDivider, filesDivider] {
            XCTAssertTrue(divider.waitForExistence(timeout: 5))
        }

        let originalSidebarX = sidebarDivider.frame.midX
        drag(sidebarDivider, in: window, by: CGVector(dx: 55, dy: 0))
        let movedSidebarX = sidebarDivider.frame.midX
        XCTAssertGreaterThan(movedSidebarX - originalSidebarX, 30)

        let originalHistoryY = historyDivider.frame.midY
        drag(historyDivider, in: window, by: CGVector(dx: 0, dy: -60))
        let movedHistoryY = historyDivider.frame.midY
        XCTAssertGreaterThan(originalHistoryY - movedHistoryY, 35)

        let originalFilesX = filesDivider.frame.midX
        drag(filesDivider, in: window, by: CGVector(dx: 52, dy: 0))
        let movedFilesX = filesDivider.frame.midX
        XCTAssertGreaterThan(movedFilesX - originalFilesX, 28)
        let movedContentFrame = window.frame

        let layoutPath = fixture.scratch.appending(path: "layout.json")
        let bytes = try Data(contentsOf: layoutPath)
        let layout = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let fractions = try XCTUnwrap(layout["splitFractions"] as? [String: Double])
        XCTAssertGreaterThan(try XCTUnwrap(layout["sidebarWidth"] as? Double), 260)
        XCTAssertLessThan(try XCTUnwrap(fractions["history.details"]), 0.50)
        XCTAssertGreaterThan(try XCTUnwrap(fractions["history.files"]), 0.34)
        enter("External", in: search, app: app)
        XCTAssertEqual(search.value as? String, "External")
        let result = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "External revision")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 6))
        let light = try snapshot(app, named: "history-light")
        app.terminate()

        launch(app, fixture: fixture, appearance: "dark", storeLayout: true)
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertEqual(workspaceWindows.count, 1)
        XCTAssertEqual(search.value as? String, "External")
        XCTAssertTrue(result.waitForExistence(timeout: 6))
        for divider in [sidebarDivider, historyDivider, filesDivider] {
            XCTAssertTrue(divider.waitForExistence(timeout: 5))
        }
        XCTAssertEqual(sidebarDivider.frame.midX - window.frame.minX, movedSidebarX - movedContentFrame.minX, accuracy: 8)
        XCTAssertEqual(historyDivider.frame.midY - window.frame.minY, movedHistoryY - movedContentFrame.minY, accuracy: 8)
        XCTAssertEqual(filesDivider.frame.midX - window.frame.minX, movedFilesX - movedContentFrame.minX, accuracy: 8)
        let dark = try snapshot(app, named: "history-dark")
        XCTAssertGreaterThan(light - dark, 0.12, "The workspace should render in both appearances.")
    }

    @MainActor
    func testAddsAFileAndDirectoryToGitignore() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.write("temp [draft].txt", "ignore this\n")
        try fixture.write("output logs/event.txt", "ignore this too\n")
        let app = testApplication()
        launch(app, fixture: fixture)
        defer { app.terminate() }
        openWorkingTree(app)

        let ignore = app.buttons["working.ignore"]
        waitUntilEnabled(ignore)
        ignore.click()
        let path = app.textFields["ignore.path"]
        XCTAssertTrue(path.waitForExistence(timeout: 5))
        for entry in ["temp [draft].txt", "output logs"] {
            enter(entry, in: path, app: app)
            let add = app.buttons["ignore.add"]
            waitUntilEnabled(add)
            add.click()
            let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", ""), object: path)
            XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 5), .completed)
        }

        _ = try snapshot(app, named: "gitignore-rules")
        waitUntilEnabled(app.buttons["ignore.save"])
        app.buttons["ignore.save"].click()
        XCTAssertTrue(workingFile(".gitignore", in: app).waitForExistence(timeout: 8))
        let rules = try String(contentsOf: fixture.root.appending(path: ".gitignore"), encoding: .utf8)
        XCTAssertEqual(rules, "/temp\\ \\[draft\\].txt\n/output\\ logs/\n")
        XCTAssertEqual(try fixture.git("check-ignore", "--", "temp [draft].txt", "output logs/event.txt"),
                       "temp [draft].txt\noutput logs/event.txt")

        try fixture.write("session.trace", "local only\n")
        XCTAssertTrue(workingFile("session.trace", in: app).waitForExistence(timeout: 8))
        ignore.click()
        let pattern = app.textFields["ignore.pattern"]
        XCTAssertTrue(pattern.waitForExistence(timeout: 5))
        app.popUpButtons["ignore.destination"].click()
        app.menuItems["Локальный info/exclude"].click()
        enter("*.trace", in: pattern, app: app)
        app.buttons["ignore.addPattern"].click()
        let save = app.buttons["ignore.save"]
        waitUntilEnabled(save)
        save.click()
        let disappears = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                     object: workingFile("session.trace", in: app))
        XCTAssertEqual(XCTWaiter.wait(for: [disappears], timeout: 8), .completed)
        XCTAssertEqual(try fixture.git("check-ignore", "--", "session.trace"), "session.trace")
        XCTAssertEqual(try String(contentsOf: fixture.root.appending(path: ".gitignore"), encoding: .utf8), rules)
    }

    @MainActor
    func testResolvesAConflictAndContinuesRebase() throws {
        try resolveConflict(language: "ru")
    }

    @MainActor
    func testResolvesAConflictAndContinuesRebaseInEnglish() throws {
        try resolveConflict(language: "en")
    }

    @MainActor
    private func resolveConflict(language: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.git("switch", "-c", "topic")
        try fixture.write("file.txt", "topic\n")
        try fixture.git("commit", "-am", "Topic")
        try fixture.git("switch", "main")
        try fixture.write("file.txt", "upstream\n")
        try fixture.git("commit", "-am", "Upstream")
        try fixture.git("switch", "topic")
        try fixture.git("rebase", "main", exitCode: 1)

        let app = testApplication()
        launch(app, fixture: fixture, language: language)
        defer { app.terminate() }
        openWorkingTree(app)
        XCTAssertFalse(app.buttons["operation.continue"].isEnabled)
        app.buttons["working.resolve"].click()

        let incoming = app.buttons["conflict.take.3"]
        XCTAssertTrue(incoming.waitForExistence(timeout: 8))
        _ = try snapshot(app, named: "rebase-conflict-\(language)")
        XCTAssertTrue(app.staticTexts[language == "en" ? "Commit Being Replayed" : "Переносимый коммит"].exists, app.debugDescription)
        XCTAssertTrue(app.staticTexts[language == "en" ? "Current Rebase State" : "Текущее состояние rebase"].exists, app.debugDescription)
        incoming.click()
        let save = app.buttons["conflict.save"]
        waitUntilEnabled(save)
        save.click()
        let next = app.buttons["operation.continue"]
        waitUntilEnabled(next)
        next.click()
        XCTAssertTrue(app.staticTexts[language == "en" ? "Working Tree Clean" : "Рабочее дерево чистое"].waitForExistence(timeout: 8))
        XCTAssertEqual(try fixture.git("show", "HEAD:file.txt"), "topic")
    }

    @MainActor
    func testRepositoryLocalizationInRussian() throws {
        try verifyRepositoryLocalization(language: "ru")
    }

    @MainActor
    func testRepositoryLocalizationInEnglish() throws {
        try verifyRepositoryLocalization(language: "en")
    }

    @MainActor
    private func verifyRepositoryLocalization(language: String) throws {
        func localized(_ russian: String, _ english: String) -> String {
            language == "en" ? english : russian
        }

        func displayedText(_ element: XCUIElement) -> String {
            if let value = element.value as? String, !value.isEmpty { return value }
            return element.label
        }

        let fixture = try Fixture()
        defer { fixture.remove() }
        let app = testApplication()
        launch(app, fixture: fixture, language: language)
        defer { app.terminate() }

        let search = app.textFields["history.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertEqual(search.placeholderValue, localized("Поиск по истории", "Search History"))

        let repositoryMenu = app.menuBars.firstMatch.menuBarItems[localized("Репозиторий", "Repository")]
        XCTAssertTrue(repositoryMenu.exists)
        repositoryMenu.click()
        XCTAssertTrue(repositoryMenu.menuItems[localized("Обновить", "Refresh")].exists)
        app.typeKey(.escape, modifierFlags: [])

        app.descendants(matching: .any).matching(identifier: "repository.operations").firstMatch.click()
        let newBranch = app.menuItems[localized("Новая ветка…", "New Branch…")].firstMatch
        XCTAssertTrue(newBranch.waitForExistence(timeout: 5))
        newBranch.click()
        let promptTitle = app.staticTexts["prompt.title"].firstMatch
        XCTAssertTrue(promptTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(displayedText(promptTitle), localized("Создать и переключиться", "Create and Switch"))
        XCTAssertTrue(app.staticTexts[localized("Укажите имя ветки и исходную ревизию.",
                                                  "Enter a branch name and a starting revision.")].exists)
        XCTAssertEqual(displayedText(app.staticTexts["prompt.field.name"]), localized("Имя ветки", "Branch Name"))
        _ = try snapshot(app, named: "branch-dialog-\(language)")
        app.buttons[localized("Отмена", "Cancel")].firstMatch.click()

        openWorkingTree(app)
        XCTAssertTrue(app.staticTexts[localized("Рабочее дерево чистое", "Working Tree Clean")].exists)
        app.buttons["working.ignore"].click()
        XCTAssertTrue(app.staticTexts[localized("Добавить в .gitignore", "Add Ignore Rules")].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["ignore.pattern"].placeholderValue, localized("Произвольное правило", "Custom Pattern"))
        app.popUpButtons["ignore.destination"].click()
        XCTAssertTrue(app.menuItems[localized("Локальный info/exclude", "Local info/exclude")].exists)
        app.typeKey(.escape, modifierFlags: [])
        app.buttons[localized("Отмена", "Cancel")].firstMatch.click()

        func selectPage(_ suffix: String, title: String) {
            let page = app.descendants(matching: .any).matching(identifier: "repository.page." + suffix).firstMatch
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            XCTAssertEqual(displayedText(page), title)
            page.click()
        }

        selectPage("reflog", title: localized("Журнал ссылок", "Reflog"))
        XCTAssertEqual(app.textFields["reflog.filter"].placeholderValue,
                       localized("Фильтр по ссылке, хешу или операции", "Filter by Ref, Hash, or Operation"))
        selectPage("stashes", title: localized("Отложения", "Stashes"))
        XCTAssertTrue(app.staticTexts[localized("Нет отложений", "No Stashes")].exists)
        selectPage("references", title: localized("Ветки и теги", "Branches and Tags"))
        XCTAssertTrue(app.buttons[localized("Новый тег…", "New Tag…")].exists)
        selectPage("remotes", title: localized("Удалённые репозитории", "Remotes"))
        XCTAssertTrue(app.staticTexts[localized("Нет удалённых репозиториев", "No Remotes")].exists)
        selectPage("worktrees", title: localized("Рабочие деревья", "Worktrees"))
        XCTAssertTrue(app.buttons[localized("Добавить дерево…", "Add Worktree…")].exists)
        selectPage("submodules", title: localized("Подмодули", "Submodules"))
        XCTAssertTrue(app.staticTexts[localized("Нет подмодулей", "No Submodules")].exists)
        selectPage("statistics", title: localized("Статистика", "Statistics"))
        let report = localized("Заметки к релизу", "Release Notes")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR value == %@", report, report)).firstMatch.exists)
        selectPage("console", title: localized("Консоль Git", "Git Console"))

        let command = app.textFields["console.command"]
        enter("\"unterminated", in: command, app: app)
        app.buttons[localized("Выполнить", "Run")].click()
        XCTAssertTrue(app.staticTexts[localized("Синтаксис команды", "Command Syntax")].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[localized("Закройте кавычки или завершите экранирование.",
                                                  "Close the quote or finish the escape sequence.")].exists)
        app.buttons[localized("ОК", "OK")].firstMatch.click()

        app.typeKey(",", modifierFlags: .command)
        let settings = app.descendants(matching: .any).matching(identifier: "settings.language").firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[localized("Внешний вид", "Appearance")].exists)
    }

    @MainActor
    private func enter(_ text: String, in field: XCUIElement, app: XCUIApplication,
                       file: StaticString = #filePath, line: UInt = #line) {
        app.activate()
        field.click()
        // All fixture strings are ASCII. XCTest can silently drop them on a Cyrillic layout.
        let original = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        let ascii = TISCopyCurrentASCIICapableKeyboardInputSource().takeRetainedValue()
        let changed = !CFEqual(original, ascii) && TISSelectInputSource(ascii) == noErr
        defer {
            if changed, CFEqual(TISCopyCurrentKeyboardInputSource().takeRetainedValue(), ascii) {
                XCTAssertEqual(TISSelectInputSource(original), noErr, file: file, line: line)
            }
        }
        field.typeText(text)
        let entered = NSPredicate(format: "value == %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: entered, object: field)
        _ = XCTWaiter.wait(for: [expectation], timeout: 3)
        XCTAssertEqual(field.value as? String, text, file: file, line: line)
    }

    @MainActor
    private func testApplication() -> XCUIApplication {
        let product = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "GitClient.app")
        return XCUIApplication(url: product)
    }

    @MainActor
    private func launch(_ app: XCUIApplication, fixture: Fixture, openRepository: Bool = true,
                        appearance: String = "light", storeLayout: Bool = false, language: String = "ru") {
        continueAfterFailure = false
        if app.state != .notRunning { app.terminate() }
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ru)"]
        app.launchEnvironment["TMPDIR"] = fixture.scratch.path + "/"
        app.launchEnvironment["GITCLIENT_UI_TEST"] = "1"
        app.launchEnvironment["GITCLIENT_UI_APPEARANCE"] = appearance
        app.launchEnvironment["GITCLIENT_UI_LANGUAGE"] = language
        app.launchEnvironment["GITCLIENT_UI_GIT"] = fixture.gitExecutable.path
        app.launchEnvironment["GITCLIENT_UI_LAYOUT_FILE"] = storeLayout ? fixture.scratch.appending(path: "layout.json").path : nil
        if openRepository {
            app.launchEnvironment["GITCLIENT_UI_REPOSITORY"] = fixture.root.path
            app.launchArguments += ["--repository", fixture.root.path]
        } else {
            app.launchEnvironment.removeValue(forKey: "GITCLIENT_UI_REPOSITORY")
        }
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 12), app.debugDescription)
    }

    @MainActor
    private func drag(_ divider: XCUIElement, in window: XCUIElement, by offset: CGVector) {
        let frame = window.frame
        let dividerFrame = divider.frame
        let start = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let destination = window.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: dividerFrame.midX - frame.minX + offset.dx,
                     dy: dividerFrame.midY - frame.minY + offset.dy))
        start.click(forDuration: 0.12, thenDragTo: destination, withVelocity: .slow, thenHoldForDuration: 0.10)
    }

    @MainActor
    private func openWorkingTree(_ app: XCUIApplication) {
        XCTAssertTrue(app.textFields["history.search"].waitForExistence(timeout: 10))
        app.descendants(matching: .any).matching(identifier: "repository.page.working").firstMatch.click()
        XCTAssertTrue(app.buttons["working.ignore"].waitForExistence(timeout: 6))
    }

    @MainActor
    private func workingFile(_ path: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", path)).firstMatch
    }

    @MainActor
    private func waitUntilEnabled(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed, file: file, line: line)
    }

    @MainActor
    @discardableResult
    private func snapshot(_ app: XCUIApplication, named name: String) throws -> Double {
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists)
        let sheet = app.sheets.firstMatch
        let showsSheet = sheet.exists
        let screenshot = showsSheet ? sheet.screenshot() : window.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let png = screenshot.pngRepresentation
        if let directory = ProcessInfo.processInfo.environment["GITCLIENT_TEST_ARTIFACTS"] {
            try png.write(to: URL(filePath: directory).appending(path: name + ".png"), options: .atomic)
        }
        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertGreaterThanOrEqual(image.width, showsSheet ? 360 : 700)
        XCTAssertGreaterThanOrEqual(image.height, showsSheet ? 220 : 450)

        let grid = 32
        var rgba = [UInt8](repeating: 0, count: grid * grid * 4)
        return try rgba.withUnsafeMutableBytes { buffer in
            let bitmap = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: grid, height: grid, bitsPerComponent: 8,
                                                bytesPerRow: grid * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            bitmap.draw(image, in: CGRect(x: 0, y: 0, width: grid, height: grid))
            let luminance = stride(from: 0, to: buffer.count, by: 4).map { offset in
                (0.2126 * Double(buffer[offset]) + 0.7152 * Double(buffer[offset + 1]) +
                 0.0722 * Double(buffer[offset + 2])) / 255
            }
            let mean = luminance.reduce(0, +) / Double(luminance.count)
            let variance = luminance.reduce(0) { $0 + pow($1 - mean, 2) } / Double(luminance.count)
            XCTAssertGreaterThan(variance.squareRoot(), 0.025, "The screenshot must contain rendered content.")
            return mean
        }
    }
}
