import Testing
@testable import GitCore

@Test func conflictBlocksPreserveContextAndLineEndings() throws {
    let left = "  leading spaces\r\n"
    let right = "last line without newline"
    let first = "<<<<<<<<< HEAD\r\ncurrent\r\n||||||||| base\r\nbase\r\n=========\r\nincoming\r\n>>>>>>>>> topic\r\n"
    let second = "<<<<<<<<< HEAD\r\n=========\r\nadded\r\n>>>>>>>>> topic\r\n"
    let original = left + first + "\r\n" + second + right
    let document = ConflictDocument(text: original, markerSize: 9)
    #expect(!document.hasMalformedMarkers)
    #expect(document.blocks.map(\.line) == [2, 10])
    #expect(document.blocks.first?.ancestor == "base\r\n")
    #expect(document.blocks.last?.current == "")
    #expect(document.render([:]) == original)
    #expect(document.render([0: .incomingThenCurrent, 1: .custom("手動")]) ==
            left + "incoming\r\ncurrent\r\n\r\n手動\r\n" + right)
    #expect(document.render([0: .ancestor, 1: .current]) == left + "base\r\n\r\n" + right)
}

@Test func incompleteMarkersFallBackToManualEditing() {
    let original = "before\n<<<<<<< HEAD\ncurrent\n=======\nincoming\n"
    let document = ConflictDocument(text: original)
    #expect(document.hasMalformedMarkers)
    #expect(document.blocks.isEmpty)
    #expect(document.render([:]) == original)
    #expect(ConflictDocument.containsMarkers(in: original, markerSize: 7))
    #expect(!ConflictDocument.containsMarkers(in: "A heading\n=======\n", markerSize: 7))
}

@Test func acceptsMarkersFromBeforeAttributeChange() {
    let text = "<<<<<<<<< HEAD\ncurrent\n=========\nincoming\n>>>>>>>>> topic\n"
    let document = ConflictDocument(text: text, markerSize: 7)
    #expect(document.blocks.count == 1)
    #expect(document.render([0: .incoming]) == "incoming\n")
    #expect(ConflictDocument.containsMarkers(in: text, markerSize: 7))
    let malformed = text.replacingOccurrences(of: ">>>>>>>>>", with: ">>>>>>>")
    #expect(ConflictDocument(text: malformed).hasMalformedMarkers)
}

@Test func keepsUnresolvedBlocksUntilEachHasAResolution() {
    let first = "<<<<<<< HEAD\na\n=======\nb\n>>>>>>> topic\n"
    let second = "<<<<<<< HEAD\nc\n=======\nd\n>>>>>>> topic\n"
    let document = ConflictDocument(text: first + "context\n" + second)

    #expect(document.render([0: .currentThenIncoming]) == "a\nb\ncontext\n" + second)
    #expect(document.render([0: .currentThenIncoming, 1: .custom("")]) == "a\nb\ncontext\n")
}

@Test func keepsOriginalBlockIfAncestorIsUnavailable() throws {
    let original = "<<<<<<< HEAD\ncurrent\n=======\nincoming\n>>>>>>> topic\n"
    let document = ConflictDocument(text: original)
    let block = try #require(document.blocks.first)

    #expect(block.ancestor == nil)
    #expect(document.render([block.id: .ancestor]) == original)
    #expect(document.render([block.id: .current]) == "current\n")
    #expect(document.render([block.id: .incoming]) == "incoming\n")
}
