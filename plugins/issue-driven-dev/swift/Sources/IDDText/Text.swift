/// Text the way the Python programs read it. Swift compares and splits by grapheme cluster: `"\r\n"` is one
/// character there, and `é` equals `e` with a combining accent. Python works on code points, and so does this.
public enum Text {
    /// The parts between U+000A, like `text.split("\n")`: no other line ending counts, and a final line feed leaves an
    /// empty last part.
    public static func lines(_ text: String) -> [String] {
        text.unicodeScalars
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { String($0) }
    }

    /// True when both hold the same Unicode scalars, like `==` in Python.
    public static func same(_ left: String, _ right: String) -> Bool {
        left.utf8.elementsEqual(right.utf8)
    }
}
