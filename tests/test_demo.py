"""Demo's cursor follows the show demo.glsl runs: the same clock, parts' ends,
part count, wipe and the plasma's, the glenz's and the bobs' themes, and the PART variant reaches it (ghostty-fx and
shader.py set the constants a cursor declares too)."""

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import shader

FX = ROOT / "shaders" / "fx"


def constant(text, name):
    found = re.findall(rf"^const \w+ {name} = ([^;]+);", text, re.M)
    assert len(found) == 1, f"{name}: {found}"
    return found[0]


class DemoShowTest(unittest.TestCase):
    def test_cursor_mirrors_the_show(self):
        demo = (FX / "demo.glsl").read_text()
        cursor = (FX / "cursor" / "bobs.glsl").read_text()
        self.assertIn("// ghostty-fx-cursor: cursor/bobs.glsl", demo)
        for name in ("PART", "SHOW", "PART_COUNT", "WIPE_TIME"):
            self.assertEqual(float(constant(demo, name)), float(constant(cursor, name)), name)
        self.assertEqual(constant(demo, r"PART_ENDS\[PART_COUNT\]"), constant(cursor, r"PART_ENDS\[PART_COUNT\]"))
        plasma = (FX / "demo" / "plasma.glsl").read_text()
        for name in ("PLASMA_THEME_COUNT", "PLASMA_THEME_BLEND"):
            self.assertEqual(float(constant(plasma, name)), float(constant(cursor, name)), name)
        glenz = (FX / "demo" / "glenz.glsl").read_text()
        for name in ("GLENZ_THEME_COUNT", "GLENZ_THEME_BLEND"):
            self.assertEqual(float(constant(glenz, name)), float(constant(cursor, name)), name)
        metaballs = (FX / "demo" / "metaballs.glsl").read_text()
        for name in ("META_THEME_COUNT", "META_THEME_BLEND"):
            self.assertEqual(float(constant(metaballs, name)), float(constant(cursor, name)), name)

    def test_part_variant_reaches_the_cursor(self):
        cursor = (FX / "cursor" / "bobs.glsl").read_text()
        shared = shader.with_shared(cursor, "PART=3,TUNNEL_SHINE=false")
        self.assertEqual(constant(shared, "PART"), "3")

    def test_parts_are_not_presets(self):
        self.assertFalse(list(FX.glob("demo-*.glsl")))
        self.assertEqual(len(list((FX / "demo").glob("*.glsl"))), int(constant((FX / "demo.glsl").read_text(), "PART_COUNT")))


if __name__ == "__main__":
    unittest.main()
