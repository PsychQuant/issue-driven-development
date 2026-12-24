import IDDText

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

/// One start of another program, with what `subprocess.run(…, capture_output=True)` does.
///
/// One thing is different: without `input` the program reads an empty stdin, where Python hands over its own. A program
/// that is started from a loop of the shell must not read the lines that the loop still needs.
public struct Command: Sendable {
    public var arguments: [Str]
    /// Where it runs; nil: where this program runs.
    public var directory: Str?
    public var environment: Environment
    /// What it can read from its stdin.
    public var input: [UInt8]?
    /// After this many seconds it is ended, with everything it started.
    public var limit: Double?

    public init(
        _ arguments: [Str], in directory: Str? = nil, environment: Environment = .current, input: [UInt8]? = nil,
        limit: Double? = nil
    ) {
        self.arguments = arguments
        self.directory = directory
        self.environment = environment
        self.input = input
        self.limit = limit
    }

    public struct Result: Sendable {
        /// The exit code, or the negative number of the signal that ended it.
        public let code: Int32
        public let output: [UInt8]
        public let errors: [UInt8]

        public init(code: Int32, output: [UInt8] = [], errors: [UInt8] = []) {
            (self.code, self.output, self.errors) = (code, output, errors)
        }
    }

    /// Runs it to its end. Throws `SystemFailure` when it cannot be started and `TimeoutFailure` at the limit. A SIGINT
    /// ends it, and then this program; see `Interrupts`.
    public func run() throws -> Result { try Interrupts.hold { try runHeld() } }

    private func runHeld() throws -> Result {
        let deadline = limit.map { Clock.now() + $0 }
        var pipes = try Pipes(withInput: input != nil)
        defer { pipes.closeAll() }
        let process = try start(pipes)
        pipes.closeFarEnds()
        do {
            let (output, errors) = try pipes.exchange(input ?? [], until: deadline)
            guard let code = try Processes.wait(process, until: deadline) else { throw DeadlinePassed() }
            return Result(code: code, output: output, errors: errors)
        } catch let interrupted as Interrupted {
            Processes.endAfterInterrupt(process)
            throw interrupted
        } catch {
            Processes.killTree(process)
            if error is DeadlinePassed { throw TimeoutFailure(command: arguments, seconds: limit!) }
            throw error
        }
    }

    // MARK: start

    private func start(_ pipes: Pipes) throws -> pid_t {
        let program = arguments[0]
        // The start would fail as well, and not say whether the directory or the program is the reason.
        if let directory {
            if directory.isEmpty { throw SystemFailure(ENOENT, directory) }
            do {
                _ = try Files.status(Paths.join(directory, "."))  // needs what `chdir` needs
            } catch let failure as SystemFailure {
                throw SystemFailure(failure.number, directory)
            }
        }
        var values = try arguments.map { strdup(try $0.systemBytes()) } + [nil]
        defer { values.forEach { free($0) } }
        var variables = try environment.values.map { strdup(try ($0 + "=" + $1).systemBytes()) } + [nil]
        defer { variables.forEach { free($0) } }

        #if canImport(Darwin)
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        #else
        var actions = posix_spawn_file_actions_t()
        var attributes = posix_spawnattr_t()
        #endif
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        if let input = pipes.input {
            posix_spawn_file_actions_adddup2(&actions, input.read, STDIN_FILENO)
        } else {
            posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        }
        posix_spawn_file_actions_adddup2(&actions, pipes.output.write, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, pipes.errors.write, STDERR_FILENO)
        if let directory { posix_spawn_file_actions_addchdir_np(&actions, try directory.systemBytes()) }

        // `Program.prepare` ignores SIGPIPE; the program that is started must not.
        var defaults = sigset_t()
        sigemptyset(&defaults)
        sigaddset(&defaults, SIGPIPE)
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        var flags = Int32(POSIX_SPAWN_SETSIGDEF)
        #if canImport(Darwin)
        flags |= POSIX_SPAWN_CLOEXEC_DEFAULT
        #endif
        posix_spawnattr_setflags(&attributes, Int16(flags))

        // Python looks for the program itself: a place where it is not is passed over, and of the other errors the
        // first one is reported.
        var process: pid_t = 0
        var failure: Int32 = 0
        for path in Self.places(of: program, in: environment) {
            let code = posix_spawn(&process, try path.systemBytes(), &actions, &attributes, &values, &variables)
            if code == 0 { return process }
            if failure == 0, code != ENOENT, code != ENOTDIR { failure = code }
        }
        throw SystemFailure(failure == 0 ? ENOENT : failure, program)
    }

    private static func places(of program: Str, in environment: Environment) -> [Str] {
        if program.contains("/") { return [program] }
        return (environment["PATH"] ?? "/bin:/usr/bin").split(":").map { Paths.join($0, program) }
    }

    /// `shutil.which(program)`
    public static func locate(_ program: Str) -> Str? {
        let path = Environment.current["PATH"] ?? standardPath()
        if path.isEmpty { return nil }
        return path.split(":").lazy.map { Paths.join($0, program) }.first(where: Files.isProgram)
    }

    private static func standardPath() -> Str {
        let size = confstr(Int32(_CS_PATH), nil, 0)
        guard size > 0 else { return "/bin:/usr/bin" }
        var buffer = [CChar](repeating: 0, count: size)
        _ = confstr(Int32(_CS_PATH), &buffer, size)
        return Str(fileSystem: buffer.dropLast().map { UInt8(bitPattern: $0) })
    }
}
