// The methods of Python's `str` that the programs use.
extension Str {
    /// `text.find(other, start)`, or nil where Python gives -1.
    public func find(_ other: Str, from start: Int = 0) -> Int? {
        let width = other.count
        guard start >= 0, start + width <= count else { return nil }
        guard let first = other.units.first else { return start }
        return units.withUnsafeBufferPointer { text in
            other.units.withUnsafeBufferPointer { wanted in
                var at = start
                while at + width <= text.count {
                    if text[at] == first {
                        var same = 1
                        while same < width, text[at + same] == wanted[same] { same += 1 }
                        if same == width { return at }
                    }
                    at += 1
                }
                return nil
            }
        }
    }

    public func contains(_ other: Str) -> Bool { find(other) != nil }
    public func hasPrefix(_ other: Str) -> Bool { units.starts(with: other.units) }
    public func hasSuffix(_ other: Str) -> Bool { units.reversed().starts(with: other.units.reversed()) }

    /// `text.count(other)` for a text that is not empty.
    public func count(of other: Str) -> Int { split(other).count - 1 }

    /// `text.split(separator)`, or `text.split(separator, most)`
    public func split(_ separator: Str, most: Int = .max) -> [Str] {
        var parts: [Str] = []
        var start = 0
        while parts.count < most, let at = find(separator, from: start) {
            parts.append(self[start..<at])
            start = at + separator.count
        }
        parts.append(from(start))
        return parts
    }

    /// `text.split()`, or `text.split(None, most)`
    public func splitAtSpace(most: Int = .max) -> [Str] {
        var parts: [Str] = []
        var at = 0
        while true {
            while at < count, Self.isSpace(units[at]) { at += 1 }
            if at == count { return parts }
            if parts.count == most { return parts + [from(at)] }
            let start = at
            while at < count, !Self.isSpace(units[at]) { at += 1 }
            parts.append(self[start..<at])
        }
    }

    /// `text.partition(separator)`
    public func partition(_ separator: Str) -> (Str, Str, Str) {
        guard let at = find(separator) else { return (self, .empty, .empty) }
        return (self[0..<at], separator, from(at + separator.count))
    }

    /// `text.replace(old, new)`, or `text.replace(old, new, most)`, for an `old` that is not empty.
    public func replacing(_ old: Str, with new: Str, most: Int = .max) -> Str { split(old, most: most).joined(new) }

    /// `text.splitlines()`: ten kinds of line ending, and no empty line behind the last one. To split at line feeds
    /// only, use `split("\n")`.
    public func splitLines() -> [Str] {
        var lines: [Str] = []
        var start = 0, at = 0
        while at < count {
            let unit = units[at]
            at += 1
            guard Self.lineEnds.contains(unit) else { continue }
            lines.append(self[start..<at - 1])
            if unit == 0x0D, at < count, units[at] == 0x0A { at += 1 }
            start = at
        }
        if start < count { lines.append(from(start)) }
        return lines
    }

    // MARK: strip

    public func strip() -> Str { stripStart().stripEnd() }
    public func stripStart() -> Str { Str(units.drop(while: Self.isSpace)) }
    public func stripEnd() -> Str { stripEnd(where: Self.isSpace) }
    /// `text.strip(characters)`
    public func strip(_ characters: Str) -> Str {
        Str(units.drop { characters.units.contains($0) }).stripEnd(characters)
    }
    /// `text.rstrip(characters)`
    public func stripEnd(_ characters: Str) -> Str { stripEnd { characters.units.contains($0) } }

    private func stripEnd(where isTaken: (UInt32) -> Bool) -> Str {
        var end = count
        while end > 0, isTaken(units[end - 1]) { end -= 1 }
        return self[0..<end]
    }

    // MARK: characters

    /// `character.isspace()`
    public static func isSpace(_ unit: UInt32) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x1C...0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000: true
        default: false
        }
    }

    private static let lineEnds: Set<UInt32> = [0x0A, 0x0B, 0x0C, 0x0D, 0x1C, 0x1D, 0x1E, 0x85, 0x2028, 0x2029]

    /// `text.lower()`
    public func lower() -> Str {
        var out: [UInt32] = []
        for (at, unit) in units.enumerated() {
            if unit == 0x3A3 {
                out.append(endsWord(at) ? 0x3C2 : 0x3C3)
            } else {
                out += Self.mapped(unit) { $0.lowercaseMapping }
            }
        }
        return Str(units: out)
    }

    /// `text.upper()`
    public func upper() -> Str { Str(units: units.flatMap { Self.mapped($0) { $0.uppercaseMapping } }) }

    private static func mapped(_ unit: UInt32, _ map: (Unicode.Scalar.Properties) -> String) -> [UInt32] {
        guard let scalar = Unicode.Scalar(unit) else { return [unit] }
        return map(scalar.properties).unicodeScalars.map(\.value)
    }

    /// Is the capital sigma at this place the last letter of a word? Then its small form is another one.
    private func endsWord(_ at: Int) -> Bool {
        func isCased(_ unit: UInt32) -> Bool? {   // nil: does not count
            guard let properties = Unicode.Scalar(unit)?.properties else { return false }
            return properties.isCaseIgnorable ? nil : properties.isCased
        }
        let before = units[..<at].reversed().lazy.compactMap(isCased).first ?? false
        let after = units[(at + 1)...].lazy.compactMap(isCased).first ?? false
        return before && !after
    }

    // MARK: numbers

    /// The digits of `str(int(text))` for a text of decimal digits of any script, as `\d` finds them.
    public func decimalNumber() -> Str {
        let digits = units.map { unit -> UInt32 in
            0x30 + UInt32(Unicode.Scalar(unit)?.properties.numericValue ?? 0)
        }
        let number = Str(digits.drop { $0 == 0x30 })
        return number.isEmpty ? "0" : number
    }

    /// `int(left) < int(right)` for two results of `decimalNumber()`: Python's integers have no largest one.
    public static func isLessNumber(_ left: Str, _ right: Str) -> Bool {
        left.count == right.count ? left < right : left.count < right.count
    }
}
