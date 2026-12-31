import AppKit

/// A text view that only knows four styles: Normal, Header, Bold and Italic.
final class NoteTextView: NSTextView {
    var onStyleChange: (() -> Void)?

    // MARK: Paste and drop

    // Pasted or dropped text comes in as plain text, so foreign fonts never sneak in.
    // AppKit's own pasteAsPlainText does nothing when readablePasteboardTypes is narrowed,
    // so read the pasteboard and insert the text ourselves.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string, .rtf, .rtfd, .fileURL, .URL] }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { readablePasteboardTypes }

    override func paste(_ sender: Any?) { insertPlainText(from: .general) }
    override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
    override func pasteAsRichText(_ sender: Any?) { paste(sender) }

    // Drag and drop and the Services menu come through here.
    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        insertPlainText(from: pboard)
    }

    @discardableResult
    func insertPlainText(from pboard: NSPasteboard) -> Bool {
        guard isEditable, let text = Self.plainText(from: pboard), !text.isEmpty else { return false }
        breakUndoCoalescing() // a paste is its own undo step, separate from typing
        insertText(text, replacementRange: selectedRange())
        breakUndoCoalescing()
        return true
    }

    /// The text on a pasteboard: plain text if there is any, otherwise the text of rich content or a link.
    static func plainText(from pboard: NSPasteboard) -> String? {
        let items = pboard.pasteboardItems ?? []
        let strings = items.compactMap { $0.string(forType: .string) }
        var text = strings.isEmpty ? pboard.string(forType: .string) : strings.joined(separator: "\n")
        if text == nil, let data = pboard.data(forType: .rtf) {
            text = NSAttributedString(rtf: data, documentAttributes: nil)?.string
        }
        if text == nil, let data = pboard.data(forType: .rtfd) {
            text = NSAttributedString(rtfd: data, documentAttributes: nil)?.string
        }
        if text == nil, let urls = pboard.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            text = urls.map { $0.isFileURL ? $0.path : $0.absoluteString }.joined(separator: "\n")
        }
        return text?
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FFFC}", with: "") // placeholders for images
    }

    // Pressing Return at the end of a header goes back to normal text.
    override func insertNewline(_ sender: Any?) {
        let wasHeader = Style.isHeader(typingAttributes[.font] as? NSFont)
        super.insertNewline(sender)
        if wasHeader {
            typingAttributes = Style.body
            onStyleChange?()
        }
    }

    var currentFont: NSFont {
        let sel = selectedRange()
        if sel.length == 0 || sel.location >= (textStorage?.length ?? 0) {
            return typingAttributes[.font] as? NSFont ?? Style.bodyFont
        }
        return textStorage?.attribute(.font, at: sel.location, effectiveRange: nil) as? NSFont ?? Style.bodyFont
    }

    // MARK: Style commands (used by the toolbar and the Format menu)

    @objc func toggleBoldStyle(_ sender: Any?) { toggle(.boldFontMask, name: "Bold") }
    @objc func toggleItalicStyle(_ sender: Any?) { toggle(.italicFontMask, name: "Italic") }

    @objc func applyHeaderStyle(_ sender: Any?) {
        let para = (string as NSString).paragraphRange(for: selectedRange())
        if para.length > 0 {
            edit(para, name: "Header") { $0.addAttributes(Style.header, range: para) }
        }
        typingAttributes = Style.header
        onStyleChange?()
    }

    @objc func applyNormalStyle(_ sender: Any?) {
        let sel = selectedRange()
        let para = (string as NSString).paragraphRange(for: sel)
        if para.length > 0 {
            edit(para, name: "Normal Text") { ts in
                ts.enumerateAttribute(.font, in: para) { value, r, _ in
                    if Style.isHeader(value as? NSFont) { ts.addAttributes(Style.body, range: r) }
                }
                if sel.length > 0 { ts.addAttributes(Style.body, range: sel) }
            }
        }
        typingAttributes = Style.body
        onStyleChange?()
    }

    private func toggle(_ trait: NSFontTraitMask, name: String) {
        let fm = NSFontManager.shared
        let sel = selectedRange()

        if sel.length == 0 {
            let font = typingAttributes[.font] as? NSFont ?? Style.bodyFont
            guard !Style.isHeader(font) else { return }
            let has = fm.traits(of: font).contains(trait)
            typingAttributes[.font] = has ? fm.convert(font, toNotHaveTrait: trait) : fm.convert(font, toHaveTrait: trait)
            onStyleChange?()
            return
        }

        guard let ts = textStorage else { return }
        var allHaveIt = true, anyBody = false
        ts.enumerateAttribute(.font, in: sel) { value, _, _ in
            let font = value as? NSFont ?? Style.bodyFont
            if Style.isHeader(font) { return }
            anyBody = true
            if !fm.traits(of: font).contains(trait) { allHaveIt = false }
        }
        guard anyBody else { return }

        edit(sel, name: name) { ts in
            ts.enumerateAttribute(.font, in: sel) { value, r, _ in
                let font = value as? NSFont ?? Style.bodyFont
                if Style.isHeader(font) { return }
                let newFont = allHaveIt ? fm.convert(font, toNotHaveTrait: trait) : fm.convert(font, toHaveTrait: trait)
                ts.addAttribute(.font, value: newFont, range: r)
            }
        }
        onStyleChange?()
    }

    /// Wraps an attribute change so it is undoable and marks the document as edited.
    private func edit(_ range: NSRange, name: String, _ body: (NSTextStorage) -> Void) {
        guard let ts = textStorage, shouldChangeText(in: range, replacementString: nil) else { return }
        ts.beginEditing()
        body(ts)
        ts.endEditing()
        didChangeText()
        undoManager?.setActionName(name)
    }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let font = currentFont
        let header = Style.isHeader(font)
        let t = Style.traits(font)
        switch item.action {
        case #selector(applyNormalStyle(_:)): item.state = header ? .off : .on; return true
        case #selector(applyHeaderStyle(_:)): item.state = header ? .on : .off; return true
        case #selector(toggleBoldStyle(_:)): item.state = !header && t.bold ? .on : .off; return !header
        case #selector(toggleItalicStyle(_:)): item.state = !header && t.italic ? .on : .off; return !header
        default: return super.validateMenuItem(item)
        }
    }
}
