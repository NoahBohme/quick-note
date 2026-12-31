import AppKit
// Drives the real editor (document + window + text view) without a screen.
_ = NSApplication.shared
var failures = 0
func check(_ name: String, _ cond: Bool, _ extra: String = "") { print((cond ? "✓ " : "✗ ") + name + (cond ? "" : "  → " + extra)); if !cond { failures += 1 } }

let doc = NoteDocument()
doc.makeWindowControllers()
let wc = doc.windowControllers.first as! EditorWindowController
let tv = wc.textView
check("text view uses the document's undo manager", tv.undoManager === doc.undoManager)
doc.undoManager?.groupsByEvent = false
func step(_ f: () -> Void) { doc.undoManager?.beginUndoGrouping(); f(); doc.undoManager?.endUndoGrouping() }
func save() -> String { String(data: try! doc.data(ofType: "com.noahbohme.quicknote.note"), encoding: .utf8)! }

check("new note is empty", save() == "")
step { tv.insertText("Groceries", replacementRange: tv.selectedRange()) }
step { tv.applyHeaderStyle(nil) }
check("header", save() == "# Groceries", save())
doc.undoManager?.beginUndoGrouping()
tv.insertNewline(nil)
tv.insertText("buy ", replacementRange: tv.selectedRange())
tv.toggleBoldStyle(nil); tv.insertText("eggs", replacementRange: tv.selectedRange()); tv.toggleBoldStyle(nil)
tv.insertText(" and ", replacementRange: tv.selectedRange())
tv.toggleItalicStyle(nil); tv.insertText("milk", replacementRange: tv.selectedRange())
check("return after header goes back to normal; typing bold/italic", save() == "# Groceries\nbuy **eggs** and *milk*", save())

// select "buy" and make it bold, then normal
let ns = tv.string as NSString
doc.undoManager?.endUndoGrouping()
tv.setSelectedRange(ns.range(of: "buy")); step { tv.toggleBoldStyle(nil) }
check("bold a selection", save() == "# Groceries\n**buy** **eggs** and *milk*", save())
tv.setSelectedRange(NSRange(location: ns.range(of: "buy").location, length: ns.length - ns.range(of: "buy").location)); step { tv.applyNormalStyle(nil) }
check("normal clears selection", save() == "# Groceries\nbuy eggs and milk", save())
tv.setSelectedRange(NSRange(location: 2, length: 0)); step { tv.applyNormalStyle(nil) }
check("normal turns header off", save() == "Groceries\nbuy eggs and milk", save())
tv.undoManager?.undo()
check("undo works", save() == "# Groceries\nbuy eggs and milk", save())
RunLoop.main.run(until: Date().addingTimeInterval(0.3))
check("document marked edited", doc.isDocumentEdited)

// paste and drop (on a private pasteboard, so your clipboard is left alone)
let pasteDoc = NoteDocument()
pasteDoc.makeWindowControllers()
let ptv = (pasteDoc.windowControllers.first as! EditorWindowController).textView
let pb = NSPasteboard(name: NSPasteboard.Name("quicknote-tests"))
func pasted(_ fill: () -> Void) -> String {
    pb.clearContents(); fill()
    ptv.string = ""; ptv.typingAttributes = Style.body
    _ = ptv.readSelection(from: pb, type: .string)
    return ptv.string
}
let big = NSAttributedString(string: "rich", attributes: [.font: NSFont.boldSystemFont(ofSize: 40)])
let all = NSRange(location: 0, length: big.length)
check("paste plain text", pasted { pb.setString("hello æøå", forType: .string) } == "hello æøå")
check("paste Windows line endings", pasted { pb.setString("a\r\nb\rc", forType: .string) } == "a\nb\nc")
check("paste rich text as plain", pasted { pb.setData(big.rtf(from: all, documentAttributes: [:])!, forType: .rtf) } == "rich")
check("pasted text gets the note's font",
      (ptv.textStorage!.attribute(.font, at: 0, effectiveRange: nil) as? NSFont) == Style.bodyFont)
check("paste a link", pasted { pb.writeObjects([NSURL(string: "https://example.com")!]) } == "https://example.com")
check("drop a file gives its path", pasted { pb.writeObjects([NSURL(fileURLWithPath: "/etc/hosts")]) } == "/etc/hosts")
_ = pasted { pb.setString("XX", forType: .string) }
RunLoop.main.run(until: Date().addingTimeInterval(0.1))
ptv.string = "one two three"
ptv.undoManager?.removeAllActions() // setting the text directly leaves stale undo steps
ptv.setSelectedRange(NSRange(location: 4, length: 3))
ptv.insertPlainText(from: pb)
check("paste replaces the selection", ptv.string == "one XX three", ptv.string)
RunLoop.main.run(until: Date().addingTimeInterval(0.1))
ptv.undoManager?.undo()
check("paste can be undone", ptv.string == "one two three", ptv.string)
pb.releaseGlobally()

// save to disk and reopen
let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("test.qnote")
try! doc.write(to: url, ofType: "com.noahbohme.quicknote.note")
let doc2 = try! NoteDocument(contentsOf: url, ofType: "com.noahbohme.quicknote.note")
doc2.makeWindowControllers()
check("reopen from disk", String(data: try! doc2.data(ofType: ""), encoding: .utf8) == "# Groceries\nbuy eggs and milk")
let bytes = (try! Data(contentsOf: url)).count
check("tiny file (\(bytes) bytes)", bytes < 40)
exit(failures == 0 ? 0 : 1)
