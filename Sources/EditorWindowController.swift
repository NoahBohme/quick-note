import AppKit

final class EditorWindowController: NSWindowController, NSToolbarDelegate, NSTextViewDelegate {
    let textView: NoteTextView
    private let styleControl = NSSegmentedControl(labels: ["Normal", "Header"], trackingMode: .selectOne,
                                                  target: nil, action: nil)
    private let emphasisControl: NSSegmentedControl

    private static let styleItem = NSToolbarItem.Identifier("style")
    private static let emphasisItem = NSToolbarItem.Identifier("emphasis")

    init(content: NSAttributedString, banner: String? = nil) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 360, height: 240)
        window.toolbarStyle = .unified

        let scroll = NSScrollView(frame: window.contentLayoutRect)
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.autoresizingMask = [.width, .height]

        let tv = NoteTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        tv.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: .greatestFiniteMagnitude)
        tv.textContainerInset = NSSize(width: 44, height: 28)
        tv.isRichText = true
        tv.importsGraphics = false
        tv.usesFontPanel = false
        tv.usesRuler = false
        tv.allowsUndo = true
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.drawsBackground = true
        tv.backgroundColor = .textBackgroundColor
        scroll.documentView = tv
        window.contentView = scroll
        textView = tv

        let bold = NSImage(systemSymbolName: "bold", accessibilityDescription: "Bold")!
        let italic = NSImage(systemSymbolName: "italic", accessibilityDescription: "Italic")!
        emphasisControl = NSSegmentedControl(images: [bold, italic], trackingMode: .selectAny,
                                             target: nil, action: nil)

        super.init(window: window)

        styleControl.target = self
        styleControl.action = #selector(styleClicked(_:))
        styleControl.setToolTip("Normal text  ⌘0", forSegment: 0)
        styleControl.setToolTip("Header  ⌘1", forSegment: 1)
        emphasisControl.target = self
        emphasisControl.action = #selector(emphasisClicked(_:))
        emphasisControl.setToolTip("Bold  ⌘B", forSegment: 0)
        emphasisControl.setToolTip("Italic  ⌘I", forSegment: 1)

        let toolbar = NSToolbar(identifier: "QuickNoteToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        tv.delegate = self
        tv.onStyleChange = { [weak self] in self?.refreshToolbar() }
        load(content)
        if let banner { window.addTitlebarAccessoryViewController(PlusPlus.banner(banner)) }
        window.center()
        window.makeFirstResponder(tv)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func load(_ content: NSAttributedString) {
        textView.textStorage?.setAttributedString(content)
        textView.typingAttributes = Style.body
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        refreshToolbar()
    }

    // MARK: Toolbar

    @objc private func styleClicked(_ sender: NSSegmentedControl) {
        if sender.selectedSegment == 1 { textView.applyHeaderStyle(sender) } else { textView.applyNormalStyle(sender) }
        window?.makeFirstResponder(textView)
        refreshToolbar()
    }

    @objc private func emphasisClicked(_ sender: NSSegmentedControl) {
        if sender.selectedSegment == 0 { textView.toggleBoldStyle(sender) } else { textView.toggleItalicStyle(sender) }
        window?.makeFirstResponder(textView)
        refreshToolbar()
    }

    func refreshToolbar() {
        let font = textView.currentFont
        let header = Style.isHeader(font)
        let t = Style.traits(font)
        styleControl.selectedSegment = header ? 1 : 0
        emphasisControl.setSelected(!header && t.bold, forSegment: 0)
        emphasisControl.setSelected(!header && t.italic, forSegment: 1)
        emphasisControl.isEnabled = !header
    }

    func textViewDidChangeSelection(_ notification: Notification) { refreshToolbar() }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.styleItem, Self.emphasisItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        switch id {
        case Self.styleItem: item.view = styleControl; item.label = "Style"
        case Self.emphasisItem: item.view = emphasisControl; item.label = "Emphasis"
        default: return nil
        }
        return item
    }
}
