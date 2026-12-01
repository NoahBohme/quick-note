import AppKit

/// The four text styles Quick Note knows about, and the fonts that draw them.
enum Style {
    static let bodySize: CGFloat = 15
    static let headerSize: CGFloat = 24

    static var bodyFont: NSFont { .systemFont(ofSize: bodySize) }
    static var headerFont: NSFont { .systemFont(ofSize: headerSize, weight: .bold) }

    /// Headers are told apart from body text by size alone.
    static func isHeader(_ font: NSFont?) -> Bool {
        (font?.pointSize ?? bodySize) > (bodySize + headerSize) / 2
    }

    static func traits(_ font: NSFont?) -> (bold: Bool, italic: Bool) {
        guard let font else { return (false, false) }
        let t = NSFontManager.shared.traits(of: font)
        return (t.contains(.boldFontMask), t.contains(.italicFontMask))
    }

    static func bodyFont(bold: Bool, italic: Bool) -> NSFont {
        let fm = NSFontManager.shared
        var font = bodyFont
        if bold { font = fm.convert(font, toHaveTrait: .boldFontMask) }
        if italic { font = fm.convert(font, toHaveTrait: .italicFontMask) }
        return font
    }

    static let paragraph: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 4
        p.paragraphSpacing = 6
        return p
    }()

    static func attributes(_ font: NSFont) -> [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: NSColor.textColor, .paragraphStyle: paragraph]
    }

    static var body: [NSAttributedString.Key: Any] { attributes(bodyFont) }
    static var header: [NSAttributedString.Key: Any] { attributes(headerFont) }
}
