import AppKit

/// Quick Note++: a read-only DjVu document.
@objc(DjVuDocument)
final class DjVuDocument: NSDocument {
    private var engine: DjVuEngine?

    override class var writableTypes: [String] { [] }
    override class var autosavesInPlace: Bool { false }

    override func read(from url: URL, ofType typeName: String) throws {
        engine = try DjVuEngine(path: url.path)
    }

    override func makeWindowControllers() {
        guard let engine else { return }
        addWindowController(DjVuWindowController(engine: engine, fileURL: fileURL))
    }

    // DjVu files are never changed, so there is nothing to save or duplicate.
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(save(_:)), #selector(duplicate(_:)), #selector(revertToSaved(_:)): return false
        default: return super.validateUserInterfaceItem(item)
        }
    }
}
