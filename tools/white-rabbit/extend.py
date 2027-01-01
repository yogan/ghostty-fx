"""White Rabbit (Matthew Welch, MIT license) with the characters it lacks, drawn
from its own letters and strokes, and room between the lines:
uv run --with fonttools --with shapely tools/white-rabbit/extend.py tools/white-rabbit/whitrabt.ttf shaders/fx/fonts/WhiteRabbitFX.ttf"""
import math, sys
from fontTools.ttLib import TTFont
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

FAMILY = "White Rabbit FX"
font = TTFont(sys.argv[1])
cmap, shapes = dict(font.getBestCmap()), font.getGlyphSet()
glyf, order = font["glyf"], font.getGlyphOrder()

def line(*points, r=200, width=200):
    """A stroke through the points, its corners rounded like the font's."""
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        la, lc = math.dist(a, b), math.dist(b, c)
        cut = min(r, la / 2, lc / 2)
        p = [b[i] + (a[i] - b[i]) * cut / la for i in (0, 1)]
        q = [b[i] + (c[i] - b[i]) * cut / lc for i in (0, 1)]
        out += [tuple((1-t)**2*p[i] + 2*t*(1-t)*b[i] + t*t*q[i] for i in (0, 1)) for t in (k/8 for k in range(9))]
    return LineString(out + [points[-1]]).buffer(width / 2, quad_segs=6)

def dot(x, y, r=100): return Point(x, y).buffer(r, quad_segs=8)
def ring(x, y, r, width=200): return dot(x, y, r).difference(dot(x, y, r - width))

def add(char, *drawn, base=None, scale=1, dx=0, dy=0):
    pen = TTGlyphPen(None)
    for letter, sx, sy, x, y in base or ():
        record = DecomposingRecordingPen(shapes); shapes[cmap[ord(letter)]].draw(record)
        record.replay(TransformPen(pen, (sx, 0, 0, sy, x, y)))
    whole = unary_union(drawn) if drawn else None
    for part in (getattr(whole, "geoms", [whole]) if whole else ()):
        for i, loop in enumerate((part.exterior, *part.interiors)):
            points = [(round(x), round(y)) for x, y in loop.coords][:-1]
            area = sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(points, points[1:] + points[:1]))
            if (area > 0) == (i == 0): points.reverse()  # outlines clockwise, holes against
            pen.moveTo(points[0]); [pen.lineTo(p) for p in points[1:]]; pen.closePath()
    name = f"uni{ord(char):04X}"
    glyph = pen.glyph(); glyf[name] = glyph
    glyph.recalcBounds(glyf)
    font["hmtx"][name] = (1200, getattr(glyph, "xMin", 0) if glyph.numberOfContours else 0)
    new[ord(char)] = name

new = {}
same = lambda letter: [(letter, 1, 1, 0, 0)]
# accents over a small letter; over a capital they sit higher
marks = {"¨": lambda y: (dot(400, y), dot(800, y)), "´": lambda y: (line((550, y - 60), (750, y + 90), width=170),),
         "`": lambda y: (line((650, y - 60), (450, y + 90), width=170),),
         "^": lambda y: (line((400, y - 60), (600, y + 90), (800, y - 60), r=20, width=160),),
         "~": lambda y: (line((350, y - 40), (500, y + 60), (700, y - 40), (850, y + 60), r=70, width=160),),
         "°": lambda y: (ring(600, y + 20, 160, 110),)}
for chars, mark in (("äa ëe öo üu ÿy ÄA ËE ÖO ÜU", "¨"), ("áa ée óo úu ýy ÁA ÉE ÓO ÚU", "´"), ("àa èe òo ùu ÀA ÈE ÒO ÙU", "`"),
                    ("âa êe ôo ûu ÂA ÊE ÔO ÛU", "^"), ("ãa õo ñn ÃA ÕO ÑN", "~"), ("åa ÅA", "°")):
    for pair in chars.split():
        add(pair[0], *marks[mark](1300 if pair[1].islower() else 1650), base=same(pair[1]))
for char, mark in (("í", "´"), ("ì", "`"), ("î", "^"), ("ï", "¨"), ("ı", None)):
    add(char, line((400, 900), (600, 900), (600, 100), r=20), line((400, 100), (800, 100)), *(marks[mark](1300) if mark else ()))
add("ß", line((200, 100), (200, 1300), (900, 1300), (900, 750), (600, 750)), line((600, 750), (1000, 750), (1000, 100), (550, 100)))
add("ç", line((620, 100), (680, -120), (480, -150), r=60, width=150), base=same("c")); add("Ç", line((620, 100), (680, -120), (480, -150), r=60, width=150), base=same("C"))
add("€", line((1000, 1150), (1000, 1300), (400, 1300), (400, 100), (1000, 100), (1000, 250)), line((180, 850), (800, 850), width=170), line((180, 550), (800, 550), width=170))
add("£", line((950, 1100), (950, 1300), (450, 1300), (450, 100)), line((200, 100), (1000, 100)), line((250, 700), (800, 700)))
add("§", line((950, 1200), (950, 1300), (250, 1300), (250, 950), (950, 850), (950, 500), (700, 500)), line((500, 850), (250, 850), (250, 550), (950, 450), (950, 100), (250, 100), (250, 200)))
add("°", ring(600, 1150, 250, 170)); add("·", dot(600, 700, 130)); add("•", dot(600, 700, 230)); add("●", dot(600, 700, 400)); add("○", ring(600, 700, 400, 150))
add("µ", line((200, 900), (200, -100)), line((200, 100), (1000, 100), (1000, 900)))
add("…", dot(200, 100), dot(600, 100), dot(1000, 100))
add("–", line((200, 700), (1000, 700))); add("—", line((100, 700), (1100, 700), width=199)); add("−", line((200, 700), (1000, 700)))
tick = lambda x, y, d=1: line((x - 50 * d, y - 120), (x + 50 * d, y + 120), width=180)
add("‘", tick(600, 1230, -1)); add("’", tick(600, 1230)); add("‚", tick(600, 30))
add("“", tick(420, 1230, -1), tick(780, 1230, -1)); add("”", tick(420, 1230), tick(780, 1230)); add("„", tick(420, 30), tick(780, 30))
chevron = lambda x, d, h=300, w=250: line((x - d * w / 2, 700 + h), (x + d * w / 2, 700), (x - d * w / 2, 700 - h), r=20)
add("›", chevron(600, 1)); add("‹", chevron(600, -1)); add("»", chevron(380, 1), chevron(820, 1)); add("«", chevron(380, -1), chevron(820, -1))
add("❯", chevron(600, 1, 500, 500)); add("❮", chevron(600, -1, 500, 500))
add("→", line((150, 700), (1050, 700)), line((700, 1050), (1050, 700), (700, 350), r=20)); add("←", line((150, 700), (1050, 700)), line((500, 1050), (150, 700), (500, 350), r=20))
add("↑", line((600, 150), (600, 1250)), line((250, 900), (600, 1250), (950, 900), r=20)); add("↓", line((600, 150), (600, 1250)), line((250, 500), (600, 150), (950, 500), r=20))
add("↔", line((150, 700), (1050, 700)), line((400, 950), (150, 700), (400, 450), r=20), line((800, 950), (1050, 700), (800, 450), r=20))
add("✓", line((200, 600), (450, 300), (1000, 1100), r=20)); add("✗", line((250, 350), (950, 1050)), line((250, 1050), (950, 350)))
add("×", line((330, 430), (870, 970)), line((330, 970), (870, 430))); add("÷", line((200, 700), (1000, 700)), dot(600, 1050, 120), dot(600, 350, 120))
add("±", line((200, 800), (1000, 800)), line((600, 450), (600, 1150)), line((200, 100), (1000, 100)))
add("≤", line((950, 1250), (250, 850), (950, 450), r=20), line((250, 130), (950, 130))); add("≥", line((250, 1250), (950, 850), (250, 450), r=20), line((250, 130), (950, 130)))
add("≠", line((200, 500), (1000, 500)), line((200, 900), (1000, 900)), line((400, 200), (800, 1200), width=160))
add("≈", *(line((200, y), (400, y + 130), (800, y - 130), (1000, y), r=150, width=180) for y in (500, 900)))
add("▶", Polygon([(200, 1200), (1050, 700), (200, 200)])); add("◀", Polygon([(1000, 1200), (150, 700), (1000, 200)]))
add("▲", Polygon([(100, 300), (600, 1150), (1100, 300)])); add("▼", Polygon([(100, 1100), (600, 250), (1100, 1100)]))
for char, letter in zip("¹²³", "123"): add(char, base=[(letter, 0.55, 0.55, 270, 650)])
add("¡", base=[("!", 1, -1, 0, 1200)]); add("¿", base=[("?", -1, -1, 1200, 1200)]); add("\u00a0")

font.setGlyphOrder(font.getGlyphOrder())
for table in font["cmap"].tables:
    if table.platformID == 3: table.cmap.update(new)
font["cmap"].tables = [t for t in font["cmap"].tables if t.platformID == 3]
hhea, os2 = font["hhea"], font["OS/2"]
hhea.ascent, hhea.descent, hhea.lineGap = 1800, -300, 0  # was 1400, -200: the lines touched
os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap, os2.usWinAscent, os2.usWinDescent = 1800, -300, 0, 1800, 300
font["post"].isFixedPitch = 1; font["post"].formatType = 3.0
names = font["name"]
for record in list(names.names):
    if record.nameID in (1, 4, 6, 16): names.removeNames(nameID=record.nameID)
for i, text in ((1, FAMILY), (4, FAMILY), (6, FAMILY.replace(" ", ""))): names.setName(text, i, 3, 1, 0x409)
names.setName(f"{FAMILY} 1", 3, 3, 1, 0x409)
font.save(sys.argv[2]); print(len(new), "characters added")
