"""tools/cursors.py: a cursor shown as Ghostty draws it passes, one that breaks
a rule is named, and nvim's color is the one it sets."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
try:
    import numpy as np
    from PIL import Image  # noqa: F401
    import moderngl  # noqa: F401
    import cursors
    import shader
except ImportError as missing:
    raise unittest.SkipTest(f"needs moderngl, numpy and pillow: {missing}")

IN_CELL = "vec4 r = iCurrentCursor; bool cell = p.x >= r.x && p.x < r.x + r.z && p.y >= r.y - r.w && p.y < r.y; "


class Cursors(unittest.TestCase):
    def found(self, body, **more):
        """The faults in the shell of a preset that does this to the screen's color c at p."""
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "fx").mkdir()
            (Path(folder) / "fx/trial.glsl").write_text(
                "// ghostty-fx: Trial\nvoid mainImage(out vec4 c, in vec2 p) { c = texture(iChannel0, p / iResolution.xy); " + body + " }\n")
            with patch.multiple(cursors, PLACES=cursors.PLACES[:1], MOMENTS=cursors.MOMENTS[:1]), \
                    patch.object(shader, "SHADERS", Path(folder)), patch.object(shader, "ghostty_config", return_value=""):
                return cursors.faults(cursors.judge(("trial", "", 2))[0]["shell"])

    def test_a_screen_left_alone_passes_also_moved(self):
        self.assertEqual(self.found(""), [])
        self.assertEqual(self.found("c = texture(iChannel0, (p + vec2(31.0, -9.0)) / iResolution.xy);"), [])

    def test_a_broken_rule_is_named(self):
        filled, = self.found(IN_CELL + "if (cell && iFocus == 0) c = vec4(0.9, 0.9, 0.9, 1.0);")
        self.assertIn("without focus filled too", filled)
        drowned, = self.found(IN_CELL + "if (cell && iFocus == 1 && r.z > 10.0 && r.w > 10.0) c = vec4(1.0);")
        self.assertIn("letter under the block hard to read", drowned)
        gone = self.found(IN_CELL + "if (cell && r.z < 10.0) c = vec4(iBackgroundColor, 1.0);")
        self.assertEqual([fault.split(" hardly")[0] for fault in gone], ["bar"])

    def test_nvims_color_is_the_one_it_sets(self):
        look = lambda preset: cursors.colors(preset, (shader.SHADERS / f"fx/{preset}.glsl").read_text())
        with patch.object(shader, "ghostty_config", return_value="cursor-color = #80faff\n"):
            self.assertEqual(look("vhs")["shell"][0], "80faff")
            self.assertEqual(look("vhs")["nvim"][0], "e95378")
            self.assertEqual(look("acid")["nvim"][0], "80faff")  # one that only reverses keeps the terminal's


if __name__ == "__main__":
    unittest.main()
