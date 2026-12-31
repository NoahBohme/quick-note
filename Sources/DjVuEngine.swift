import Foundation
import CoreGraphics
import CDjVu

/// Size of a page in pixels (already adjusted for the page's initial rotation).
struct PageInfo {
    var width: Int
    var height: Int
    var dpi: Int
    var rotation: Int   // 0...3, quarter turns counter-clockwise
}

/// A piece of hidden text with its bounding box in page pixels (origin bottom-left, unrotated).
struct TextWord {
    let text: String
    let rect: CGRect
}

enum DjVuError: LocalizedError {
    case openFailed(String)
    var errorDescription: String? {
        switch self { case .openFailed(let m): return "The DjVu file could not be opened. \(m)" }
    }
}

/// Thin wrapper around the djvulibre ddjvuapi. After init, every call must happen on `queue`.
final class DjVuEngine {
    let queue = DispatchQueue(label: "quicknote.djvu", qos: .userInitiated)
    private var ctx: OpaquePointer?
    private var doc: OpaquePointer?
    private var lastError: String?
    private var textCache: [Int: [TextWord]] = [:]
    private(set) var pages: [PageInfo] = []

    init(path: String) throws {
        ctx = ddjvu_context_create("QuickNote")
        guard let ctx else { throw DjVuError.openFailed("Could not create decoder context.") }
        ddjvu_cache_set_size(ctx, 64 * 1024 * 1024)
        doc = ddjvu_document_create_by_filename_utf8(ctx, path, 1)
        guard let doc else { throw DjVuError.openFailed("The file could not be read.") }

        while djr_document_status(doc).rawValue < DDJVU_JOB_OK.rawValue { pump(wait: true) }
        if djr_document_status(doc).rawValue >= DDJVU_JOB_FAILED.rawValue {
            throw DjVuError.openFailed(lastError ?? "It may be damaged or not a DjVu document.")
        }

        let n = Int(ddjvu_document_get_pagenum(doc))
        guard n > 0 else { throw DjVuError.openFailed("The document has no pages.") }
        pages.reserveCapacity(n)
        for i in 0..<n {
            var info = ddjvu_pageinfo_t()
            var st: ddjvu_status_t
            repeat {
                st = ddjvu_document_get_pageinfo_imp(doc, Int32(i), &info, UInt32(MemoryLayout<ddjvu_pageinfo_t>.size))
                if st.rawValue < DDJVU_JOB_OK.rawValue { pump(wait: true) }
            } while st.rawValue < DDJVU_JOB_OK.rawValue
            if st == DDJVU_JOB_OK && info.width > 0 && info.height > 0 {
                let rot = Int(info.rotation) & 3
                let (w, h) = rot % 2 == 1 ? (Int(info.height), Int(info.width)) : (Int(info.width), Int(info.height))
                pages.append(PageInfo(width: w, height: h, dpi: info.dpi > 0 ? Int(info.dpi) : 300, rotation: rot))
            } else {
                pages.append(PageInfo(width: 2550, height: 3300, dpi: 300, rotation: 0))
            }
        }
    }

    deinit {
        if let doc { djr_document_release(doc) }
        if let ctx { ddjvu_context_release(ctx) }
    }

    private func pump(wait: Bool) {
        guard let ctx else { return }
        if wait { ddjvu_message_wait(ctx) }
        while let msg = ddjvu_message_peek(ctx) {
            if msg.pointee.m_any.tag == DDJVU_ERROR, let m = msg.pointee.m_error.message {
                lastError = String(cString: m)
            }
            ddjvu_message_pop(ctx)
        }
    }

    /// Renders a whole page. `scale` = output pixels per page pixel. Call on `queue`.
    func renderPage(_ index: Int, scale: CGFloat) -> CGImage? {
        guard let doc, let page = ddjvu_page_create_by_pageno(doc, Int32(index)) else { return nil }
        defer { djr_page_release(page) }
        while djr_page_status(page).rawValue < DDJVU_JOB_OK.rawValue { pump(wait: true) }

        let pw = Int(ddjvu_page_get_width(page)), ph = Int(ddjvu_page_get_height(page))
        guard pw > 0, ph > 0 else { return nil }
        let w = max(1, Int((CGFloat(pw) * scale).rounded()))
        let h = max(1, Int((CGFloat(ph) * scale).rounded()))

        guard let fmt = ddjvu_format_create(DDJVU_FORMAT_RGB24, 0, nil) else { return nil }
        defer { ddjvu_format_release(fmt) }
        ddjvu_format_set_row_order(fmt, 1)
        ddjvu_format_set_y_direction(fmt, 1)

        let rowSize = w * 3
        var pagerect = ddjvu_rect_t(x: 0, y: 0, w: UInt32(w), h: UInt32(h))
        var renderrect = pagerect
        var data = Data(repeating: 255, count: rowSize * h)   // white if nothing gets drawn
        _ = data.withUnsafeMutableBytes { buf in
            ddjvu_page_render(page, DDJVU_RENDER_COLOR, &pagerect, &renderrect, fmt,
                              UInt(rowSize), buf.baseAddress!.assumingMemoryBound(to: CChar.self))
        }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: rowSize,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Hidden (OCR) text of a page, word by word. Call on `queue`.
    func pageText(_ index: Int) -> [TextWord] {
        if let cached = textCache[index] { return cached }
        guard let doc else { return [] }
        let dummy = OpaquePointer(bitPattern: 2)   // miniexp_dummy
        var exp: OpaquePointer?
        while true {
            exp = ddjvu_document_get_pagetext(doc, Int32(index), "word")
            if exp == dummy { pump(wait: true) } else { break }
        }
        var words: [TextWord] = []
        if let exp {
            collect(exp, into: &words)
            ddjvu_miniexp_release(doc, exp)
        }
        textCache[index] = words
        return words
    }

    /// Plain text of a page (lines joined by newlines where possible). Call on `queue`.
    func plainText(_ index: Int) -> String {
        let words = pageText(index)
        var out = ""
        var lastY: CGFloat?
        for w in words {
            if let ly = lastY { out += abs(w.rect.midY - ly) > w.rect.height * 0.6 ? "\n" : " " }
            out += w.text
            lastY = w.rect.midY
        }
        return out
    }

    private func collect(_ e: OpaquePointer?, into words: inout [TextWord]) {
        guard let e, miniexp_consp(e) != 0 else { return }
        var p = miniexp_cdr(e)
        var c: [Int32] = []
        for _ in 0..<4 {
            let v = miniexp_car(p)
            guard miniexp_numberp(v) != 0 else { return }
            c.append(miniexp_to_int(v))
            p = miniexp_cdr(p)
        }
        let rect = CGRect(x: CGFloat(c[0]), y: CGFloat(c[1]),
                          width: CGFloat(c[2] - c[0]), height: CGFloat(c[3] - c[1]))
        while miniexp_consp(p) != 0 {
            let item = miniexp_car(p)
            if miniexp_stringp(item) != 0, let s = miniexp_to_str(item) {
                let t = String(cString: s).trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { words.append(TextWord(text: t, rect: rect)) }
            } else {
                collect(item, into: &words)
            }
            p = miniexp_cdr(p)
        }
    }

    /// Finds `query` in a page's text; returns one array of rects per match. Call on `queue`.
    func find(_ query: String, onPage index: Int) -> [[CGRect]] {
        let words = pageText(index)
        guard !words.isEmpty else { return [] }
        var text = ""
        var spans: [(Int, Int)] = []
        for w in words {
            let start = (text as NSString).length
            text += w.text
            spans.append((start, (text as NSString).length))
            text += " "
        }
        let ns = text as NSString
        var results: [[CGRect]] = []
        var range = NSRange(location: 0, length: ns.length)
        while range.length > 0 {
            let r = ns.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: range)
            if r.location == NSNotFound { break }
            let rects = zip(spans, words).compactMap { span, w in
                span.0 < NSMaxRange(r) && span.1 > r.location ? w.rect : nil
            }
            if !rects.isEmpty { results.append(rects) }
            let next = NSMaxRange(r)
            range = NSRange(location: next, length: ns.length - next)
        }
        return results
    }
}
