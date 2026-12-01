import AppKit

/// Quick Note++: an Excel workbook shown as a simple grid.
@objc(SpreadsheetDocument)
final class SpreadsheetDocument: NSDocument {
    var workbook = Workbook(sheets: [Sheet(name: "Sheet1")])
    private var sheetController: SheetWindowController? { windowControllers.first as? SheetWindowController }

    // Never overwrite an Excel file behind your back; only save when you press ⌘S.
    override class var autosavesInPlace: Bool { false }

    override func makeWindowControllers() {
        addWindowController(SheetWindowController())
    }

    override func data(ofType typeName: String) throws -> Data {
        sheetController?.commitPendingEdit()
        return try XLSX.write(workbook)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        workbook = try XLSX.read(data)
        sheetController?.reloadAll()
    }

    /// Every cell change goes through here, so it is undoable and marks the file as edited.
    func setCell(_ cell: Cell?, at pos: CellPos, sheet: Int) {
        let old = workbook.sheets[sheet].cells[pos]
        guard old != cell else { return }
        undoManager?.registerUndo(withTarget: self) { $0.setCell(old, at: pos, sheet: sheet) }
        undoManager?.setActionName("Edit Cell")
        workbook.sheets[sheet].cells[pos] = cell
        sheetController?.cellChanged(pos, sheet: sheet)
    }
}

final class SheetWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate,
                                   NSTextFieldDelegate, NSToolbarDelegate {
    private let table = GridTableView()
    private let formulaField = NSTextField()
    private let refLabel = NSTextField(labelWithString: "A1")
    private let sheetPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private static let sheetItem = NSToolbarItem.Identifier("sheet")
    private static let rowHeader = NSUserInterfaceItemIdentifier("rowHeader")

    private var sheetIndex = 0
    private var selected = CellPos(row: 0, col: 0)
    private var editingPos: CellPos?
    private var rowCount = 0, colCount = 0

    private var doc: SpreadsheetDocument? { document as? SpreadsheetDocument }
    private var sheet: Sheet {
        guard let doc, sheetIndex < doc.workbook.sheets.count else { return Sheet(name: "") }
        return doc.workbook.sheets[sheetIndex]
    }

    override var document: AnyObject? { didSet { reloadAll() } }

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 480, height: 300)
        window.toolbarStyle = .unified
        super.init(window: window)

        // Formula bar: cell name + what's in the cell (value or =formula).
        refLabel.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        refLabel.textColor = .secondaryLabelColor
        refLabel.alignment = .center
        formulaField.placeholderString = "Type a value or =formula"
        formulaField.font = .systemFont(ofSize: 13)
        formulaField.delegate = self
        let bar = NSStackView(views: [refLabel, formulaField])
        bar.orientation = .horizontal
        bar.spacing = 8
        bar.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 12)
        refLabel.widthAnchor.constraint(equalToConstant: 56).isActive = true

        // The grid.
        table.grid = self
        table.dataSource = self
        table.delegate = self
        table.style = .plain
        table.rowHeight = 22
        table.intercellSpacing = NSSize(width: 1, height: 1)
        table.gridStyleMask = [.solidVerticalGridLineMask, .solidHorizontalGridLineMask]
        table.selectionHighlightStyle = .none
        table.allowsColumnReordering = false
        table.allowsColumnSelection = false
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.target = self
        table.action = #selector(cellClicked)
        table.doubleAction = #selector(cellDoubleClicked)
        let header = NSTableColumn(identifier: Self.rowHeader)
        header.title = ""
        header.width = 46
        header.resizingMask = []
        table.addTableColumn(header)

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.borderType = .noBorder

        let separator = NSBox()
        separator.boxType = .separator
        let container = NSView()
        for v in [bar, separator, scroll] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(v)
            v.leadingAnchor.constraint(equalTo: container.leadingAnchor).isActive = true
            v.trailingAnchor.constraint(equalTo: container.trailingAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor),
            separator.topAnchor.constraint(equalTo: bar.bottomAnchor),
            scroll.topAnchor.constraint(equalTo: separator.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        window.contentView = container
        window.initialFirstResponder = table

        sheetPopup.target = self
        sheetPopup.action = #selector(sheetChosen)
        let toolbar = NSToolbar(identifier: "QuickNoteSheetToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.addTitlebarAccessoryViewController(
            PlusPlus.banner("Basic mode: saving keeps cell values and formulas, not formatting or charts."))
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Model → grid

    func reloadAll() {
        guard let doc else { return }
        sheetIndex = max(0, min(sheetIndex, doc.workbook.sheets.count - 1))
        sheetPopup.removeAllItems()
        sheetPopup.addItems(withTitles: doc.workbook.sheets.map(\.name))
        sheetPopup.selectItem(at: sheetIndex)
        updateSize(force: true)
        table.reloadData()
        select(selected)
    }

    /// Always show some empty room beyond the data to type into.
    @discardableResult
    private func updateSize(force: Bool = false) -> Bool {
        let rows = max(sheet.maxRow + 51, 100)
        let cols = max(sheet.maxCol + 6, 26)
        guard force || rows != rowCount || cols != colCount else { return false }
        rowCount = rows
        if force || cols != colCount {
            colCount = cols
            for column in table.tableColumns.dropFirst() { table.removeTableColumn(column) }
            for c in 0..<colCount {
                let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("\(c)"))
                column.title = XLSX.columnName(c)
                column.headerCell.alignment = .center
                column.width = 100
                column.minWidth = 36
                table.addTableColumn(column)
            }
        }
        return true
    }

    func cellChanged(_ pos: CellPos, sheet changedSheet: Int) {
        if changedSheet != sheetIndex {
            sheetIndex = changedSheet
            selected = pos
            reloadAll()
            return
        }
        if updateSize() { table.reloadData() } else { reload([pos]) }
        if pos == selected && editingPos == nil { formulaField.stringValue = sheet.cells[pos]?.raw ?? "" }
    }

    private func reload(_ positions: [CellPos]) {
        for p in positions where p.row < rowCount && p.col < colCount {
            table.reloadData(forRowIndexes: [p.row], columnIndexes: IndexSet([0, p.col + 1]))
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rowCount }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn else { return nil }
        let view = tableView.makeView(withIdentifier: GridCell.id, owner: nil) as? GridCell ?? GridCell()
        if tableColumn.identifier == Self.rowHeader {
            view.show("\(row + 1)", header: true, selected: row == selected.row, numeric: false)
        } else {
            let col = Int(tableColumn.identifier.rawValue) ?? 0
            let cell = sheet.cells[CellPos(row: row, col: col)]
            view.show(cell?.display ?? "", header: false, selected: selected == CellPos(row: row, col: col),
                      numeric: cell?.isNumeric ?? false)
        }
        return view
    }

    // MARK: Selection and editing

    private func select(_ pos: CellPos, scroll: Bool = true) {
        let p = CellPos(row: min(max(pos.row, 0), max(rowCount - 1, 0)),
                        col: min(max(pos.col, 0), max(colCount - 1, 0)))
        let old = selected
        selected = p
        reload([old, p])
        if scroll {
            table.scrollRowToVisible(p.row)
            table.scrollColumnToVisible(p.col + 1)
        }
        refLabel.stringValue = XLSX.columnName(p.col) + "\(p.row + 1)"
        if editingPos == nil { formulaField.stringValue = sheet.cells[p]?.raw ?? "" }
    }

    @objc private func cellClicked() {
        let row = table.clickedRow, col = table.clickedColumn
        guard row >= 0, col >= 1 else { return }
        select(CellPos(row: row, col: col - 1), scroll: false)
        window?.makeFirstResponder(table)
    }

    @objc private func cellDoubleClicked() {
        cellClicked()
        beginEditing(with: nil)
    }

    private func beginEditing(with initial: String?) {
        editingPos = selected
        window?.makeFirstResponder(formulaField)
        if let initial { formulaField.stringValue = initial }
        let end = (formulaField.stringValue as NSString).length
        formulaField.currentEditor()?.selectedRange = NSRange(location: end, length: 0)
    }

    func commitPendingEdit() {
        guard let pos = editingPos else { return }
        editingPos = nil
        let newCell = Cell.fromInput(formulaField.stringValue)
        if (newCell?.raw ?? "") != (sheet.cells[pos]?.raw ?? "") {
            doc?.setCell(newCell, at: pos, sheet: sheetIndex)
        }
    }

    private func finishEditing(moving d: (row: Int, col: Int)) {
        if editingPos == nil { editingPos = selected }
        commitPendingEdit()
        select(CellPos(row: selected.row + d.row, col: selected.col + d.col))
        window?.makeFirstResponder(table)
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        if editingPos == nil { editingPos = selected }
    }

    func controlTextDidEndEditing(_ obj: Notification) { commitPendingEdit() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finishEditing(moving: (1, 0)); return true
        case #selector(NSResponder.insertTab(_:)): finishEditing(moving: (0, 1)); return true
        case #selector(NSResponder.insertBacktab(_:)): finishEditing(moving: (0, -1)); return true
        case #selector(NSResponder.cancelOperation(_:)):
            editingPos = nil
            formulaField.stringValue = sheet.cells[selected]?.raw ?? ""
            window?.makeFirstResponder(table)
            return true
        default: return false
        }
    }

    /// Spreadsheet keys: arrows move, Return edits, Delete clears, typing starts editing.
    func handleKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 123: select(CellPos(row: selected.row, col: selected.col - 1))
        case 124: select(CellPos(row: selected.row, col: selected.col + 1))
        case 125: select(CellPos(row: selected.row + 1, col: selected.col))
        case 126: select(CellPos(row: selected.row - 1, col: selected.col))
        case 48: select(CellPos(row: selected.row, col: selected.col + (shift ? -1 : 1)))
        case 36, 76: beginEditing(with: nil)
        case 51, 117: clearCell()
        default:
            guard let chars = event.characters, !chars.isEmpty,
                  chars.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0xF700 && $0.value != 0x7F })
            else { return false }
            beginEditing(with: chars)
        }
        return true
    }

    func clearCell() { doc?.setCell(nil, at: selected, sheet: sheetIndex) }

    func copyCell() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(sheet.cells[selected]?.display ?? "", forType: .string)
    }

    /// Pastes text; tab/newline separated text (e.g. copied from Excel) fills several cells.
    func pasteCells() {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if lines.count > 1, lines.last == "" { lines.removeLast() }
        for (r, line) in lines.enumerated() {
            for (c, value) in line.components(separatedBy: "\t").enumerated() {
                doc?.setCell(Cell.fromInput(value), at: CellPos(row: selected.row + r, col: selected.col + c), sheet: sheetIndex)
            }
        }
    }

    @objc private func sheetChosen() {
        commitPendingEdit()
        sheetIndex = sheetPopup.indexOfSelectedItem
        selected = CellPos(row: 0, col: 0)
        reloadAll()
        window?.makeFirstResponder(table)
    }

    // MARK: Toolbar

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.sheetItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == Self.sheetItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.view = sheetPopup
        item.label = "Sheet"
        item.toolTip = "Choose sheet"
        return item
    }
}

/// The table view that acts like a spreadsheet grid.
final class GridTableView: NSTableView {
    weak var grid: SheetWindowController?

    override func keyDown(with event: NSEvent) {
        if grid?.handleKey(event) == true { return }
        super.keyDown(with: event)
    }

    @objc func copy(_ sender: Any?) { grid?.copyCell() }
    @objc func cut(_ sender: Any?) { grid?.copyCell(); grid?.clearCell() }
    @objc func paste(_ sender: Any?) { grid?.pasteCells() }
}

/// One cell of the grid.
final class GridCell: NSView {
    static let id = NSUserInterfaceItemIdentifier("GridCell")
    private let label = NSTextField(labelWithString: "")
    private var isHeader = false
    private var isSelected = false

    init() {
        super.init(frame: .zero)
        identifier = Self.id
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ text: String, header: Bool, selected: Bool, numeric: Bool) {
        label.stringValue = text
        label.alignment = header ? .center : (numeric ? .right : .left)
        label.font = header ? .monospacedDigitSystemFont(ofSize: 11, weight: .regular) : .systemFont(ofSize: 13)
        label.textColor = header ? .secondaryLabelColor : .labelColor
        isHeader = header
        isSelected = selected
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHeader {
            (isSelected ? NSColor.controlAccentColor.withAlphaComponent(0.18) : NSColor.windowBackgroundColor).setFill()
            bounds.fill()
        } else if isSelected {
            NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
            bounds.fill()
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
            outline.lineWidth = 2
            outline.stroke()
        }
    }
}
