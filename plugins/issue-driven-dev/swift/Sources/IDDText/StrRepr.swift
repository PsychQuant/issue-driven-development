extension Str {
    /// `repr(text)`, which is `{text!r}` in an f-string.
    public var repr: Str {
        let quote: UInt32 = units.contains(0x27) && !units.contains(0x22) ? 0x22 : 0x27
        var out: [UInt32] = [quote]
        for unit in units {
            switch unit {
            case quote, 0x5C: out += [0x5C, unit]
            case 0x09: out += Str(#"\t"#).units
            case 0x0A: out += Str(#"\n"#).units
            case 0x0D: out += Str(#"\r"#).units
            case 0x20...0x7E: out.append(unit)
            case _ where Self.isPrintable(unit): out.append(unit)
            case ...0xFF: out += Str(#"\x"# + Self.hex(unit, width: 2)).units
            case ...0xFFFF: out += Str(#"\u"# + Self.hex(unit, width: 4)).units
            default: out += Str(#"\U"# + Self.hex(unit, width: 8)).units
            }
        }
        out.append(quote)
        return Str(units: out)
    }

    /// Small hexadecimal digits, at least `width` of them.
    public static func hex(_ number: UInt32, width: Int) -> String {
        let digits = String(number, radix: 16)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }

    /// `character.isprintable()` with the characters of Unicode 15.0, which is what Python 3.12 has.
    static func isPrintable(_ unit: UInt32) -> Bool {
        if unit == 0x20 { return true }
        guard let properties = Unicode.Scalar(unit)?.properties, let age = properties.age, age <= (15, 0) else {
            return false
        }
        switch properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return false
        default: return true
        }
    }
}

extension [Str] {
    /// `repr` of a list of strings
    public var repr: Str { "[" + map(\.repr).joined(", ") + "]" }
}
