import IDDSpecChange
import IDDSystem

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

// One executable, one subcommand per program that moved from Python or bash. Exit code 69 is kept for
// `scripts/idd`: it means that there is no executable, so no subcommand may use it.
Program.prepare()
let arguments = Program.arguments()

switch arguments.first {
case "version" where arguments.count == 1:
    print(iddVersion)
case "spec-change":
    exit(SpecChange.run(Array(arguments.dropFirst())))
default:
    Program.printError("usage: idd version | idd spec-change <subcommand> …")
    exit(64)
}
