#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

/// A SIGINT came while a program was run. It never leaves the outermost `Interrupts.hold`.
struct Interrupted: Error {}

// What the handler of the signal reads. A program has one thread, and only `prepare` and `hold` write it.
nonisolated(unsafe) private var pipeOfInterrupts: (read: Int32, write: Int32) = (-1, -1)
nonisolated(unsafe) private var holds: Int32 = 0

/// Ctrl-C, for work that must not be left half done: Python raises `KeyboardInterrupt`, which runs every `finally`, and
/// then ends by the signal. Outside of `hold` a SIGINT ends the program at once, which is the same where no `finally` is.
public enum Interrupts {
    /// Called by `Program.prepare`. Without it `hold` only runs its body.
    static func prepare() {
        var old = sigaction()
        guard sigaction(SIGINT, nil, &old) == 0, isDefault(old) else { return }  // ignored by the caller: Python too
        var ends: [Int32] = [-1, -1]
        guard pipe(&ends) == 0 else { return }
        for end in ends {
            _ = fcntl(end, F_SETFD, FD_CLOEXEC)
            _ = fcntl(end, F_SETFL, O_NONBLOCK)
        }
        pipeOfInterrupts = (ends[0], ends[1])
        signal(SIGINT) { _ in
            if holds == 0 {
                signal(SIGINT, SIG_DFL)
                raise(SIGINT)  // it comes when this handler returns
            } else {
                let number = errno
                var sign: UInt8 = 0
                _ = write(pipeOfInterrupts.write, &sign, 1)
                errno = number
            }
        }
    }

    /// Runs the body to its end even if a SIGINT comes, and then ends the program by it. A command that runs in the body
    /// is ended and throws, so what the body has to put back belongs behind a `Result`.
    public static func hold<Value>(_ body: () throws -> Value) rethrows -> Value {
        guard pipeOfInterrupts.read >= 0 else { return try body() }
        holds += 1
        defer {
            // A signal that comes between the two lines ends the program in the handler.
            holds -= 1
            if holds == 0 && isPending {
                signal(SIGINT, SIG_DFL)
                raise(SIGINT)
            }
        }
        return try body()
    }

    /// It can be read once a SIGINT came; -1 when nobody holds them.
    static var sign: Int32 { pipeOfInterrupts.read }

    static var isPending: Bool {
        var files = [pollfd(fd: sign, events: Int16(POLLIN), revents: 0)]
        return sign >= 0 && uninterrupted { Int(poll(&files, 1, 0)) } > 0
    }

    private static func isDefault(_ action: sigaction) -> Bool {
        #if canImport(Darwin)
        let handler = action.__sigaction_u.__sa_handler
        #elseif canImport(Musl)
        let handler = action.__sa_handler.sa_handler
        #else
        let handler = action.__sigaction_handler.sa_handler
        #endif
        return unsafeBitCast(handler, to: Int.self) == unsafeBitCast(SIG_DFL, to: Int.self)
    }
}
