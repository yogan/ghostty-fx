"""What the FX page shows of a preset beside its shader: colors, scheme, nvim
highlights, font and accent color, and that its script finds what it changes."""

import re
import unittest

import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("shader_page", ROOT / "tools/shader.py")
shader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shader)


def text(preset):
    return (ROOT / f"shaders/fx/{preset}.glsl").read_text()


class PageLook(unittest.TestCase):
    def test_a_preset_with_a_scheme_and_a_font(self):
        look = shader.page_look(text("synthwave"))
        self.assertEqual((look["scheme"], look["accent"], look["font"]["family"]),
                         ("Fluoromachine", "pink", "Tech Mono FX"))
        self.assertEqual(look["font"]["pt"], shader.display_font_sizes("synthwave"))
        self.assertIn(f"FONT_EM = {look['font']['em']};", text("synthwave"))
        self.assertEqual(look["nvim"]["doc"]["fg"], "#9a86cf")

    def test_a_table_of_its_own_has_no_scheme(self):
        look = shader.page_look(text("matrix"))
        self.assertTrue(look["colors"])
        self.assertFalse({"scheme", "nvim"} & look.keys())

    def test_a_preset_without_a_look(self):
        self.assertEqual(shader.page_look("// ghostty-fx: Plain\n"), {"colors": {}})

    def test_links_and_missing_groups(self):
        look = shader.nvim_look({"@function": {"link": "Function"}, "Function": {"fg": "#111111", "bold": True},
                                 "String": {"fg": "#222222"}, "Type": {"link": "Type"}, "CursorLine": {"bg": "#333333"}})
        self.assertEqual(look["function"], {"fg": "#111111", "bold": True})  # @function.call as @function
        self.assertEqual(look["doc"], {"fg": "#222222"})  # @string.documentation, @string, String
        self.assertEqual(look["type"], {})  # a loop ends
        self.assertEqual(look["line"], {"bg": "#333333"})

    def test_the_page_finds_the_constants_it_sets(self):
        page = (ROOT / "tools/fx-page.html").read_text()
        for name in ("CURSOR_HEIGHT_1X", "FONT_EM"):
            pattern = re.search(rf"/\^?(const \w+ {name} = \[\^;\]\+;)/", page)[1]
            for preset in shader.available():
                for path in shader.stages(preset):
                    source = path.read_text()
                    if f" {name} = " in source:
                        self.assertRegex(source, pattern, path.name)


if __name__ == "__main__":
    unittest.main()
