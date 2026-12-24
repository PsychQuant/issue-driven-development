import Foundation
import IDDText
import Testing

@testable import IDDSystem

/// A folder that is removed with its last user
final class Folder: Sendable {
    let root: Str

    init() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "idd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        root = try Paths.real(Str(url.path(percentEncoded: false)))
    }

    deinit { try? FileManager.default.removeItem(atPath: root.description) }

    func path(_ name: Str) -> Str { Paths.join(root, name) }
}

@Suite("Files are read and replaced")
struct FilesTests {
    let folder: Folder
    init() throws { folder = try Folder() }

    // spec-example: swift-executable / a file is replaced in one step
    @Test("A replaced file has the new bytes and the permissions, and nothing else is left")
    func replace() throws {
        let file = folder.path("a b.yaml")
        try Files.write(file, Array("old".utf8))
        try Files.replace(file, with: [0xFF, 0x0A], permissions: 0o640, prefix: ".tmp-")
        #expect(try Files.read(file) == [0xFF, 0x0A])
        #expect(try Files.status(file).permissions == 0o640)
        #expect(try Files.list(folder.root) == ["a b.yaml"])
    }

    @Test("When a file cannot be replaced, the temporary one is removed")
    func replaceFails() throws {
        let place = folder.path("folder")
        try FileManager.default.createDirectory(atPath: place.description + "/inside", withIntermediateDirectories: true)
        #expect(throws: SystemFailure.self) { try Files.replace(place, with: [0x61], permissions: 0o600, prefix: ".tmp-") }
        #expect(try Files.list(folder.root) == ["folder"])
    }

    @Test("Text is read with the line ends of Python")
    func lineEnds() throws {
        let file = folder.path("text")
        try Files.write(file, Array("a\r\nb\rc\n\r".utf8))
        #expect(try Files.readText(file) == "a\nb\nc\n\n")
        try Files.write(file, [0x61, 0xFF])
        #expect(try Files.readTextReplacing(file) == "a\u{FFFD}")
        #expect(throws: DecodeFailure.self) { try Files.readText(file) }
    }

    @Test("What is at a path", arguments: [("file", FileStatus.Kind.file), ("link", .link), (".", .directory)])
    func status(name: String, kind: FileStatus.Kind) throws {
        try Files.write(folder.path("file"), [])
        try FileManager.default.createSymbolicLink(atPath: folder.path("link").description, withDestinationPath: "none")
        #expect(try Files.status(folder.path(Str(name)), followLinks: false).kind == kind)
        #expect(!Files.isFile(folder.path("link")))
        #expect(Files.isThere(folder.path("link")))
        #expect(throws: SystemFailure(ENOENT, folder.path("link"))) { try Files.status(folder.path("link")) }
    }

    @Test("A path without its links")
    func real() throws {
        try FileManager.default.createDirectory(atPath: folder.path("deep/er").description, withIntermediateDirectories: true)
        for (name, target) in [("link", "deep/er"), ("round", "round"), ("up", "deep/../deep")] {
            try FileManager.default.createSymbolicLink(atPath: folder.path(Str(name)).description, withDestinationPath: target)
        }
        #expect(try Paths.real(folder.path("link/../x")) == folder.path("deep/x"))
        #expect(try Paths.real(folder.path("up/er/none/y")) == folder.path("deep/er/none/y"))
        #expect(try Paths.real(folder.path("round")) == folder.path("round"))
    }
}

@Suite("The comments that count")
struct CommentAuthorTests {
    private static func comment(_ association: Str, _ login: Str) -> JSONObject {
        ["author_association": .string(association), "user": .object(["login": .string(login)])]
    }

    @Test("Writers count, and the operator only when the rule asks for it", arguments: [
        ("OWNER", "x", true, true), ("MEMBER", "x", true, true), ("COLLABORATOR", "x", true, true), ("NONE", "x", false, false),
        ("CONTRIBUTOR", "Me", false, true), ("NONE", "", false, false), ("owner", "x", false, false),
    ])
    func counts(association: String, login: String, writers: Bool, orOperator: Bool) throws {
        let comment = Self.comment(Str(association), Str(login))
        var rule = CommentAuthorRule()
        #expect(try rule.counts(comment) == writers)
        var withOperator = CommentAuthorRule { "me" }
        #expect(try withOperator.counts(comment) == orOperator)
    }

    @Test("GitHub is asked once, and only when the answer matters")
    func asksOnce() throws {
        nonisolated(unsafe) var asked = 0
        var rule = CommentAuthorRule { asked += 1; return "me" }
        #expect(try rule.counts(Self.comment("OWNER", "x")))
        #expect(asked == 0)
        for _ in 0..<2 { #expect(try rule.counts(Self.comment("NONE", "me"))) }
        #expect(asked == 1)
    }
}
