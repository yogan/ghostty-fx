"""Synthwave's darkness along words, with the sun high in the sky (readable.py's moments
are all before that): it dims the sun between letters, leaves it alone away from them,
and a line one or two pixels wide gets one soft dark band, never a row of copies."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
try:
    import moderngl
    import numpy as np
    import shader
except ImportError as missing:
    raise unittest.SkipTest(f"needs moderngl and numpy: {missing}")

W, H = 3024, 1964
NOON = 475.0  # seconds into the loop
AT, TOP, NEAR = 2178, 700, 60  # a spot inside the sun's upper half, and pixels to each side


class SynthwaveSun(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            cls.context = moderngl.create_standalone_context(require=410)
        except Exception as error:
            raise unittest.SkipTest(f"needs a GPU: {error}")
        cls.addClassCleanup(cls.context.release)
        paths = shader.stages("synthwave")
        theme = shader.preset_theme(paths[-1].read_text())
        cls.color = {name: tuple(int(theme[name][i:i + 2], 16) for i in (0, 2, 4)) for name in ("base", "surface2", "overlay1", "text")}
        ground = tuple(v / 255 for v in cls.color["base"])
        # by the cursor's size: Retina and a 1x monitor
        cls.chains = [shader.Chain(cls.context, paths, (W, H), dict(
            iChannel0=0, iResolution=(W, H, 1), iTimeCursorChange=-1000.0, iCursorVisible=0, iFocus=1, iForegroundColor=(0.8, 0.8, 0.9),
            iBackgroundColor=ground, iCurrentCursor=away, iPreviousCursor=away))
            for away in ((-4000.0, -4000.0, 20.0, 43.0), (-4000.0, -4000.0, 13.0, 29.0))]

    def shot(self, chain, draw=None):
        screen = np.zeros((H, W, 4), np.uint8)
        if draw:
            draw(screen)
        source = self.context.texture((W, H), 4, screen.tobytes())
        source.repeat_x = source.repeat_y = False
        out = np.frombuffer(chain.render(source, NOON, cursor_age=1000.0).read(), np.uint8).reshape(H, W, 4)
        source.release()
        return out[TOP:TOP + 40, AT - NEAR:AT + NEAR + 1, :3].astype(float).sum((0, 2))

    def test_dark_between_letters(self):
        for chain, pen in zip(self.chains, (4, 2)):  # a stem's width; the next one follows after four of them
            def stems(screen):
                for x in range(AT - 50 * pen, AT - pen, 4 * pen):
                    screen[TOP - 10:TOP + 50, x:x + pen] = (*self.color["overlay1"], 255)
            plain = self.shot(chain)
            self.assertGreater(plain.min(), 40 * 3 * 70, "no sun there")
            light = self.shot(chain, stems) / plain
            gaps = [light[NEAR - k * pen + pen // 2] for k in (4, 8, 12)]  # the middle between two stems
            self.assertLess(max(gaps), 0.85, "the sun shines between the letters")
            self.assertGreater(min(gaps), 0.3, "a black outline, not a shadow")
            self.assertGreater(light[NEAR + 24:].min(), 0.97, "dark away from the word")

    def test_a_thin_line_has_no_copies(self):
        for chain in self.chains:
            plain = self.shot(chain)
            for color in ("surface2", "overlay1", "text"):
                for wide in (1, 2):
                    def line(screen):
                        screen[:, AT:AT + wide] = (*self.color[color], 255)
                    light = self.shot(chain, line) / plain  # 1: as without the line
                    # from beyond the line and its seam outwards it only gets lighter
                    for side in (light[NEAR + 8:], light[NEAR - 6::-1]):
                        drop = (np.maximum.accumulate(side) - side).max()
                        self.assertLess(drop, 0.06, f"a line of {color}, {wide} wide, shows again beside itself")


if __name__ == "__main__":
    unittest.main()
