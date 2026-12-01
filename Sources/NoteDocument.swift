import AppKit

@objc(NoteDocument)
final class NoteDocument: NSDocument {
    private var content = NSAttributedString(string: "", attributes: Style.body)
    private var editor: EditorWindowController? { windowControllers.first as? EditorWindowController }

    override class var autosavesInPlace: Bool { true }

    override func makeWindowControllers() {
        addWindowController(EditorWindowController(content: content))
    }

    override func data(ofType typeName: String) throws -> Data {
        let text = editor?.textView.textStorage ?? content
        return Data(NoteFormat.serialize(text).utf8)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        guard let source = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        content = NoteFormat.parse(source)
        editor?.load(content) // keeps Revert working
    }
}
