import IDDText

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

/// The functions of `os.path` that work on the text of a path, and the two that ask the system about links.
public enum Paths {
    private static let slash: UInt32 = 0x2F

    /// `os.path.isabs(path)`
    public static func isAbsolute(_ path: Str) -> Bool { path.units.first == slash }

    /// `os.path.join(first, *others)`
    public static func join(_ first: Str, _ others: Str...) -> Str {
        others.reduce(first) { path, next in
            if isAbsolute(next) { return next }
            return path.isEmpty || path.units.last == slash ? path + next : path + "/" + next
        }
    }

    /// `os.path.split(path)`
    private static func split(_ path: Str) -> (Str, Str) {
        let start = (path.units.lastIndex(of: slash) ?? -1) + 1
        let head = path[0..<start]
        let short = head.stripEnd("/")
        return (short.isEmpty ? head : short, path.from(start))
    }

    /// `os.path.dirname(path)`
    public static func directory(_ path: Str) -> Str { split(path).0 }
    /// `os.path.basename(path)`
    public static func name(_ path: Str) -> Str { split(path).1 }

    /// `os.path.normpath(path)`
    public static func normal(_ path: Str) -> Str {
        if path.isEmpty { return "." }
        // Two slashes at the start, and only two, have a meaning of their own in POSIX.
        let root: Str = !isAbsolute(path) ? "" : path.hasPrefix("//") && !path.hasPrefix("///") ? "//" : "/"
        var parts: [Str] = []
        for part in path.split("/") where !part.isEmpty && part != "." {
            if part != ".." || (root.isEmpty && parts.isEmpty) || parts.last == ".." {
                parts.append(part)
            } else if !parts.isEmpty {
                parts.removeLast()
            }
        }
        let text = root + parts.joined("/")
        return text.isEmpty ? "." : text
    }

    /// `os.path.abspath(path)`
    public static func absolute(_ path: Str) throws -> Str {
        normal(isAbsolute(path) ? path : join(try workingDirectory(), path))
    }

    /// `os.getcwd()`
    private static func workingDirectory() throws -> Str {
        guard let name = getcwd(nil, 0) else { throw SystemFailure(errno) }
        defer { free(name) }
        return Str(fileSystem: UnsafeRawBufferPointer(start: name, count: strlen(name)))
    }

    /// `os.path.relpath(path, start)`
    public static func relative(_ path: Str, to start: Str) throws -> Str {
        if path.isEmpty { throw ValueFailure("no path specified") }
        let from = try absolute(start).split("/").filter { !$0.isEmpty }
        let to = try absolute(path).split("/").filter { !$0.isEmpty }
        let same = zip(from, to).prefix { $0 == $1 }.count
        let parts = Array(repeating: ".." as Str, count: from.count - same) + to[same...]
        return parts.isEmpty ? "." : parts.joined("/")
    }

    /// `os.path.realpath(path)`: every link resolved; what is not there, and a link that leads to itself, stay as written.
    public static func real(_ path: Str) throws -> Str {
        var seen: [Str: Str?] = [:]
        return try absolute(try resolve(.empty, path, &seen).0)
    }

    private static func resolve(_ start: Str, _ path: Str, _ seen: inout [Str: Str?]) throws -> (Str, Bool) {
        var done = isAbsolute(path) ? "/" : start
        var rest = isAbsolute(path) ? path.from(1) : path
        while !rest.isEmpty {
            let name: Str
            (name, _, rest) = rest.partition("/")
            if name.isEmpty || name == "." { continue }
            if name == ".." {
                if done.isEmpty {
                    done = ".."
                    continue
                }
                let last: Str
                (done, last) = split(done)
                if last == ".." { done = join(done, "..", "..") }
                continue
            }
            let next = join(done, name)
            let kind: FileStatus.Kind?
            do {
                kind = try Files.status(next, followLinks: false).kind
            } catch is SystemFailure {
                kind = nil
            }
            guard kind == .link else {
                done = next
                continue
            }
            if let known = seen[next] {
                guard let known else { return (join(next, rest), false) }
                done = known
                continue
            }
            seen[next] = .some(nil)
            let (target, isWhole) = try resolve(done, try link(next), &seen)
            if !isWhole { return (join(target, rest), false) }
            seen[next] = target
            done = target
        }
        return (done, true)
    }

    /// `os.readlink(path)`
    private static func link(_ path: Str) throws -> Str {
        let name = try path.systemBytes()
        var size = 1024
        while true {
            var buffer = [CChar](repeating: 0, count: size)
            let count = readlink(name, &buffer, size)
            guard count >= 0 else { throw SystemFailure(errno, path) }
            if count < size { return Str(fileSystem: buffer[..<count].map { UInt8(bitPattern: $0) }) }
            size *= 2
        }
    }

    /// `os.path.expanduser("~")`
    public static func home() -> Str {
        let home = Environment.current["HOME"]
            ?? getpwuid(getuid()).flatMap { entry in
                entry.pointee.pw_dir.map { Str(fileSystem: UnsafeRawBufferPointer(start: $0, count: strlen($0))) }
            } ?? "~"
        let short = home.stripEnd("/")
        return short.isEmpty ? "/" : short
    }
}
