#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

struct DeadlinePassed: Error {}

/// `time.monotonic()`: a clock that no change of the time of day moves, in seconds. It stands still while the computer
/// sleeps, so that a command does not reach its limit then. On macOS that is not CLOCK_MONOTONIC.
enum Clock {
    static func now() -> Double {
        #if canImport(Darwin)
        let clock = CLOCK_UPTIME_RAW
        #else
        let clock = CLOCK_MONOTONIC
        #endif
        var time = timespec()
        clock_gettime(clock, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1e9
    }
}

/// The pipes to a program that was started. All of them are served at the same time: a program that waits until
/// somebody reads its stderr would never end while this one only reads its stdout.
struct Pipes {
    struct Pipe {
        var read: Int32
        var write: Int32

        init() throws {
            var ends: [Int32] = [-1, -1]
            guard pipe(&ends) == 0 else { throw SystemFailure(errno) }
            // Not `pipe2`, which Glibc does not show to Swift. In between, no other thread may start a program, or that
            // one would keep the pipe open; `idd` has one thread.
            for end in ends { _ = fcntl(end, F_SETFD, FD_CLOEXEC) }
            (read, write) = (ends[0], ends[1])
        }

        mutating func closeRead() { Self.close(&read) }
        mutating func closeWrite() { Self.close(&write) }

        private static func close(_ file: inout Int32) {
            if file >= 0 { _ = systemClose(file) }
            file = -1
        }
    }

    var input: Pipe?
    var output: Pipe
    var errors: Pipe

    init(withInput: Bool) throws {
        output = try Pipe()
        do {
            errors = try Pipe()
        } catch {
            output.closeRead()
            output.closeWrite()
            throw error
        }
        guard withInput else { return }
        do {
            input = try Pipe()
        } catch {
            closeAll()
            throw error
        }
    }

    /// Closes the ends that only the started program uses. Without this no pipe would ever end.
    mutating func closeFarEnds() {
        input?.closeRead()
        output.closeWrite()
        errors.closeWrite()
    }

    mutating func closeAll() {
        closeFarEnds()
        input?.closeWrite()
        output.closeRead()
        errors.closeRead()
    }

    /// Writes the input and reads both outputs until all three are done. Throws `Interrupted` at a SIGINT.
    mutating func exchange(_ data: [UInt8], until deadline: Double?) throws -> (output: [UInt8], errors: [UInt8]) {
        var (sent, output, errors) = (0, [UInt8](), [UInt8]())
        if let file = input?.write {
            if data.isEmpty { input?.closeWrite() } else { _ = fcntl(file, F_SETFL, fcntl(file, F_GETFL) | O_NONBLOCK) }
        }
        while self.output.read >= 0 || self.errors.read >= 0 || (input?.write ?? -1) >= 0 {
            // `poll` passes over a negative number.
            var files = [
                pollfd(fd: self.output.read, events: Int16(POLLIN), revents: 0),
                pollfd(fd: self.errors.read, events: Int16(POLLIN), revents: 0),
                pollfd(fd: input?.write ?? -1, events: Int16(POLLOUT), revents: 0),
                pollfd(fd: Interrupts.sign, events: Int16(POLLIN), revents: 0),
            ]
            var wait: Int32 = -1
            if let deadline {
                let left = deadline - Clock.now()
                if left <= 0 { throw DeadlinePassed() }
                wait = Int32(min(left * 1000 + 1, 60_000))
            }
            if poll(&files, nfds_t(files.count), wait) < 0 {
                if errno == EINTR { continue }
                throw SystemFailure(errno)
            }
            if files[3].revents != 0 { throw Interrupted() }
            if files[0].revents != 0, try !Self.receive(self.output.read, &output) { self.output.closeRead() }
            if files[1].revents != 0, try !Self.receive(self.errors.read, &errors) { self.errors.closeRead() }
            if files[2].revents != 0 {
                let count = data.withUnsafeBytes { systemWrite(files[2].fd, $0.baseAddress! + sent, $0.count - sent) }
                // A program that ends without reading all of its input is no error.
                if count >= 0 { sent += count } else if errno != EAGAIN && errno != EINTR { sent = data.count }
                if sent == data.count { input?.closeWrite() }
            }
        }
        return (output, errors)
    }

    /// Reads once; false at the end of the pipe.
    private static func receive(_ file: Int32, _ data: inout [UInt8]) throws -> Bool {
        var buffer = [UInt8](repeating: 0, count: 1 << 16)
        let count = uninterrupted { systemRead(file, &buffer, 1 << 16) }
        guard count >= 0 else { throw SystemFailure(errno) }
        data += buffer[..<count]
        return count > 0
    }
}

private func systemClose(_ file: Int32) -> Int32 { close(file) }
