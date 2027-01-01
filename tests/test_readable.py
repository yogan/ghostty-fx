"""tools/readable.py: letters are found where a preset moved them, and one with
too little contrast to what is around it counts as lost."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
try:
    import numpy as np
    from PIL import Image  # noqa: F401
    import readable
except ImportError as missing:
    raise unittest.SkipTest(f"needs numpy and pillow: {missing}")


class Readable(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ink = readable.code((100, 100, 100))[..., 3].astype(np.float32) / 255

    def grid(self, letters=0.2, ground=0.0, by=(0, 0), spot=None):
        """The contrasts on a screen of that light, its text moved, with a bright spot."""
        ink = np.roll(self.ink, by, (0, 1))
        back = np.full_like(ink, ground)
        if spot:
            back[spot] = letters
        return readable.contrasts(back + (letters - back) * ink, ink, self.ink)

    def test_contrast_is_that_of_light(self):
        grid = self.grid()
        self.assertAlmostEqual(float(np.nanmedian(grid)), 0.25 / 0.05, places=2)
        self.assertEqual(int((grid < readable.LOST).sum()), 0)

    def test_moved_letters_are_followed(self):
        grid = self.grid(by=(14, -22))
        self.assertGreater(float((grid[~np.isnan(grid)] > 4.5).mean()), 0.99)

    def test_a_bright_spot_loses_the_letters_on_it(self):
        spot = slice(10 * 45, 16 * 45), slice(20 * 20, 60 * 20)
        grid = self.grid(spot=spot)
        lost = grid < readable.LOST
        self.assertTrue(lost[11:15, 21:59][~np.isnan(grid[11:15, 21:59])].all())
        self.assertEqual(int(lost.sum()), int(lost[9:17, 19:61].sum()))
        share, y, x = readable.worst_area(grid)
        self.assertEqual(share, 1)
        self.assertTrue(9 <= y <= 16 and 8 <= x <= 60)

    def test_hold_turns_down_what_got_harder_to_read(self):
        limits = {"lost": {"Old": 0.02}, "not judged": ["Color"]}
        said = lambda lost, unknown=(): list(readable.harder(lost, unknown, limits))
        self.assertEqual(said({"Old": 0.0205, "New": readable.SHARE}, ["Color"]), [])
        self.assertEqual(len(said({"Old": 0.03, "New": 0.01}, ["Gone"])), 3)


if __name__ == "__main__":
    unittest.main()
