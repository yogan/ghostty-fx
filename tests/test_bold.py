"""tools/bold.py: thickened strokes that close the gaps in letters are found."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
try:
    import numpy as np
    import CoreText  # noqa: F401
    import Quartz  # noqa: F401
    import bold
    import shader
except ImportError as missing:
    raise unittest.SkipTest(f"needs numpy and pyobjc: {missing}")


class Bold(unittest.TestCase):
    def test_a_gap_is_what_lies_between_two_strokes(self):
        ink = np.zeros((5, 9))
        ink[1:4, 1:3] = ink[1:4, 5:7] = 1
        self.assertEqual(bold.gaps(ink), 3)  # a row each, and none along the columns
        ink[1:4, 3:5] = 0.8  # nearly filled
        self.assertEqual(bold.gaps(ink), 0)

    def test_fixedsys_needs_its_bold_face(self):
        font = shader.preset_font("crt-color")
        self.assertLess(bold.closed(font, 1)[0], bold.LIMIT)
        both = bold.faces
        self.addCleanup(setattr, bold, "faces", both)
        bold.faces = lambda font, size: (both(font, size)[0],) * 2 + (True,)
        for scale in (1, 2):
            share, blots, _ = bold.closed(font, scale)
            self.assertGreater(share, bold.LIMIT)
            self.assertLessEqual(set("mWM"), set(blots))

    def test_where_italics_come_from(self):
        font = shader.preset_font("crt-color")
        self.assertEqual(bold.italics(font), "upright")
        self.assertEqual(bold.italics({**font, "styles": ()}), "slanted")
        system = dict(file="", styles=())
        self.assertEqual(bold.italics(dict(system, family="Menlo")), "its own")
        self.assertEqual(bold.italics(dict(system, family="Monaco")), "slanted")


if __name__ == "__main__":
    unittest.main()
