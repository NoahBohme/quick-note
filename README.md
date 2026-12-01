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
- **Native and lightweight:** under 1 MB (a ~300 KB download), pure Swift + AppKit, no dependencies, no network, no tracking.
- **Feels like a Mac app:** autosave, versions, undo, find, dark mode, tabs, Open Recent.
- **Universal:** runs natively on Apple Silicon and Intel, macOS 13 Ventura or newer.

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
- Pasted text is always pasted as plain text, so stray fonts and colors never sneak in.
- Double-click any `.qnote` file in Finder to open it in Quick Note.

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

You only need the Xcode Command Line Tools (`xcode-select --install`). No Xcode project, no packages.

```bash
git clone https://github.com/NoahBohme/quick-note.git
cd quick-note
./build.sh        # → build/Quick Note.app and dist/QuickNote.zip
./test.sh         # format + editor tests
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
Resources/                      Info.plist and app icon
scripts/make-icon.swift         draws the icon
Tests/                          format and headless editor tests
```

## Contributing

Issues and pull requests are welcome. Quick Note's whole point is being small, so new features
need a very good reason. Bug fixes, polish and accessibility improvements are always welcome.

## License

[MIT](LICENSE). Use it, fork it, ship it.
