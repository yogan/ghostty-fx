"""tools/scheme.py: a preset's colors from a Neovim color scheme."""
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
try:
    import scheme
except ImportError as missing:
    raise unittest.SkipTest(f"needs moderngl, numpy and pillow: {missing}")


class Apart(unittest.TestCase):
    def test_a_color_of_its_own_stays(self):
        self.assertEqual(scheme.apart("63cdcf", {"ffffff", "63cd80"}), "63cdcf")

    def test_a_color_the_scheme_uses_moves_in_blue(self):
        self.assertEqual(scheme.apart("63cdcf", {"63cdcf"}), "63cdd8")

    def test_it_moves_down_where_there_is_no_room_above(self):
        self.assertEqual(scheme.apart("82aaff", {"82aaff"}), "82aaf6")

    def test_it_keeps_clear_of_like_colors_too(self):
        self.assertEqual(scheme.apart("63cdcf", {"63cdcf", "65cfda"}), "63cdc6")


THEMES = scheme.shader.SHADERS / "fx/themes"
LOOKS = {path.name: scheme.shader.switcher()["looks"].parse_theme(path.read_text())
         for path in sorted(THEMES.iterdir()) if path.suffix == "" and path.name != "catppuccin"}


class Warnings(unittest.TestCase):
    """Claude's statusline warns in nvim's colors, in every preset with a theme."""

    def test_they_are_those_of_nvims_diagnostics(self):
        for preset, theme in LOOKS.items():
            path = THEMES / f"{preset}.json"
            if not path.exists():
                continue  # its nvim is Catppuccin in the theme's colors
            own = {name: theme[source] for name, source in scheme.BAR.get(preset, {}).items() if name in ("warning", "error")}
            expected = {"warning": theme["yellow"], "error": theme["red"]} | scheme.alarms(json.loads(path.read_text()), theme) | own
            with self.subTest(preset):
                self.assertEqual({name: theme[name] for name in expected if name in ("warning", "error")}, expected)

    def test_they_are_readable_and_apart(self):
        for preset, theme in LOOKS.items():
            steps = [theme[name] for name in ("warning", "high", "error")]
            enough = min(scheme.ALARMS, scheme.contrast(theme["blue"], theme["surface0"]))
            with self.subTest(preset):
                self.assertEqual(len(set(steps)), 3, steps)
                for color in steps:
                    self.assertGreaterEqual(scheme.contrast(color, theme["surface0"]), enough, color)


@unittest.skipUnless(shutil.which("nvim"), "no nvim")
class Capture(unittest.TestCase):
    def test_a_group_linked_to_itself_sets_nothing(self):
        with tempfile.TemporaryDirectory() as plugin:
            (Path(plugin) / "colors").mkdir()
            (Path(plugin) / "colors/loop.lua").write_text(
                'vim.api.nvim_set_hl(0, "Exception", { link = "Exception" })\n'
                'vim.api.nvim_set_hl(0, "Normal", { fg = "#abcdef" })\n')
            groups, _ = scheme.capture(plugin, "loop")
        self.assertEqual(groups["Exception"], {})
        self.assertEqual(groups["Normal"], {"fg": "#abcdef"})


if __name__ == "__main__":
    unittest.main()
