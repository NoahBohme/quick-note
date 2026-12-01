import AppKit
import PDFKit

/// Quick Note++: a simple, read-only PDF reader.
@objc(PDFViewerDocument)
final class PDFViewerDocument: NSDocument {
    private(set) var pdf: PDFDocument?

    override class var autosavesInPlace: Bool { false }

    override func makeWindowControllers() {
        addWindowController(PDFWindowController(pdf: pdf))
    }

    override func read(from data: Data, ofType typeName: String) throws {
        guard let document = PDFDocument(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        if document.isLocked && !Self.unlock(document) { throw CocoaError(.userCancelled) }
        pdf = document
        (windowControllers.first as? PDFWindowController)?.show(document)
    }

    // Only used by File → Duplicate; PDFs are opened as "Viewer", so they can't be edited or saved over.
    override func data(ofType typeName: String) throws -> Data {
        guard let data = pdf?.dataRepresentation() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    /// Asks for the password of a protected PDF.
    private static func unlock(_ document: PDFDocument) -> Bool {
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        while true {
            let alert = NSAlert()
            alert.messageText = "This PDF is password protected"
            alert.informativeText = "Enter the password to open it."
            alert.accessoryView = field
            alert.addButton(withTitle: "Open")
            alert.addButton(withTitle: "Cancel")
            alert.window.initialFirstResponder = field
            guard alert.runModal() == .alertFirstButtonReturn else { return false }
            if document.unlock(withPassword: field.stringValue) { return true }
            field.stringValue = ""
        }
    }
}

final class PDFWindowController: NSWindowController, NSToolbarDelegate {
    let pdfView = PDFView()
    private let pageLabel = NSTextField(labelWithString: "")
    private let zoomControl: NSSegmentedControl
    private static let pageItem = NSToolbarItem.Identifier("page")
    private static let zoomItem = NSToolbarItem.Identifier("zoom")

    init(pdf: PDFDocument?) {
        let visible = NSScreen.main?.visibleFrame.height ?? 900
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: min(980, visible - 60)),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 360, height: 300)
        window.toolbarStyle = .unified

        let images = ["minus.magnifyingglass", "plus.magnifyingglass", "arrow.up.left.and.down.right.magnifyingglass"]
            .map { NSImage(systemSymbolName: $0, accessibilityDescription: nil)! }
        zoomControl = NSSegmentedControl(images: images, trackingMode: .momentary, target: nil, action: nil)

        super.init(window: window)

        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true
        pdfView.autoScales = true
        pdfView.backgroundColor = .underPageBackgroundColor
        window.contentView = pdfView
        window.initialFirstResponder = pdfView

        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        pageLabel.textColor = .secondaryLabelColor
        zoomControl.target = self
        zoomControl.action = #selector(zoomClicked(_:))
        zoomControl.setToolTip("Zoom out  ⌘−", forSegment: 0)
        zoomControl.setToolTip("Zoom in  ⌘+", forSegment: 1)
        zoomControl.setToolTip("Fit to window  ⌘9", forSegment: 2)

        let toolbar = NSToolbar(identifier: "QuickNotePDFToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar

        NotificationCenter.default.addObserver(self, selector: #selector(updatePage),
                                               name: .PDFViewPageChanged, object: pdfView)
        if let pdf { show(pdf) }
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ pdf: PDFDocument) {
        pdfView.document = pdf
        pdfView.autoScales = true
        updatePage()
    }

    @objc private func updatePage() {
        guard let doc = pdfView.document, let page = pdfView.currentPage else { pageLabel.stringValue = ""; return }
        pageLabel.stringValue = "Page \(doc.index(for: page) + 1) of \(doc.pageCount)"
    }

    @objc private func zoomClicked(_ sender: NSSegmentedControl) {
        switch sender.selectedSegment {
        case 0: pdfView.zoomOut(sender)
        case 1: pdfView.zoomIn(sender)
        default: zoomToFit(sender)
        }
    }

    @objc func zoomToFit(_ sender: Any?) { pdfView.autoScales = true }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.pageItem, Self.zoomItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        switch id {
        case Self.pageItem: item.view = pageLabel; item.label = "Page"
        case Self.zoomItem: item.view = zoomControl; item.label = "Zoom"
        default: return nil
        }
        return item
    }
}
