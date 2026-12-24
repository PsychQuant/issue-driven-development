import IDDText
import Testing

@testable import IDDSpecChange

// The rows of scripts/tests/spec-change-grep-records, which cannot load this program as a module.
@Suite("The records of git grep -z")
struct MarkerSearchTests {
    @Test("Each shape of output", arguments: [
        ("two records", "r:a.sh\0one\nr:b.sh\0two\n", ["r:a.sh|one", "r:b.sh|two"]),
        ("newline in a name", "r:a\nb.sh\0one\n", ["r:a\nb.sh|one"]),
        ("NUL in a line", "r:a.sh\0x\0y\n", ["r:a.sh|x\0y"]),
        ("no newline at the end", "r:a.sh\0one", ["r:a.sh|one"]),
        ("empty output", "", []),
        ("an empty line", "r:a.sh\0\nr:b.sh\0two\n", ["r:a.sh|", "r:b.sh|two"]),
    ])
    func records(name: String, output: String, expected: [String]) {
        #expect(MarkerSearch.records(Str(output)).map { $0.name + "|" + $0.line } == expected.map { Str($0) })
    }
}
