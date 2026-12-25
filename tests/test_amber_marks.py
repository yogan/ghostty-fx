"""Amber CRT's cursor stage tags marked text, and only that: ordinary blue on a
panel, dimmed or in a letter's soft edge, lands on the marked blue's line from
the background and once came out half pale (Claude's statusline). It renders
with OpenGL: uv run --with moderngl python3 -m unittest discover -s tests"""

import sys
import unittest
from pathlib import Path

try:
    import moderngl
except ImportError:
    moderngl = None

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import shader

GLASS, PANEL = "1e1e2e", "313244"  # base, surface 0


@unittest.skipIf(moderngl is None, "needs moderngl: uv run --with moderngl python3 -m unittest ...")
class AmberMarksTest(unittest.TestCase):
    def tagged(self, color, panel, coverage):
        """Whether a 2 pixel stroke of color over panel, so far covered, is tagged."""
        ctx = moderngl.create_standalone_context(require=410)
        self.addCleanup(ctx.release)
        size = (64, 8)
        under, over = shader.display_p3(panel), shader.display_p3(color)
        stroke = [round(u + (o - u) * coverage) for u, o in zip(under, over)]
        row = [stroke if x in (31, 32) else [round(u) for u in under] for x in range(size[0])]
        pixels = bytes(v for _ in range(size[1]) for p in row for v in (*p, 255))
        chain = shader.Chain(ctx, [shader.SHADERS / "fx/cursor/power.glsl"], size,
                             dict(iChannel0=0, iResolution=(*size, 1), iTime=3.0,
                                  iBackgroundColor=tuple(c / 255 for c in shader.display_p3(GLASS))))
        out = chain.render(ctx.texture(size, 4, pixels)).read()
        return out[4 * (4 * size[0] + 31) + 3] == 255

    def test_theme_colors_are_not_marked(self):
        for name, color in dict(green="a6e3a1", text="cdd6f4", blue="89b4fa",
                                yellow="f9e2af", lavender="b4befe").items():
            for coverage in (0.45, 0.5, 0.6, 0.7, 0.8, 1.0):
                with self.subTest(color=name, coverage=coverage):
                    self.assertFalse(self.tagged(color, PANEL, coverage))

    def test_markers_are(self):
        for name, color in dict(green="a6e3a7", text="cdd6fa", blue="89b4f4",
                                yellow="f9e2b5", lavender="b4bef8").items():
            for panel in (GLASS, PANEL):
                for coverage in (0.8, 1.0):
                    with self.subTest(color=name, panel=panel, coverage=coverage):
                        self.assertTrue(self.tagged(color, panel, coverage))


if __name__ == "__main__":
    unittest.main()
