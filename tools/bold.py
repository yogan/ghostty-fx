#!/usr/bin/env python3
"""Whether bold text keeps the gaps in its letters, in every font a preset brings and
at its sizes, and where its italics come from, offline: no window.

uv run --with numpy --with pyobjc-framework-Quartz --with pyobjc-framework-CoreText tools/bold.py [PRESET...]
  --hold   exit code 1 where one closes more than the limit, is thickened by Ghostty
           and not in THICKENED, or has its italics slanted by it and is not in
           SLANTED (tests.py runs this)

A font without a bold face is drawn as Ghostty does: every stroke thickened by a
fourteenth of the size. In a pixel font that closes gaps one step of its grid wide,
and m, W and e become blots. Closed is the share of the gaps between two strokes,
along each row and column of pixels, that the regular letter has and the bold one
has not. A font that is not installed is not judged.

Italics are the font's own, or upright (the font line's styles), or, where it has none,
the regular letters slanted by Ghostty: fine in some fonts, but it takes a pixel font
off its grid. So each of those is looked at once, and listed in SLANTED if it may stay.
"""

import argparse
import sys

import numpy as np

import shader

LETTERS = [chr(code) for code in range(33, 127)]
# Fonts with a bold face of their own close up to 21%, as heavier strokes do; Color
# CRT's Fixedsys, thickened, 37%, which the user found hard to read (December 2026).
LIMIT = 0.25
# looked at in December 2026, all fine slanted
SLANTED = {"aoc", "clawd", "crt-amber", "matrix", "watcher", "crt-game", "bloom", "synthwave", "acid"}
# A thickened bold that stays under LIMIT can still run together once the effect's glow
# or raster is on: Matrix, Bloom and Game CRT did on a monitor, at 16 to 19%, while Synthwave
# at 21% reads fine. No figure of the font alone tells them apart, so each is looked at
# in its preset on both displays (look-preview.py bold), and listed here with its font.
# These are fine but for signs such as # and @ (December 2026).
THICKENED = {"watcher": "OCR A", "acid": "Syne Mono"}
STROKE, GAP = 0.5, 0.4  # how bright a stroke is at least, and how much darker the gap beside it


def faces(font, size):
    """The regular and the bold face, and whether Ghostty has to thicken the
    regular one for bold; None for a font that is not there."""
    import CoreText as ct
    import Quartz
    from Foundation import NSURL

    def described(**more):
        names = {ct.kCTFontFamilyNameAttribute: font["family"], **more}
        return ct.CTFontCreateWithFontDescriptor(ct.CTFontDescriptorCreateWithAttributes(names), size, None)

    if files := shader.switcher()["font_files"](font, shader.SHADERS / "fx"):
        # as in this checkout, installed or not
        given = [Quartz.CGFontCreateWithDataProvider(Quartz.CGDataProviderCreateWithURL(NSURL.fileURLWithPath_(str(file)))) for file in files]
        faces = [ct.CTFontCreateWithGraphicsFont(face, size, None, None) for face in given]
        return faces[0], faces[-1], len(faces) == 1
    if font["styles"]:  # Ghostty takes these as they are, a regular one for bold too
        regular, bold = (described(**{ct.kCTFontStyleNameAttribute: style}) for style in font["styles"])
        return (regular, bold, False) if ct.CTFontCopyFamilyName(regular) == font["family"] else None
    regular = described()
    bold = ct.CTFontCreateCopyWithSymbolicTraits(regular, size, None, ct.kCTFontBoldTrait, ct.kCTFontBoldTrait)
    if ct.CTFontCopyFamilyName(regular) != font["family"]:
        return None
    own = bold is not None and ct.CTFontCopyFamilyName(bold) == font["family"] and ct.CTFontGetSymbolicTraits(bold) & ct.kCTFontBoldTrait
    return regular, bold if own else regular, not own


def italics(font):
    """Where a font's italics come from: its own, upright or slanted."""
    import CoreText as ct
    if font["styles"]:
        return "upright"
    if font["file"]:  # those that come with the shaders have none
        return "slanted"
    names = ct.CTFontDescriptorCreateWithAttributes({ct.kCTFontFamilyNameAttribute: font["family"]})
    regular = ct.CTFontCreateWithFontDescriptor(names, 12, None)
    slanted = ct.CTFontCreateCopyWithSymbolicTraits(regular, 12, None, ct.kCTFontItalicTrait, ct.kCTFontItalicTrait)
    own = (slanted is not None and ct.CTFontCopyFamilyName(slanted) == font["family"]
           and ct.CTFontGetSymbolicTraits(slanted) & ct.kCTFontItalicTrait)
    return "its own" if own else "slanted"


def drawn(face, letter, size, thicker=0.0):
    """How much of each pixel a letter covers; None where the font lacks it."""
    import CoreText as ct
    import Quartz
    there, glyphs = ct.CTFontGetGlyphsForCharacters(face, letter, None, 1)
    if not there:
        return None
    side = int(size * 1.8)
    context = Quartz.CGBitmapContextCreate(None, side, side, 8, side, Quartz.CGColorSpaceCreateDeviceGray(), 0)
    Quartz.CGContextSetGrayFillColor(context, 1, 1)
    Quartz.CGContextSetGrayStrokeColor(context, 1, 1)
    if thicker:
        Quartz.CGContextSetTextDrawingMode(context, Quartz.kCGTextFillStroke)
        Quartz.CGContextSetLineWidth(context, thicker)
    ct.CTFontDrawGlyphs(face, glyphs, [(int(size * 0.4), int(size * 0.5))], 1, context)
    data = Quartz.CGDataProviderCopyData(Quartz.CGImageGetDataProvider(Quartz.CGBitmapContextCreateImage(context)))
    return np.frombuffer(bytes(data), np.uint8).reshape(side, side) / 255


def gaps(ink):
    """How often a stroke is followed by a gap and another stroke, along every
    row and every column."""
    count = 0
    for lines in (ink, ink.T):
        for line in lines[lines.max(1) >= STROKE].tolist():
            high = low = 0.0  # the stroke's, and the darkest since
            for value in line:
                if high < STROKE or value > high:
                    high = low = value
                elif value >= max(STROKE, low + GAP) and high - low >= GAP:
                    count, high, low = count + 1, value, value
                else:
                    low = min(low, value)
    return count


def closed(font, scale):
    """The share of gaps that bold closes on a display of that scale, the letters
    that lose half of theirs, and whether the font has no bold; None without it."""
    size = font["sizes"][scale] * scale
    found = faces(font, size)
    if not found:
        return None
    regular, bold, thickened = found
    before = after = 0
    blots = ""
    for letter in LETTERS:
        plain, heavy = drawn(regular, letter, size), drawn(bold, letter, size, max(size / 14, 1) if thickened else 0)
        if plain is None or heavy is None:
            continue
        had = gaps(plain)
        kept = min(gaps(heavy), had)
        before, after = before + had, after + kept
        if had >= 3 and kept <= had / 2:
            blots += letter
    return 1 - after / before, blots, thickened


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("presets", nargs="*", metavar="PRESET")
    parser.add_argument("--hold", action="store_true")
    args = parser.parse_args()
    faults, missing, judged = [], [], {}
    print(f"{'':20}{'font':20}{'bold':11}{'monitor':>8}{'built-in':>10}   {'italics':10}closed on either")
    for preset in args.presets or shader.available():
        font = shader.preset_font(preset)
        if not font:  # runs in the user's own
            continue
        key = font["family"], *(font["sizes"][scale] for scale in (1, 2))
        if key not in judged:
            judged[key] = [closed(font, scale) for scale in (1, 2)]
        if None in judged[key]:
            missing.append(f"{preset} ({font['family']})")
            continue
        (monitor, some, thickened), (builtin, more, _) = judged[key]
        share, slant = max(monitor, builtin), italics(font)
        print(f"{preset:20}{font['family']:20}{'thickened' if thickened else 'as regular' if len(set(font['styles'])) == 1 else 'its own':11}{monitor:8.0%}{builtin:10.0%}"
              f"   {slant:10}{''.join(dict.fromkeys(some + more))}{'   look' if share > LIMIT else ''}")
        if share > LIMIT:
            faults.append(f"{preset}: {share:.0%} of the gaps in bold letters close, limit {LIMIT:.0%}: give the font a bold face, as tools/embolden.py does")
        if thickened and THICKENED.get(preset) != font["family"]:
            faults.append(f"{preset}: {font['family']} has no bold, and Ghostty thickens its strokes: look at it in the preset on both "
                          "displays (look-preview.py bold), then list it in THICKENED or give the font a bold face (tools/embolden.py)")
        if slant == "slanted" and preset not in SLANTED:
            faults.append(f"{preset}: {font['family']} has no italics, and Ghostty slants its letters: look at them, "
                          "then list it in SLANTED or make them upright (styles Regular, Bold in the font line)")
    if missing:
        print("Not judged, font not installed: " + ", ".join(missing))
    if args.hold and faults:
        print("Bold or italics:\n  " + "\n  ".join(faults))
    return int(args.hold and bool(faults))


if __name__ == "__main__":
    sys.exit(main())
