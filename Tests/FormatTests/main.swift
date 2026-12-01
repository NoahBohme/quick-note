import AppKit
// Run: ./test.sh
var failures = 0
func check(_ name: String, _ cond: Bool) { print((cond ? "✓ " : "✗ ") + name); if !cond { failures += 1 } }
func roundTrip(_ s: String) -> String { NoteFormat.serialize(NoteFormat.parse(s)) }

let samples = [
  "# Shopping\nmilk and **eggs**\n*remember* the ***bread***",
  "plain only",
  "**a***b*",
  "*a****b***",
  "**a*****b***",
  "***a*****b**",
  "escaped \\* star and \\\\ slash",
  "\\# not a header",
  "# header with \\* star",
  "",
  "line\n\n\nafter blanks",
  "emoji 🎉 **bøld ünïcode**",
]
for s in samples { check("round trip: \(s.debugDescription)", roundTrip(s) == s) }

let p = NoteFormat.parse("# Title\n**B** *I* ***BI*** n")
let fm = NSFontManager.shared
func traitsAt(_ i: Int) -> NSFontTraitMask { fm.traits(of: p.attribute(.font, at: i, effectiveRange: nil) as! NSFont) }
check("header is big", Style.isHeader(p.attribute(.font, at: 0, effectiveRange: nil) as? NSFont))
check("bold", traitsAt(6).contains(.boldFontMask) && !traitsAt(6).contains(.italicFontMask))
check("italic", traitsAt(8).contains(.italicFontMask) && !traitsAt(8).contains(.boldFontMask))
check("bold italic", traitsAt(10).contains(.italicFontMask) && traitsAt(10).contains(.boldFontMask))
check("plain", traitsAt(13) == [] || !(traitsAt(13).contains(.boldFontMask) || traitsAt(13).contains(.italicFontMask)))
check("text", p.string == "Title\nB I BI n")
exit(failures == 0 ? 0 : 1)
