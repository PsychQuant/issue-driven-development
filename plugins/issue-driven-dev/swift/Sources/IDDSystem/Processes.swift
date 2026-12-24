import IDDText

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

enum Processes {
    /// Waits for the end of a process of ours: its exit code, or the negative number of the signal that ended it. nil
    /// when the deadline comes first. Throws `Interrupted` at a SIGINT.
    static func wait(_ process: pid_t, until deadline: Double?) throws -> Int32? {
        var status: Int32 = 0
        var pause: UInt32 = 500
        while true {
            let ended = uninterrupted { waitpid(process, &status, WNOHANG) }
            if ended == process { break }
            if ended < 0 { return 0 }  // somebody else took it; Python says 0 then
            if Interrupts.isPending { throw Interrupted() }
            if let deadline, Clock.now() >= deadline { return nil }
            usleep(pause)
            pause = min(pause * 2, 50_000)
        }
        let signal = status & 0x7F
        return signal == 0 ? (status >> 8) & 0xFF : -signal
    }

    /// What Python does with a program it runs when a SIGINT comes: the program can have got the signal as well, so it
    /// has a quarter of a second to end by itself, and what it started is left alone.
    static func endAfterInterrupt(_ process: pid_t) {
        let end = Clock.now() + 0.25
        while Clock.now() < end {
            if uninterrupted({ waitpid(process, nil, WNOHANG) }) != 0 { return }
            usleep(5_000)
        }
        kill(process, SIGKILL)
        _ = uninterrupted { waitpid(process, nil, 0) }
    }

    /// Ends a process of ours and everything it started, and waits for it.
    ///
    /// The processes are looked for by their parents, not by a process group. A group of its own would take the program
    /// out of the group of the caller: Ctrl-C and a `kill` of that group would then leave it running, and it could not
    /// ask for a password on the terminal. What is not found is a process whose parent has ended before.
    static func killTree(_ process: pid_t) {
        var all = [process]
        kill(process, SIGSTOP)  // so that it starts nothing more
        var next = 0
        while next < all.count {
            for child in children(of: all[next]) where !all.contains(child) {
                kill(child, SIGSTOP)
                all.append(child)
            }
            next += 1
        }
        for process in all { kill(process, SIGKILL) }
        _ = uninterrupted { waitpid(process, nil, 0) }
    }

    #if canImport(Darwin)
    private static func children(of process: pid_t) -> [pid_t] {
        var size = 256
        while true {
            var found = [pid_t](repeating: 0, count: size)
            let count = Int(proc_listchildpids(process, &found, Int32(size * MemoryLayout<pid_t>.stride)))
            if count < size { return Array(found.prefix(max(0, count))) }
            size *= 2
        }
    }
    #else
    private static func children(of process: pid_t) -> [pid_t] {
        ((try? Files.list("/proc")) ?? []).compactMap { name in
            // `<number> (<name>) <state> <parent> …`, and the name can hold spaces and parentheses.
            guard let number = pid_t(name.description),
                let text = try? Str(replacing: Files.read("/proc/\(name)/stat")),
                let end = text.units.lastIndex(of: 0x29)
            else { return nil }
            let fields = text.from(end + 1).splitAtSpace(most: 2)
            return fields.count > 1 && fields[1] == Str(Int(process)) ? number : nil
        }
    }
    #endif
}
