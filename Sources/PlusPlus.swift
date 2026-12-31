import AppKit
import UniformTypeIdentifiers

/// Quick Note++ is an optional mode (off by default) that lets Quick Note open
/// Word (.docx), Excel (.xlsx), PDF and DjVu files with only the most basic features.
enum PlusPlus {
    static let defaultsKey = "QuickNotePlusPlus"
    static let changed = Notification.Name("QuickNotePlusPlusChanged")

    static let wordType = "org.openxmlformats.wordprocessingml.document"
    static let excelType = "org.openxmlformats.spreadsheetml.sheet"
    static let pdfType = "com.adobe.pdf"
    static let djvuType = "org.djvuzone.djvu"
    static let noteType = "com.noahbohme.quicknote.note"
    static let types: Set<String> = [wordType, excelType, pdfType, djvuType]

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: defaultsKey)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// A slim strip under the toolbar reminding you what gets kept when saving.
    static func banner(_ text: String) -> NSTitlebarAccessoryViewController {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        let badge = NSTextField(labelWithString: "Quick Note++")
        badge.font = .systemFont(ofSize: 11, weight: .semibold)
        badge.textColor = .controlAccentColor
        badge.translatesAutoresizingMaskIntoConstraints = false

        let view = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 24))
        view.addSubview(badge)
        view.addSubview(label)
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            badge.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -14),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        let vc = NSTitlebarAccessoryViewController()
        vc.view = view
        vc.layoutAttribute = .bottom
        return vc
    }
}

/// Keeps Word, Excel, PDF and DjVu files out unless Quick Note++ is turned on.
final class DocumentController: NSDocumentController {
    // Another app may claim .djvu files under a different type name; always treat them as ours.
    override func typeForContents(of url: URL) throws -> String {
        if ["djvu", "djv"].contains(url.pathExtension.lowercased()) { return PlusPlus.djvuType }
        return try super.typeForContents(of: url)
    }

    override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument {
        if PlusPlus.types.contains(typeName) && !PlusPlus.isEnabled {
            let alert = NSAlert()
            alert.messageText = "Turn on Quick Note++?"
            alert.informativeText = "“\(url.lastPathComponent)” is a Word, Excel, PDF or DjVu file. Quick Note++ can open it "
                + "with just the basics: text and the four styles for Word, values and formulas for Excel, and reading for PDF and DjVu."
            alert.addButton(withTitle: "Turn On")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { throw CocoaError(.userCancelled) }
            PlusPlus.isEnabled = true
        }
        return try super.makeDocument(withContentsOf: url, ofType: typeName)
    }

    override func beginOpenPanel(_ openPanel: NSOpenPanel, forTypes inTypes: [String]?,
                                 completionHandler: @escaping (Int) -> Void) {
        super.beginOpenPanel(openPanel, forTypes: filtered(inTypes), completionHandler: completionHandler)
    }

    override func runModalOpenPanel(_ openPanel: NSOpenPanel, forTypes types: [String]?) -> Int {
        super.runModalOpenPanel(openPanel, forTypes: filtered(types))
    }

    private func filtered(_ types: [String]?) -> [String]? {
        PlusPlus.isEnabled ? types : types?.filter { !PlusPlus.types.contains($0) }
    }

    func openUntitled(ofType type: String) {
        do {
            let doc = try makeUntitledDocument(ofType: type)
            addDocument(doc)
            doc.makeWindowControllers()
            doc.showWindows()
        } catch {
            NSApp.presentError(error)
        }
    }
}

/// One file type Quick Note can be the default app for.
struct DefaultAppType {
    let title: String
    let uti: String
    let needsPlusPlus: Bool

    static let all = [
        DefaultAppType(title: "Notes (.qnote)", uti: PlusPlus.noteType, needsPlusPlus: false),
        DefaultAppType(title: "PDF documents (.pdf)", uti: PlusPlus.pdfType, needsPlusPlus: true),
        DefaultAppType(title: "DjVu documents (.djvu)", uti: PlusPlus.djvuType, needsPlusPlus: true),
        DefaultAppType(title: "Word documents (.docx)", uti: PlusPlus.wordType, needsPlusPlus: true),
        DefaultAppType(title: "Excel spreadsheets (.xlsx)", uti: PlusPlus.excelType, needsPlusPlus: true),
    ]

    var isAvailable: Bool { !needsPlusPlus || PlusPlus.isEnabled }

    /// Is Quick Note the app that opens this type when you double-click a file?
    var isDefault: Bool {
        guard let type = UTType(uti), let app = NSWorkspace.shared.urlForApplication(toOpen: type) else { return false }
        return Bundle(url: app)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }

    /// macOS may ask you to confirm the change.
    func makeDefault(completion: @escaping (Error?) -> Void) {
        guard let type = UTType(uti) else { return completion(nil) }
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type) { error in
            DispatchQueue.main.async { completion(error) }
        }
    }
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private let checkbox = NSButton(checkboxWithTitle: "Enable Quick Note++", target: nil, action: nil)
    private let useAllButton = NSButton(title: "Use Quick Note as Default", target: nil, action: nil)
    private var rows: [(type: DefaultAppType, label: NSTextField, button: NSButton)] = []

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Settings"
        super.init(window: window)
        window.delegate = self

        // Quick Note++
        checkbox.target = self
        checkbox.action = #selector(toggled)
        checkbox.font = .systemFont(ofSize: 13, weight: .semibold)
        let info = Self.note(
            "Open Word, Excel, PDF and DjVu files with just the basics:\n"
            + "• Word (.docx): text, headers, bold and italic\n"
            + "• Excel (.xlsx): cell values, formulas and multiple sheets\n"
            + "• PDF: read, zoom, select and copy text\n"
            + "• DjVu: read, zoom, search and copy a page's text\n\n"
            + "Anything else in Word and Excel files (images, tables, colors, charts, cell formatting) "
            + "is left out when you save, so keep a copy of important files.")

        // Default app
        let heading = NSTextField(labelWithString: "Default App")
        heading.font = .systemFont(ofSize: 13, weight: .semibold)
        let defaultInfo = Self.note("Choose which files open in Quick Note when you double-click them in Finder.")
        let grid = NSGridView(numberOfColumns: 2, rows: 0)
        grid.rowSpacing = 6
        grid.columnSpacing = 16
        for type in DefaultAppType.all {
            let label = NSTextField(labelWithString: type.title)
            let button = NSButton(title: "Make Default", target: self, action: #selector(makeOneDefault(_:)))
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.tag = rows.count
            grid.addRow(with: [label, button])
            rows.append((type, label, button))
        }
        grid.column(at: 0).width = 220
        useAllButton.target = self
        useAllButton.action = #selector(makeAllDefault)
        useAllButton.bezelStyle = .rounded
        useAllButton.keyEquivalent = "\r"

        let separator = NSBox()
        separator.boxType = .separator

        let stack = NSStackView(views: [checkbox, info, separator, heading, defaultInfo, grid, useAllButton])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.setCustomSpacing(18, after: info)
        stack.setCustomSpacing(18, after: separator)
        stack.setCustomSpacing(16, after: grid)
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 22, right: 24)
        separator.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -48).isActive = true
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.center()

        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: PlusPlus.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private static func note(_ text: String) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: 12)
        field.textColor = .secondaryLabelColor
        field.preferredMaxLayoutWidth = 400
        return field
    }

    // The default app can change outside Quick Note, so check again whenever Settings comes forward.
    func windowDidBecomeKey(_ notification: Notification) { refresh() }

    @objc func refresh() {
        checkbox.state = PlusPlus.isEnabled ? .on : .off
        var anyToChange = false
        for row in rows {
            let available = row.type.isAvailable
            let isDefault = row.type.isDefault
            row.label.textColor = available ? .labelColor : .tertiaryLabelColor
            row.button.title = isDefault ? "✓ Default" : "Make Default"
            row.button.isEnabled = available && !isDefault
            row.button.toolTip = available ? nil : "Turn on Quick Note++ first"
            if available && !isDefault { anyToChange = true }
        }
        useAllButton.isEnabled = anyToChange
        useAllButton.title = anyToChange ? "Use Quick Note as Default" : "Quick Note Is the Default"
    }

    @objc private func toggled() { PlusPlus.isEnabled = checkbox.state == .on }

    @objc private func makeOneDefault(_ sender: NSButton) {
        rows[sender.tag].type.makeDefault { [weak self] error in
            if let error { NSApp.presentError(error) }
            self?.refresh()
        }
    }

    /// Makes Quick Note the default for every type that's turned on, one after another.
    @objc private func makeAllDefault() {
        var pending = rows.map(\.type).filter { $0.isAvailable && !$0.isDefault }
        func next() {
            guard !pending.isEmpty else { refresh(); return }
            pending.removeFirst().makeDefault { [weak self] error in
                if let error { NSApp.presentError(error); self?.refresh(); return }
                next()
            }
        }
        next()
    }
}
