"""The accents policy of bin/ghostty-fx: defaults per power and display, and a
choice that lasts only for the effect at hand."""

import json
import os
import re
import runpy
import subprocess
import tempfile
import unittest
from contextlib import ExitStack, redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / "bin/ghostty-fx"
REAL_RUN = subprocess.run  # before setUp mocks it, for the tests that need git

# A cheap effect (accents add 0.4 W on the built-in display) and a costly one
# (14 W); the external figures are small for both.
CHEAP = """// ghostty-fx: Cheap
// Power (GPU over effects off):
// external 0.00 W, with accents 0.10 W; built-in 0.50 W, with accents 0.90 W.
const bool ACCENTS = true;
"""
COSTLY = """// ghostty-fx: Costly
// Power (GPU over effects off):
// external 0.10 W, with accents 0.80 W; built-in 1.70 W, with accents 15.8 W.
const bool ACCENTS = true;
"""
PLAIN = """// ghostty-fx: Plain
"""
OWN_FONT = """// ghostty-fx: Own Font
// ghostty-fx-font: Some Mono; 2x 22 pt; 1x 28.5 pt; cask font-some
const vec2 FONT_EM = vec2(0.54, 1.0); // its proportions
"""
NORMAL_KEYS = "font-size = 22\nkeybind = f17=set_font_size:17\nkeybind = f18=set_font_size:22\nkeybind = f19=set_font_size:23\n"


class FxTest(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        home = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        self.config = home / ".config/ghostty"
        fx = self.config / "shaders/fx"
        fx.mkdir(parents=True)
        for name, text in (("cheap", CHEAP), ("costly", COSTLY), ("plain", PLAIN)):
            (fx / f"{name}.glsl").write_text(text)
        (fx / "order").write_text("cheap\ncostly\nplain\n")
        stack.enter_context(patch.dict(os.environ, {"HOME": str(home), "GHOSTTY_FX_ACCENTS": "",
                                                    "GHOSTTY_FX_MEASURING": ""}))
        stack.enter_context(patch("subprocess.run")).return_value.returncode = 1  # no Ghostty
        self.main = runpy.run_path(str(SCRIPT))["main"]
        self.fx_dir = fx
        self.git_pushed_text = self.main.__globals__["pushed_text"]
        # released as they are (none new or edited), unless a test says otherwise
        self.main.__globals__["pushed_text"] = lambda relative: (fx / relative).read_text() if (fx / relative).is_file() else None

    def fx(self, *args):
        out = StringIO()
        with redirect_stdout(out):
            self.main(list(args))
        return out.getvalue()

    def state(self):
        text = (self.config / "fx-state.js").read_text()
        return json.loads(text.removeprefix("ghosttyFxState(").removesuffix(");\n"))

    def accents(self):
        return self.state()["accentsByPreset"]


class AccentsPolicy(FxTest):
    def test_defaults(self):
        self.fx("power", "ac")
        self.fx("display", "normal")
        self.fx("cheap")
        self.assertEqual(self.accents(), {"cheap": True, "costly": True, "plain": True})
        self.fx("display", "dense")  # the built-in display, on AC as on battery
        self.fx("cheap")
        self.assertEqual(self.accents(), {"cheap": True, "costly": False, "plain": False})
        self.fx("display", "normal")
        self.fx("power", "battery")  # the monitors, on battery: both cheap there
        self.assertEqual(self.accents(), {"cheap": True, "costly": True, "plain": False})

    def test_choice_lasts_for_the_effect_at_hand(self):
        self.fx("power", "battery")
        self.fx("display", "dense")
        self.fx("costly")
        # on, against the default: what it costs, and what the accents add
        self.assertEqual(self.fx("accents").splitlines()[1], "16 W · +14 W for accents")
        self.assertTrue(self.state()["accents"])
        self.assertEqual(self.state()["override"], "costly")
        self.fx("next")  # plain
        self.fx("prev")  # costly again: its default
        self.assertFalse(self.state()["accents"])
        self.assertIsNone(self.state()["override"])

    def test_choice_back_to_the_default_is_no_choice(self):
        self.fx("cheap")
        # off, against the default: what is left, and what that saves
        self.assertEqual(self.fx("accents", "off").splitlines()[1], "≈ 0 W · 0.1 W saved")
        self.assertEqual(self.state()["override"], "cheap")
        self.assertEqual(self.fx("accents", "on").splitlines()[1], "0.1 W")  # the default: no hint
        self.assertIsNone(self.state()["override"])

    def test_off_and_power_change_bring_back_the_defaults(self):
        self.fx("power", "ac")
        self.fx("cheap")
        self.fx("accents", "off")
        self.fx("toggle")  # off
        self.fx("toggle")  # cheap again
        self.assertTrue(self.state()["accents"])
        self.fx("accents", "off")
        self.fx("power", "ac")  # unchanged: the choice stays
        self.assertFalse(self.state()["accents"])
        self.fx("power", "battery")
        self.assertTrue(self.state()["accents"])

    def test_figures_of_this_mac(self):
        # this Mac's lines, though another machine's come first
        fx = self.config / "shaders/fx/two.glsl"
        fx.write_text("// ghostty-fx: Two\n"
                      "// Power (GPU over effects off; M4 Pro, December 2026; see):\n"
                      "// external 0.10 W, with accents 0.20 W; built-in 1.00 W, with accents 9.00 W.\n"
                      "// Power (GPU over effects off; M5 Pro, December 2026; see):\n"
                      "// external 0.10 W, with accents 0.20 W; built-in 1.00 W, with accents 2.00 W.\n"
                      "const bool ACCENTS = true;\n")
        (self.config / "shaders/fx/order").write_text("cheap\ncostly\nplain\ntwo\n")
        self.fx("power", "battery")
        self.fx("display", "dense")
        with patch.dict(self.main.__globals__, chip=lambda: "M5 Pro"):
            self.fx("two")
            self.assertTrue(self.accents()["two"])  # 1 W more on the M5
        with patch.dict(self.main.__globals__, chip=lambda: "M4 Pro"):
            self.fx("two")
            self.assertFalse(self.accents()["two"])  # 8 W more on the M4

    def test_version_lasts_for_the_effect_at_hand(self):
        # costly as pushed: its header only differs in plain (comments
        # don't count) and cheap's code differs, with its figures still the
        # pushed ones; plain is new
        then = {"costly.glsl": COSTLY.replace("Power (GPU", "Power  (GPU"),
                "cheap.glsl": CHEAP + "const float K = 1.0;\n"}
        self.fx("power", "ac")
        with patch.dict(self.main.__globals__, pushed_text=then.get):
            out = self.fx("cheap")
            self.assertEqual(out.splitlines()[1:], ["not measured", "✎ Edited version"])
            self.assertEqual(self.state()["version"], "edited")
            out = self.fx("version")
            self.assertEqual(out.splitlines()[1:], ["0.1 W", "Pushed version"])
            self.assertIn("fx-run/cheap-pushed.glsl", (self.config / "fx.conf").read_text())
            self.assertEqual(self.state()["version"], "pushed")
            self.assertEqual(self.fx("costly").splitlines()[1:], ["0.8 W"])  # unchanged code
            self.assertEqual(self.fx("version"), "")
            self.fx("cheap")  # back: as edited
            self.assertEqual(self.state()["version"], "edited")
            self.assertIn("shaders/fx/cheap.glsl", (self.config / "fx.conf").read_text())
            self.fx("version", "pushed")
            self.fx("off")
            self.fx("toggle")
            self.assertEqual(self.state()["version"], "edited")

    def test_a_new_preset_switches_to_its_base(self):
        # cheap is new (not pushed) with a base: the code its figures measured,
        # in another commit (refs/fx-base/cheap); costly is new without one
        base = {"cheap.glsl": CHEAP + "const float K = 1.0;\n"}
        self.fx("power", "ac")
        with patch.dict(self.main.__globals__, pushed_text=lambda relative: None,
                        base_rev=lambda name: "b1" if name == "cheap" else None,
                        pushed_files=lambda revision=None: base if revision == "b1" else None):
            self.assertEqual(self.fx("cheap").splitlines()[-1], "✎ Edited version")
            self.assertEqual(self.fx("version").splitlines()[-1], "Base version")
            self.assertIn("fx-run/cheap-pushed.glsl", (self.config / "fx.conf").read_text())
            self.assertEqual(self.state()["version"], "pushed")
            self.fx("costly")
            self.assertEqual(self.fx("version"), "")  # one version only

    def test_stamped_figures_count_for_the_code_they_measured(self):
        # this Mac measured cheap as pushed (stamped with that code); the
        # edit is not measured, though its file carries those lines
        g = self.main.__globals__
        then = CHEAP.replace("// Power (GPU over effects off):\n", "")
        stamp = g["fingerprint"](then, "")
        now = ("// ghostty-fx: Cheap\n"
               f"// Power (GPU over effects off; M5 Pro, December 2026; code {stamp}; see):\n"
               "// external 0.30 W, with accents 0.60 W; built-in 1.00 W, with accents 2.00 W.\n"
               "const bool ACCENTS = true;\nconst float K = 1.0;\n")
        (self.config / "shaders/fx/cheap.glsl").write_text(now)
        self.fx("power", "ac")
        with patch.dict(g, pushed_text={"cheap.glsl": then}.get, chip=lambda: "M5 Pro"):
            self.assertEqual(self.fx("cheap").splitlines()[1:], ["not measured", "✎ Edited version"])
            self.assertEqual(self.fx("version").splitlines()[1:], ["0.6 W", "Pushed version"])

    def test_version_keeps_the_accents_as_they_show(self):
        # by their figures, on battery and a dense display, the pushed version
        # would start accents off (15 W more), the edited one on (an edit
        # starts them on anyway, but were it not so): the switch keeps what shows
        then = COSTLY.replace("Costly", "Cheap")
        (self.config / "shaders/fx/cheap.glsl").write_text(CHEAP + "const float K = 1.0;\n")
        self.fx("power", "battery")
        self.fx("display", "dense")
        with patch.dict(self.main.__globals__, pushed_text={"cheap.glsl": then}.get, testing=lambda name: False):
            self.fx("cheap")
            self.assertTrue(self.state()["accents"])
            self.fx("version")
            self.assertEqual(self.state()["version"], "pushed")
            self.assertTrue(self.state()["accents"])
            self.fx("accents", "off")
            self.fx("version")
            self.assertEqual(self.state()["version"], "edited")
            self.assertFalse(self.state()["accents"])

    def git(self, *args):
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t",
                   GIT_COMMITTER_EMAIL="t@t", GIT_CONFIG_GLOBAL="/dev/null")
        REAL_RUN(["git", "-C", str(self.fx_dir), *args], check=True, capture_output=True, env=env)

    def test_pushed_from_git_counts_the_cursor_shader(self):
        fx = self.fx_dir
        (fx / "cursor").mkdir()
        (fx / "cursor/x.glsl").write_text("void mainImage(out vec4 c, in vec2 p) { c = vec4(0.0); }\n")
        (fx / "cheap.glsl").write_text(CHEAP.replace("// Power", "// ghostty-fx-cursor: cursor/x.glsl\n// Power", 1))
        self.git("init", "-q")
        self.git("add", ".")
        self.git("commit", "-q", "-m", "pushed")
        g = self.main.__globals__
        with patch.dict(g, pushed_text=self.git_pushed_text), patch("subprocess.run", REAL_RUN):
            edited = g["edited"]
            self.assertFalse(edited("cheap"))
            # only the cursor edited: the preset is, and as pushed runs the pushed cursor
            (fx / "cursor/x.glsl").write_text("void mainImage(out vec4 c, in vec2 p) { c = vec4(1.0); }\n")
            self.assertTrue(edited("cheap"))
            self.fx("cheap")
            self.fx("version")
            self.assertEqual(self.state()["version"], "pushed")
            self.assertIn("custom-shader = fx-run/cursor%2Fx-pushed.glsl", (self.config / "fx.conf").read_text())
            # another cursor named (the old one gone): edited, and as pushed still runs
            (fx / "cursor/x.glsl").rename(fx / "cursor/y.glsl")
            (fx / "cheap.glsl").write_text((fx / "cheap.glsl").read_text().replace("cursor/x", "cursor/y"))
            self.assertTrue(edited("cheap"))
            self.fx("cheap")
            self.assertIn("cursor%2Fx-pushed.glsl", (self.config / "fx.conf").read_text())
            # a new preset: not in git
            self.assertIsNone(self.git_pushed_text("new.glsl"))

    def test_without_git_all_count_as_released(self):
        g = self.main.__globals__
        with patch.dict(g, pushed_text=self.git_pushed_text):  # git "fails" (setUp's mock)
            self.assertFalse(g["testing"]("cheap"))
            self.assertFalse(g["edited"]("cheap"))

    def test_new_and_edited_come_first_while_there_are_any(self):
        # plain not pushed yet, cheap edited, costly as pushed
        then = {"cheap.glsl": CHEAP + "const float K = 1.0;\n", "costly.glsl": COSTLY}
        steps = lambda: [self.state()["preset"] for _ in range(3) if self.fx("next") is not None]
        with patch.dict(self.main.__globals__, pushed_text=then.get):
            self.fx("plain")
            self.assertEqual(steps(), ["cheap", "costly", "plain"])
            self.fx("prev")
            self.assertEqual(self.state()["preset"], "costly")
        with patch.dict(self.main.__globals__, pushed_text={"cheap.glsl": CHEAP, "costly.glsl": COSTLY, "plain.glsl": PLAIN}.get):
            self.fx("cheap")
            self.assertEqual(steps(), ["costly", "plain", "cheap"])  # all released: the order

    def test_new_and_edited_start_with_accents_on(self):
        # on battery and a dense display, where costly's 15 W start them
        # off: edited, it starts with them, for testing; released, off
        then = COSTLY
        (self.config / "shaders/fx/costly.glsl").write_text(COSTLY + "const float K = 1.0;\n")
        self.fx("power", "battery")
        self.fx("display", "dense")
        with patch.dict(self.main.__globals__, pushed_text={"costly.glsl": then}.get):
            self.assertIn("not measured", self.fx("costly"))
            self.assertTrue(self.state()["accents"])
        self.fx("costly")  # as pushed (no edit): 15 W more, off
        self.assertFalse(self.state()["accents"])

    def test_a_bound_under_the_floor(self):
        # "<0.8 W": anything up to that; the accents add a range, and count
        # at their most for the default
        (self.fx_dir / "low.glsl").write_text(
            "// ghostty-fx: Low\n// Power (GPU over effects off):\n"
            "// external 0.15 W, with accents 0.34 W; built-in <0.8 W, with accents 1.60 W.\n"
            "const bool ACCENTS = true;\n")
        (self.fx_dir / "order").write_text("cheap\ncostly\nplain\nlow\n")
        self.fx("power", "battery")
        self.fx("display", "dense")
        self.assertEqual(self.fx("low").splitlines()[1], "1.6 W")
        self.assertTrue(self.state()["accents"])  # at most 1.6 W more: cheap
        self.assertEqual(self.fx("accents", "off").splitlines()[1], "<0.8 W · 0.8–1.6 W saved")
        self.fx("display", "normal")
        self.assertEqual(self.fx("low").splitlines()[1], "0.3 W")

    def test_headers_stamp_as_ghostty_fx_reads(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location("shader", SCRIPT.parents[1] / "tools/shader.py")
        shader = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(shader)
        a, b = "// c\nfloat x = 1.0; /* n */\n", "void main() {}\n"
        self.assertEqual(shader.measured_code(a, b), self.main.__globals__["fingerprint"](a, b))

    def test_accents_without_any_to_switch_do_nothing(self):
        self.fx("plain")
        self.assertEqual(self.fx("accents"), "")
        self.fx("off")
        self.assertEqual(self.fx("accents", "on"), "")
        self.assertFalse((self.config / "fx.override").exists())

    def test_variants_step_through_the_parts(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "const bool FIZZ = true; // bubbles\nconst bool FAR = true;\nconst float K = 1.0;\n")
        self.fx("power", "ac")
        self.fx("cheap")
        conf = lambda: (self.config / "fx.conf").read_text()
        out = self.fx("variant")
        self.assertEqual(out.splitlines()[-1], "Variant 1: without fizz")
        self.assertEqual(len(out.splitlines()), 4)  # the variant on the alert's fourth line
        self.assertEqual(self.state()["variant"], "FIZZ=false")
        run = self.config / "fx-run/cheap-FIZZ-false.glsl"
        self.assertIn("fx-run/cheap-FIZZ-false.glsl", conf())
        self.assertIn("const bool FIZZ = false; // bubbles", run.read_text())
        self.assertIn("const bool FAR = true;", run.read_text())
        self.assertEqual(self.fx("variant", "next").splitlines()[-1], "Variant 2: without far")
        self.assertNotIn("Variant", self.fx("variant"))  # round to the whole effect
        self.assertIn("shaders/fx/cheap.glsl", conf())
        self.assertIsNone(self.state()["variant"])
        self.assertIn("without far", self.fx("variant", "prev"))
        self.fx("variant", "FIZZ=false,K=0.5")
        self.assertIn("const float K = 0.5;", (self.config / "fx-run/cheap-FIZZ-false-K-0-5.glsl").read_text())
        with self.assertRaises(ValueError):
            self.fx("variant", "NOPE=1")
        self.fx("costly")  # the next effect: whole again
        self.assertIsNone(self.state()["variant"])
        self.assertEqual(self.fx("variant"), "")  # costly has no parts
        self.fx("cheap")
        self.assertIn("shaders/fx/cheap.glsl", conf())

    def test_variants_step_through_a_choices_other_options(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "const bool FIZZ = true; // bubbles\nconst int SKY = 1; // the sky: plain | gradient | clouds\n")
        self.fx("power", "ac")
        self.fx("cheap")
        self.assertEqual(self.fx("variant").splitlines()[-1], "Variant 1: without fizz")
        self.assertEqual(self.fx("variant").splitlines()[-1], "Variant 2: plain")
        self.assertEqual(self.state()["variant"], "SKY=0")
        self.assertIn("const int SKY = 0;", (self.config / "fx-run/cheap-SKY-0.glsl").read_text())
        self.assertEqual(self.fx("variant").splitlines()[-1], "Variant 3: clouds")
        whole = self.fx("variant")  # round to the whole effect, the sky it has
        self.assertEqual(whole.splitlines()[-1], "Variant 0: gradient")
        self.assertEqual(self.fx("variant", "SKY=2,FIZZ=false").splitlines()[-1],
                         "Variant: clouds, without fizz")

    def test_no_variant_line_when_switching_to_an_effect_with_a_choice(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "// ghostty-fx-variants: PART\nconst int PART = 0; // the part: all | tunnel\n")
        self.fx("power", "ac")
        self.assertNotIn("Variant", self.fx("cheap"))
        self.assertIn("Variant 1: tunnel", self.fx("variant"))
        self.assertIn("Variant 0: all", self.fx("variant"))  # stepped back to it
        self.assertNotIn("Variant", self.fx("cheap"))
        self.fx("costly")
        self.assertNotIn("Variant", self.fx("prev"))

    def test_variants_only_those_the_effect_names(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "// ghostty-fx-variants: SEAM\nconst bool FIZZ = true; // bubbles\n"
            "const int SEAM = 1; // the seam: wide | lean\n")
        self.fx("power", "ac")
        self.fx("cheap")
        self.assertEqual(self.fx("variant").splitlines()[-1], "Variant 1: wide")
        whole = self.fx("variant")  # the only variant: back to the whole effect
        self.assertEqual(whole.splitlines()[-1], "Variant 0: lean")
        self.assertEqual(self.fx("variant", "prev").splitlines()[-1], "Variant 1: wide")
        self.assertEqual(self.fx("variant", "toggle").splitlines()[-1], "Variant 0: lean")

    def test_toggle_between_a_variant_and_the_whole_effect(self):
        (self.fx_dir / "cheap.glsl").write_text(CHEAP + "const bool FIZZ = true; // bubbles\nconst bool FAR = true;\n")
        self.fx("power", "ac")
        self.fx("cheap")
        self.assertEqual(self.fx("variant", "toggle"), "")  # no variant yet: nothing to do
        self.fx("variant", "next")
        out = self.fx("variant", "toggle")
        self.assertEqual(out.splitlines()[-1], "Variant 0: whole effect")
        self.assertIsNone(self.state()["variant"])
        self.assertIn("shaders/fx/cheap.glsl", (self.config / "fx.conf").read_text())
        self.assertEqual(self.fx("variant", "toggle").splitlines()[-1], "Variant 1: without fizz")
        self.assertEqual(self.state()["variant"], "FIZZ=false")
        self.fx("variant", "toggle")
        self.fx("variant", "next")  # stepping on: a new choice, from the whole effect
        self.assertEqual(self.state()["variant"], "FIZZ=false")
        self.fx("variant", "off")
        self.assertEqual(self.fx("variant", "toggle"), "")  # off forgets it
        self.fx("variant", "next")
        self.fx("variant", "toggle")
        self.fx("costly")
        self.fx("cheap")
        self.assertEqual(self.fx("variant", "toggle"), "")  # another effect forgets it too

    def test_a_variant_sets_the_cursors_constants_it_shares(self):
        fx = self.fx_dir
        (fx / "cursor").mkdir()
        (fx / "cursor/x.glsl").write_text("const int STAGE = -1;\nvoid mainImage(out vec4 c, in vec2 p) { c = vec4(0.0); }\n")
        (fx / "cheap.glsl").write_text(CHEAP.replace("// Power", "// ghostty-fx-cursor: cursor/x.glsl\n// Power", 1)
                                       + "const bool FIZZ = true; // bubbles\nconst int STAGE = -1;\n")
        self.fx("power", "ac")
        self.fx("cheap")
        conf = lambda: (self.config / "fx.conf").read_text()
        self.fx("variant", "STAGE=1,FIZZ=false")
        self.assertIn("custom-shader = fx-run/cursor%2Fx-STAGE-1.glsl", conf())
        self.assertIn("const int STAGE = 1;", (self.config / "fx-run/cursor%2Fx-STAGE-1.glsl").read_text())
        self.fx("variant", "FIZZ=false")  # none the cursor has: it runs as it is
        self.assertIn("custom-shader = shaders/fx/cursor/x.glsl", conf())

    def test_a_variant_holds_across_versions(self):
        # pushed before FIZZ was a part: switched off there, it changes nothing
        (self.fx_dir / "cheap.glsl").write_text(CHEAP + "const bool FIZZ = true; // bubbles\nconst bool FAR = true;\n")
        then = {"cheap.glsl": CHEAP + "const bool FAR = true;\n"}
        with patch.dict(self.main.__globals__, pushed_text=then.get):
            self.fx("cheap")
            self.fx("variant", "FIZZ=false,FAR=false")
            self.assertEqual(self.fx("version").splitlines()[-1],
                             "Variant: without fizz (not in this version), without far")
            self.assertEqual(self.state()["version"], "pushed")
            text = (self.config / "fx-run/cheap-pushed-FIZZ-false-FAR-false.glsl").read_text()
            self.assertIn("const bool FAR = false;", text)
            self.assertEqual(self.fx("version").splitlines()[-1], "Variant: without fizz, far")


class PresetFonts(FxTest):
    """A preset's own font: the config it runs with, and how windows get there."""

    def setUp(self):
        super().setUp()
        (self.fx_dir / "own.glsl").write_text(OWN_FONT)
        (self.config / "config").write_text(NORMAL_KEYS)
        self.installed, self.screens, self.windows = True, [(3024, 2), (2560, 1)], {"A": 1, "B": 2}
        self.did = []  # what Ghostty was asked to do, a reload with the font and font-size it finds
        self.loaded = lambda: [
            value for value in re.findall(r"^(?:font-family|font-size) = (.*)$",
                                          (self.config / "config").read_text() + self.conf(), re.M) if value != '""']
        for name, value in dict(
            font_installed=lambda family: self.installed, displays=lambda: self.screens,
            ghostties=lambda: [1], terminals=lambda pid: [(name, name) for name in self.windows],
            on_display=lambda tty, screens: self.windows[tty],
            perform=lambda pid, terminal, action, wait=False: self.did.append(
                ("reload", *self.loaded()[1:]) if action == "reload_config" else (terminal, action)),
        ).items():
            self.main.__globals__[name] = value

    def conf(self):
        return (self.config / "fx.conf").read_text() if (self.config / "fx.conf").exists() else ""

    def test_the_config_names_font_and_sizes(self):
        self.fx("own")
        for line in ('font-family = "Some Mono"', "keybind = f17=set_font_size:22", "keybind = f18=set_font_size:28.5",
                     "keybind = f19=set_font_size:30", "font-size = 28.5"):  # 23 / 22 * 28.5 = 29.8
            self.assertIn(line, self.conf().splitlines())
        self.assertIn("custom-shader = shaders/fx/own.glsl", self.conf())
        self.fx("plain")
        self.assertNotRegex(self.conf(), "font|keybind")

    def test_a_projector_size_of_its_own(self):
        (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("; cask", "; projector 33 pt; cask"))
        self.fx("own")
        self.assertIn("keybind = f19=set_font_size:33\n", self.conf())

    def test_a_font_line_must_be_whole(self):
        (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("2x 22 pt; ", ""))
        with self.assertRaisesRegex(ValueError, "not a font line"):
            self.fx("own")

    def test_one_reload_changes_font_and_size_on_the_monitor(self):
        self.fx("plain")
        self.assertEqual(self.did, [])  # no font before or after: a plain reload
        self.fx("own")
        self.assertEqual(self.did, [("A", "reset_font_size"), ("reload", '"Some Mono"', "28.5"),
                                    ("B", "set_font_size:22"), ("A", "set_font_size:28.5")])
        self.did.clear()
        self.fx("accents")  # nothing about the font: no window touched
        self.fx("own")
        self.assertEqual(self.did, [])
        self.fx("off")
        self.assertEqual(self.did, [("A", "reset_font_size"), ("reload", "22"),
                                    ("B", "set_font_size:17"), ("A", "set_font_size:22")])

    def test_retina_alone_takes_font_size_there_and_back_first(self):
        self.screens, self.windows = [(3024, 2)], {"B": 2}
        self.fx("own")
        self.assertEqual(self.did, [("reload", "17"), ("B", "reset_font_size"), ("reload", '"Some Mono"', "22"),
                                    ("B", "set_font_size:22")])
        self.did.clear()
        self.fx("plain")
        self.assertEqual(self.did, [("B", "reset_font_size"), ("reload", "17"), ("B", "set_font_size:17"), ("reload",)])
        self.assertNotIn("font-size", self.conf())

    def test_windows_whose_size_no_key_sets_stay_so(self):
        (self.config / "config").write_text("font-size = 14\n")
        self.fx("own")
        self.did.clear()
        self.fx("plain")
        self.assertEqual(self.did[-1], ("A", "reset_font_size"))

    def test_missing_font_runs_in_the_normal_one_and_says_so(self):
        self.installed = False
        self.assertEqual(self.fx("own").splitlines()[4], "⚠ Font missing: cask font-some")
        self.assertNotRegex(self.conf(), "font-family|keybind")
        self.assertEqual(self.did, [])
        # with the normal font's proportions
        self.assertIn("custom-shader = fx-run/own-normal-font.glsl", self.conf())
        self.assertIn("FONT_EM = vec2(0.6, 1.32);", (self.config / "fx-run/own-normal-font.glsl").read_text())
        with patch.dict(os.environ, GHOSTTY_FX_MEASURING="on"), self.assertRaisesRegex(ValueError, "font-some"):
            self.fx("own")

    def test_fonts_off_lasts(self):
        self.fx("own")
        self.did.clear()
        self.assertEqual(self.fx("fonts", "off"), "Preset fonts off\n")
        self.assertIn(("A", "set_font_size:22"), self.did)
        self.fx("plain")
        self.assertNotIn("missing", self.fx("own"))
        self.assertNotIn("font-family", self.conf())
        with patch.dict(os.environ, GHOSTTY_FX_MEASURING="on"):
            self.fx("own")  # a measurement is of the preset with its font
        self.assertIn("font-family", self.conf())
        self.fx("fonts", "on")
        self.assertIn("font-family", self.conf())

    def test_without_apple_events_the_font_changes_alone(self):
        def refuse(*_, **__):
            raise ValueError("Apple event: error -1743")

        self.main.__globals__["terminals"] = refuse
        subprocess.run.return_value.returncode = 0
        with redirect_stderr(StringIO()):
            self.assertEqual(self.fx("own").splitlines()[4], "⚠ Font size not set: Cmd+0 sets it")
        self.assertEqual(subprocess.run.call_args[0][0][:2], ["pkill", "-USR2"])

    def test_a_font_edit_is_an_edit(self):
        then = {"own.glsl": OWN_FONT}
        with patch.dict(self.main.__globals__, pushed_text=then.get):
            self.assertNotIn("Edited", self.fx("own"))
            (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("28.5", "28"))
            self.assertIn("Edited", self.fx("own"))
            self.fx("version", "pushed")
            self.assertIn("keybind = f18=set_font_size:28.5", self.conf())


if __name__ == "__main__":
    unittest.main()
