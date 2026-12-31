import AppKit

private extension NSToolbarItem.Identifier {
    static let nav = NSToolbarItem.Identifier("nav")
    static let page = NSToolbarItem.Identifier("page")
    static let zoom = NSToolbarItem.Identifier("zoom")
    static let search = NSToolbarItem.Identifier("search")
}

/// Quick Note++: a read-only DjVu reader with search, zoom and page navigation.
final class DjVuWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSTextFieldDelegate {
    let engine: DjVuEngine
    let fileURL: URL?
    let pagesView: DjVuPagesView
    private let scrollView = NSScrollView()
    private let pageField = NSTextField()
    private let pageCountLabel = NSTextField(labelWithString: "")
    private var searchItem: NSSearchToolbarItem?

    private var matches: [(page: Int, rects: [CGRect])] = []
    private var matchIndex = -1
    private var lastQuery = ""
    private var searchToken = 0
    private var searchCancelled = DjVuSearchFlag()

    private var lastPageKey: String? { fileURL.map { "lastPage:" + $0.path } }

    init(engine: DjVuEngine, fileURL: URL?) {
        self.engine = engine
        self.fileURL = fileURL
        self.pagesView = DjVuPagesView(engine: engine)

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 900)
        let h = min(screen.height * 0.92, 1200)
        let w = min(screen.width * 0.8, h * 0.82)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 420, height: 320)
        window.toolbarStyle = .unified
        window.tabbingMode = .preferred
        super.init(window: window)
        window.delegate = self

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .underPageBackgroundColor
        scrollView.documentView = pagesView
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true
        window.contentView = scrollView

        NotificationCenter.default.addObserver(self, selector: #selector(clipScrolled), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(clipResized), name: NSView.frameDidChangeNotification, object: scrollView.contentView)

        pageField.alignment = .right
        pageField.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        pageField.target = self
        pageField.action = #selector(pageFieldEntered(_:))
        pageField.delegate = self
        pageField.translatesAutoresizingMaskIntoConstraints = false
        pageField.widthAnchor.constraint(equalToConstant: 52).isActive = true
        pageCountLabel.stringValue = "of \(engine.pages.count)"
        pageCountLabel.textColor = .secondaryLabelColor

        let toolbar = NSToolbar(identifier: "QuickNoteDjVuToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar

        pagesView.onPageChange = { [weak self] p in self?.pageChanged(p) }
        window.center()
        window.setFrameAutosaveName("QuickNoteDjVuWindow")
        pagesView.relayout()
        pageChanged(0)

        if let key = lastPageKey {
            let saved = UserDefaults.standard.integer(forKey: key)
            if saved > 0 { DispatchQueue.main.async { self.pagesView.goToPage(saved) } }
        }
        window.makeFirstResponder(pagesView)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { NotificationCenter.default.removeObserver(self) }

    // MARK: State

    private func pageChanged(_ p: Int) {
        pageField.stringValue = "\(p + 1)"
        if matches.isEmpty { window?.subtitle = "Page \(p + 1) of \(engine.pages.count)" }
    }

    @objc private func clipScrolled() { pagesView.updateCurrentPage() }

    @objc private func clipResized() {
        if pagesView.fitMode != .none || pagesView.frame.width <= scrollView.contentView.bounds.width + 1 {
            pagesView.relayout()
        }
    }

    func windowWillClose(_ notification: Notification) {
        searchCancelled.cancel()
        if let key = lastPageKey { UserDefaults.standard.set(pagesView.currentPage, forKey: key) }
    }

    // MARK: Toolbar

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.nav, .page, .flexibleSpace, .zoom, .search]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar) + [.space]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        func sym(_ n: String, _ d: String) -> NSImage { NSImage(systemSymbolName: n, accessibilityDescription: d)! }
        switch id {
        case .nav:
            let seg = NSSegmentedControl(images: [sym("chevron.up", "Previous Page"), sym("chevron.down", "Next Page")],
                                         trackingMode: .momentary, target: self, action: #selector(navSegment(_:)))
            seg.setToolTip("Previous Page", forSegment: 0)
            seg.setToolTip("Next Page", forSegment: 1)
            let item = NSToolbarItem(itemIdentifier: id)
            item.view = seg
            item.label = "Page"
            return item
        case .page:
            let stack = NSStackView(views: [pageField, pageCountLabel])
            stack.spacing = 6
            let item = NSToolbarItem(itemIdentifier: id)
            item.view = stack
            item.label = "Go to Page"
            return item
        case .zoom:
            let seg = NSSegmentedControl(images: [sym("minus.magnifyingglass", "Zoom Out"),
                                                  sym("arrow.left.and.right", "Fit Width"),
                                                  sym("rectangle.portrait", "Fit Page"),
                                                  sym("plus.magnifyingglass", "Zoom In")],
                                         trackingMode: .momentary, target: self, action: #selector(zoomSegment(_:)))
            for (i, t) in ["Zoom Out", "Fit Width", "Fit Page", "Zoom In"].enumerated() { seg.setToolTip(t, forSegment: i) }
            let item = NSToolbarItem(itemIdentifier: id)
            item.view = seg
            item.label = "Zoom"
            return item
        case .search:
            let item = NSSearchToolbarItem(itemIdentifier: id)
            item.searchField.placeholderString = "Search text"
            item.searchField.sendsWholeSearchString = true
            item.searchField.sendsSearchStringImmediately = false
            item.searchField.target = self
            item.searchField.action = #selector(searchEntered(_:))
            item.preferredWidthForSearchField = 220
            searchItem = item
            return item
        default:
            return nil
        }
    }

    @objc private func navSegment(_ s: NSSegmentedControl) {
        s.selectedSegment == 0 ? previousPage(s) : nextPage(s)
    }

    @objc private func zoomSegment(_ s: NSSegmentedControl) {
        switch s.selectedSegment {
        case 0: zoomOut(s)
        case 1: fitWidth(s)
        case 2: fitPage(s)
        default: zoomIn(s)
        }
    }

    @objc private func pageFieldEntered(_ f: NSTextField) {
        if let n = Int(f.stringValue.trimmingCharacters(in: .whitespaces)) { pagesView.goToPage(n - 1) }
        pageChanged(pagesView.currentPage)
        window?.makeFirstResponder(pagesView)
    }

    // MARK: Menu actions (found through the responder chain)

    @objc func nextPage(_ sender: Any?) { pagesView.goToPage(pagesView.currentPage + 1) }
    @objc func previousPage(_ sender: Any?) { pagesView.goToPage(pagesView.currentPage - 1) }
    @objc func goToPagePrompt(_ sender: Any?) { window?.makeFirstResponder(pageField) }
    @objc func zoomIn(_ sender: Any?) { pagesView.setZoom(pagesView.zoom * 1.25) }
    @objc func zoomOut(_ sender: Any?) { pagesView.setZoom(pagesView.zoom / 1.25) }
    @objc func zoomToFit(_ sender: Any?) { fitWidth(sender) } // same menu item as the PDF reader
    @objc func fitWidth(_ sender: Any?) { pagesView.setFit(.width) }
    @objc func fitPage(_ sender: Any?) { pagesView.setFit(.page) }

    /// Edit → Find uses the same menu items as the note editor.
    @objc func performFindPanelAction(_ sender: Any?) {
        switch (sender as? NSMenuItem).flatMap({ NSTextFinder.Action(rawValue: $0.tag) }) {
        case .nextMatch: stepMatch(+1)
        case .previousMatch: stepMatch(-1)
        default: searchItem?.beginSearchInteraction()
        }
    }

    /// ⌘C copies the text of the page you're on.
    @objc func copy(_ sender: Any?) {
        let page = pagesView.currentPage
        engine.queue.async { [engine] in
            let text = engine.plainText(page)
            DispatchQueue.main.async {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self.window?.subtitle = text.isEmpty ? "Page \(page + 1) has no text layer" : "Copied text of page \(page + 1)"
            }
        }
    }

    // MARK: Search

    @objc private func searchEntered(_ f: NSSearchField) {
        let q = f.stringValue.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if q == lastQuery && !matches.isEmpty { stepMatch(NSEvent.modifierFlags.contains(.shift) ? -1 : 1); return }
        runSearch(q)
    }

    private func runSearch(_ query: String) {
        searchCancelled.cancel()
        lastQuery = query
        matches = []
        matchIndex = -1
        pagesView.highlights = [:]
        pagesView.activeHighlight = nil
        guard !query.isEmpty else { pageChanged(pagesView.currentPage); return }

        let flag = DjVuSearchFlag()
        searchCancelled = flag
        let start = pagesView.currentPage
        let n = engine.pages.count
        window?.subtitle = "Searching…"
        engine.queue.async { [engine] in
            var found: [(Int, [CGRect])] = []
            for i in 0..<n {
                if flag.isCancelled { return }
                for m in engine.find(query, onPage: i) { found.append((i, m)) }
                if i % 25 == 24 {
                    let done = i + 1
                    DispatchQueue.main.async { if !flag.isCancelled { self.window?.subtitle = "Searching… page \(done) of \(n)" } }
                }
            }
            DispatchQueue.main.async {
                guard !flag.isCancelled else { return }
                self.matches = found.map { (page: $0.0, rects: $0.1) }
                var hl: [Int: [CGRect]] = [:]
                for m in found { hl[m.0, default: []] += m.1 }
                self.pagesView.highlights = hl
                if found.isEmpty {
                    self.window?.subtitle = "No matches for “\(query)”"
                    NSSound.beep()
                } else {
                    self.matchIndex = (found.firstIndex { $0.0 >= start } ?? 0) - 1
                    self.stepMatch(+1)
                }
            }
        }
    }

    private func stepMatch(_ d: Int) {
        guard !matches.isEmpty else {
            if !lastQuery.isEmpty { NSSound.beep() } else { searchItem?.beginSearchInteraction() }
            return
        }
        matchIndex = (matchIndex + d + matches.count) % matches.count
        let m = matches[matchIndex]
        pagesView.activeHighlight = m
        pagesView.reveal(page: m.page, rects: m.rects)
        window?.subtitle = "Match \(matchIndex + 1) of \(matches.count) — page \(m.page + 1)"
    }
}

final class DjVuSearchFlag {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
}
