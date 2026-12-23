#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

// One executable, one subcommand per program that moved from Python or bash. Exit code 69 is kept for
// `scripts/idd`: it means that there is no executable, so no subcommand may use it.
let usage = "usage: idd version\n"

switch Array(CommandLine.arguments.dropFirst()) {
case ["version"]:
    print(iddVersion)
default:
    // Not `fputs` with `stderr`: that is a variable in glibc, and Swift 6 refuses to read it.
    _ = usage.withCString { write(STDERR_FILENO, $0, strlen($0)) }
    exit(64)
}
