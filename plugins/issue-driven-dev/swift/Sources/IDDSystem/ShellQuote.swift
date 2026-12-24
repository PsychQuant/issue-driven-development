import IDDText

extension Str {
    /// `shlex.quote(text)`
    public var quotedForShell: Str {
        if isEmpty { return "''" }
        let plain = units.allSatisfy { unit in
            switch unit {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A: true
            default: Str("_@%+=:,./-").units.contains(unit)
            }
        }
        return plain ? self : "'" + replacing("'", with: "'\"'\"'") + "'"
    }
}
