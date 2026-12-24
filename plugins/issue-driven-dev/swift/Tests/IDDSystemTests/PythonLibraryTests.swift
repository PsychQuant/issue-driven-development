import Foundation
import IDDSystem
import IDDText
import Testing

/// One question and the answer of Python's own library, from Tests/fixtures/make_python_library.py
struct LibraryRow: Decodable, CustomTestStringConvertible {
    let operation: String
    let arguments: [[UInt32]]
    let answer: Answer

    var testDescription: String { "\(operation) \(arguments.map { Str(units: $0).repr })" }

    enum Answer: Decodable, Equatable {
        case text([UInt32])
        case texts([[UInt32]])
        case error(type: [UInt32], message: [UInt32])

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let error = try? container.decode([String: [[UInt32]]].self) {
                self = .error(type: error["error"]![0], message: error["error"]![1])
            } else if let text = try? container.decode([UInt32].self) {
                self = .text(text)
            } else {
                self = .texts(try container.decode([[UInt32]].self))
            }
        }

        static func some(_ text: Str) -> Answer { .text(text.units) }
        static func some(_ texts: [Str]) -> Answer { texts.isEmpty ? .text([]) : .texts(texts.map(\.units)) }
    }

    static let all: [LibraryRow] = {
        let package = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let file = package.appending(path: "fixtures/python-library.json")
        return try! JSONDecoder().decode([LibraryRow].self, from: Data(contentsOf: file))
    }()

    func ours() throws -> Answer {
        let text = Str(units: arguments.first ?? [])
        let second = Str(units: arguments.last ?? [])
        let bytes = text.units.map { UInt8(truncatingIfNeeded: $0) }
        do {
            switch operation {
            case "splitlines": return .some(text.splitLines())
            case "splitspace": return .some(text.splitAtSpace())
            case "splitspace2": return .some(text.splitAtSpace(most: 2))
            case "split": return .some(text.split(second))
            case "strip": return .some(text.strip())
            case "lstrip": return .some(text.stripStart())
            case "rstrip": return .some(text.stripEnd())
            case "lower": return .some(text.lower())
            case "upper": return .some(text.upper())
            case "repr": return .some(text.repr)
            case "quote": return .some(text.quotedForShell)
            case "dumps": return .some(JSONValue.string(text).written())
            case "dumps-plain": return .some(JSONValue.string(text).written(ascii: false))
            case "loads": return .some(try JSONReader.read(text).written())
            case "normpath": return .some(Paths.normal(text))
            case "dirname": return .some(Paths.directory(text))
            case "basename": return .some(Paths.name(text))
            case "join": return .some(Paths.join(text, second))
            case "relpath": return .some(try Paths.relative(text, to: second))
            case "decode": return .some(try Str(utf8: bytes))
            case "decode-replace": return .some(Str(replacing: bytes))
            case "decode-escape": return .some(Str(fileSystem: bytes))
            default: throw CocoaError(.coderInvalidValue)
            }
        } catch let failure as any PythonError {
            return .error(type: failure.typeName.units, message: failure.message.units)
        }
    }
}

@Suite("Text, JSON and paths are those of Python")
struct PythonLibraryTests {
    // spec-example: swift-executable / text, JSON and paths as in Python
    @Test("A row of python-library.json", arguments: LibraryRow.all)
    func row(_ row: LibraryRow) throws {
        #expect(try row.ours() == row.answer)
    }

    @Test("The table was read")
    func tableIsThere() { #expect(LibraryRow.all.count > 300) }

    @Test("A key that comes twice keeps its place and takes the last value; a new key goes to the end")
    func keys() {
        var object: JSONObject = ["b": "1", "a": "2"]
        object.add("b", "3")
        object.add("c", ["x", true])
        #expect(JSONValue.object(object).written() == #"{"b": "3", "a": "2", "c": ["x", true]}"#)
    }

    // The program reads on its main thread, whose stack is larger than that of the thread of a test.
    @Test("JSON that is too deep is an error, not the end of the program")
    func depth() async {
        let typeName: Str? = await withCheckedContinuation { continuation in
            let thread = Thread {
                do {
                    _ = try JSONReader.read(Str(units: Array(repeating: 0x5B, count: 100_000)))
                    continuation.resume(returning: nil)
                } catch {
                    continuation.resume(returning: (error as? any PythonError)?.typeName)
                }
            }
            thread.stackSize = 64 << 20
            thread.start()
        }
        #expect(typeName == "RecursionError")
    }
}
