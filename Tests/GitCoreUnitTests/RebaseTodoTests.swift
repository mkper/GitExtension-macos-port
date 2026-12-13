import GitCore
import Testing

@Test func validatesMergeTodoLabelsAndResets() throws {
    try RebaseTodo.validate(["label onto", "reset [new root]", "pick abcdef12 Root",
                             "label topic", "reset onto", "merge -C aabb1122 topic # Join"])
    #expect(throws: GitError.self) { try RebaseTodo.validate(["reset later", "label later"]) }
    #expect(throws: GitError.self) { try RebaseTodo.validate(["label topic", "merge topic missing"]) }
    #expect(throws: GitError.self) { try RebaseTodo.validate(["label topic", "label topic"]) }
    #expect(throws: GitError.self) { try RebaseTodo.validate(["merge -C invalid topic"]) }
    #expect(throws: GitError.self) { try RebaseTodo.validate(["exec git status"]) }
}
