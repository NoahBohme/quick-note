import AppKit
// Opens a real DjVu file through the document class and checks pages, rendering, text and search.
_ = NSApplication.shared
var failures = 0
func check(_ name: String, _ cond: Bool, _ extra: String = "") { print((cond ? "✓ " : "✗ ") + name + (cond ? "" : "  → " + extra)); if !cond { failures += 1 } }

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let controller = DocumentController()
check("type of .djvu files", (try? controller.typeForContents(of: url)) == PlusPlus.djvuType)
let doc = try! DjVuDocument(contentsOf: url, ofType: PlusPlus.djvuType)
doc.makeWindowControllers()
let wc = doc.windowControllers.first as! DjVuWindowController
let engine = wc.engine
check("pages", engine.pages.count == 3, "\(engine.pages.count)")
for i in engine.pages.indices {
    let image = engine.queue.sync { engine.renderPage(i, scale: 0.25) }
    let bytes = image?.dataProvider?.data as Data? ?? Data()
    check("page \(i + 1) renders with content", Set(bytes).count > 1)
}
let text = engine.queue.sync { engine.plainText(0) }
check("text layer", !text.isEmpty)
if let word = text.split(whereSeparator: \.isWhitespace).first {
    check("search finds “\(word)”", !engine.queue.sync { engine.find(String(word), onPage: 0) }.isEmpty)
}
wc.nextPage(nil)
check("next page", wc.pagesView.currentPage == 1, "\(wc.pagesView.currentPage)")
check("a DjVu file can't be saved over", !doc.validateUserInterfaceItem(NSMenuItem(title: "", action: #selector(NSDocument.save(_:)), keyEquivalent: "")))

let junk = FileManager.default.temporaryDirectory.appendingPathComponent("broken.djvu")
try! Data("not a djvu file".utf8).write(to: junk)
check("a broken file gives an error", (try? DjVuDocument(contentsOf: junk, ofType: PlusPlus.djvuType)) == nil)
exit(failures == 0 ? 0 : 1)
