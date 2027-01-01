"""Kelly Slab (Denis Masharov, SIL Open Font License) as a terminal font, near
to the screens of the computer Mother in Alien: every letter on one width with
strokes of one weight, 0 and O, 1, l and I told apart, and what it lacks:
uv run --with fonttools --with shapely tools/mother-slab/extend.py tools/mother-slab/KellySlab-Regular.ttf shaders/fx/fonts/MotherSlabFX.ttf"""
import math, sys, unicodedata
from fontTools.ttLib import TTFont
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.basePen import decomposeQuadraticSegment
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

FAMILY = "Mother Slab FX"  # the license keeps the name Kelly for the original
WIDTH, FULL = 600, 524     # a cell, and the widest letter in it
THIN, STEM = 70, 78        # an upright stroke: there, and here
font = TTFont(sys.argv[1])
cmap, shapes = dict(font.getBestCmap()), font.getGlyphSet()
glyf = font["glyf"]

def line(*points, r=60, width=70):
    """A stroke through the points, its ends cut square, its corners rounded."""
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        la, lc = math.dist(a, b), math.dist(b, c)
        cut = min(r, la / 2, lc / 2)
        p = [b[i] + (a[i] - b[i]) * cut / la for i in (0, 1)]
        q = [b[i] + (c[i] - b[i]) * cut / lc for i in (0, 1)]
        out += [tuple((1-t)**2*p[i] + 2*t*(1-t)*b[i] + t*t*q[i] for i in (0, 1)) for t in (k/8 for k in range(9))]
    return LineString(out + [points[-1]]).buffer(width / 2, cap_style="flat", join_style="mitre")

def dot(x, y, r=50): return Point(x, y).buffer(r, quad_segs=8)
def ring(x, y, r, width=60): return dot(x, y, r).difference(dot(x, y, r - width))

def shape(char):
    """A letter of the original as an area."""
    record, loops, at = DecomposingRecordingPen(shapes), [], None
    shapes[cmap[ord(char)]].draw(record)
    for do, args in record.value:
        if do == "moveTo": loops.append([args[0]])
        elif do == "lineTo": loops[-1].append(args[0])
        elif do == "qCurveTo":
            if args[-1] is None:  # a dot: curves only, no point on the outline
                start = tuple((args[-2][i] + args[0][i]) / 2 for i in (0, 1))
                loops.append([start]); args = (*args[:-1], start)
            for b, c in decomposeQuadraticSegment(args):
                a = loops[-1][-1]
                loops[-1] += [tuple((1-t)**2*a[i] + 2*t*(1-t)*b[i] + t*t*c[i] for i in (0, 1)) for t in (k/6 for k in range(1, 7))]
    # filled wherever the outlines around a point do not cancel out
    parts = []
    for loop in loops:
        if len(loop) < 3: continue
        area = sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(loop, loop[1:] + loop[:1]))
        parts.append((Polygon(loop).buffer(0), 1 if area > 0 else -1))
    parts.sort(key=lambda part: -part[0].area)
    whole = Polygon()
    for part, _ in parts:
        inside = part.representative_point()
        whole = whole.union(part) if sum(turn for other, turn in parts if other.area >= part.area and other.contains(inside)) else whole.difference(part)
    return whole

def middle(area, x=WIDTH / 2):
    x0, _, x1, _ = area.bounds
    return affinity.translate(area, x - (x0 + x1) / 2)

def fitted(area, most=1.25):
    """Wider or narrower, with the upright strokes back at one weight after it:
    grown sideways only, which a buffer is where up and down hardly count."""
    x0, _, x1, _ = area.bounds
    stem = STEM if x1 - x0 < 600 else STEM - 12  # m, w and alike are crowded
    k = min((FULL - stem) / (x1 - x0 - THIN), most)
    wide = affinity.scale(area, k, 1000, origin=(0, 0))
    return middle(affinity.scale(wide.buffer((stem - THIN * k) / 2, join_style="mitre", mitre_limit=2), 1, 1 / 1000, origin=(0, 0)))

drawn = {}
for code in cmap:
    char = chr(code)
    area = shape(char)
    if area.is_empty: drawn[char] = None; continue
    wide = area.bounds[2] - area.bounds[0]
    letter = unicodedata.category(char)[0] == "L" or char.isdigit() or char in "?&$€£§"
    # signs are lighter than letters there: code is full of them
    drawn[char] = fitted(area) if letter or wide > FULL else middle(area.buffer(14 if char in ".,:;…·" else 7, join_style="mitre"))

# narrow letters fill their cell with serifs
mid, base = WIDTH / 2, box(110, 0, 490, 62)
stem = lambda top, x=mid: box(x - STEM / 2, 0, x + STEM / 2, top)
drawn["ı"] = unary_union([base, stem(500), box(130, 438, mid, 500)])
drawn["i"] = unary_union([drawn["ı"], dot(mid, 645, 52)])
drawn["l"] = unary_union([box(110, 688, 270, 750), line((250, 750), (250, 31), (500, 31), r=90, width=STEM)])
drawn["1"] = unary_union([base, stem(750), line((mid + 5, 715), (125, 560), width=66)])
for char in "íìîïĩīĭį":
    if ord(char) in cmap:
        rest = shape(char).intersection(box(-500, -400, 900, -1) if char == "į" else box(-500, 520, 900, 1200))
        drawn[char] = unary_union([drawn["i" if char == "į" else "ı"], middle(rest)])
# a slash through the zero, inside it
zero = drawn["0"]
drawn["0"] = zero.union(line((150, 130), (450, 620), width=56).intersection(zero.convex_hull))
drawn["@"] = unary_union([line((505, -60), (75, -60), (75, 680), (525, 680), (525, 130), (400, 130), r=90, width=62),
                          line((400, 480), (235, 480), (235, 130), (400, 130), r=60, width=62), box(369, 99, 431, 511)])
upright = drawn["u"].intersection(box(0, 200, mid, 300)).bounds
drawn["µ"] = drawn["u"].union(box(upright[0], -200, upright[2], 300))
drawn["_"] = box(0, -112, WIDTH, -58)
for opening, closing in ("“”", "‘’"): drawn[opening] = affinity.scale(drawn[closing], -1, 1, origin=(mid, 0))

low, high, left, right = 80, 620, 60, 540
at = (low + high) / 2
chevron = lambda d, h=250, w=230: line((mid - d * w / 2, at + h), (mid + d * w / 2, at), (mid - d * w / 2, at - h), r=0.1)
turned = lambda area, angle: affinity.rotate(area, angle, origin=(mid, at))
arrow = unary_union([box(left, at - 35, right - 30, at + 35), line((right - 200, at + 190), (right - 10, at), (right - 200, at - 190), r=0.1)])
drawn.update({"→": arrow, "←": turned(arrow, 180), "↑": turned(arrow, 90), "↓": turned(arrow, 270),
    "↔": unary_union([box(110, at - 35, 490, at + 35)] + [turned(line((390, at + 160), (550, at), (390, at - 160), r=0.1), angle) for angle in (0, 180)]),
    "❯": chevron(1), "❮": chevron(-1), "✓": line((80, 330), (230, 150), (530, 600), r=0.1), "✗": unary_union([line((100, 130), (500, 570)), line((100, 570), (500, 130))]),
    "−": box(80, at - 33, 520, at + 33), "≠": unary_union([box(80, 230, 520, 296), box(80, 404, 520, 470), line((200, 120), (400, 580), width=60)]),
    "≈": unary_union([line((80, y - 30), (200, y + 60), (400, y - 60), (520, y + 30), r=70, width=62) for y in (250, 450)]),
    "●": dot(mid, at, 215), "○": ring(mid, at, 215), "▶": Polygon([(90, 590), (530, at), (90, 110)]), "◀": Polygon([(510, 590), (70, at), (510, 110)]),
    "▲": Polygon([(50, 130), (mid, 580), (550, 130)]), "▼": Polygon([(50, 570), (mid, 120), (550, 570)]), "\u00a0": None})

new = {}
for char, area in drawn.items():
    pen = TTGlyphPen(None)
    for part in (getattr(area, "geoms", [area]) if area else ()):
        for i, loop in enumerate((part.exterior, *part.interiors)):
            points = [(round(x), round(y)) for x, y in loop.simplify(0.6).coords][:-1]
            if len(points) < 3: continue
            turn = sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(points, points[1:] + points[:1]))
            if (turn > 0) == (i == 0): points.reverse()  # outlines clockwise, holes against
            pen.moveTo(points[0]); [pen.lineTo(p) for p in points[1:]]; pen.closePath()
    name, glyph = f"uni{ord(char):04X}", pen.glyph()
    glyf[name] = glyph; glyph.recalcBounds(glyf)
    font["hmtx"][name] = (WIDTH, glyph.xMin if glyph.numberOfContours > 0 else 0)
    new[ord(char)] = name
missing = font.getGlyphOrder()[0]
glyf[missing] = glyf[new[ord("○")]]; font["hmtx"][missing] = (WIDTH, 0)
for table in ("GPOS", "GSUB", "GDEF", "kern", "prep", "fpgm", "cvt ", "gasp", "DSIG", "hdmx", "VDMX", "LTSH"):
    if table in font: del font[table]
font["cmap"].tables = [table for table in font["cmap"].tables if table.platformID == 3]
for table in font["cmap"].tables: table.cmap = dict(new)
# the original's glyphs go
from fontTools.subset import Options, Subsetter
options = Options(); options.name_IDs = ["*"]; options.notdef_outline = True; options.glyph_names = False
keep = Subsetter(options); keep.populate(unicodes=list(new)); keep.subset(font)
font["post"].isFixedPitch = 1; font["OS/2"].panose.bProportion = 9; font["OS/2"].xAvgCharWidth = WIDTH
names = font["name"]
for ident in (1, 2, 3, 4, 6, 16, 17, 18): names.removeNames(nameID=ident)
for ident, text in ((1, FAMILY), (2, "Regular"), (3, f"{FAMILY} 1"), (4, FAMILY), (6, FAMILY.replace(" ", ""))): names.setName(text, ident, 3, 1, 0x409)
font.save(sys.argv[2]); print(len(new), "characters")
