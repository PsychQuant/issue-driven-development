import Foundation
import IDDText
import Testing

@testable import IDDSystem

private func shell(
    _ script: Str, _ arguments: Str..., in directory: Str? = nil, input: [UInt8]? = nil, limit: Double? = 60
) throws -> Command.Result {
    try Command(["/bin/sh", "-c", script, "sh"] + arguments, in: directory, input: input, limit: limit).run()
}

// One after the other: programs that are started at the same time by several threads can keep each other's pipes open.
@Suite("Another program is run as subprocess.run does", .serialized)
struct CommandTests {
    @Test("Its exit code, or the negative number of its signal", arguments: [("exit 7", 7), ("kill -9 $$", -9), (":", 0)])
    func code(script: String, code: Int32) throws {
        #expect(try shell(Str(script)).code == code)
    }

    // spec-example: swift-executable / more output than a pipe holds
    @Test("Both outputs and the input can be larger than a pipe")
    func fullPipes() throws {
        let megabyte = [UInt8](repeating: 0x61, count: 1 << 20)
        let both = "cat; head -c 1048576 /dev/zero >&2; head -c 1048576 /dev/zero"
        let result = try shell(Str(both), input: megabyte)
        #expect(result.code == 0)
        #expect(result.output.count == 2 << 20)
        #expect(result.output.starts(with: megabyte))
        #expect(result.errors.count == 1 << 20)
    }

    @Test("A program that does not read its input is no error")
    func unreadInput() throws {
        signal(SIGPIPE, SIG_IGN)  // as `Program.prepare` does
        #expect(try shell("exit 3", input: [UInt8](repeating: 0x61, count: 1 << 20)).code == 3)
    }

    @Test("Bytes that are no UTF-8 come back as they are, and an argument can hold them")
    func bytes() throws {
        #expect(try shell(#"printf '%s' "$1""#, "a\u{E9}" + Str(fileSystem: [0xFF, 0x0A])).output == [0x61, 0xC3, 0xA9, 0xFF, 0x0A])
    }

    // spec-example: swift-executable / the stdin of a program that is started
    @Test("Without an input the program reads an empty stdin")
    func emptyInput() throws {
        // The stdin of the tests can be empty itself, so they get one with a text for as long as this takes.
        let folder = try Folder()
        try Files.write(folder.path("text"), Array("text\n".utf8))
        let own = dup(STDIN_FILENO)
        let text = open(folder.path("text").description, O_RDONLY)
        defer {
            if own >= 0 { dup2(own, STDIN_FILENO) } else { close(STDIN_FILENO) }
            close(own)
            close(text)
        }
        try #require(dup2(text, STDIN_FILENO) == STDIN_FILENO)
        #expect(try shell("cat && echo end").output == Array("end\n".utf8))
    }

    #if canImport(Darwin)
    @Test("The time that the computer sleeps does not count for the limit")
    func clock() {
        #expect(abs(Clock.now() - Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9) < 5)
    }
    #endif

    @Test("The program gets the environment and the directory that are asked for")
    func surroundings() throws {
        var environment = Environment.current
        environment["IDD_TEST_VALUE"] = "é x"
        let result = try Command(["/bin/sh", "-c", #"printf '%s|' "$IDD_TEST_VALUE"; pwd"#], in: "/", environment: environment).run()
        #expect(result.output == Array("é x|/\n".utf8))
    }

    // spec-example: swift-executable / the end at the limit
    @Test("At the limit it ends, and what it started ends with it")
    func limit() throws {
        let folder = try Folder()
        let started = ContinuousClock.now
        let script: Str = #"(echo $$ > "$1"; exec sleep 300) & sh -c 'echo $$ > "$1"; sleep 300' sh "$2"; wait"#
        let error = #expect(throws: TimeoutFailure.self) {
            try shell(script, folder.path("first"), folder.path("second"), limit: 2)
        }
        #expect(ContinuousClock.now - started < .seconds(60))
        #expect(error?.message.hasSuffix("timed out after 2 seconds") == true)
        let process = try #require(pid_t(Str(utf8: Files.read(folder.path("second"))).strip().description))
        var isOver = false
        for _ in 0..<500 where !isOver {
            isOver = Self.hasEnded(process)
            if !isOver { usleep(20_000) }
        }
        #expect(isOver)
    }

    /// Is it out of the table of processes, or in it as a zombie? A process that ended stays there until its new parent
    /// asks for it. That is process 1, and in a container it can be a program that never does.
    private static func hasEnded(_ process: pid_t) -> Bool {
        if kill(process, 0) != 0 { return true }
        // `<number> (<name>) <state> …`; macOS has no such file, and its process 1 asks at once.
        guard let text = try? Str(replacing: Files.read("/proc/\(process)/stat")) else { return false }
        return text.splitAtSpace(most: 3)[2] == "Z"
    }

    @Test("A process that keeps the output open does not hold the caller past the limit")
    func heldOutput() {
        #expect(throws: TimeoutFailure.self) { try shell("sleep 30 & exit 0", limit: 0.5) }
    }

    @Test("What cannot be started is the error of Python")
    func notStarted() throws {
        let folder = try Folder()
        try Files.write(folder.path("plain"), [])
        func failure(_ command: Command) -> SystemFailure? { #expect(throws: SystemFailure.self) { try command.run() } }
        #expect(failure(Command(["idd-no-such-program"]))?.typeName == "FileNotFoundError")
        #expect(failure(Command([folder.path("plain")]))?.typeName == "PermissionError")
        #expect(failure(Command(["/bin/sh"], in: folder.path("none")))?.message == "[Errno 2] No such file or directory: \(folder.path("none").repr)")
        #expect(failure(Command(["/bin/sh"], in: folder.path("plain")))?.typeName == "NotADirectoryError")
        #expect(failure(Command(["/bin/sh"], in: ""))?.message == "[Errno 2] No such file or directory: ''")
    }
}
