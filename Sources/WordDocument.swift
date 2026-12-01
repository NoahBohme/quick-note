import AppKit

/// Quick Note++: a Word file shown in the regular Quick Note editor.
@objc(WordDocument)
final class WordDocument: NSDocument {
    private var content = NSAttributedString(string: "", attributes: Style.body)
    private var editor: EditorWindowController? { windowControllers.first as? EditorWindowController }

    // Never overwrite a Word file behind your back; only save when you press ⌘S.
    override class var autosavesInPlace: Bool { false }

    override func makeWindowControllers() {
        addWindowController(EditorWindowController(
            content: content,
            banner: "Basic mode: saving keeps text, headers, bold and italic."))
    }

    override func data(ofType typeName: String) throws -> Data {
        try WordFormat.write(editor?.textView.textStorage ?? content)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        content = try WordFormat.read(data)
        editor?.load(content)
    }
}

/// Converts .docx to and from Quick Note's four styles.
enum WordFormat {
    static func read(_ data: Data) throws -> NSAttributedString {
        let raw = try NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
            documentAttributes: nil)
        return normalize(raw, paragraphs: paragraphStyles(data))
    }

    /// macOS's .docx import ignores paragraph styles like "Heading 1", so read them ourselves:
    /// every paragraph's text, and whether its style is a heading or title.
    static func paragraphStyles(_ data: Data) -> [(text: String, heading: Bool)] {
        (try? XLSX.withUnzipped(data) { dir -> [(text: String, heading: Bool)] in
            var headingStyles: Set<String> = []
            var styleId: String?
            SAX.run(try? Data(contentsOf: dir.appendingPathComponent("word/styles.xml")), start: { name, a in
                if name == "style" { styleId = a["w:styleId"] }
                guard let id = styleId else { return }
                if name == "name", let n = a["w:val"]?.lowercased(), n.hasPrefix("heading") || n == "title" {
                    headingStyles.insert(id)
                }
                if name == "outlineLvl", let level = Int(a["w:val"] ?? ""), level < 9 { headingStyles.insert(id) }
            })

            var paragraphs: [(text: String, heading: Bool)] = []
            var text = "", heading = false
            SAX.run(try? Data(contentsOf: dir.appendingPathComponent("word/document.xml")), start: { name, a in
                switch name {
                case "p": text = ""; heading = false
                case "pStyle": if headingStyles.contains(a["w:val"] ?? "") { heading = true }
                case "outlineLvl": if let level = Int(a["w:val"] ?? ""), level < 9 { heading = true }
                default: break
                }
            }, end: { name, t in
                if name == "t" { text += t }
                if name == "p" { paragraphs.append((text, heading)) }
            })
            return paragraphs
        }) ?? []
    }

    /// Maps any Word formatting onto Normal / Header / Bold / Italic.
    /// A paragraph counts as a header when its text is clearly bigger than the document's usual size.
    static func normalize(_ raw: NSAttributedString,
                          paragraphs: [(text: String, heading: Bool)] = []) -> NSAttributedString {
        let ns = raw.string as NSString
        var sizes: [CGFloat: Int] = [:]
        raw.enumerateAttribute(.font, in: NSRange(location: 0, length: raw.length)) { value, r, _ in
            sizes[(value as? NSFont)?.pointSize ?? 12, default: 0] += r.length
        }
        let baseSize = sizes.max { $0.value < $1.value }?.key ?? 12

        func squash(_ s: String) -> String {
            s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        }
        let styled = paragraphs.map { (text: squash($0.text), heading: $0.heading) }
        var cursor = 0

        let out = NSMutableAttributedString()
        var location = 0
        while location < ns.length {
            let para = ns.paragraphRange(for: NSRange(location: location, length: 0))
            var largest: CGFloat = 0
            raw.enumerateAttribute(.font, in: para) { value, r, _ in
                let text = ns.substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { largest = max(largest, (value as? NSFont)?.pointSize ?? baseSize) }
            }
            // Find the same paragraph in the .docx to see if its style is a heading.
            var styledHeading = false
            let text = squash(ns.substring(with: para))
            if !text.isEmpty,
               let i = styled.indices.dropFirst(cursor).prefix(30).first(where: { styled[$0].text == text }) {
                styledHeading = styled[i].heading
                cursor = i + 1
            }
            let isHeader = styledHeading || largest >= baseSize * 1.25

            raw.enumerateAttribute(.font, in: para) { value, r, _ in
                let text = ns.substring(with: r).replacingOccurrences(of: "\u{FFFC}", with: "") // drop images
                guard !text.isEmpty else { return }
                let attributes: [NSAttributedString.Key: Any]
                if isHeader {
                    attributes = Style.header
                } else {
                    let t = Style.traits(value as? NSFont)
                    attributes = Style.attributes(Style.bodyFont(bold: t.bold, italic: t.italic))
                }
                out.append(NSAttributedString(string: text, attributes: attributes))
            }
            location = NSMaxRange(para)
        }
        // Word always ends with a paragraph mark; don't show it as an extra empty line.
        if out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    static func write(_ text: NSAttributedString) throws -> Data {
        let out = NSMutableAttributedString(attributedString: text)
        let full = NSRange(location: 0, length: out.length)
        let fm = NSFontManager.shared

        // Use a font every Word install has, at Word-like sizes, in black (not the dark-mode text color).
        out.enumerateAttribute(.font, in: full) { value, r, _ in
            let font = value as? NSFont ?? Style.bodyFont
            let header = Style.isHeader(font)
            let t = Style.traits(font)
            var wordFont = NSFont(name: "Arial", size: header ? 18 : 11) ?? .systemFont(ofSize: header ? 18 : 11)
            if header || t.bold { wordFont = fm.convert(wordFont, toHaveTrait: .boldFontMask) }
            if t.italic && !header { wordFont = fm.convert(wordFont, toHaveTrait: .italicFontMask) }
            out.addAttribute(.font, value: wordFont, range: r)
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 6
        out.addAttributes([.foregroundColor: NSColor.black, .paragraphStyle: paragraph], range: full)

        return try out.data(from: full, documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
    }
}
