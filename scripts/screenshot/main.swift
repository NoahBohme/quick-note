import AppKit
// Renders a sample note offscreen to docs/screenshot.png (used in the README).
let app = NSApplication.shared
app.appearance = NSAppearance(named: .aqua)
let doc = NoteDocument()
try! doc.read(from: Data("""
# Monday standup
Ship the **new onboarding** flow before Friday.
Ask Sam about the *pricing page* copy.

# Ideas
A tiny notes app that does ***one thing well***.
Keep the file format so simple you could read it in TextEdit.
""".utf8), ofType: "com.noahbohme.quicknote.note")
doc.fileURL = URL(fileURLWithPath: "/tmp/Standup.qnote")
doc.makeWindowControllers()
let wc = doc.windowControllers.first as! EditorWindowController
let win = wc.window!
win.setContentSize(NSSize(width: 640, height: 430))
let tv = wc.textView
tv.setSelectedRange(NSRange(location: 40, length: 0))
win.orderFront(nil)
RunLoop.main.run(until: Date().addingTimeInterval(0.6))
let frameView = win.contentView!.superview!
let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)!
frameView.cacheDisplay(in: frameView.bounds, to: rep)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print("wrote", CommandLine.arguments[1])
