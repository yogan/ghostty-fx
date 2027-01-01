"""Fixedsys Excelsior (public domain) without its own signs at the codes that are free
for private use, as Nerd Font icons have those: Ghostty takes a font's own first.
uv run --with fonttools tools/fixedsys/extend.py tools/fixedsys/FixedsysExcelsior.ttf shaders/fx/fonts/FixedsysFX.ttf"""
import sys
from fontTools.ttLib import TTFont

FAMILY = "Fixedsys FX"  # a name of its own, beside an installed original
font = TTFont(sys.argv[1])
for table in font["cmap"].tables:
    for code in [code for code in table.cmap if 0xE000 <= code <= 0xF8FF or code >= 0xF0000]:
        del table.cmap[code]
font["post"].isFixedPitch = 1
names = font["name"]
names.names = [name for name in names.names if name.nameID in (0, 5)]
for number, text in {1: FAMILY, 2: "Regular", 3: FAMILY, 4: FAMILY, 6: FAMILY.replace(" ", "")}.items():
    names.setName(text, number, 3, 1, 0x409)
    names.setName(text, number, 1, 0, 0)
font.save(sys.argv[2])
