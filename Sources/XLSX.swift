import Foundation

// MARK: - Spreadsheet model

struct CellPos: Hashable {
    var row: Int
    var col: Int
}

enum CellValue: Equatable {
    case text(String)
    case number(Double)
    case bool(Bool)
    case date(Double) // Excel serial date
}

struct Cell: Equatable {
    var value: CellValue
    var formula: String? = nil // without the leading "="

    var display: String {
        switch value {
        case .text(let s): return s
        case .number(let d): return XLSX.formatNumber(d)
        case .bool(let b): return b ? "TRUE" : "FALSE"
        case .date(let d): return XLSX.formatDate(d)
        }
    }

    /// What you see and type in the formula bar.
    var raw: String { formula.map { "=" + $0 } ?? display }

    var isNumeric: Bool {
        switch value {
        case .number, .date: return true
        default: return false
        }
    }

    /// Turns what someone typed into a cell. Empty input clears the cell.
    static func fromInput(_ input: String) -> Cell? {
        let s = input.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if s.hasPrefix("="), s.count > 1 { return Cell(value: .text(""), formula: String(s.dropFirst())) }
        if let d = XLSX.parseNumber(s) { return Cell(value: .number(d)) }
        if let d = XLSX.parseDate(s) { return Cell(value: .date(d)) }
        if s.uppercased() == "TRUE" { return Cell(value: .bool(true)) }
        if s.uppercased() == "FALSE" { return Cell(value: .bool(false)) }
        return Cell(value: .text(input))
    }
}

struct Sheet {
    var name: String
    var cells: [CellPos: Cell] = [:]
    var maxRow: Int { cells.keys.reduce(-1) { max($0, $1.row) } }
    var maxCol: Int { cells.keys.reduce(-1) { max($0, $1.col) } }
}

struct Workbook {
    var sheets: [Sheet]
}

// MARK: - .xlsx reading and writing

/// A small .xlsx reader/writer. Reads values, formulas, shared strings, dates and all sheets.
/// Writes a clean, minimal workbook with values and formulas (no formatting).
enum XLSX {

    // MARK: Reading

    /// Unpacks an Office file (it's a zip) into a temporary folder for the duration of `body`.
    static func withUnzipped<T>(_ data: Data, _ body: (URL) throws -> T) throws -> T {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let zip = dir.appendingPathComponent("in.zip")
        try data.write(to: zip)
        let out = dir.appendingPathComponent("x")
        try run("/usr/bin/unzip", ["-qq", "-o", zip.path, "-d", out.path], okCodes: [0, 1])
        return try body(out)
    }

    static func read(_ data: Data) throws -> Workbook {
        try withUnzipped(data) { try read(unzipped: $0) }
    }

    private static func read(unzipped out: URL) throws -> Workbook {
        func file(_ path: String) -> Data? { try? Data(contentsOf: out.appendingPathComponent(path)) }

        guard let workbookXML = file("xl/workbook.xml") else { throw CocoaError(.fileReadCorruptFile) }

        let shared = sharedStrings(file("xl/sharedStrings.xml"))
        let dateStyles = dateStyleIndexes(file("xl/styles.xml"))

        var rels: [String: String] = [:]
        SAX.run(file("xl/_rels/workbook.xml.rels"), start: { name, a in
            if name == "Relationship", let id = a["Id"], let target = a["Target"] { rels[id] = target }
        })

        var sheetList: [(name: String, rid: String)] = []
        SAX.run(workbookXML, start: { name, a in
            guard name == "sheet" else { return }
            let rid = a["r:id"] ?? a.first { $0.key.hasSuffix(":id") }?.value ?? ""
            sheetList.append((a["name"] ?? "Sheet\(sheetList.count + 1)", rid))
        })

        var workbook = Workbook(sheets: [])
        for entry in sheetList {
            guard let target = rels[entry.rid] else { continue }
            let path = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
            var sheet = Sheet(name: entry.name)
            sheet.cells = cells(file(path), shared: shared, dateStyles: dateStyles)
            workbook.sheets.append(sheet)
        }
        if workbook.sheets.isEmpty { workbook.sheets = [Sheet(name: "Sheet1")] }
        return workbook
    }

    private static func sharedStrings(_ data: Data?) -> [String] {
        var strings: [String] = []
        var current = ""
        var inPhonetic = false
        SAX.run(data, start: { name, _ in
            if name == "si" { current = "" } else if name == "rPh" { inPhonetic = true }
        }, end: { name, text in
            switch name {
            case "t": if !inPhonetic { current += text }
            case "rPh": inPhonetic = false
            case "si": strings.append(current)
            default: break
            }
        })
        return strings
    }

    /// Which cell style indexes (`s="…"`) display numbers as dates.
    private static func dateStyleIndexes(_ data: Data?) -> Set<Int> {
        var customFormats: [Int: String] = [:]
        var xfFormats: [Int] = []
        var inCellXfs = false
        SAX.run(data, start: { name, a in
            if name == "numFmt", let id = Int(a["numFmtId"] ?? "") { customFormats[id] = a["formatCode"] ?? "" }
            if name == "cellXfs" { inCellXfs = true }
            if name == "xf", inCellXfs { xfFormats.append(Int(a["numFmtId"] ?? "0") ?? 0) }
        }, end: { name, _ in
            if name == "cellXfs" { inCellXfs = false }
        })

        func isDate(_ id: Int) -> Bool {
            if (14...22).contains(id) || (45...47).contains(id) { return true }
            guard var code = customFormats[id]?.lowercased() else { return false }
            code = code.replacingOccurrences(of: #""[^"]*""#, with: "", options: .regularExpression)
            code = code.replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
            code = code.replacingOccurrences(of: #"\\."#, with: "", options: .regularExpression)
            return code.contains { "ydmh".contains($0) }
        }
        return Set(xfFormats.indices.filter { isDate(xfFormats[$0]) })
    }

    private static func cells(_ data: Data?, shared: [String], dateStyles: Set<Int>) -> [CellPos: Cell] {
        var result: [CellPos: Cell] = [:]
        var row = -1, col = -1
        var pos: CellPos?
        var type = "n", style = 0
        var value = "", formula = "", inline = ""
        var hasValue = false

        SAX.run(data, start: { name, a in
            switch name {
            case "row":
                row = (Int(a["r"] ?? "") ?? (row + 2)) - 1
                col = -1
            case "c":
                pos = a["r"].flatMap(parseRef) ?? CellPos(row: row, col: col + 1)
                col = pos!.col
                type = a["t"] ?? "n"
                style = Int(a["s"] ?? "") ?? 0
                value = ""; formula = ""; inline = ""; hasValue = false
            default: break
            }
        }, end: { name, text in
            switch name {
            case "v": value = text; hasValue = true
            case "f": formula = text
            case "t": inline += text
            case "c":
                guard let p = pos else { return }
                var cellValue: CellValue?
                switch type {
                case "s": if let i = Int(value), i < shared.count { cellValue = .text(shared[i]) }
                case "inlineStr": cellValue = .text(inline)
                case "str", "e": cellValue = .text(value)
                case "b": cellValue = .bool(value == "1")
                default:
                    if hasValue, let d = Double(value) { cellValue = dateStyles.contains(style) ? .date(d) : .number(d) }
                }
                let f = formula.isEmpty ? nil : formula
                if cellValue == nil && f == nil { return }
                result[p] = Cell(value: cellValue ?? .text(""), formula: f)
            default: break
            }
        })
        return result
    }

    // MARK: Writing

    static func write(_ workbook: Workbook) throws -> Data {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let root = dir.appendingPathComponent("x")

        func put(_ path: String, _ body: String) throws {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data((#"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n" + body).utf8).write(to: url)
        }

        let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let relNS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let sheets = workbook.sheets.isEmpty ? [Sheet(name: "Sheet1")] : workbook.sheets
        let n = sheets.count

        try put("[Content_Types].xml", """
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\
            <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
            <Default Extension="xml" ContentType="application/xml"/>\
            <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\
            <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>\
            \((1...n).map { #"<Override PartName="/xl/worksheets/sheet\#($0).xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"# }.joined())\
            </Types>
            """)
        try put("_rels/.rels", """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
            <Relationship Id="rId1" Type="\(relNS)/officeDocument" Target="xl/workbook.xml"/>\
            </Relationships>
            """)
        try put("xl/workbook.xml", """
            <workbook xmlns="\(main)" xmlns:r="\(relNS)"><sheets>\
            \(sheets.enumerated().map { #"<sheet name="\#(escape($1.name))" sheetId="\#($0 + 1)" r:id="rId\#($0 + 1)"/>"# }.joined())\
            </sheets><calcPr calcId="0" fullCalcOnLoad="1"/></workbook>
            """)
        try put("xl/_rels/workbook.xml.rels", """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
            \((1...n).map { #"<Relationship Id="rId\#($0)" Type="\#(relNS)/worksheet" Target="worksheets/sheet\#($0).xml"/>"# }.joined())\
            <Relationship Id="rId\(n + 1)" Type="\(relNS)/styles" Target="styles.xml"/>\
            </Relationships>
            """)
        // Style 0 = normal, style 1 = date (built-in format 14).
        try put("xl/styles.xml", """
            <styleSheet xmlns="\(main)">\
            <fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>\
            <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>\
            <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>\
            <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>\
            <cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\
            <xf numFmtId="14" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>\
            <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>\
            </styleSheet>
            """)
        for (i, sheet) in sheets.enumerated() {
            try put("xl/worksheets/sheet\(i + 1).xml", #"<worksheet xmlns="\#(main)"><sheetData>"# + rowsXML(sheet) + "</sheetData></worksheet>")
        }

        let out = dir.appendingPathComponent("out.xlsx")
        try run("/usr/bin/zip", ["-q", "-X", "-r", out.path, "."], in: root)
        return try Data(contentsOf: out)
    }

    private static func rowsXML(_ sheet: Sheet) -> String {
        let byRow = Dictionary(grouping: sheet.cells, by: { $0.key.row })
        var xml = ""
        for row in byRow.keys.sorted() {
            xml += #"<row r="\#(row + 1)">"#
            for (pos, cell) in byRow[row]!.sorted(by: { $0.key.col < $1.key.col }) {
                xml += cellXML(pos, cell)
            }
            xml += "</row>"
        }
        return xml
    }

    private static func cellXML(_ pos: CellPos, _ cell: Cell) -> String {
        let ref = columnName(pos.col) + "\(pos.row + 1)"
        let f = cell.formula.map { "<f>\(escape($0))</f>" } ?? ""
        switch cell.value {
        case .text(let s):
            if cell.formula != nil {
                return s.isEmpty ? #"<c r="\#(ref)">\#(f)</c>"# : #"<c r="\#(ref)" t="str">\#(f)<v>\#(escape(s))</v></c>"#
            }
            return #"<c r="\#(ref)" t="inlineStr"><is><t xml:space="preserve">\#(escape(s))</t></is></c>"#
        case .number(let d): return #"<c r="\#(ref)">\#(f)<v>\#(number(d))</v></c>"#
        case .date(let d): return #"<c r="\#(ref)" s="1">\#(f)<v>\#(number(d))</v></c>"#
        case .bool(let b): return #"<c r="\#(ref)" t="b">\#(f)<v>\#(b ? 1 : 0)</v></c>"#
        }
    }

    // MARK: Helpers

    static func columnName(_ col: Int) -> String {
        var n = col + 1, name = ""
        while n > 0 {
            name = String(UnicodeScalar(UInt8(65 + (n - 1) % 26))) + name
            n = (n - 1) / 26
        }
        return name
    }

    static func parseRef(_ ref: String) -> CellPos? {
        var col = 0, digits = ""
        for ch in ref.uppercased() {
            if let a = ch.asciiValue, (65...90).contains(a), digits.isEmpty { col = col * 26 + Int(a - 64) }
            else if ch.isNumber { digits.append(ch) }
            else if ch != "$" { return nil }
        }
        guard col > 0, let row = Int(digits), row > 0 else { return nil }
        return CellPos(row: row - 1, col: col - 1)
    }

    private static let displayFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = 10
        return f
    }()

    static func formatNumber(_ d: Double) -> String {
        displayFormatter.string(from: NSNumber(value: d)) ?? "\(d)"
    }

    static func parseNumber(_ s: String) -> Double? {
        guard s.contains(where: \.isNumber) else { return nil }
        if let d = Double(s), d.isFinite { return d }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.isLenient = false
        if let n = f.number(from: s), f.string(from: n) != nil { return n.doubleValue }
        return nil
    }

    private static func dateFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = format
        return f
    }
    private static let dayFormat = dateFormatter("yyyy-MM-dd")
    private static let minuteFormat = dateFormatter("yyyy-MM-dd HH:mm")
    private static let timeFormat = dateFormatter("HH:mm")

    static func formatDate(_ serial: Double) -> String {
        let date = Date(timeIntervalSince1970: (serial - 25569) * 86400)
        if serial < 1 { return timeFormat.string(from: date) }
        let hasTime = abs(serial - serial.rounded(.down)) > 1e-9
        return (hasTime ? minuteFormat : dayFormat).string(from: date)
    }

    static func parseDate(_ s: String) -> Double? {
        guard let date = minuteFormat.date(from: s) ?? dayFormat.date(from: s) else { return nil }
        return date.timeIntervalSince1970 / 86400 + 25569
    }

    private static func number(_ d: Double) -> String {
        if d == d.rounded(), abs(d) < 1e15 { return String(Int64(d)) }
        return "\(d)"
    }

    static func escape(_ s: String) -> String {
        var out = ""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\t", "\n", "\r": out.unicodeScalars.append(scalar)
            default: if scalar.value >= 0x20 { out.unicodeScalars.append(scalar) }
            }
        }
        return out
    }

    private static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("quicknote-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func run(_ tool: String, _ args: [String], in dir: URL? = nil, okCodes: Set<Int32> = [0]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        if let dir { p.currentDirectoryURL = dir }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard okCodes.contains(p.terminationStatus) else { throw CocoaError(.fileReadCorruptFile) }
    }
}

/// A tiny event-based XML reader.
final class SAX: NSObject, XMLParserDelegate {
    private var onStart: (String, [String: String]) -> Void = { _, _ in }
    private var onEnd: (String, String) -> Void = { _, _ in }
    private var text = ""

    static func run(_ data: Data?,
                    start: @escaping (String, [String: String]) -> Void = { _, _ in },
                    end: @escaping (String, String) -> Void = { _, _ in }) {
        guard let data else { return }
        let sax = SAX()
        sax.onStart = start
        sax.onEnd = end
        let parser = XMLParser(data: data)
        parser.delegate = sax
        parser.parse()
    }

    private func local(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        text = ""
        onStart(local(elementName), attributeDict)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        onEnd(local(elementName), text)
        text = ""
    }
}
