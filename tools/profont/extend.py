"""ProFont IIx (Tobias Jung and others, MIT) with more room between the lines:
uv run --with fonttools tools/profont/extend.py tools/profont/ProFontIIx.ttf shaders/fx/fonts/ProFontFX.ttf"""
import sys
from fontTools.ttLib import TTFont

FAMILY = "ProFont FX"  # a name of its own, beside an installed original
LINE = 1.38  # em; the original's is 1.23
font = TTFont(sys.argv[1])
rows, sizes = font["hhea"], font["OS/2"]
more = round(LINE * font["head"].unitsPerEm) - (rows.ascent - rows.descent + rows.lineGap)
rows.ascent, rows.descent, rows.lineGap = rows.ascent + more - more // 2, rows.descent - more // 2, 0
sizes.sTypoAscender, sizes.sTypoDescender, sizes.sTypoLineGap = rows.ascent, rows.descent, 0
sizes.usWinAscent, sizes.usWinDescent = rows.ascent, -rows.descent
font["post"].isFixedPitch = 1
names = font["name"]
names.names = [name for name in names.names if name.nameID in (0, 5)]
for number, text in {1: FAMILY, 2: "Regular", 3: FAMILY, 4: FAMILY, 6: FAMILY.replace(" ", "")}.items():
    names.setName(text, number, 3, 1, 0x409)
    names.setName(text, number, 1, 0, 0)
font.save(sys.argv[2])
