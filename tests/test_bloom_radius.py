"""Offline regression for Bloom's halo radius on 1x and 2x surfaces. It renders
with OpenGL: uv run --with moderngl python3 -m unittest discover -s tests"""

import sys
import tempfile
import unittest
from pathlib import Path

try:
    import moderngl
except ImportError:
    moderngl = None

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import shader


@unittest.skipIf(moderngl is None, "needs moderngl: uv run --with moderngl python3 -m unittest ...")
class BloomRadiusTest(unittest.TestCase):
    def test_halo_on_two_surfaces(self):
        self.check_halo(shader.SHADERS / "fx/bloom.glsl")

    def test_preview_calibration(self):
        source = (shader.SHADERS / "fx/bloom.glsl").read_text()
        calibration = "const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;"
        self.assertIn(calibration, source)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "bloom.glsl"
            path.write_text(
                source.replace(calibration, "uniform float CURSOR_HEIGHT_1X;")
            )
            # FX page sets this uniform to the rounded cursor height divided
            # by its display scale, even as the card and font size change.
            for height in (8, 39):
                with self.subTest(preview_height_1x=height):
                    self.check_halo(path, height)

    def check_halo(self, path, preview_height=None):
        ctx = moderngl.create_standalone_context(require=410)
        self.addCleanup(ctx.release)
        size = (64, 64)
        # Same framebuffer dimensions on both monitors. Only the cursor metrics
        # differ. Leave the bright stroke fixed to isolate the full-screen pass.
        data = bytes(
            255 if 30 <= x < 34 and 24 <= y < 40 else 0
            for y in range(64)
            for x in range(64)
            for _ in range(4)
        )
        texture = ctx.texture(size, 4, data)
        uniforms = dict(iChannel0=0, iResolution=(*size, 1))
        chain = shader.Chain(ctx, [path], size, uniforms)
        program = chain.passes[0][0]

        def render(current, previous, style, prev_style):
            for name, value in dict(
                iCurrentCursor=(32, 40, *current),
                iPreviousCursor=(32, 40, *previous),
                iCurrentCursorStyle=style,
                iPreviousCursorStyle=prev_style,
            ).items():
                if name in program:
                    program[name].value = value
            return chain.render(texture).read()

        for scale in (1, 2):
            if preview_height is None:
                block = (12 * scale, 26 * scale)
                invalid_width = 64
            else:
                height = preview_height * scale + int(scale == 2)
                program["CURSOR_HEIGHT_1X"].value = height / scale
                block = (round(height / 2.2), height)
                invalid_width = 6 * block[0]  # wider than even a two-cell 2x glyph
            bar = (1, block[1])
            underline = (block[0], 1)
            wide = (2 * block[0], 1)
            reference = render(block, block, 0, 0)
            # A 24-point spiral reaches just under 7 pixels per unit of scale.
            leftmost = min(
                x for x in range(30) for y in range(64) if reference[(y * 64 + x) * 4]
            )
            self.assertLessEqual(abs((30 - leftmost) - 7 * scale), 2)
            for current, previous in [
                (underline, block),
                (block, underline),
                (bar, block),
                (wide, block),
                (block, wide),
                ((0, 0), block),
                ((invalid_width, 3), block),
                (block, (0, 0)),
            ]:
                for style, prev_style in [
                    (3, 0),
                    (0, 3),
                ]:  # r, Esc; stale or fresh style
                    with self.subTest(
                        scale=scale, current=current, previous=previous, style=style
                    ):
                        self.assertTrue(
                            render(current, previous, style, prev_style) == reference
                        )


if __name__ == "__main__":
    unittest.main()
