import IDDText

// `environ` is a variable of C, which Swift 6 does not let a program read otherwise. It is read once, at the start.
#if canImport(Darwin)
@preconcurrency import Darwin
#elseif canImport(Musl)
@preconcurrency import Musl
#else
@preconcurrency import Glibc
#endif

/// The environment of a process: `os.environ`.
public struct Environment: Sendable {
    public private(set) var values: [Str: Str]

    /// The environment this program was started with.
    public static let current = Environment(values: read())

    public subscript(_ name: Str) -> Str? {
        get { values[name] }
        set { values[name] = newValue }
    }

    private static func read() -> [Str: Str] {
        var found: [Str: Str] = [:]
        guard var entry = environ as UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>? else { return found }
        while let text = entry.pointee {
            let (name, equals, value) = Str(fileSystem: UnsafeRawBufferPointer(start: text, count: strlen(text))).partition("=")
            if !equals.isEmpty, found[name] == nil { found[name] = value }
            entry += 1
        }
        return found
    }
}

/// Nobody reads what the program prints, or it cannot be written. A caller must not take it for the error of a file it
/// was reading, so it is no `PythonError`.
public struct OutputFailure: Error {}

/// What a program does with its caller: `sys.argv`, `print` and the start of the process.
public enum Program {
    /// The arguments behind the name of the program. `CommandLine.arguments` puts U+FFFD where one is not UTF-8.
    public static func arguments() -> [Str] {
        (1..<max(1, Int(CommandLine.argc))).compactMap { index in
            CommandLine.unsafeArgv[index].map { Str(fileSystem: UnsafeRawBufferPointer(start: $0, count: strlen($0))) }
        }
    }

    /// Call this once, before anything else.
    public static func prepare() {
        // A file that is opened gets the lowest number that is free. If the caller closed one of the first three, a pipe
        // or a file would take its place. Nothing can be written to this one, so `print` still fails.
        while true {
            let file = open("/dev/null", O_RDONLY | O_CLOEXEC)
            if file > STDERR_FILENO { close(file) }
            if file < 0 || file > STDERR_FILENO { break }
        }
        Interrupts.prepare()
        // A write to a pipe without a reader is an error to handle, as in Python, and not the end of the process.
        signal(SIGPIPE, SIG_IGN)
        #if !canImport(Darwin)
        // Python closes the files of its caller in the programs it starts. On macOS the start of a process does it.
        for file in 3..<Int32(min(4096, max(256, sysconf(Int32(_SC_OPEN_MAX))))) {
            let flags = fcntl(file, F_GETFD)
            if flags >= 0 { _ = fcntl(file, F_SETFD, flags | FD_CLOEXEC) }
        }
        #endif
    }

    /// `print(text)`. Throws `EncodeFailure` where Python does: for a lone surrogate, unless the locale is one in which
    /// Python writes the bytes that `os.fsdecode` escaped as they were.
    public static func print(_ text: Str) throws {
        let line = text + "\n"
        let bytes = writesEscapedBytes() ? try line.fileSystemBytes() : try line.utf8()
        do {
            try Files.writeAll(STDOUT_FILENO, bytes)
        } catch {
            throw OutputFailure()
        }
    }

    /// `print(text, file=sys.stderr)`
    public static func printError(_ text: Str) {
        try? Files.writeAll(STDERR_FILENO, (text + "\n").utf8WithBackslashes())
    }

    private static func writesEscapedBytes() -> Bool {
        let names: [Str] = ["LC_ALL", "LC_CTYPE", "LANG"]
        let locale = names.lazy.compactMap { Environment.current[$0] }.first { !$0.isEmpty } ?? "C"
        return ["C", "POSIX", "C.UTF-8", "C.utf8", "UTF-8"].contains(locale)
    }
}
