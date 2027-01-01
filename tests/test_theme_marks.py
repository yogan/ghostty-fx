"""The cursor stages of Amber CRT, Matrix and Game CRT tag marked text, and only
that, so no other color of the preset's theme, or of its nvim scheme, may be
taken for it, on any panel, dimmed or in a letter's soft edge. It renders with
OpenGL: uv run --with moderngl python3 -m unittest discover -s tests"""

import json
import sys
import unittest
from pathlib import Path

try:
    import moderngl
except ImportError:
    moderngl = None

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import shader

STAGES = {"crt-amber": "power", "matrix": "glyphs", "crt-game": "grain"}
THEMES = {preset: shader.preset_theme((shader.SHADERS / f"fx/{preset}.glsl").read_text()) for preset in STAGES}
SCHEME = json.loads((shader.SHADERS / "fx/themes/crt-game.json").read_text())
# marked in nvim, beside the theme's own; and what else nvim draws there
FUNCTION = SCHEME["Function"]["fg"][1:]
OTHERS = {"crt-game": sorted({hl["fg"][1:] for hl in SCHEME.values() if "fg" in hl} - {FUNCTION})}
PANELS = ("base", "surface0", "surface1", "surface2", "removed", "removed_part", "added", "added_part")


@unittest.skipIf(moderngl is None, "needs moderngl: uv run --with moderngl python3 -m unittest ...")
class ThemeMarksTest(unittest.TestCase):
    def tagged(self, preset, colors, coverage):
        """Which of the (color, panel) pairs are tagged, as a 2 pixel stroke of
        the one so far covering the other. A row of the picture for each."""
        ctx = moderngl.create_standalone_context(require=410)
        self.addCleanup(ctx.release)
        rows = b""
        for color, panel in colors:
            under, over = shader.display_p3(panel), shader.display_p3(color)
            stroke = [round(u + (o - u) * coverage) for u, o in zip(under, over)]
            rows += bytes(v for x in range(64) for v in (*(stroke if x in (31, 32) else [round(u) for u in under]), 255))
        size = (64, len(colors))
        cursor = dict.fromkeys(("iCurrentCursor", "iPreviousCursor"), (-99, -99, 0, 0))
        chain = shader.Chain(ctx, [shader.SHADERS / f"fx/cursor/{STAGES[preset]}.glsl"], size,
                             dict(iChannel0=0, iResolution=(*size, 1), iTime=3.0, **cursor,
                                  iBackgroundColor=tuple(c / 255 for c in shader.display_p3(THEMES[preset]["base"]))))
        out = chain.render(ctx.texture(size, 4, rows)).read()
        return [out[4 * (y * 64 + 31) + 3] == 255 for y in range(len(colors))]

    def test_other_colors_are_not_marked(self):
        for preset, theme in THEMES.items():
            colors = {color for color in theme.values() if color != theme["marked"]} | {*OTHERS.get(preset, ()), *shader.listed_colors(preset)}
            pairs = [(color, theme[panel]) for color in sorted(colors) for panel in PANELS]
            for coverage in (0.5, 0.75, 1.0):
                found = self.tagged(preset, pairs, coverage)
                self.assertEqual([pair for pair, tag in zip(pairs, found) if tag], [], (preset, coverage))

    def test_marked_text_is(self):
        for preset, theme in THEMES.items():
            # Game CRT compares with the background, so on a panel only whole letters count
            for coverage in (0.6, 0.8, 1.0):
                for color in (theme["marked"], *([FUNCTION] if preset == "crt-game" else [])):
                    panels = PANELS if preset != "crt-game" or coverage == 1.0 else PANELS[:1]
                    found = self.tagged(preset, [(color, theme[panel]) for panel in panels], coverage)
                    self.assertEqual([panel for panel, tag in zip(panels, found) if not tag], [], (preset, color, coverage))


if __name__ == "__main__":
    unittest.main()
