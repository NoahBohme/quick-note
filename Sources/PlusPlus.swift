import AppKit

/// Quick Note++ is an optional mode (off by default) that lets Quick Note open
/// Word (.docx) and Excel (.xlsx) files with only the most basic features.
enum PlusPlus {
    static let defaultsKey = "QuickNotePlusPlus"
    static let changed = Notification.Name("QuickNotePlusPlusChanged")

    static let wordType = "org.openxmlformats.wordprocessingml.document"
    static let excelType = "org.openxmlformats.spreadsheetml.sheet"
    static let types: Set<String> = [wordType, excelType]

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

/// Keeps Word and Excel files out unless Quick Note++ is turned on.
final class DocumentController: NSDocumentController {
    override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument {
        if PlusPlus.types.contains(typeName) && !PlusPlus.isEnabled {
            let alert = NSAlert()
            alert.messageText = "Turn on Quick Note++?"
            alert.informativeText = "“\(url.lastPathComponent)” is a Word or Excel file. Quick Note++ can open it with basic editing: "
                + "text, headers, bold and italic for Word, and cell values and formulas for Excel."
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

final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()
    private let checkbox = NSButton(checkboxWithTitle: "Enable Quick Note++", target: nil, action: nil)

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 180),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Settings"
        super.init(window: window)

        checkbox.target = self
        checkbox.action = #selector(toggled)
        checkbox.font = .systemFont(ofSize: 13, weight: .semibold)

        let info = NSTextField(wrappingLabelWithString:
            "Open and edit Word (.docx) and Excel (.xlsx) files with just the basics:\n"
            + "• Word: text, headers, bold and italic\n"
            + "• Excel: cell values, formulas and multiple sheets\n\n"
            + "Everything else in the file (images, tables, colors, charts, cell formatting) "
            + "is left out when you save, so keep a copy of important files.")
        info.font = .systemFont(ofSize: 12)
        info.textColor = .secondaryLabelColor
        info.preferredMaxLayoutWidth = 380

        let stack = NSStackView(views: [checkbox, info])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 22, right: 24)
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.center()

        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: PlusPlus.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func refresh() { checkbox.state = PlusPlus.isEnabled ? .on : .off }
    @objc private func toggled() { PlusPlus.isEnabled = checkbox.state == .on }
}
