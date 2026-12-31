import AppKit

/// Thread-safe set of page indexes the view currently wants rendered.
final class DjVuWantedPages {
    private var set = Set<Int>()
    private let lock = NSLock()
    func replace(_ s: Set<Int>) { lock.lock(); set = s; lock.unlock() }
    func contains(_ i: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return set.contains(i) }
}

/// Continuous vertical list of pages, rendered lazily on the engine queue.
final class DjVuPagesView: NSView {
    enum FitMode { case none, width, page }

    let engine: DjVuEngine
    var onPageChange: ((Int) -> Void)?

    private(set) var zoom: CGFloat = 1
    var fitMode: FitMode = .width
    private(set) var pageRects: [CGRect] = []
    private(set) var currentPage = 0

    /// Search highlights in page-pixel coordinates.
    var highlights: [Int: [CGRect]] = [:] { didSet { needsDisplay = true } }
    var activeHighlight: (page: Int, rects: [CGRect])? { didSet { needsDisplay = true } }

    private let margin: CGFloat = 20
    private let gap: CGFloat = 14
    private var baseSizes: [CGSize] = []   // page size in points at 100 %
    private var cache: [Int: (image: CGImage, scale: CGFloat)] = [:]
    private var pending = Set<Int>()
    private let wanted = DjVuWantedPages()

    init(engine: DjVuEngine) {
        self.engine = engine
        baseSizes = engine.pages.map {
            let dpi = CGFloat($0.dpi)
            return CGSize(width: CGFloat($0.width) / dpi * 72, height: CGFloat($0.height) / dpi * 72)
        }
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    private var clipView: NSClipView? { enclosingScrollView?.contentView }
    var pageCount: Int { baseSizes.count }

    // MARK: Layout & zoom

    private func fittedZoom(_ mode: FitMode) -> CGFloat? {
        guard let clip = clipView, !baseSizes.isEmpty else { return nil }
        let maxW = baseSizes.map(\.width).max() ?? 1
        let zw = (clip.bounds.width - 2 * margin) / maxW
        switch mode {
        case .none: return nil
        case .width: return max(0.05, zw)
        case .page:
            let s = baseSizes[min(currentPage, baseSizes.count - 1)]
            return max(0.05, min((clip.bounds.width - 2 * margin) / s.width, (clip.bounds.height - 2 * gap) / s.height))
        }
    }

    /// Recomputes page rectangles, keeping the reading position stable.
    func relayout() {
        let anchor = readingAnchor()
        if let z = fittedZoom(fitMode) { zoom = z }
        let clipW = clipView?.bounds.width ?? 0
        let sizes = baseSizes.map { CGSize(width: ($0.width * zoom).rounded(), height: ($0.height * zoom).rounded()) }
        let totalW = max(clipW, (sizes.map(\.width).max() ?? 0) + 2 * margin)
        var y = margin
        pageRects = sizes.map { s in
            defer { y += s.height + gap }
            return CGRect(x: ((totalW - s.width) / 2).rounded(), y: y, width: s.width, height: s.height)
        }
        setFrameSize(NSSize(width: totalW, height: y - gap + margin))
        restore(anchor)
        needsDisplay = true
    }

    func setZoom(_ z: CGFloat) {
        fitMode = .none
        zoom = min(max(z, 0.1), 8)
        relayout()
    }

    func setFit(_ mode: FitMode) {
        fitMode = mode
        relayout()
        if mode == .page { goToPage(currentPage) }
    }

    private func readingAnchor() -> (page: Int, fy: CGFloat, fx: CGFloat)? {
        guard !pageRects.isEmpty, let clip = clipView else { return nil }
        let v = clip.bounds
        let r = pageRects[currentPage]
        return (currentPage, (v.minY - r.minY) / r.height, v.midX / max(bounds.width, 1))
    }

    private func restore(_ a: (page: Int, fy: CGFloat, fx: CGFloat)?) {
        guard let a, let clip = clipView, a.page < pageRects.count else { return }
        let r = pageRects[a.page]
        let v = clip.bounds
        scrollTo(NSPoint(x: a.fx * bounds.width - v.width / 2, y: r.minY + a.fy * r.height))
    }

    private func scrollTo(_ p: NSPoint) {
        guard let clip = clipView, let sv = enclosingScrollView else { return }
        let v = clip.bounds
        let x = min(max(0, p.x), max(0, bounds.width - v.width))
        let y = min(max(0, p.y), max(0, bounds.height - v.height))
        clip.scroll(to: NSPoint(x: x, y: y))
        sv.reflectScrolledClipView(clip)
    }

    // MARK: Navigation

    func goToPage(_ i: Int) {
        guard !pageRects.isEmpty else { return }
        let i = min(max(i, 0), pageRects.count - 1)
        let r = pageRects[i]
        var y = r.minY - gap / 2
        if fitMode == .page, let clip = clipView { y = r.midY - clip.bounds.height / 2 }
        scrollTo(NSPoint(x: clipView?.bounds.minX ?? 0, y: y))
        updateCurrentPage()
    }

    func reveal(page: Int, rects: [CGRect]) {
        guard page < pageRects.count, let clip = clipView, let first = rects.first else { return }
        let u = rects.reduce(first) { $0.union($1) }
        let vr = viewRect(forPageRect: u, page: page)
        let v = clip.bounds
        if !v.insetBy(dx: 0, dy: v.height * 0.15).contains(vr) {
            scrollTo(NSPoint(x: v.contains(vr) ? v.minX : vr.midX - v.width / 2, y: vr.midY - v.height / 2))
        }
        updateCurrentPage()
    }

    func scrollBy(_ dy: CGFloat) {
        guard let clip = clipView else { return }
        scrollTo(NSPoint(x: clip.bounds.minX, y: clip.bounds.minY + dy))
    }

    func updateCurrentPage() {
        guard let v = clipView?.bounds, !pageRects.isEmpty else { return }
        let probe = v.minY + v.height * 0.35
        var lo = 0, hi = pageRects.count - 1
        while lo < hi {   // first page whose bottom edge is below the probe line
            let mid = (lo + hi) / 2
            if pageRects[mid].maxY + gap / 2 < probe { lo = mid + 1 } else { hi = mid }
        }
        if lo != currentPage { currentPage = lo; onPageChange?(lo) }
    }

    private func visibleRange(in rect: NSRect) -> ClosedRange<Int>? {
        guard !pageRects.isEmpty else { return nil }
        var lo = 0, hi = pageRects.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if pageRects[mid].maxY < rect.minY { lo = mid + 1 } else { hi = mid }
        }
        var end = lo
        while end + 1 < pageRects.count && pageRects[end + 1].minY <= rect.maxY { end += 1 }
        return pageRects[lo].minY <= rect.maxY ? lo...end : nil
    }

    // MARK: Drawing

    private func viewRect(forPageRect pr: CGRect, page: Int) -> CGRect {
        let r = pageRects[page]
        let info = engine.pages[page]
        let sx = r.width / CGFloat(info.width), sy = r.height / CGFloat(info.height)
        return CGRect(x: r.minX + pr.minX * sx, y: r.minY + (CGFloat(info.height) - pr.maxY) * sy,
                      width: pr.width * sx, height: pr.height * sy)
    }

    private func desiredScale(_ i: Int) -> CGFloat {
        let backing = window?.backingScaleFactor ?? 2
        let info = engine.pages[i]
        var s = pageRects[i].width * backing / CGFloat(info.width)
        let maxPixels: CGFloat = 24_000_000
        let px = CGFloat(info.width * info.height) * s * s
        if px > maxPixels { s *= sqrt(maxPixels / px) }
        return s
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        dirtyRect.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let vis = visibleRect
        if let range = visibleRange(in: vis) {
            var w = Set(range)
            if range.upperBound + 1 < pageRects.count { w.insert(range.upperBound + 1) }
            if range.lowerBound > 0 { w.insert(range.lowerBound - 1) }
            wanted.replace(w)
        }

        guard let range = visibleRange(in: dirtyRect) else { return }
        for i in range {
            let r = pageRects[i]
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: NSColor.black.withAlphaComponent(0.3).cgColor)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(r)
            ctx.restoreGState()

            let target = desiredScale(i)
            if let c = cache[i] {
                ctx.saveGState()
                ctx.interpolationQuality = .high
                ctx.translateBy(x: r.minX, y: r.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(c.image, in: CGRect(origin: .zero, size: r.size))
                ctx.restoreGState()
                if abs(c.scale - target) / target > 0.02 { request(i, scale: target) }
            } else {
                request(i, scale: target)
            }

            if engine.pages[i].rotation == 0 {
                if let hs = highlights[i] {
                    NSColor.systemYellow.withAlphaComponent(0.35).setFill()
                    for h in hs { NSBezierPath(rect: viewRect(forPageRect: h, page: i).insetBy(dx: -1, dy: -1)).fill() }
                }
                if let a = activeHighlight, a.page == i {
                    NSColor.systemOrange.withAlphaComponent(0.55).setFill()
                    for h in a.rects {
                        NSBezierPath(roundedRect: viewRect(forPageRect: h, page: i).insetBy(dx: -2, dy: -2), xRadius: 2, yRadius: 2).fill()
                    }
                }
            }
        }
        // Prefetch the page after the visible ones.
        if let vr = visibleRange(in: vis), vr.upperBound + 1 < pageRects.count, cache[vr.upperBound + 1] == nil {
            request(vr.upperBound + 1, scale: desiredScale(vr.upperBound + 1))
        }
    }

    private func request(_ i: Int, scale: CGFloat) {
        guard !pending.contains(i) else { return }
        pending.insert(i)
        let engine = self.engine, wanted = self.wanted
        engine.queue.async { [weak self] in
            let image = wanted.contains(i) ? engine.renderPage(i, scale: scale) : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.pending.remove(i)
                if let image {
                    self.cache[i] = (image, scale)
                    self.evict()
                    if i < self.pageRects.count { self.setNeedsDisplay(self.pageRects[i].insetBy(dx: -8, dy: -8)) }
                }
            }
        }
    }

    private func evict() {
        guard let vr = visibleRange(in: visibleRect) else { return }
        let keep = (vr.lowerBound - 3)...(vr.upperBound + 3)
        for k in cache.keys where !keep.contains(k) { cache.removeValue(forKey: k) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    // MARK: Input

    override func magnify(with event: NSEvent) {
        setZoom(zoom * (1 + event.magnification))
    }

    override func keyDown(with e: NSEvent) {
        let page = clipView?.bounds.height ?? 400
        switch Int(e.keyCode) {
        case 123: goToPage(currentPage - 1)                       // ←
        case 124: goToPage(currentPage + 1)                       // →
        case 125: scrollBy(48)                                    // ↓
        case 126: scrollBy(-48)                                   // ↑
        case 49: scrollBy(e.modifierFlags.contains(.shift) ? -page * 0.9 : page * 0.9)  // space
        case 121: scrollBy(page * 0.9)                            // page down
        case 116: scrollBy(-page * 0.9)                           // page up
        case 115: goToPage(0)                                     // home
        case 119: goToPage(pageRects.count - 1)                   // end
        default: super.keyDown(with: e)
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }
}
