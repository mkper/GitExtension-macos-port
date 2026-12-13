import GitCore
import Testing

@Suite struct DiffPatchTests {
    private static let fileHeaders = [
        "diff --git a/file.txt b/file.txt",
        "--- a/file.txt",
        "+++ b/file.txt"
    ]

    private static let changes = patch([
        "@@ -10,4 +10,4 @@",
        " above",
        "-old one",
        "+new one",
        "-old two",
        "+new two",
        " below"
    ])

    @Test func isolatesSelectedReplacement() {
        let diff = DiffPatch(Self.changes)

        #expect(diff.canSelectLines)
        #expect(diff.selection(hunk: 0, lines: [1, 2], reverse: false) == Self.patch([
            "@@ -10,4 +10,4 @@",
            " above",
            "-old one",
            "+new one",
            " old two",
            " below"
        ]))
    }

    @Test func reversesOnlySelectedLinesWhenUnstaging() {
        let diff = DiffPatch(Self.changes)

        #expect(diff.selection(hunk: 0, lines: [1, 2], reverse: true) == Self.patch([
            "@@ -10,4 +10,4 @@",
            " above",
            "+old one",
            "-new one",
            " new two",
            " below"
        ]))
    }

    @Test func maintainsOffsetsForAZeroLengthRange() {
        let diff = DiffPatch(Self.patch(["@@ -3,0 +4 @@ section", "+added line"]))

        #expect(diff.selection(hunk: 0, lines: nil, reverse: false) ==
                Self.patch(["@@ -3,0 +4,1 @@", "+added line"]))
        #expect(diff.selection(hunk: 0, lines: nil, reverse: true) ==
                Self.patch(["@@ -4,1 +3,0 @@", "-added line"]))
    }

    @Test func keepsNoNewlineMetadataForSelectedLines() {
        let marker = "\\ No newline at end of file"
        let diff = DiffPatch(Self.patch(["@@ -1 +1 @@", "-old", marker, "+new", marker]))

        #expect(diff.selection(hunk: 0, lines: [0], reverse: false) ==
                Self.patch(["@@ -1,1 +0,0 @@", "-old", marker]))
    }

    @Test func extractsOnlyRequestedHunk() {
        let diff = DiffPatch(Self.patch(["@@ -1 +1 @@", "-first", "+changed first",
                                       "@@ -20 +20 @@", "-last", "+changed last"]))

        #expect(diff.hunks.map(\.id) == [0, 1])
        #expect(diff.selection(hunk: 1, lines: nil, reverse: false) ==
                Self.patch(["@@ -20,1 +20,1 @@", "-last", "+changed last"]))
    }

    @Test func rejectsMissingHunkAndContextOnlySelection() {
        let diff = DiffPatch(Self.changes)

        #expect(diff.selection(hunk: 1, lines: nil, reverse: false) == nil)
        #expect(diff.selection(hunk: 0, lines: [], reverse: false) == nil)
        #expect(diff.selection(hunk: 0, lines: [0, 5], reverse: false) == nil)
    }

    @Test(arguments: ["new file mode 100644", "deleted file mode 100644",
                      "rename from old.txt", "copy from old.txt", "old mode 100755"])
    func disablesLineSelectionWhenThePatchChangesFileMetadata(_ metadata: String) {
        let lines = [Self.fileHeaders[0], metadata] + Self.fileHeaders[1...] + ["@@ -1 +1 @@", "-old", "+new"]
        let diff = DiffPatch(lines.joined(separator: "\n") + "\n")

        #expect(!diff.canSelectLines)
        #expect(diff.selection(hunk: 0, lines: nil, reverse: false) == nil)
    }

    @Test func disablesLineSelectionForSeveralFiles() {
        let second = "diff --git a/other.txt b/other.txt\n--- a/other.txt\n+++ b/other.txt\n@@ -1 +1 @@\n-old\n+new\n"
        let diff = DiffPatch(Self.changes + second)

        #expect(!diff.canSelectLines)
        #expect(diff.selection(hunk: 0, lines: nil, reverse: false) == nil)
    }

    private static func patch(_ body: [String]) -> String {
        (fileHeaders + body).joined(separator: "\n") + "\n"
    }
}
