"""A bold face for a font that has none: Ghostty thickens every stroke instead, by a
fourteenth of the size, which closes the gaps in letters such as m, W and e. In a
pixel font (DOTS) a stroke grows to its right only, and only where about two dots are
free; in any other (OUTLINES) a little to every side, or more to the left and right.
uv run --with fonttools --with shapely tools/embolden.py REGULAR FAMILY:
  shaders/fx/fonts/FixedsysFX.ttf "Fixedsys FX"
  VT323-Regular.ttf (Homebrew: font-vt323) "VT323 FX"
  DepartureMono-Regular.otf (Homebrew: font-departure-mono) "Departure Mono FX"
  shaders/fx/fonts/WhiteRabbitFX.ttf "White Rabbit FX"
  shaders/fx/fonts/MotherSlabFX.ttf "Mother Slab FX"
  NovaMono.ttf (Homebrew: font-nova-mono) "Nova FX"
  shaders/fx/fonts/ProFontFX.ttf "ProFont FX"
  ShareTechMono-Regular.ttf (Homebrew: font-share-tech-mono) "Tech Mono FX"
  3270-Regular.otf (Homebrew: font-3270) "IBM 3270 FX"
Writes both faces into shaders/fx/fonts, the regular one as it is but for its name."""
from collections import Counter
from pathlib import Path
import sys

from fontTools.misc.bezierTools import cubicPointAtT
from fontTools.pens.basePen import BasePen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont, newTable

FOLDER = Path(__file__).resolve().parents[1] / "shaders/fx/fonts"
# In each font's units: the height of the rows its letters are cut into, a dot, and
# how much wider strokes get, by eye: less is hard to tell from regular
DOTS = {"Fixedsys FX": (10, 10, 7), "VT323 FX": (10, 40, 26), "Departure Mono FX": (50, 50, 28)}


# How much wider a stroke gets on each side, in em, by eye. Ghostty's: 0.036
OUTLINES = {"White Rabbit FX": 0.0165, "Mother Slab FX": 0.022, "Nova FX": 0.014, "IBM 3270 FX": 0.022, "ProFont FX": 0.02, "Tech Mono FX": 0.016}
# and the share of that a stroke grows up and down, where less keeps the slit in e open
FLAT = {"ProFont FX": 0.4}


class Corners(BasePen):
    """A glyph's outlines as corners alone, curves in eight pieces."""

    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.outlines = []

    def _moveTo(self, p):
        self.outlines.append([p])

    def _lineTo(self, p):
        self.outlines[-1].append(p)

    def _curveToOne(self, a, b, c):
        start = self.outlines[-1][-1]
        self.outlines[-1] += [cubicPointAtT(start, a, b, c, i / 8) for i in range(1, 9)]


def strokes(glyphs, name, step):
    """Each row's strokes, [left, right] by the row's number, as its middle has them."""
    pen = Corners(glyphs)
    glyphs[name].draw(pen)
    heights, rows = [y for outline in pen.outlines for _, y in outline], {}
    if not heights:
        return rows
    for row in range(int(min(heights) // step), int(-(-max(heights) // step))):
        middle, winding, crossings = (row + 0.5) * step, 0, []
        for outline in pen.outlines:
            for p, q in zip(outline, outline[1:] + outline[:1]):
                if (p[1] <= middle) != (q[1] <= middle):
                    crossings.append((p[0] + (middle - p[1]) * (q[0] - p[0]) / (q[1] - p[1]), 1 if q[1] > p[1] else -1))
        crossings.sort()
        for (left, turn), (right, _) in zip(crossings, crossings[1:]):
            winding += turn
            if winding and right > left:
                found = rows.setdefault(row, [])
                if found and left - found[-1][1] < 1:
                    found[-1][1] = right
                else:
                    found.append([left, right])
    return rows


def grown(rows, width, step, dot, grow):
    """The strokes as boxes, (left, right, bottom), wider where there is room: the
    next one two dots off, or a dot left in the letter's own cell."""
    for row, found in rows.items():
        for i, (left, right) in enumerate(found):
            room = found[i + 1][0] - right >= 1.75 * dot if i + 1 < len(found) else width - right >= 0.75 * dot
            yield round(left), round(right + grow * room), row * step


def outline(boxes, step):
    """One outline around boxes that lie edge to edge."""
    stops, edges = sorted({x for left, right, _ in boxes for x in (left, right)}), Counter()
    for left, right, low in boxes:
        high, corners = low + step, [x for x in stops if left <= x <= right]
        for a, b in zip(corners, corners[1:]):
            for p, q in (((a, low), (a, high)), ((a, high), (b, high)), ((b, high), (b, low)), ((b, low), (a, low))):
                if edges[q, p]:
                    edges[q, p] -= 1  # between two boxes
                else:
                    edges[p, q] += 1
    ways = {}
    for (p, q), count in edges.items():
        if count:
            ways.setdefault(p, []).append(q)
    pen = TTGlyphPen(None)
    while ways:
        start = p = next(iter(ways))
        loop, way = [], (0, 0)
        while not loop or p != start:
            loop.append(p)
            # where two shapes meet at a corner, the right turn keeps them apart
            q = max(ways[p], key=lambda q: way[1] * (q[0] - p[0]) - way[0] * (q[1] - p[1]))
            ways[p].remove(q)
            if not ways[p]:
                del ways[p]
            way, p = (q[0] - p[0], q[1] - p[1]), q
        bends = [p for before, p, after in zip(loop[-1:] + loop, loop, loop[1:] + loop[:1])
                 if not (before[0] == p[0] == after[0] or before[1] == p[1] == after[1])]
        pen.moveTo(bends[0])
        for p in bends[1:]:
            pen.lineTo(p)
        pen.closePath()
    return pen.glyph()


def area(corners):
    return sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(corners, corners[1:] + corners[:1])) / 2


def wider(glyphs, name, by, flat=1):
    """A letter with its outline moved out by that much to the left and right, and by
    that share of it up and down, or None for one without an outline."""
    from shapely.affinity import scale
    from shapely.geometry import Polygon
    from shapely.geometry.polygon import orient
    pen = Corners(glyphs)
    glyphs[name].draw(pen)
    # the largest is filled; what runs its way round adds to it, the others are holes
    outlines = sorted((o for o in pen.outlines if len(o) > 2 and area(o)), key=lambda o: -abs(area(o)))
    if not outlines:
        return None
    shape = Polygon()
    for corners in outlines:
        piece = Polygon(corners).buffer(0)
        shape = shape.union(piece) if area(corners) * area(outlines[0]) > 0 else shape.difference(piece)
    shape = scale(shape, 1, 1 / flat, origin=(0, 0)).buffer(by, quad_segs=3).simplify(by / 25)
    shape = scale(shape, 1, flat, origin=(0, 0))
    out = TTGlyphPen(None)
    for polygon in getattr(shape, "geoms", [shape]):
        for ring in (orient(polygon, -1).exterior, *orient(polygon, -1).interiors):
            corners = [(round(x), round(y)) for x, y in ring.coords[:-1]]
            out.moveTo(corners[0])
            for p in corners[1:]:
                out.lineTo(p)
            out.closePath()
    return out.glyph()


def outgrown(font, by, flat=1):
    """Every letter and sign wider by that many em a side, see wider(). Lines, blocks and icons
    stay, as they meet at the edges of their cells."""
    glyphs, units = font.getGlyphSet(), by * font["head"].unitsPerEm
    joined = {name for code, name in font.getBestCmap().items() if 0x2500 <= code < 0x25A0 or 0xE000 <= code < 0xF900 or code >= 0xF0000}
    drawings = {}
    for name in font.getGlyphOrder():
        drawn = wider(glyphs, name, 0 if name in joined else units, flat)
        drawings[name] = drawn or TTGlyphPen(None).glyph()
    return drawings


def redrawn(font, drawings):
    """The font with those glyphs, as TrueType outlines."""
    if "glyf" not in font:
        del font["CFF "]
        font["glyf"], font["loca"] = newTable("glyf"), newTable("loca")
        font["glyf"].glyphOrder, font["glyf"].glyphs = font.getGlyphOrder(), {}
        font["maxp"].tableVersion = 0x10000
        for name in ("TwilightPoints", "Storage", "FunctionDefs", "InstructionDefs", "StackElements", "SizeOfInstructions", "ComponentElements"):
            setattr(font["maxp"], "max" + name, 0)
        font["maxp"].maxZones = 1
        font["post"].formatType, font["post"].extraNames, font["post"].mapping = 2.0, [], {}
        font.sfntVersion = "\0\1\0\0"
    for name, glyph in drawings.items():
        font["glyf"][name] = glyph
        glyph.recalcBounds(font["glyf"])
        font["hmtx"][name] = (font["hmtx"][name][0], getattr(glyph, "xMin", 0))
    # hints and pictures for small sizes, of the outlines before
    for name in ("EBDT", "EBLC", "VDMX", "fpgm", "prep", "cvt ", "gasp"):
        if name in font:
            del font[name]
    return font


def named(font, family, style):
    names, full = font["name"], family if style == "Regular" else f"{family} {style}"
    names.names = [name for name in names.names if name.nameID not in (1, 2, 3, 4, 6, 16, 17)]
    for number, text in {1: family, 2: style, 3: full, 4: full, 6: f"{family.replace(' ', '')}-{style}"}.items():
        names.setName(text, number, 3, 1, 0x409)
        names.setName(text, number, 1, 0, 0)
    if "CFF " in font:
        cff = font["CFF "].cff
        cff.fontNames, cff[0].FamilyName, cff[0].FullName = [f"{family.replace(' ', '')}-{style}"], family, full
    if "DSIG" in font:
        del font["DSIG"]
    return font


def bold(font, family, drawings):
    """The font as its family's bold face, with those glyphs."""
    redrawn(font, drawings)
    font["OS/2"].usWeightClass = 700
    font["OS/2"].fsSelection = font["OS/2"].fsSelection & ~0x40 | 0x20
    font["head"].macStyle |= 1
    return named(font, family, "Bold")


def main():
    source, family = Path(sys.argv[1]), sys.argv[2]
    regular = FOLDER / f"{family.replace(' ', '')}{source.suffix}"
    if source.resolve() != regular:
        font = TTFont(source)
        named(font, family, "Regular").save(regular)
    font = TTFont(regular)
    if family in OUTLINES:
        drawings = outgrown(font, OUTLINES[family], FLAT.get(family, 1))
    else:
        step, dot, grow = DOTS[family]
        glyphs = font.getGlyphSet()
        drawings = {name: outline(list(grown(strokes(glyphs, name, step), glyphs[name].width, step, dot, grow)), step)
                    for name in font.getGlyphOrder()}
    bold(font, family, drawings).save(regular.with_name(regular.stem + "-Bold.ttf"))


if __name__ == "__main__":
    main()
