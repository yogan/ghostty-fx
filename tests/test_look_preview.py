"""The parts of tools/look-preview.py that need no window: the group, a preset's
copy, what counts as changed, fonts that crash Ghostty, the page's data, and how
a run goes on after a crash (with a window that is none)."""

from contextlib import redirect_stdout
import importlib.util
from io import StringIO
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))  # as when it runs
spec = importlib.util.spec_from_file_location("look_preview", ROOT / "tools/look-preview.py")
look = importlib.util.module_from_spec(spec)
spec.loader.exec_module(look)


def font_file(**tables):
    """A font file with just these tables."""
    head, body, at = struct.pack(">4s4H", b"\0\1\0\0", len(tables), 0, 0, 0), b"", 12 + 16 * len(tables)
    for tag, data in tables.items():
        head += struct.pack(">4sIII", tag.encode().ljust(4), 0, at + len(body), len(data))
        body += data
    return head + body


EMPTY_SVG = bytes.fromhex("00000000000a000000000000")  # Eirian's
SVG = struct.pack(">HIIH", 0, 10, 0, 1) + bytes(12)


class Picture:
    def save(self, file, **_):
        file.write_text("picture")


class Window:
    """A home that takes pictures of nothing; `ends` gives Ghostty's exit code
    for a pair, None to go on."""

    def __init__(self, ends=lambda color, font: None):
        self.ends, self.window, self.process, self.opened, self.worn = ends, None, mock.Mock(), 0, []

    def open(self, _):
        self.opened += 1
        self.window = (1, 1048.0)
        self.process.poll.return_value = None
        return self.window

    def close(self):
        self.window = None

    def wear(self, preset, texts, color, font):
        self.worn.append(look.pair_name(preset, color, font))
        if (code := self.ends(color, font)) is not None:
            raise look.WindowGone(code)

    def pictures(self):
        return {app: Picture() for app, _ in look.APPS}


class LookPreviewTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name).resolve()
        for theme in ("one", "two"):
            (self.folder / theme).mkdir()
            for name in ("synthwave", "synthwave.json", "synthwave-license.txt"):
                (self.folder / theme / name).write_text("# a theme\nbase 101010\ntext eeeeee\n" if name == "synthwave" else "{}")
        (self.folder / "good.ttf").write_bytes(font_file(glyf=b"1234"))
        self.group = {"title": "A group", "out": "out", "presets": [{"id": "synthwave", "name": "Synthwave", "time": 12,
            "colors": [{"id": "one", "name": "One", "theme": "one", "tag": "recommended"}, {"id": "two", "theme": "two"}],
            "fonts": [{"id": "good", "family": "Good", "size": 17, "files": ["good.ttf"]}, {"id": "other", "family": "Other", "size": 19}]}]}

    def read(self):
        (self.folder / "group.json").write_text(json.dumps(self.group))
        return look.read_group(self.folder / "group.json")

    def page(self):
        page = look.Page(self.read())
        page.write()
        return page

    def shoot(self, page, window):
        preset, problems = page.group["presets"][0], []
        with redirect_stdout(StringIO()):
            look.shoot_preset(preset, [pair for pair in look.pairs(preset) if not page.done(look.pair_name(preset, *pair))],
                              window, page, threading.Lock(), problems)
        return problems

    # ---------- the group ----------

    def test_a_group_has_all_pairs_and_the_preset_as_it_is_first(self):
        preset = self.read()["presets"][0]
        names = [look.pair_name(preset, *pair) for pair in look.pairs(preset)]
        self.assertEqual(names, ["synthwave-now-now", "synthwave-one-good", "synthwave-two-good", "synthwave-one-other", "synthwave-two-other"])
        preset["colors"] = []
        self.assertEqual([look.pair_name(preset, *pair) for pair in look.pairs(preset)], ["synthwave-now-now", "synthwave-now-good", "synthwave-now-other"])

    def test_all_that_is_wrong_with_a_group_is_told_at_once(self):
        preset = self.group["presets"][0]
        preset["colors"][0]["theme"] = "none"
        preset["colors"][1]["id"] = "now"
        preset["fonts"][0]["files"] = ["none.ttf"]
        del preset["time"]
        with self.assertRaises(SystemExit) as error:
            self.read()
        for part in ("no synthwave, synthwave.json", "now is no id", "no file", "needs a time"):
            self.assertIn(part, str(error.exception))

    # ---------- a preset's copy ----------

    def test_every_preset_and_cursor_stage_freezes_before_its_code(self):
        for path in [*(ROOT / "shaders/fx").glob("*.glsl"), *(ROOT / "shaders/fx/cursor").glob("*.glsl")]:
            with self.subTest(path.name):
                head, code = look.frozen(path.read_text(), 12).split("#define iTime 12.0\n#define iTimeCursorChange -1000.0\n")
                self.assertTrue(all(not line or line.startswith("//") for line in head.splitlines()))
                self.assertEqual(head + code, path.read_text())

    def test_another_theme_and_font_take_the_place_of_its_own(self):
        text = (ROOT / "shaders/fx/crt-game.glsl").read_text()
        font = {"family": "Other", "size": 17}
        new = look.dressed(text, "crt-game", {"id": "x"}, font)
        self.assertEqual(new.split("\n")[0], text.split("\n")[0])
        self.assertEqual(look.FONT_LINE.findall(new), ["// ghostty-fx-font: Other; 2x 17 pt; 1x 22 pt; cask font-x\n"])
        self.assertEqual(look.THEME_LINE.findall(new), ["// ghostty-fx-theme: themes/crt-game\n"])
        same = look.dressed(text, "crt-game")
        self.assertEqual(look.FONT_LINE.findall(same), look.FONT_LINE.findall(text))
        self.assertEqual(look.THEME_LINE.findall(same), look.THEME_LINE.findall(text))

    @unittest.skipIf(importlib.util.find_spec("fontTools") is None, "needs fonttools")
    def test_a_fonts_proportions_reach_the_shaders(self):
        # the fonts that ship give what their presets name
        for preset, file, size in (("crt-game", "MotherSlabFX", 18), ("matrix", "WhiteRabbitFX", 20), ("aoc", "ProFontFX", 14.5), ("crt-color", "FixedsysFX", 20)):
            text = (ROOT / f"shaders/fx/{preset}.glsl").read_text()
            font = {"family": file, "size": size, "files": [ROOT / f"shaders/fx/fonts/{file}.ttf"]}
            own = [float(part) for part in re.search(r"FONT_EM = vec2\((.+?), (.+?)\)", text).groups()]
            for a, b in zip(look.proportions(font), own):
                self.assertAlmostEqual(a, b, places=3, msg=preset)
            for stage in ("clawd", "cursor/twinkle"):
                fitted = look.fitted((ROOT / f"shaders/fx/{stage}.glsl").read_text(), font)
                self.assertIn(f"FONT_EM = vec2({own[0]:.4g}, {own[1]:.4g});", fitted)
                points = float(re.search(r"CURSOR_HEIGHT_1X = ([\d.]+) \* FONT_EM\.y;", fitted)[1])
                self.assertGreaterEqual(2 * (size - 2) / points, 1.5)  # Retina
                self.assertLess((1.3 * size + 2) / points, 1.5)  # a monitor

    def test_marked_text_is_found_in_a_themes_colors(self):
        for preset in ("clawd", "abyss", "demo"):
            new = look.marking((ROOT / f"shaders/fx/{preset}.glsl").read_text(), "crt-game", ROOT / "shaders/fx/themes")
            self.assertIn("const int MARKER_COUNT = 2;", new)
            self.assertIn("MARKERS[MARKER_COUNT] = vec3[](vec3(174.79, 122.83, 80.28), vec3(82.10, 86.81, 103.46));", new)
            self.assertNotIn("#a6e3a1 green", new)

    def test_the_real_desktop_is_left_alone(self):
        text = (ROOT / "shaders/fx/crt-game.glsl").read_text()
        self.assertTrue(look.DESKTOP_LINES.search(text))
        self.assertIsNone(look.DESKTOP_LINES.search(look.dressed(text, "crt-game")))

    def test_a_window_starts_in_the_size_of_its_display(self):
        config = "font-size = 22\nkeybind = f17=set_font_size:17\nkeybind = f18=set_font_size:22.5\n"
        self.assertTrue(look.sized(config, 2).startswith("font-size = 17\n"))
        self.assertTrue(look.sized(config, 1).startswith("font-size = 22.5\n"))
        self.assertEqual(look.sized("font-size = 13\n", 2), "font-size = 13\n")

    # ---------- fonts ----------

    def test_an_empty_svg_table_is_a_fault(self):
        self.assertIn("SVG", look.font_fault(font_file(glyf=b"1234", SVG=EMPTY_SVG)))
        self.assertIsNone(look.font_fault(font_file(glyf=b"1234", SVG=SVG)))
        self.assertIsNone(look.font_fault(font_file(glyf=b"1234")))
        (self.folder / "good.ttf").write_bytes(font_file(SVG=EMPTY_SVG))
        self.assertEqual(list(look.faulty_fonts(self.read())), [("synthwave", "good")])

    def test_the_shipped_fonts_have_no_fault(self):
        for path in (ROOT / "shaders/fx/fonts").glob("*.ttf"):
            self.assertIsNone(look.font_fault(path.read_bytes()), path.name)

    # ---------- what is taken again ----------

    def test_only_what_changed_is_taken_again(self):
        page = self.page()
        self.assertEqual(self.shoot(page, Window()), [])
        self.assertTrue(all(map(page.done, page.wanted)))

        def left():
            page = self.page()
            return sorted(pair.removeprefix("synthwave-") for pair in page.wanted if not page.done(pair))

        self.assertEqual(left(), [])
        self.group["presets"][0]["fonts"][1]["note"] = "words alone change no picture"
        self.assertEqual(left(), [])
        self.group["presets"][0]["fonts"][1]["size"] = 20
        self.assertEqual(left(), ["one-other", "two-other"])
        self.group["presets"][0]["fonts"][1]["size"] = 19
        (self.folder / "two/synthwave").write_text("base 202020\n")
        self.assertEqual(left(), ["two-good", "two-other"])
        self.group["presets"][0]["time"] = 13
        self.assertEqual(len(left()), 5)

    def test_pictures_of_a_choice_taken_out_go(self):
        self.shoot(self.page(), Window())
        self.group["presets"][0]["fonts"].pop()
        self.page()
        self.assertEqual(len(list((self.folder / "out/shots").iterdir())), 3 * len(look.APPS))

    # ---------- a run ----------

    def test_a_font_that_crashes_is_named_and_the_rest_goes_on(self):
        page = self.page()
        window = Window(lambda color, font: 1 if font and font["id"] == "good" else None)
        problems = self.shoot(page, window)
        self.assertEqual(len(problems), 1)
        self.assertIn("font Good", problems[0])
        self.assertEqual(sum("good" in pair for pair in window.worn), 1)
        self.assertEqual(sorted(pair for pair in page.wanted if not page.done(pair)),
                         ["synthwave-one-good", "synthwave-two-good"])
        data = page.data()
        self.assertEqual(data["total"], len(data["shots"]))
        self.assertEqual(data["presets"][0]["fonts"][0]["note"], "Crashes Ghostty.")

    def test_a_closed_window_is_opened_again_but_not_forever(self):
        codes = [0, 0]
        page, window = self.page(), Window(lambda *_: codes.pop() if codes else None)
        self.assertEqual(self.shoot(page, window), [])
        self.assertEqual(window.opened, 3)
        page.record.clear()
        window = Window(lambda *_: 0)
        self.assertIn("did not stay open", self.shoot(page, window)[0])
        self.assertEqual(window.opened, 4)

    def test_a_picture_equal_to_the_one_before_is_not_taken(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("needs pillow")
        home, shades = look.Home(self.folder / "home"), [10, 10, 10, 20]
        home.folder.mkdir()
        home.window, home.process = (1, 50.0), mock.Mock()
        home.process.poll.return_value = None

        def capture(command, **_):
            Image.new("RGB", (100, 100), (shades.pop(0),) * 3).save(command[-1])

        with mock.patch.object(look, "awake", return_value=True), mock.patch.object(look, "pause"), \
                mock.patch.object(look, "window_of", return_value=(1, 50.0)), \
                mock.patch.object(subprocess, "run", side_effect=capture):
            first, second = home.picture(), home.picture()
            self.assertEqual((first.getpixel((0, 0))[0], second.getpixel((0, 0))[0]), (10, 20))
            self.assertEqual(first.size, (100, 34))
            shades[:] = [20] * 3
            with self.assertRaises(TimeoutError):
                home.picture(tries=3)

    def test_a_shrunken_window_is_taken_again(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("needs pillow")
        home, widths = look.Home(self.folder / "home"), [42, 71, 100]
        home.folder.mkdir()
        # measured as it opened, it was smaller
        home.window, home.process = (1, 48.0), mock.Mock()
        home.process.poll.return_value = None

        def capture(command, **_):
            Image.new("RGB", (widths.pop(0), 100)).save(command[-1])

        with mock.patch.object(look, "awake", return_value=True), mock.patch.object(look, "pause"), \
                mock.patch.object(look, "window_of", return_value=(1, 50.0)), \
                mock.patch.object(subprocess, "run", side_effect=capture):
            self.assertEqual(home.picture().width, 100)

    def test_every_app_has_its_window(self):
        for app, _ in [*look.APPS, *look.EVERY]:
            self.assertTrue(app == "fish" or app in look.NVIMS or app in look.PRINTS, app)
        self.assertLessEqual(dict(look.APPS).keys(), dict(look.EVERY).keys())
        # the page's buttons are the tabs in the pictures, whose first is fish
        self.assertEqual([app for app, _ in look.APPS], [name for _, name in look.APPS])
        self.assertEqual((look.APPS[0][0], look.EVERY[0][0]), ("fish", "fish"))
        # one key and one column each on the page
        page = (ROOT / "tools/look-preview.html").read_text()
        self.assertIn(f"#app{{grid-template-columns:repeat({len(look.APPS)},", page)
        self.assertIn(f"<kbd>{len(look.APPS)}</kbd>", page)

    def test_a_preset_is_asked_for_with_all_its_variants_or_one(self):
        import shader
        ids = lambda *names: [f"{preset}:{variant.id}" for preset, variant in shader.asked(names)]
        self.assertEqual(ids("clawd", "rain"), ["clawd:full", "clawd:skating", "rain:full"])
        self.assertEqual(ids("clawd:skating"), ["clawd:skating"])
        self.assertGreater(len(ids()), len(shader.available()))
        for wrong in ("clawd:nope", "nope"):
            with self.assertRaises(SystemExit):
                ids(wrong)
        self.assertEqual([shader.titled(*it) for it in shader.asked(["clawd:skating", "rain"])], ["Clawd in Space, Skating", "Rain"])

    def test_what_another_preset_has_is_marked(self):
        (self.folder / "one/synthwave").write_text((ROOT / "shaders/fx/themes/demo").read_text())
        (self.folder / "two/synthwave").write_text("# terafox (https://github.com/EdenEast/nightfox.nvim, see x), as\n")
        self.group["presets"][0]["fonts"][1]["family"] = "Geist Mono"
        preset = self.page().data()["presets"][0]
        self.assertEqual([color["used"] for color in preset["colors"]], [["Demo"], []])
        self.assertEqual(preset["colors"][1]["note"], "Thermal Camera has carbonfox.")
        self.assertEqual([font["used"] for font in preset["fonts"]], [[], ["Tetromino"]])
        # its own does not count
        self.assertNotIn("Tech Mono FX", look.used("synthwave")[0])

    def test_the_data_file_calls_the_page(self):
        page = self.page()
        text = (self.folder / "out/data.js").read_text()
        data = json.loads(text.removeprefix("group(").removesuffix(");\n"))
        self.assertEqual((data["title"], data["total"], data["shots"]), ("A group", 5, {}))
        self.assertEqual([color["tag"] for color in data["presets"][0]["colors"]], ["recommended", ""])
        base = next(line.split()[1] for line in (ROOT / "shaders/fx/themes/synthwave").read_text().splitlines()
                    if line.startswith("base "))
        self.assertEqual(data["presets"][0]["now"]["color"]["sw"][0], f"#{base}")
        self.assertEqual(data["presets"][0]["colors"][0]["sw"][0], "#101010")
        self.assertTrue((page.out / "index.html").is_file())


if __name__ == "__main__":
    unittest.main()
