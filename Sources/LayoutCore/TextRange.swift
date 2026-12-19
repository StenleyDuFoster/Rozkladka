import Foundation

public enum TextRange {
    /// Finds the token immediately before the caret on the same line.
    /// The caller can supply a bounded suffix of the text before the caret.
    public static func previousToken(in prefix: String, truncated: Bool = false) -> NSRange? {
        var start = prefix.endIndex
        while start > prefix.startIndex {
            let previous = prefix.index(before: start)
            let character = prefix[previous]
            if character.isNewline { return nil }
            if !character.isWhitespace { break }
            start = previous
        }
        let end = start
        while start > prefix.startIndex {
            let previous = prefix.index(before: start)
            if prefix[previous].isWhitespace { break }
            start = previous
        }
        guard start < end, !truncated || start > prefix.startIndex else { return nil }
        return NSRange(start..<end, in: prefix)
    }
}
