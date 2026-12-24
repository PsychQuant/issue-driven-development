import IDDText

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

/// What `os.stat` and `os.lstat` say about a file.
public struct FileStatus: Sendable {
    public enum Kind: Sendable { case directory, file, link, other }
    public let kind: Kind
    /// `stat.S_IMODE(status.st_mode)`
    public let permissions: UInt32
    let device: UInt64
    let inode: UInt64

    /// `os.path.samestat(self, other)`
    public func isSameFile(as other: FileStatus) -> Bool { device == other.device && inode == other.inode }
}

/// The calls of `os`, `os.path` and `open` that the programs use, with Python's errors.
public enum Files {
    // MARK: what is there

    /// `os.stat(path)`, or `os.lstat(path)`
    public static func status(_ path: Str, followLinks: Bool = true) throws -> FileStatus {
        let name = try path.systemBytes()
        var info = stat()
        guard (followLinks ? stat(name, &info) : lstat(name, &info)) == 0 else { throw SystemFailure(errno, path) }
        let mode = UInt32(info.st_mode)
        let kind: FileStatus.Kind =
            switch mode & UInt32(S_IFMT) {
            case UInt32(S_IFDIR): .directory
            case UInt32(S_IFREG): .file
            case UInt32(S_IFLNK): .link
            default: .other
            }
        return FileStatus(
            kind: kind, permissions: mode & 0o7777, device: UInt64(truncatingIfNeeded: info.st_dev),
            inode: UInt64(truncatingIfNeeded: info.st_ino))
    }

    /// `os.path.isdir(path)`
    public static func isDirectory(_ path: Str) -> Bool { (try? status(path))?.kind == .directory }
    /// `os.path.isfile(path)`
    public static func isFile(_ path: Str) -> Bool { (try? status(path))?.kind == .file }
    /// `os.path.islink(path)`
    public static func isLink(_ path: Str) -> Bool { (try? status(path, followLinks: false))?.kind == .link }
    /// `os.path.lexists(path)`
    public static func isThere(_ path: Str) -> Bool { (try? status(path, followLinks: false)) != nil }

    /// Can this file be run by `shutil.which`?
    static func isProgram(_ path: Str) -> Bool {
        guard let name = try? path.systemBytes() else { return false }
        return access(name, F_OK | X_OK) == 0 && !isDirectory(path)
    }

    /// `os.listdir(path)`, in the order of the system
    public static func list(_ path: Str) throws -> [Str] { try entries(path).map(\.name) }

    /// `os.scandir(path)`: the names, and which are directories. A link to one is none. The kind is part of the entry, so
    /// it is known in a directory that can be listed and not entered.
    public static func entries(_ path: Str) throws -> [(name: Str, isDirectory: Bool)] {
        guard let folder = opendir(try path.systemBytes()) else { throw SystemFailure(errno, path) }
        defer { closedir(folder) }
        var found: [(name: Str, isDirectory: Bool)] = []
        while true {
            errno = 0
            guard let entry = readdir(folder) else {
                if errno != 0 { throw SystemFailure(errno, path) }
                return found
            }
            // The places of the fields and not a copy of the entry: the name can be longer than the type says.
            let field = UnsafeRawPointer(entry) + MemoryLayout<dirent>.offset(of: \.d_name)!
            let name = Array(UnsafeRawBufferPointer(start: field, count: strlen(field.assumingMemoryBound(to: CChar.self))))
            if name == [0x2E] || name == [0x2E, 0x2E] { continue }
            let kind = (UnsafeRawPointer(entry) + MemoryLayout<dirent>.offset(of: \.d_type)!).load(as: UInt8.self)
            let text = Str(fileSystem: name)
            let isUnknown = kind == UInt8(DT_UNKNOWN)  // some file systems do not say it
            let isDirectory = isUnknown
                ? (try? status(Paths.join(path, text), followLinks: false))?.kind == .directory : kind == UInt8(DT_DIR)
            found.append((text, isDirectory))
        }
    }

    // MARK: read

    /// `open(path, "rb").read()`
    public static func read(_ path: Str) throws -> [UInt8] {
        let file = try open(path, O_RDONLY)
        defer { close(file) }
        var info = stat()
        if fstat(file, &info) == 0, UInt32(info.st_mode) & UInt32(S_IFMT) == UInt32(S_IFDIR) {
            throw SystemFailure(EISDIR, path)
        }
        var data: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 1 << 16)
        while true {
            let got = uninterrupted { systemRead(file, &buffer, 1 << 16) }
            // The path is part of the error of an open, not of the error of a read.
            guard got >= 0 else { throw SystemFailure(errno) }
            if got == 0 { return data }
            data += buffer[..<got]
        }
    }

    /// `open(path, encoding="utf-8").read()`: a carriage return, alone or before a line feed, is read as a line feed.
    public static func readText(_ path: Str) throws -> Str { try Str(utf8: read(path)).withLineFeeds() }

    /// The same with `errors="replace"`
    public static func readTextReplacing(_ path: Str) throws -> Str { try Str(replacing: read(path)).withLineFeeds() }

    // MARK: change

    /// `open(path, "wb").write(data)`
    public static func write(_ path: Str, _ data: [UInt8]) throws {
        let file = try open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o666)
        defer { close(file) }
        try writeAll(file, data)
    }

    /// `os.unlink(path)`
    public static func remove(_ path: Str) throws {
        guard unlink(try path.systemBytes()) == 0 else { throw SystemFailure(errno, path) }
    }

    /// `os.rmdir(path)`
    public static func removeDirectory(_ path: Str) throws {
        guard rmdir(try path.systemBytes()) == 0 else { throw SystemFailure(errno, path) }
    }

    /// Puts a new file with this content and these permissions at the path in one step, so that a reader sees the old
    /// file or the new one. A hard link to the old one keeps the old content. The work is done in a file next to it whose
    /// name begins with `prefix`; it is gone when this fails.
    public static func replace(_ path: Str, with data: [UInt8], permissions: UInt32, prefix: Str) throws {
        try Interrupts.hold {
            let (file, name) = try makeTemporary(in: Paths.directory(path), prefix: prefix)
            do {
                do {
                    defer { close(file) }
                    try writeAll(file, data)
                }
                guard chmod(try name.systemBytes(), mode_t(permissions)) == 0 else { throw SystemFailure(errno, name) }
                guard rename(try name.systemBytes(), try path.systemBytes()) == 0 else { throw SystemFailure(errno, name) }
            } catch {
                try? remove(name)
                throw error
            }
        }
    }

    /// `tempfile.mkstemp(prefix=prefix, dir=directory)`: a file that only this user can read, and that is new.
    static func makeTemporary(in directory: Str, prefix: Str) throws -> (file: Int32, name: Str) {
        let letters = Array("abcdefghijklmnopqrstuvwxyz0123456789_")
        for _ in 0..<10_000 {
            let name = Paths.join(directory, prefix + Str(String((0..<8).map { _ in letters.randomElement()! })))
            do {
                return (try open(name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600), name)
            } catch let failure as SystemFailure where failure.number == EEXIST {
                continue
            }
        }
        throw SystemFailure(EEXIST)
    }

    // MARK: files of the system

    private static func open(_ path: Str, _ flags: Int32, _ mode: mode_t = 0) throws -> Int32 {
        let name = try path.systemBytes()
        let file = uninterrupted { systemOpen(name, flags | O_CLOEXEC, mode) }
        guard file >= 0 else { throw SystemFailure(errno, path) }
        return file
    }

    static func writeAll(_ file: Int32, _ data: [UInt8]) throws {
        var done = 0
        while done < data.count {
            let count = data.withUnsafeBytes { bytes in
                uninterrupted { systemWrite(file, bytes.baseAddress! + done, bytes.count - done) }
            }
            guard count >= 0 else { throw SystemFailure(errno) }
            done += count
        }
    }
}

// Inside `Files` these names would mean its own functions.
private func systemOpen(_ name: [CChar], _ flags: Int32, _ mode: mode_t) -> Int32 { open(name, flags, mode) }
func systemRead(_ file: Int32, _ buffer: UnsafeMutableRawPointer, _ count: Int) -> Int { read(file, buffer, count) }
func systemWrite(_ file: Int32, _ bytes: UnsafeRawPointer, _ count: Int) -> Int { write(file, bytes, count) }

extension Str {
    /// The text with every line ending made a line feed, as Python reads a file in text mode.
    func withLineFeeds() -> Str {
        guard units.contains(0x0D) else { return self }
        var out: [UInt32] = []
        out.reserveCapacity(count)
        for (at, unit) in units.enumerated() where !(unit == 0x0A && at > 0 && units[at - 1] == 0x0D) {
            out.append(unit == 0x0D ? 0x0A : unit)
        }
        return Str(units: out)
    }
}
