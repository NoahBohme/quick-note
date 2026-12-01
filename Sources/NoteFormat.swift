import AppKit

/// The `.qnote` file format: plain UTF-8 text with three tiny rules.
///
///     # A line starting with "# " is a header
///     **bold**, *italic*, ***bold italic***
///     \*  \#  \\   a backslash makes the next character literal
///
/// Lines are separated by "\n". That's the whole format.
enum NoteFormat {

    // MARK: Writing

    static func serialize(_ text: NSAttributedString) -> String {
        let ns = text.string as NSString
        var lines: [String] = []
        var start = 0
        while true {
            let search = NSRange(location: start, length: ns.length - start)
            let newline = ns.range(of: "\n", options: [], range: search)
            let end = newline.location == NSNotFound ? ns.length : newline.location
            lines.append(serializeLine(text, NSRange(location: start, length: end - start)))
            if newline.location == NSNotFound { break }
            start = end + 1
        }
        return lines.joined(separator: "\n")
    }

    private static func serializeLine(_ text: NSAttributedString, _ range: NSRange) -> String {
        guard range.length > 0 else { return "" }
        let line = text.attributedSubstring(from: range)
        let firstFont = line.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        if Style.isHeader(firstFont) {
            return "# " + escape(line.string, atLineStart: false)
        }

        // Merge neighbouring runs that share the same bold/italic state.
        var segments: [(text: String, bold: Bool, italic: Bool)] = []
        line.enumerateAttribute(.font, in: NSRange(location: 0, length: line.length)) { value, r, _ in
            let t = Style.traits(value as? NSFont)
            let piece = (line.string as NSString).substring(with: r)
            if let last = segments.last, last.bold == t.bold, last.italic == t.italic {
                segments[segments.count - 1].text += piece
            } else {
                segments.append((piece, t.bold, t.italic))
            }
        }

        var out = ""
        for (i, seg) in segments.enumerated() {
            let mark = seg.bold && seg.italic ? "***" : seg.bold ? "**" : seg.italic ? "*" : ""
            out += mark + escape(seg.text, atLineStart: i == 0 && mark.isEmpty) + mark
        }
        return out
    }

    private static func escape(_ s: String, atLineStart: Bool) -> String {
        var out = ""
        for (i, ch) in s.enumerated() {
            if ch == "\\" || ch == "*" || (ch == "#" && i == 0 && atLineStart) {
                out.append("\\")
            }
            out.append(ch)
        }
        return out
    }

    // MARK: Reading

    static func parse(_ source: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let lines = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        for (i, line) in lines.enumerated() {
            var lineAttributes = Style.body
            if line.hasPrefix("# ") {
                lineAttributes = Style.header
                out.append(NSAttributedString(string: unescape(line.dropFirst(2)), attributes: lineAttributes))
            } else {
                parseInline(line, into: out)
            }
            if i < lines.count - 1 {
                out.append(NSAttributedString(string: "\n", attributes: lineAttributes))
            }
        }
        return out
    }

    private static func parseInline(_ line: String, into out: NSMutableAttributedString) {
        var bold = false, italic = false
        var buffer = ""
        func flush() {
            guard !buffer.isEmpty else { return }
            let font = Style.bodyFont(bold: bold, italic: italic)
            out.append(NSAttributedString(string: buffer, attributes: Style.attributes(font)))
            buffer = ""
        }

        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count {
                buffer.append(chars[i + 1])
                i += 2
            } else if c == "*" {
                var stars = 0
                while i < chars.count, chars[i] == "*" { stars += 1; i += 1 }
                flush()
                // *** toggles both, ** toggles bold, * toggles italic.
                while stars >= 3 { bold.toggle(); italic.toggle(); stars -= 3 }
                if stars == 2 { bold.toggle() } else if stars == 1 { italic.toggle() }
            } else {
                buffer.append(c)
                i += 1
            }
        }
        flush()
    }

    private static func unescape(_ s: Substring) -> String {
        var out = ""
        var escaping = false
        for ch in s {
            if escaping { out.append(ch); escaping = false }
            else if ch == "\\" { escaping = true }
            else { out.append(ch) }
        }
        if escaping { out.append("\\") }
        return out
    }
}
