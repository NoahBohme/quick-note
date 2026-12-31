import AppKit
import UniformTypeIdentifiers
// Quick Note++ tests: .xlsx and .docx round trips.
// Usage: office-tests            run the tests
//        office-tests dump FILE  print a summary of a .xlsx/.docx (used to check files from other apps)
_ = NSApplication.shared
var failures = 0
func check(_ name: String, _ cond: Bool, _ extra: @autoclosure () -> String = "") {
    print((cond ? "✓ " : "✗ ") + name + (cond ? "" : "  → " + extra())); if !cond { failures += 1 }
}

let args = CommandLine.arguments
if args.count == 3, args[1] == "dump" {
    let url = URL(fileURLWithPath: args[2]); let data = try! Data(contentsOf: url)
    if url.pathExtension == "xlsx" {
        let wb = try! XLSX.read(data)
        for s in wb.sheets {
            print("[\(s.name)] \(s.cells.count) cells")
            for (p, c) in s.cells.sorted(by: { ($0.key.row, $0.key.col) < ($1.key.row, $1.key.col) }).prefix(Int(ProcessInfo.processInfo.environment["LIMIT"] ?? "12")!) {
                print("  \(XLSX.columnName(p.col))\(p.row + 1) = \(c.display.debugDescription)" + (c.formula.map { "  [=\($0)]" } ?? ""))
            }
        }
    } else {
        print(NoteFormat.serialize(try! WordFormat.read(data)))
    }
    exit(0)
}

// XLSX round trip
var s1 = Sheet(name: "Budget & <Plan>")
s1.cells[CellPos(row: 0, col: 0)] = Cell(value: .text("Item \"one\" & <two>"))
s1.cells[CellPos(row: 0, col: 1)] = Cell(value: .number(3.5))
s1.cells[CellPos(row: 1, col: 1)] = Cell(value: .number(42))
s1.cells[CellPos(row: 2, col: 1)] = Cell(value: .number(45.5), formula: "SUM(B1:B2)")
s1.cells[CellPos(row: 3, col: 0)] = Cell(value: .date(46357))
s1.cells[CellPos(row: 4, col: 0)] = Cell(value: .bool(true))
s1.cells[CellPos(row: 5, col: 27)] = Cell(value: .text("  æøå 🎉  "))
s1.cells[CellPos(row: 6, col: 0)] = Cell(value: .text(""), formula: "A1&\"!\"")
var s2 = Sheet(name: "Empty")
let wb = Workbook(sheets: [s1, s2])
let data = try! XLSX.write(wb)
let back = try! XLSX.read(data)
check("xlsx: sheet names", back.sheets.map(\.name) == ["Budget & <Plan>", "Empty"], "\(back.sheets.map(\.name))")
check("xlsx: all cells survive", back.sheets[0].cells == s1.cells, "\(back.sheets[0].cells)")
check("xlsx: empty sheet", back.sheets[1].cells.isEmpty)
check("xlsx: column AB", XLSX.columnName(27) == "AB" && XLSX.parseRef("AB6") == CellPos(row: 5, col: 27))
check("xlsx: dates display", Cell(value: .date(46357)).display == "2026-12-01", Cell(value: .date(46357)).display)
check("xlsx: typed input", Cell.fromInput("=SUM(A1)")?.formula == "SUM(A1)" && Cell.fromInput("12")?.value == .number(12)
      && Cell.fromInput("2026-12-01")?.value == .date(46357) && Cell.fromInput("hej")?.value == .text("hej") && Cell.fromInput("  ") == nil)
let tmp = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory())
try! data.write(to: tmp.appendingPathComponent("roundtrip.xlsx"))

// DOCX round trip
let note = NoteFormat.parse("# Shopping list\nbuy **eggs** and *milk*\n***both*** at once\n\n# Later\nplain æøå")
let docx = try! WordFormat.write(note)
let docBack = try! WordFormat.read(docx)
check("docx: styles survive", NoteFormat.serialize(docBack) == NoteFormat.serialize(note), NoteFormat.serialize(docBack))
check("docx: empty document", (try? WordFormat.read(WordFormat.write(NSAttributedString()))) != nil)
try! docx.write(to: tmp.appendingPathComponent("roundtrip.docx"))

// The real documents and window controllers
let wdoc = WordDocument()
try! wdoc.read(from: docx, ofType: PlusPlus.wordType)
wdoc.makeWindowControllers()
check("word document opens in editor", NoteFormat.serialize((wdoc.windowControllers.first as! EditorWindowController).textView.textStorage!) == NoteFormat.serialize(note))
let sdoc = SpreadsheetDocument()
try! sdoc.read(from: data, ofType: PlusPlus.excelType)
sdoc.makeWindowControllers()
sdoc.setCell(Cell.fromInput("=B1*2"), at: CellPos(row: 10, col: 3), sheet: 0)
check("spreadsheet edit", sdoc.workbook.sheets[0].cells[CellPos(row: 10, col: 3)]?.formula == "B1*2")
let saved = try! XLSX.read(try! sdoc.data(ofType: PlusPlus.excelType))
check("spreadsheet saves edit", saved.sheets[0].cells[CellPos(row: 10, col: 3)]?.formula == "B1*2")

// PDF reader
let page = NSTextView(frame: NSRect(x: 0, y: 0, width: 612, height: 792))
page.string = "Hello from a PDF"
let pdfData = page.dataWithPDF(inside: page.bounds)
let pdoc = PDFViewerDocument()
try! pdoc.read(from: pdfData, ofType: PlusPlus.pdfType)
pdoc.makeWindowControllers()
let pwc = pdoc.windowControllers.first as! PDFWindowController
check("pdf opens", pwc.pdfView.document?.pageCount == 1)
check("pdf text readable", pwc.pdfView.document?.string?.contains("Hello from a PDF") == true)
check("pdf is gated by Quick Note++", PlusPlus.types.contains(PlusPlus.pdfType))
check("bad pdf is rejected", (try? PDFViewerDocument().read(from: Data("nope".utf8), ofType: PlusPlus.pdfType)) == nil)

// Default app status can be read for every type (we never change it in tests)
for t in DefaultAppType.all { _ = t.isDefault }
// Check the app's own Info.plist, not the Mac's type list: Quick Note may not be installed here (CI).
let info = NSDictionary(contentsOfFile: "Resources/Info.plist") as? [String: Any] ?? [:]
let opens = (info["CFBundleDocumentTypes"] as? [[String: Any]] ?? []).flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
let declared = ["UTExportedTypeDeclarations", "UTImportedTypeDeclarations"]
    .flatMap { info[$0] as? [[String: Any]] ?? [] }.compactMap { $0["UTTypeIdentifier"] as? String }
check("default-app types are declared in Info.plist",
      DefaultAppType.all.allSatisfy { opens.contains($0.uti) && (declared.contains($0.uti) || $0.uti == PlusPlus.pdfType) })
exit(failures == 0 ? 0 : 1)
