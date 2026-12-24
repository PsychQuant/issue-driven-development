import IDDText

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

/// An error that a Python program would name in a message: the name of its class, and `str(error)`.
public protocol PythonError: Error {
    var typeName: Str { get }
    var message: Str { get }
}

extension DecodeFailure: PythonError { public var typeName: Str { "UnicodeDecodeError" } }
extension EncodeFailure: PythonError { public var typeName: Str { "UnicodeEncodeError" } }

/// `ValueError`
public struct ValueFailure: PythonError, Equatable {
    public let message: Str
    public init(_ message: Str) { self.message = message }
    public var typeName: Str { "ValueError" }
}

/// `subprocess.TimeoutExpired`
public struct TimeoutFailure: PythonError, Equatable {
    public let command: [Str]
    public let seconds: Double
    public var typeName: Str { "TimeoutExpired" }
    public var message: Str { "Command '\(command.repr)' timed out after \(Self.shown(seconds)) seconds" }

    /// The limit as it is written in a message: 600, and 0.3 in a test.
    public static func shown(_ seconds: Double) -> Str {
        seconds == seconds.rounded() ? "\(Int(seconds))" : Str(String(seconds))
    }
}

/// `OSError`
public struct SystemFailure: PythonError, Equatable {
    public let number: Int32
    public let path: Str?

    public init(_ number: Int32, _ path: Str? = nil) { (self.number, self.path) = (number, path) }

    /// `error.strerror`
    public var reason: Str {
        #if canImport(Musl)
        // The executable for Linux has its own C library, with other words for these than the one Python uses there.
        switch number {
        case ELOOP: return "Too many levels of symbolic links"
        case ENAMETOOLONG: return "File name too long"
        case EIO: return "Input/output error"
        case EMFILE: return "Too many open files"
        case EROFS: return "Read-only file system"
        default: break
        }
        #endif
        return Str(String(cString: strerror(number)))
    }

    /// `str(error)`
    public var message: Str { path.map { "[Errno \(number)] \(reason): \($0.repr)" } ?? "[Errno \(number)] \(reason)" }

    public var typeName: Str {
        switch number {
        case ENOENT: "FileNotFoundError"
        case EACCES, EPERM: "PermissionError"
        case EEXIST: "FileExistsError"
        case EISDIR: "IsADirectoryError"
        case ENOTDIR: "NotADirectoryError"
        case EPIPE: "BrokenPipeError"
        case EINTR: "InterruptedError"
        case ETIMEDOUT: "TimeoutError"
        default: "OSError"
        }
    }
}

extension Str {
    /// The bytes for a call of the system, with the NUL behind them.
    func systemBytes() throws -> [CChar] {
        let bytes = try fileSystemBytes()
        if bytes.contains(0) { throw ValueFailure("embedded null byte") }
        return bytes.map { CChar(bitPattern: $0) } + [0]
    }
}

/// Runs a call of the system again while a signal interrupts it. The caller reads `errno` right after.
func uninterrupted<Result: SignedInteger>(_ call: () -> Result) -> Result {
    while true {
        let result = call()
        if result != -1 || errno != EINTR { return result }
    }
}
