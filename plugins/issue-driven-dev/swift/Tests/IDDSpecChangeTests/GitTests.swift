import IDDSystem
import IDDText
import Testing

@testable import IDDSpecChange

// The rows of scripts/tests/spec-change that make the limit of git smaller, which another process cannot do. The alias
// is a git command that does not end.
@Suite("A git command that does not end")
struct GitTests {
    private static let endless: [Str] = ["-c", "alias.hang=!sleep 300", "hang"]

    @Test("In the main repository it is an error that says so")
    func inMainRepository() {
        let error = #expect(throws: Fail.self) { try Git.run("/", Self.endless, limit: 0.3) }
        #expect(error?.message.contains("did not end within 0.3 seconds") == true)
    }

    @Test("In a submodule it is one that could not be searched")
    func inSubmodule() throws {
        #expect(try Submodules.git("/", Self.endless, limit: 0.3).code == 128)
    }

    @Test("The version that a submodule needs", arguments: [
        ("git version 2.45.0\n", true), ("git version 2.44.9\n", false), ("git version 2.50.1 (Apple Git-155)\n", true),
        ("git version 3.0\n", true), ("git\n", false), ("", false),
    ])
    func version(output: String, isEnough: Bool) {
        #expect(Submodules.isNewEnough(Array(output.utf8)) == isEnough)
    }
}
