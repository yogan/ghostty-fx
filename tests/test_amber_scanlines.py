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

        # Ghostty's metrics at font-size 20: a block's height is a fraction of
        # a pixel off the underline's width times 2.2, which once rounded to
        # rows a pixel apart.
        for scale in (1, 2):
            cell_w, cell_h = 12 * scale, 26 * scale
            reference = render(20, 100, cell_w, cell_h)
            for name, cursor in [
                ("underline", (20, 100, cell_w, 1 * scale)),
                ("bar", (20, 100, 2 * scale, cell_h)),
                ("moved", (44, 40, cell_w, cell_h)),
                ("moved underline", (8, 67, cell_w, 2 * scale)),
            ]:
                with self.subTest(scale=scale, cursor=name):
                    self.assertTrue(render(*cursor) == reference)


if __name__ == "__main__":
    unittest.main()
