import AppKit
// Renders a sample note offscreen to docs/screenshot.png (used in the README).
let app = NSApplication.shared
app.appearance = NSAppearance(named: .aqua)
func render(_ win: NSWindow, to path: String) {
    win.orderFront(nil)
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    let frameView = win.contentView!.superview!
    let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)!
    frameView.cacheDisplay(in: frameView.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

if CommandLine.arguments.contains("settings") {
    let win = SettingsWindowController.shared.window!
    render(win, to: CommandLine.arguments[1])
    exit(0)
}

if CommandLine.arguments.contains("pdf") {
    let page = NSTextView(frame: NSRect(x: 0, y: 0, width: 612, height: 792))
    page.textContainerInset = NSSize(width: 60, height: 70)
    page.textStorage?.setAttributedString(NoteFormat.parse("# Quarterly report\nRevenue grew **12%** compared to last quarter.\nCosts stayed *flat*.\n\n# Next steps\nHire two engineers.\nLaunch the new onboarding flow."))
    let doc = PDFViewerDocument()
    try! doc.read(from: page.dataWithPDF(inside: page.bounds), ofType: PlusPlus.pdfType)
    doc.fileURL = URL(fileURLWithPath: "/tmp/Report.pdf")
    doc.makeWindowControllers()
    let win = doc.windowControllers.first!.window!
    win.setContentSize(NSSize(width: 640, height: 520))
    render(win, to: CommandLine.arguments[1])
    exit(0)
}

if CommandLine.arguments.contains("sheet") {
    var sheet = Sheet(name: "December")
    let rows: [[String]] = [["Expense", "Amount", "Date"], ["Coffee beans", "89,5", "2026-12-01"],
                            ["Train ticket", "48", "2026-12-02"], ["Notebook", "35", "2026-12-03"], ["Total", "=SUM(B2:B4)", ""]]
    for (r, row) in rows.enumerated() { for (c, v) in row.enumerated() { sheet.cells[CellPos(row: r, col: c)] = Cell.fromInput(v) } }
    sheet.cells[CellPos(row: 4, col: 1)]?.value = .number(172.5)
    let doc = SpreadsheetDocument()
    doc.workbook = Workbook(sheets: [sheet, Sheet(name: "November")])
    doc.fileURL = URL(fileURLWithPath: "/tmp/Expenses.xlsx")
    doc.makeWindowControllers()
    let win = doc.windowControllers.first!.window!
    win.setContentSize(NSSize(width: 640, height: 300))
    render(win, to: CommandLine.arguments[1])
    exit(0)
}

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
