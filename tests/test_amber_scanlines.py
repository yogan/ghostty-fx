"""Amber CRT's scanlines stay put when the cursor changes shape (nvim's r turns
the block into an underline a few pixels high) or moves. It renders with
OpenGL: uv run --with moderngl python3 -m unittest discover -s tests"""

import sys
import unittest
from pathlib import Path

try:
    import moderngl
except ImportError:
    moderngl = None

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import shader


@unittest.skipIf(moderngl is None, "needs moderngl: uv run --with moderngl python3 -m unittest ...")
class AmberScanlinesTest(unittest.TestCase):
    def test_lines_ignore_cursor_shape_and_position(self):
        ctx = moderngl.create_standalone_context(require=410)
        self.addCleanup(ctx.release)
        size = (64, 160)
        # a flat mid-grey screen, so only the scanlines vary over it
        texture = ctx.texture(size, 4, bytes([128, 128, 128, 255]) * (size[0] * size[1]))
        chain = shader.Chain(ctx, [shader.SHADERS / "fx/crt-amber.glsl"], size,
                             dict(iChannel0=0, iResolution=(*size, 1), iTime=3.0))
        program = chain.passes[0][0]

        def render(x, y, w, h):
            program["iCurrentCursor"].value = (x, y, w, h)
            return chain.render(texture).read()

        # Ghostty's metrics at the preset's sizes (IBM 3270, 0.54 and 1 em, each
        # rounded): several heights share the underline's width in whole pixels.
        for scale, cell_w, cell_h in ((1, 15, 29), (1, 16, 30), (2, 24, 44)):
            reference = render(20, 100, cell_w, cell_h)
            for name, cursor in [
                ("underline", (20, 100, cell_w, 1 * scale)),
                ("bar", (20, 100, 2 * scale, cell_h)),
                ("moved", (44, 40, cell_w, cell_h)),
                ("moved underline", (8, 67, cell_w, 2 * scale)),
            ]:
                with self.subTest(scale=scale, cursor=name):
                    self.assertTrue(render(*cursor) == reference)
        # at any size while the cursor before still tells it (Cmd +/-, then r)
        for cell_w, cell_h in ((15, 28), (16, 31), (26, 48)):
            reference = render(20, 100, cell_w, cell_h)
            program["iPreviousCursor"].value = (20, 100, cell_w, cell_h)
            with self.subTest(cursor="underline after a block", height=cell_h):
                self.assertTrue(render(20, 100, cell_w, 2) == reference)

    def test_lines_keep_to_the_rows(self):
        # each display's font size, with the row Ghostty gives it: the font's
        # height in whole pixels, then adjust-cell-height's 8%; in the font
        # the preset brings, and in the normal one, for which ghostty-fx sets FONT_EM
        ctx = moderngl.create_standalone_context(require=410)
        self.addCleanup(ctx.release)
        for name, em, cell_w, cell_h, row in (
            ("Retina 22 pt", None, 24, 44, 48), ("monitor 28.5 pt", None, 15, 29, 31), ("projector 30 pt", None, 16, 30, 32),
            ("Retina 17 pt", "vec2(0.6, 1.32)", 20, 45, 49), ("monitor 22 pt", "vec2(0.6, 1.32)", 13, 29, 31),
            ("projector 23 pt", "vec2(0.6, 1.32)", 14, 30, 32), ("Retina 20 pt", "vec2(0.6, 1.32)", 24, 53, 57),
        ):
            size = (16, row * 40)
            texture = ctx.texture(size, 4, bytes([128, 128, 128, 255]) * (size[0] * size[1]))
            text = (shader.SHADERS / "fx/crt-amber.glsl").read_text()
            # flat and evenly lit, so rows alike come out alike
            for old, new in (("warp = 0.35", "warp = 0.0"), ("VIGNETTE = 0.4", "VIGNETTE = 0.0"),
                             ("ROLL_STRENGTH = 0.05", "ROLL_STRENGTH = 0.0"),
                             ("HUM_STRENGTH = 0.06", "HUM_STRENGTH = 0.0"),
                             ("FONT_EM = vec2(0.54, 1.0)", f"FONT_EM = {em or 'vec2(0.54, 1.0)'}")):
                self.assertIn(old, text)
                text = text.replace(old, new)
            chain = shader.Chain(ctx, [shader.SHADERS / "fx/crt-amber.glsl"], size,
                                 dict(iChannel0=0, iResolution=(*size, 1), iTime=3.0), text)
            for shape, cursor in (("block", (0, 100, cell_w, cell_h)), ("underline", (0, 100, cell_w, 2))):
                with self.subTest(size=name, cursor=shape):
                    chain.passes[0][0]["iCurrentCursor"].value = cursor
                    red = chain.render(texture).read()[4 * 8::4 * size[0]]
                    first, last = red[row:2 * row], red[38 * row:39 * row]
                    self.assertLessEqual(max(abs(a - b) for a, b in zip(first, last)), 1)


if __name__ == "__main__":
    unittest.main()
