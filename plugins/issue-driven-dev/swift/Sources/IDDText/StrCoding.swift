/// `UnicodeDecodeError` of Python for UTF-8.
public struct DecodeFailure: Error, Equatable {
    public let bytes: Range<Int>
    public let first: UInt8
    public let reason: String

    /// `str(error)`
    public var message: Str {
        bytes.count == 1
            ? "'utf-8' codec can't decode byte 0x\(Str.hex(UInt32(first), width: 2)) in position \(bytes.lowerBound): \(reason)"
            : "'utf-8' codec can't decode bytes in position \(bytes.lowerBound)-\(bytes.upperBound - 1): \(reason)"
    }
}

/// `UnicodeEncodeError` of Python for UTF-8.
public struct EncodeFailure: Error, Equatable {
    public let characters: Range<Int>
    public let first: UInt32

    /// `str(error)`
    public var message: Str {
        characters.count == 1
            ? "'utf-8' codec can't encode character '\\u\(Str.hex(first, width: 4))' in position \(characters.lowerBound): surrogates not allowed"
            : "'utf-8' codec can't encode characters in position \(characters.lowerBound)-\(characters.upperBound - 1): surrogates not allowed"
    }
}

extension Str {
    /// `data.decode("utf-8")`
    public init(utf8 data: some Collection<UInt8>) throws(DecodeFailure) {
        let decoded = Self.decode(Array(data)) { _ in nil }
        if let failure = decoded.failure { throw failure }
        units = decoded.units
    }

    /// `data.decode("utf-8", "replace")`
    public init(replacing data: some Collection<UInt8>) {
        units = Self.decode(Array(data)) { _ in [0xFFFD] }.units
    }

    /// `os.fsdecode(data)`: a byte that is not UTF-8 becomes a lone surrogate, and `fileSystemBytes()` gives it back.
    public init(fileSystem data: some Collection<UInt8>) {
        units = Self.decode(Array(data)) { bad in bad.map { 0xDC00 + UInt32($0) } }.units
    }

    /// `text.encode("utf-8")`
    public func utf8() throws(EncodeFailure) -> [UInt8] { try encoded { _ in nil } }

    /// `os.fsencode(text)`
    public func fileSystemBytes() throws(EncodeFailure) -> [UInt8] {
        try encoded { Self.isEscapedByte($0) ? [UInt8($0 - 0xDC00)] : nil }
    }

    /// `text.encode("utf-8", "backslashreplace")`, which is how Python writes to stderr.
    public func utf8WithBackslashes() -> [UInt8] {
        try! encoded { Array(#"\u"#.utf8) + Array(Self.hex($0, width: 4).utf8) }
    }

    private func encoded(_ surrogate: (UInt32) -> [UInt8]?) throws(EncodeFailure) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(count)
        for (at, unit) in units.enumerated() {
            if unit < 0x80 {
                out.append(UInt8(unit))
            } else if let scalar = Unicode.Scalar(unit) {
                out += UTF8.encode(scalar)!
            } else if let bytes = surrogate(unit) {
                out += bytes
            } else {
                let end = units[at...].firstIndex { !Self.isSurrogate($0) } ?? count
                throw EncodeFailure(characters: at..<end, first: unit)
            }
        }
        return out
    }

    /// Decodes until `handler` gives nil for the bytes that are not UTF-8.
    private static func decode(
        _ data: [UInt8], _ handler: (ArraySlice<UInt8>) -> [UInt32]?
    ) -> (units: [UInt32], failure: DecodeFailure?) {
        var out: [UInt32] = []
        out.reserveCapacity(data.count)
        var at = 0
        while at < data.count {
            let byte = data[at]
            if byte < 0x80 {
                out.append(UInt32(byte))
                at += 1
                continue
            }
            let (length, reason) = sequence(data, at)
            if let reason {
                guard let instead = handler(data[at..<at + length]) else {
                    return (out, DecodeFailure(bytes: at..<at + length, first: byte, reason: reason))
                }
                out += instead
            } else {
                let lead = UInt32(byte) & (0x7F >> UInt32(length))
                out.append(data[at + 1..<at + length].reduce(lead) { $0 << 6 | UInt32($1 & 0x3F) })
            }
            at += length
        }
        return (out, nil)
    }

    /// How many bytes the sequence at this place has, or how many bytes are wrong and why.
    private static func sequence(_ data: [UInt8], _ at: Int) -> (Int, String?) {
        let length: Int
        var second: ClosedRange<UInt8> = 0x80...0xBF
        switch data[at] {
        case 0xC2...0xDF: length = 2
        case 0xE0: (length, second) = (3, 0xA0...0xBF)
        case 0xED: (length, second) = (3, 0x80...0x9F)
        case 0xE1...0xEF: length = 3
        case 0xF0: (length, second) = (4, 0x90...0xBF)
        case 0xF1...0xF3: length = 4
        case 0xF4: (length, second) = (4, 0x80...0x8F)
        default: return (1, "invalid start byte")
        }
        for next in 1..<length {
            guard at + next < data.count else { return (next, "unexpected end of data") }
            let allowed = next == 1 ? second : 0x80...0xBF
            guard allowed.contains(data[at + next]) else { return (next, "invalid continuation byte") }
        }
        return (length, nil)
    }
}
