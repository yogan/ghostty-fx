"""Singularity's darkness along words: a line one or two pixels wide, such as nvim's
indent guides, gets none or one soft dark band, never a row of copies beside it."""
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
AT, NEAR = 1100, 40  # a column over the bright gas left of the hole, and pixels to each side


class SingularityLines(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            cls.context = moderngl.create_standalone_context(require=410)
        except Exception as error:
            raise unittest.SkipTest(f"needs a GPU: {error}")
        cls.addClassCleanup(cls.context.release)
        ground = tuple(v / 255 for v in (30, 30, 46))
        # by the cursor's size: Retina and a 1x monitor
        cls.chains = [shader.Chain(cls.context, shader.stages("singularity"), (W, H), dict(
            iChannel0=0, iResolution=(W, H, 1), iTimeCursorChange=-1000.0, iCursorVisible=0, iFocus=1, iForegroundColor=(0.8, 0.8, 0.9),
            iBackgroundColor=ground, iCurrentCursor=away, iPreviousCursor=away))
            for away in ((-4000.0, -4000.0, 20.0, 45.0), (-4000.0, -4000.0, 13.0, 29.0))]

    def shot(self, chain, color=None, wide=0):
        screen = np.zeros((H, W, 4), np.uint8)
        if color:
            screen[:, AT:AT + wide] = (*color, 255)
        source = self.context.texture((W, H), 4, screen.tobytes())
        source.repeat_x = source.repeat_y = False
        out = np.frombuffer(chain.render(source, 31.0, cursor_age=1000.0).read(), np.uint8).reshape(H, W, 4)
        source.release()
        return out[960:1000, AT - NEAR:AT + NEAR + 1, :3].astype(float).sum((0, 2))

    def test_a_thin_line_has_no_copies(self):
        for chain in self.chains:
            plain = self.shot(chain)
            self.assertGreater(plain.min(), 40 * 3 * 40, "no bright gas there")
            for color in ((49, 50, 68), (90, 120, 190), (205, 214, 244)):  # an indent guide, a bracket, bright text
                for wide in (1, 2):
                    light = self.shot(chain, color, wide) / plain  # 1: as without the line
                    # from beyond the line and its rim outwards it only gets lighter
                    for side in (light[NEAR + 8:], light[NEAR - 6::-1]):
                        drop = (np.maximum.accumulate(side) - side).max()
                        self.assertLess(drop, 0.06, f"a line of {color}, {wide} wide, shows again beside itself")


if __name__ == "__main__":
    unittest.main()
