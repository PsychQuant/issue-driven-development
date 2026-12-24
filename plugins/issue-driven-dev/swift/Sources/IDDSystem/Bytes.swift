/// The methods of Python's `bytes` that the programs use. They know ASCII only.
extension Collection<UInt8> {
    /// `data.split(bytes([separator]))`
    public func parts(at separator: UInt8) -> [SubSequence] { split(separator: separator, omittingEmptySubsequences: false) }

    /// `not data.strip()`
    public var isBlank: Bool { allSatisfy(Self.isSpace) }

    public static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || 0x09...0x0D ~= byte }
}

extension BidirectionalCollection<UInt8> {
    /// `data.endswith(end)`
    public func ends(with end: StaticString) -> Bool {
        end.withUTF8Buffer { reversed().starts(with: $0.reversed()) }
    }

    /// `data.rstrip()`, or `data.rstrip(…)` for the bytes that `isTaken` says
    public func withoutEnd(_ isTaken: (UInt8) -> Bool = Self.isSpace) -> [UInt8] {
        Array(reversed().drop(while: isTaken).reversed())
    }
}
