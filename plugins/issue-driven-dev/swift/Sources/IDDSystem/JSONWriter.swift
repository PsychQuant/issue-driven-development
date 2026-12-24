import IDDText

extension JSONValue {
    /// `json.dumps(value, ensure_ascii=…)`: `", "` and `": "` between the parts, the keys in their order.
    public func written(ascii: Bool = true) -> Str {
        var out: [UInt32] = []
        write(to: &out, ascii: ascii)
        return Str(units: out)
    }

    private func write(to out: inout [UInt32], ascii: Bool) {
        switch self {
        case .null: out += Str("null").units
        case .bool(let value): out += Str(value ? "true" : "false").units
        case .integer(let digits): out += digits.units
        case .number(let value): out += Str(Self.written(value)).units
        case .string(let text): Self.write(text, to: &out, ascii: ascii)
        case .array(let items):
            out.append(0x5B)
            for (index, item) in items.enumerated() {
                if index > 0 { out += [0x2C, 0x20] }
                item.write(to: &out, ascii: ascii)
            }
            out.append(0x5D)
        case .object(let object):
            out.append(0x7B)
            for (index, key) in object.keys.enumerated() {
                if index > 0 { out += [0x2C, 0x20] }
                Self.write(key, to: &out, ascii: ascii)
                out += [0x3A, 0x20]
                object[key]!.write(to: &out, ascii: ascii)
            }
            out.append(0x7D)
        }
    }

    private static func write(_ text: Str, to out: inout [UInt32], ascii: Bool) {
        out.append(0x22)
        for unit in text.units {
            switch unit {
            case 0x22, 0x5C: out += [0x5C, unit]
            case 0x08: out += [0x5C, 0x62]
            case 0x09: out += [0x5C, 0x74]
            case 0x0A: out += [0x5C, 0x6E]
            case 0x0C: out += [0x5C, 0x66]
            case 0x0D: out += [0x5C, 0x72]
            case 0x20...0x7E: out.append(unit)
            case 0x7F... where !ascii: out.append(unit)
            case 0x10000...:
                let rest = unit - 0x10000
                out += escaped(0xD800 + rest >> 10) + escaped(0xDC00 + rest & 0x3FF)
            default: out += escaped(unit)
            }
        }
        out.append(0x22)
    }

    private static func escaped(_ unit: UInt32) -> [UInt32] { Str(#"\u"# + Str.hex(unit, width: 4)).units }

    /// `repr(number)`, and the names that `json` has for the three values that are no numbers of JSON
    static func written(_ value: Double) -> String {
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
        // The digits of both languages are the shortest ones that give the same number; only their form differs.
        var text = Array(String(value))
        let sign = text.first == "-" ? "-" : ""
        if !sign.isEmpty { text.removeFirst() }
        var exponent = 0
        if let mark = text.firstIndex(of: "e") {
            exponent = Int(String(text[(mark + 1)...]).replacingPlus())!
            text.removeSubrange(mark...)
        }
        let point = text.firstIndex(of: ".") ?? text.count
        var digits = text.filter { $0 != "." }
        var place = point + exponent  // of the decimal point in the digits
        while digits.count > 1, digits[0] == "0" {
            digits.removeFirst()
            place -= 1
        }
        while digits.count > 1, digits.last == "0" { digits.removeLast() }
        if digits == ["0"] { return sign + "0.0" }
        if -4 < place && place <= 16 {
            if place <= 0 { return sign + "0." + String(repeating: "0", count: -place) + String(digits) }
            if digits.count <= place {
                return sign + String(digits) + String(repeating: "0", count: place - digits.count) + ".0"
            }
            return sign + String(digits[..<place]) + "." + String(digits[place...])
        }
        let power = place - 1
        let fraction = digits.count > 1 ? "." + String(digits[1...]) : ""
        let number = String(abs(power))
        return sign + String(digits[0]) + fraction + "e" + (power < 0 ? "-" : "+")
            + String(repeating: "0", count: max(0, 2 - number.count)) + number
    }
}

extension String {
    fileprivate func replacingPlus() -> String { first == "+" ? String(dropFirst()) : self }
}
