import AppKit
import PDFKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build()
        MainMenu.updatePlusPlusItems()
        NotificationCenter.default.addObserver(forName: PlusPlus.changed, object: nil, queue: .main) { _ in
            MainMenu.updatePlusPlusItems()
        }
    }

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.showWindow(sender)
        SettingsWindowController.shared.window?.makeKeyAndOrderFront(sender)
    }

    @objc func newWordDocument(_ sender: Any?) {
        (NSDocumentController.shared as? DocumentController)?.openUntitled(ofType: PlusPlus.wordType)
    }

    @objc func newSpreadsheet(_ sender: Any?) {
        (NSDocumentController.shared as? DocumentController)?.openUntitled(ofType: PlusPlus.excelType)
    }

    // Clicking the app always gives you a fresh note.
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }
}

enum MainMenu {
    static let plusPlusTag = 900
    private static weak var fileMenu: NSMenu?

    /// "New Word Document" and "New Spreadsheet" only show when Quick Note++ is on.
    static func updatePlusPlusItems() {
        for item in fileMenu?.items ?? [] where item.tag == plusPlusTag { item.isHidden = !PlusPlus.isEnabled }
    }

    static func build() -> NSMenu {
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: "About Quick Note", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings(_:)), keyEquivalent: ",")
        app.addItem(withTitle: "Use Quick Note as Default…", action: #selector(AppDelegate.showSettings(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Quick Note", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Quick Note", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(app, titled: "Quick Note", to: main)

        let file = NSMenu(title: "File")
        file.addItem(withTitle: "New Note", action: #selector(NSDocumentController.newDocument(_:)), keyEquivalent: "n")
        let word = file.addItem(withTitle: "New Word Document", action: #selector(AppDelegate.newWordDocument(_:)), keyEquivalent: "")
        word.tag = plusPlusTag
        let excel = file.addItem(withTitle: "New Spreadsheet", action: #selector(AppDelegate.newSpreadsheet(_:)), keyEquivalent: "")
        excel.tag = plusPlusTag
        file.addItem(withTitle: "Open…", action: #selector(NSDocumentController.openDocument(_:)), keyEquivalent: "o")
        let recent = NSMenu(title: "Open Recent")
        recent.addItem(withTitle: "Clear Menu", action: #selector(NSDocumentController.clearRecentDocuments(_:)), keyEquivalent: "")
        file.addItem(withTitle: "Open Recent", action: nil, keyEquivalent: "").submenu = recent
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        file.addItem(withTitle: "Save…", action: #selector(NSDocument.save(_:)), keyEquivalent: "s")
        file.addItem(withTitle: "Duplicate", action: #selector(NSDocument.duplicate(_:)), keyEquivalent: "S")
        file.addItem(withTitle: "Rename…", action: #selector(NSDocument.rename(_:)), keyEquivalent: "")
        file.addItem(withTitle: "Move To…", action: #selector(NSDocument.move(_:)), keyEquivalent: "")
        file.addItem(withTitle: "Revert to Saved", action: #selector(NSDocument.revertToSaved(_:)), keyEquivalent: "")
        add(file, to: main)
        fileMenu = file

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let find = NSMenu(title: "Find")
        for (title, key, action) in [("Find…", "f", NSTextFinder.Action.showFindInterface),
                                     ("Find Next", "g", .nextMatch),
                                     ("Find Previous", "G", .previousMatch)] {
            find.addItem(withTitle: title, action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: key)
                .tag = action.rawValue
        }
        edit.addItem(withTitle: "Find", action: nil, keyEquivalent: "").submenu = find
        add(edit, to: main)

        let format = NSMenu(title: "Format")
        format.addItem(withTitle: "Normal Text", action: #selector(NoteTextView.applyNormalStyle(_:)), keyEquivalent: "0")
        format.addItem(withTitle: "Header", action: #selector(NoteTextView.applyHeaderStyle(_:)), keyEquivalent: "1")
        format.addItem(.separator())
        format.addItem(withTitle: "Bold", action: #selector(NoteTextView.toggleBoldStyle(_:)), keyEquivalent: "b")
        format.addItem(withTitle: "Italic", action: #selector(NoteTextView.toggleItalicStyle(_:)), keyEquivalent: "i")
        add(format, to: main)

        let view = NSMenu(title: "View")
        view.addItem(withTitle: "Zoom In", action: #selector(PDFView.zoomIn(_:)), keyEquivalent: "+")
        view.addItem(withTitle: "Zoom Out", action: #selector(PDFView.zoomOut(_:)), keyEquivalent: "-")
        view.addItem(withTitle: "Zoom to Fit", action: #selector(PDFWindowController.zoomToFit(_:)), keyEquivalent: "9")
        view.addItem(withTitle: "Fit Page", action: #selector(DjVuWindowController.fitPage(_:)), keyEquivalent: "8")
        view.addItem(.separator())
        view.addItem(withTitle: "Go to Page…", action: #selector(DjVuWindowController.goToPagePrompt(_:)), keyEquivalent: "g")
            .keyEquivalentModifierMask = [.command, .option]
        add(view, to: main)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        add(window, to: main)
        NSApp.windowsMenu = window

        return main
    }

    private static func add(_ menu: NSMenu, titled title: String? = nil, to main: NSMenu) {
        let item = NSMenuItem(title: title ?? menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        main.addItem(item)
    }
}

let app = NSApplication.shared
_ = DocumentController() // the first one created becomes NSDocumentController.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
