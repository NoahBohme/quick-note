<p align="center">
  <img src="docs/icon.png" width="128" alt="Quick Note icon">
</p>

<h1 align="center">Quick Note</h1>

<p align="center">
  <b>The smallest possible notes app for your Mac.</b><br>
  Click it, type, save. Bold, italic, header, normal. That's it.
</p>

<p align="center">
  <a href="https://github.com/NoahBohme/quick-note/releases/latest/download/QuickNote.zip"><b>⬇︎ Download for macOS</b></a>
  &nbsp;·&nbsp;
  <a href="#the-qnote-format">The .qnote format</a>
  &nbsp;·&nbsp;
  <a href="#build-it-yourself">Build it yourself</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" width="640" alt="Quick Note window with a header, bold and italic text">
</p>

---

## Why

Most note apps want accounts, sync, folders, tags, plugins and a sidebar.
Quick Note wants none of that. You open it, a blank note appears, you write, you save.

- **Opens straight to a new note.** No library, no welcome screen.
- **Four styles, nothing else:** Normal, Header, **Bold**, *Italic*.
- **Its own tiny file format** (`.qnote`). It's just text, so it's readable anywhere.
- **Native and lightweight:** about 5 MB (a ~2 MB download), Swift + AppKit, nothing else to install, no network, no tracking.
- **Feels like a Mac app:** autosave, versions, undo, find, dark mode, tabs, Open Recent.
- **Universal:** runs natively on Apple Silicon and Intel, macOS 13 Ventura or newer.
- **Optional Quick Note++:** switch it on to open Word, Excel, PDF and DjVu files with just the basics ([see below](#quick-note-optional)).
- **One click to make it your default** for notes (and PDF, DjVu, Word and Excel if you like) in Settings.

## Install

1. **[Download QuickNote.zip](https://github.com/NoahBohme/quick-note/releases/latest/download/QuickNote.zip)** from the latest release.
2. Unzip it and drag **Quick Note** into your **Applications** folder.
3. The first time, **right-click the app → Open**, then click **Open** again.

> **Why step 3?** Quick Note is free and isn't notarized with a paid Apple Developer account,
> so macOS asks you to confirm once. If macOS says it "can't verify" the app, go to
> **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.

**Or install from Terminal in one line** (files downloaded this way skip the warning):

```bash
curl -fsSL https://github.com/NoahBohme/quick-note/releases/latest/download/QuickNote.zip -o /tmp/QuickNote.zip && ditto -xk /tmp/QuickNote.zip /Applications && open "/Applications/Quick Note.app"
```

## Use it

| Style | Toolbar | Shortcut |
| --- | --- | --- |
| Normal text | **Normal** | <kbd>⌘</kbd> <kbd>0</kbd> |
| Header | **Header** | <kbd>⌘</kbd> <kbd>1</kbd> |
| Bold | **B** | <kbd>⌘</kbd> <kbd>B</kbd> |
| Italic | ***I*** | <kbd>⌘</kbd> <kbd>I</kbd> |

- <kbd>⌘</kbd> <kbd>N</kbd> new note · <kbd>⌘</kbd> <kbd>S</kbd> save · <kbd>⌘</kbd> <kbd>O</kbd> open · <kbd>⌘</kbd> <kbd>F</kbd> find
- Press <kbd>Return</kbd> at the end of a header and you're back to normal text.
- Pasted text is always pasted as plain text, so stray fonts and colors never sneak in. Links and files paste as their address or path.
- Double-click any `.qnote` file in Finder to open it in Quick Note.

## Quick Note++ (optional)

Quick Note++ is **off by default**. Turn it on in **Quick Note → Settings…** (<kbd>⌘</kbd> <kbd>,</kbd>),
or just open a Word, Excel, PDF or DjVu file and click **Turn On** when asked.

<p align="center">
  <img src="docs/screenshot-plusplus.png" width="560" alt="Quick Note++ showing an Excel file as a simple grid">
</p>

| | Word (`.docx`) | Excel (`.xlsx`) | PDF |
| --- | --- | --- | --- |
| **Open** | ✓ | ✓ every sheet | ✓ (asks for the password if it's protected) |
| **Edit** | the same four styles: Normal, Header, Bold, Italic | cell values, numbers, dates, `=formulas` | read only: scroll, zoom, select and copy text |
| **Save** | ✓ | ✓ (opens in Excel, Numbers, LibreOffice and Google Sheets) | not needed, never changed |
| **New** | File → New Word Document | File → New Spreadsheet | |
| **Kept when saving** | text, headers, bold, italic | values and formulas on every sheet | |
| **Left out when saving** | images, tables, colors, fonts, comments | cell formatting, charts, merged cells, comments | |

**Reading a PDF:** scroll through the pages, zoom with <kbd>⌘</kbd> <kbd>+</kbd> / <kbd>⌘</kbd> <kbd>−</kbd>,
fit to the window with <kbd>⌘</kbd> <kbd>9</kbd>, and select text to copy it. The toolbar shows which page you're on.

**Reading a DjVu file** (`.djvu`, `.djv`): works like PDF and is read only. Search the hidden (OCR) text with <kbd>⌘</kbd> <kbd>F</kbd>,
copy the current page's text with <kbd>⌘</kbd> <kbd>C</kbd>, go to a page with <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>G</kbd>,
and fit the width or the page with <kbd>⌘</kbd> <kbd>9</kbd> / <kbd>⌘</kbd> <kbd>8</kbd>. Each file reopens on the page where you stopped.

Quick Note++ never saves an Office file on its own. Nothing changes until you press <kbd>⌘</kbd> <kbd>S</kbd>.
Because saving keeps only the basics, **save a copy** (File → Duplicate) if the original has formatting you want to keep.

**In a spreadsheet:** click a cell and start typing, or use the formula bar at the top.
<kbd>Return</kbd> moves down, <kbd>Tab</kbd> moves right, arrow keys move around, <kbd>Delete</kbd> clears a cell,
and you can paste a block of cells copied from Excel. Formulas are worked out by Excel or Numbers when the file is opened there;
Quick Note++ shows the last result saved in the file.

## Make Quick Note your default app

Open **Quick Note → Settings…** (or **Quick Note → Use Quick Note as Default…**) and click
**Use Quick Note as Default**. Double-clicking a `.qnote` file in Finder will then always open Quick Note.
With Quick Note++ turned on you can do the same for PDF, DjVu, Word and Excel files, all together or one type at a time.
macOS may ask you to confirm the change.

<p align="center">
  <img src="docs/screenshot-settings.png" width="380" alt="Quick Note settings with Quick Note++ and the default-app buttons">
</p>

## The `.qnote` format

A `.qnote` file is plain UTF-8 text with three rules:

```text
# A line that starts with "# " is a header
Normal text is just text.
**bold**, *italic* and ***bold italic***
Use a backslash to write a literal \* or \# or \\
```

That's the entire spec. Lines are separated by a newline, nothing else is stored:
no fonts, no metadata, no hidden XML. A note with a header and a sentence is a few dozen bytes,
and you can open, read, grep or diff any note with any text editor, forever.
(If it looks familiar, it's a tiny subset of Markdown.)

## Build it yourself

You need the Xcode Command Line Tools (`xcode-select --install`) and `cmake` (`brew install cmake`). No Xcode project.
The first build downloads and compiles DjVuLibre and libjpeg-turbo into `vendor/`, which takes a minute or two.

```bash
git clone https://github.com/NoahBohme/quick-note.git
cd quick-note
./build.sh        # → build/Quick Note.app and dist/QuickNote.zip
./test.sh         # format, editor, Quick Note++ and DjVu tests
```

### Project layout

```text
Sources/
  main.swift                    app delegate and menus
  NoteDocument.swift            NSDocument: open, save, autosave
  EditorWindowController.swift  window, toolbar
  NoteTextView.swift            the four styles
  NoteFormat.swift              .qnote reader and writer
  Style.swift                   fonts and spacing
  PlusPlus.swift                Quick Note++ setting, settings, default app
  WordDocument.swift            Quick Note++: .docx ⇄ the four styles
  SpreadsheetDocument.swift     Quick Note++: spreadsheet grid
  XLSX.swift                    Quick Note++: .xlsx reader and writer
  PDFViewerDocument.swift       Quick Note++: PDF reader
  DjVuDocument.swift            Quick Note++: DjVu reader (document)
  DjVuWindowController.swift    Quick Note++: DjVu window, toolbar, search
  DjVuPagesView.swift           Quick Note++: DjVu scrolling pages
  DjVuEngine.swift              Quick Note++: wrapper around DjVuLibre
  CDjVu/                        C module for DjVuLibre
Resources/                      Info.plist and app icon
scripts/make-icon.swift         draws the icon
scripts/build-djvulibre.sh      builds DjVuLibre as a universal static library
Tests/                          format, editor, Office and DjVu tests
```

## Contributing

Issues and pull requests are welcome. Quick Note's whole point is being small, so new features
need a very good reason. Bug fixes, polish and accessibility improvements are always welcome.

## License

Quick Note's own source code is [MIT](LICENSE). The built app includes [DjVuLibre](https://djvu.sourceforge.net/)
(GNU GPL v2 or later) and libjpeg-turbo, so the app as a whole is distributed under the GPL.
Their licenses are inside the app, and `scripts/build-djvulibre.sh` fetches their exact source.
