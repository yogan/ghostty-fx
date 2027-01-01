"""bin/ghostty-fx: the variants a preset offers, which one starts per power and
display, the one picked and remembered; versions, parts and fonts."""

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

# A cheap effect (its Plain variant saves 0.4 W on the built-in display) and a
# costly one (14 W); the external figures are small for both.
CHEAP = """// ghostty-fx: Cheap
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off):
// external 0.00 W, with accents 0.10 W; built-in 0.50 W, with accents 0.90 W.
const bool ACCENTS = true;
"""
COSTLY = """// ghostty-fx: Costly
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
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
        stack.enter_context(patch.dict(os.environ, {"HOME": str(home), "GHOSTTY_FX_VARIANT": "",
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

    def conf(self):
        return (self.config / "fx.conf").read_text()

    def running(self, name="costly"):
        return self.state()["variants"][name]


class Variants(FxTest):
    def test_the_lighter_one_starts_where_it_saves_enough(self):
        self.fx("power", "ac")
        self.fx("display", "normal")
        self.fx("cheap")
        self.assertEqual(self.state()["variants"], {"cheap": "full", "costly": "full", "plain": "full"})
        self.fx("display", "dense")  # the built-in display on AC: from 3 W
        self.assertEqual(self.state()["variants"], {"cheap": "full", "costly": "plain", "plain": "full"})
        (self.fx_dir / "mid.glsl").write_text(COSTLY.replace("15.8 W", "3.0 W"))  # 1.3 W more
        self.fx("cheap")
        self.assertEqual(self.running("mid"), "full")
        self.fx("power", "battery")  # from 1 W
        self.assertEqual((self.running("mid"), self.running("cheap")), ("plain", "full"))
        self.fx("display", "normal")  # on the monitors both save little
        self.assertEqual(set(self.state()["variants"].values()), {"full"})

    def test_the_one_picked_is_remembered_and_wins(self):
        self.fx("power", "battery")
        self.fx("display", "dense")
        self.assertEqual(self.fx("costly").splitlines(), ["Costly · Plain", "1.7 W · 14 W saved"])
        self.assertIn("fx-run/costly-ACCENTS-false.glsl", self.conf())
        self.assertEqual(self.fx("variant").splitlines(), ["Costly · Full", "16 W · +14 W for Full"])
        self.assertIn("shaders/fx/costly.glsl", self.conf())
        self.fx("next")  # plain
        self.fx("off")
        self.fx("costly")
        self.assertEqual(self.running(), "full")
        self.fx("power", "ac")
        self.fx("power", "battery")
        self.assertEqual(self.running(), "full")
        self.assertEqual(self.state()["defaults"]["costly"], "plain")
        self.fx("variant", "auto")
        self.assertEqual(self.running(), "plain")
        self.fx("display", "normal")
        self.assertEqual(self.running(), "full")
        self.fx("variant", "plain")  # and lighter where the full one would start
        self.assertEqual(self.running(), "plain")
        with self.assertRaises(ValueError):
            self.fx("variant", "nope")

    def test_without_variants_nothing_happens(self):
        self.assertEqual(self.fx("plain").splitlines(), ["Plain"])
        self.assertEqual(self.fx("variant"), "")
        self.fx("off")
        self.assertEqual(self.fx("variant", "plain"), "")
        self.assertFalse((self.config / "fx.variants").exists())

    def test_the_variants_of_the_selected_effect_are_listed(self):
        self.assertEqual(self.fx("list", "variants"), "")  # effects off
        self.fx("costly")
        self.assertEqual([line.split() for line in self.fx("list", "variants").splitlines()], [["full", "Full"], ["plain", "Plain"]])
        with self.assertRaises(ValueError):
            self.fx("list", "nope")

    def test_the_names_are_listed_in_one_column(self):
        (self.fx_dir / "a-rather-long-name-of-one.glsl").write_text("// ghostty-fx: Long\n")
        lines = self.fx("list").splitlines()
        self.assertEqual({line.index(name) for line, name in zip(lines, ("Cheap", "Costly", "Plain", "Long"))}, {27})

    def test_without_figures_the_full_one_starts(self):
        (self.fx_dir / "new.glsl").write_text(re.sub(r"// Power.*\n//.*\n", "", COSTLY))
        self.fx("power", "battery")
        self.fx("display", "dense")
        self.fx("new")
        self.assertEqual(self.running("new"), "full")

    def test_a_choices_options(self):
        (self.fx_dir / "cheap.glsl").write_text(
            "// ghostty-fx: Stages\n// Power (GPU over effects off):\n// external 0.40 W, Open sea 0.30 W; built-in 2.40 W.\n"
            "// ghostty-fx-variants: STAGE\nconst bool FIZZ = true;\nconst int STAGE = 0; // the stage: all | open sea | ember\n")
        self.fx("power", "ac")
        self.assertEqual(self.fx("cheap").splitlines(), ["Stages · All", "0.4 W"])
        self.assertEqual(self.fx("variant").splitlines(), ["Stages · Open sea", "0.3 W"])
        self.assertIn("const int STAGE = 1;", (self.config / "fx-run/cheap-STAGE-1.glsl").read_text())
        self.assertEqual(self.fx("variant").splitlines(), ["Stages · Ember", "not measured"])
        self.assertEqual(self.fx("parts").splitlines()[-1], "Parts 1: without fizz")  # the stage is no part
        self.assertIn("fx-run/cheap-STAGE-2-FIZZ-false.glsl", self.conf())
        self.assertNotIn("Parts", self.fx("parts"))
        self.assertEqual(self.fx("variant").splitlines()[0], "Stages · All")
        self.assertEqual(self.fx("variant", "prev").splitlines()[0], "Stages · Ember")
        self.assertEqual(self.fx("variant", "open-sea").splitlines()[0], "Stages · Open sea")

    def test_a_variants_line_must_be_whole(self):
        with self.assertRaises(ValueError):
            self.main.__globals__["variants_in"]("// ghostty-fx-variants: Plain: no accents\n")

    def test_the_repos_presets_offer_what_they_can_set(self):
        g = self.main.__globals__
        for path in sorted((SCRIPT.parents[1] / "shaders/fx").glob("*.glsl")):
            text = path.read_text()
            for v in g["variants_in"](text)[1:]:
                self.assertEqual(g["shared_changes"](text, v.changes), v.changes, f"{path.stem}: {v.name}")

    def test_figures_of_this_mac(self):
        # this Mac's lines, though another machine's come first
        (self.fx_dir / "two.glsl").write_text(
            "// ghostty-fx: Two\n// ghostty-fx-variants: Plain: ACCENTS=false, lighter\n"
            "// Power (GPU over effects off; M4 Pro, December 2026; see):\n"
            "// external 0.10 W, with accents 0.20 W; built-in 1.00 W, with accents 9.00 W.\n"
            "// Power (GPU over effects off; M5 Pro, December 2026; see):\n"
            "// external 0.10 W, with accents 0.20 W; built-in 1.90 W, Plain 1.50 W.\n"
            "const bool ACCENTS = true;\n")
        self.fx("power", "battery")
        self.fx("display", "dense")
        for chip, starts, line in (("M5 Pro", "full", "1.9 W"), ("M4 Pro", "plain", "1.0 W · 8.0 W saved"),
                                   ("M9", "full", "9.0 W")):  # another Mac's figures show, but decide nothing
            with patch.dict(self.main.__globals__, chip=lambda: chip):
                self.assertEqual(self.fx("two").splitlines()[1], line)
                self.assertEqual(self.running("two"), starts)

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

    def test_a_variant_holds_across_versions(self):
        (self.fx_dir / "cheap.glsl").write_text(CHEAP + "const float K = 1.0;\n")
        with patch.dict(self.main.__globals__, pushed_text={"cheap.glsl": CHEAP.replace("// ghostty-fx-variants: Plain: ACCENTS=false, lighter\n", "")}.get):
            self.fx("cheap")
            self.fx("variant", "plain")
            self.assertEqual(self.fx("version").splitlines()[0], "Cheap · Plain")
            self.assertIn("fx-run/cheap-pushed-ACCENTS-false.glsl", self.conf())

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

    def test_a_bound_under_the_floor(self):
        # "<0.8 W": anything up to that; the lighter one saves a range, and
        # counts at its most for the default
        (self.fx_dir / "low.glsl").write_text(
            "// ghostty-fx: Low\n// ghostty-fx-variants: Plain: ACCENTS=false, lighter\n// Power (GPU over effects off):\n"
            "// external 0.15 W, with accents 0.34 W; built-in <0.8 W, with accents 1.60 W.\n"
            "const bool ACCENTS = true;\n")
        self.fx("display", "dense")
        self.fx("power", "ac")
        self.assertEqual(self.fx("low").splitlines()[1], "1.6 W")
        self.fx("power", "battery")
        self.assertEqual(self.fx("low").splitlines()[1], "<0.8 W · 0.8–1.6 W saved")
        self.fx("display", "normal")
        self.assertEqual(self.fx("low").splitlines()[1], "0.3 W")

    def test_headers_stamp_as_ghostty_fx_reads(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location("shader", SCRIPT.parents[1] / "tools/shader.py")
        shader = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(shader)
        a, b = "// c\nfloat x = 1.0; /* n */\n", "void main() {}\n"
        self.assertEqual(shader.measured_code(a, b), self.main.__globals__["fingerprint"](a, b))

    def test_parts_step_through(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "const bool FIZZ = true; // bubbles\nconst bool FAR = true;\nconst float K = 1.0;\n")
        self.fx("power", "ac")
        self.fx("cheap")
        conf = lambda: (self.config / "fx.conf").read_text()
        out = self.fx("parts")
        self.assertEqual(out.splitlines()[-1], "Parts 1: without fizz")
        self.assertEqual(len(out.splitlines()), 4)  # the parts on the alert's fourth line
        self.assertEqual(self.state()["parts"], "FIZZ=false")
        run = self.config / "fx-run/cheap-FIZZ-false.glsl"
        self.assertIn("fx-run/cheap-FIZZ-false.glsl", conf())
        self.assertIn("const bool FIZZ = false; // bubbles", run.read_text())
        self.assertIn("const bool FAR = true;", run.read_text())
        old, recent = (run.with_name(f"other-{name}.glsl") for name in ("old", "recent"))
        for path in (old, recent):
            path.write_text("")
        os.utime(old, (1, 1))
        self.assertEqual(self.fx("parts", "next").splitlines()[-1], "Parts 2: without far")
        self.assertEqual((old.exists(), recent.exists()), (False, True))  # unused copies go after a week
        self.assertNotIn("Parts", self.fx("parts"))  # round to the whole effect
        self.assertIn("shaders/fx/cheap.glsl", conf())
        self.assertIsNone(self.state()["parts"])
        self.assertIn("without far", self.fx("parts", "prev"))
        self.fx("parts", "FIZZ=false,K=0.5")
        self.assertIn("const float K = 0.5;", (self.config / "fx-run/cheap-FIZZ-false-K-0-5.glsl").read_text())
        with self.assertRaises(ValueError):
            self.fx("parts", "NOPE=1")
        self.fx("costly")  # the next effect: whole again
        self.assertIsNone(self.state()["parts"])
        self.assertEqual(self.fx("parts"), "")  # costly has no parts
        self.fx("cheap")
        self.assertIn("shaders/fx/cheap.glsl", conf())

    def test_parts_step_through_a_choices_other_options(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "const bool FIZZ = true; // bubbles\nconst int SKY = 1; // the sky: plain | gradient | clouds\n")
        self.fx("power", "ac")
        self.fx("cheap")
        self.assertEqual(self.fx("parts").splitlines()[-1], "Parts 1: without fizz")
        self.assertEqual(self.fx("parts").splitlines()[-1], "Parts 2: plain")
        self.assertEqual(self.state()["parts"], "SKY=0")
        self.assertIn("const int SKY = 0;", (self.config / "fx-run/cheap-SKY-0.glsl").read_text())
        self.assertEqual(self.fx("parts").splitlines()[-1], "Parts 3: clouds")
        whole = self.fx("parts")  # round to the whole effect, the sky it has
        self.assertEqual(whole.splitlines()[-1], "Parts 0: gradient")
        self.assertEqual(self.fx("parts", "SKY=2,FIZZ=false").splitlines()[-1],
                         "Parts: clouds, without fizz")

    def test_no_parts_line_when_switching_to_an_effect_with_a_choice(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "// ghostty-fx-parts: PART\nconst int PART = 0; // the part: all | tunnel\n")
        self.fx("power", "ac")
        self.assertNotIn("Parts", self.fx("cheap"))
        self.assertIn("Parts 1: tunnel", self.fx("parts"))
        self.assertIn("Parts 0: all", self.fx("parts"))  # stepped back to it
        self.assertNotIn("Parts", self.fx("cheap"))
        self.fx("costly")
        self.assertNotIn("Parts", self.fx("prev"))

    def test_parts_only_those_the_effect_names(self):
        (self.fx_dir / "cheap.glsl").write_text(
            CHEAP + "// ghostty-fx-parts: SEAM\nconst bool FIZZ = true; // bubbles\n"
            "const int SEAM = 1; // the seam: wide | lean\n")
        self.fx("power", "ac")
        self.fx("cheap")
        self.assertEqual(self.fx("parts").splitlines()[-1], "Parts 1: wide")
        whole = self.fx("parts")  # the only one: back to the whole effect
        self.assertEqual(whole.splitlines()[-1], "Parts 0: lean")
        self.assertEqual(self.fx("parts", "prev").splitlines()[-1], "Parts 1: wide")
        self.assertEqual(self.fx("parts", "toggle").splitlines()[-1], "Parts 0: lean")

    def test_toggle_between_parts_and_the_whole_effect(self):
        (self.fx_dir / "cheap.glsl").write_text(CHEAP + "const bool FIZZ = true; // bubbles\nconst bool FAR = true;\n")
        self.fx("power", "ac")
        self.fx("cheap")
        self.assertEqual(self.fx("parts", "toggle"), "")  # none yet: nothing to do
        self.fx("parts", "next")
        out = self.fx("parts", "toggle")
        self.assertEqual(out.splitlines()[-1], "Parts 0: whole effect")
        self.assertIsNone(self.state()["parts"])
        self.assertIn("shaders/fx/cheap.glsl", (self.config / "fx.conf").read_text())
        self.assertEqual(self.fx("parts", "toggle").splitlines()[-1], "Parts 1: without fizz")
        self.assertEqual(self.state()["parts"], "FIZZ=false")
        self.fx("parts", "toggle")
        self.fx("parts", "next")  # stepping on: a new choice, from the whole effect
        self.assertEqual(self.state()["parts"], "FIZZ=false")
        self.fx("parts", "off")
        self.assertEqual(self.fx("parts", "toggle"), "")  # off forgets it
        self.fx("parts", "next")
        self.fx("parts", "toggle")
        self.fx("costly")
        self.fx("cheap")
        self.assertEqual(self.fx("parts", "toggle"), "")  # another effect forgets it too

    def test_parts_set_the_cursors_constants_it_shares(self):
        fx = self.fx_dir
        (fx / "cursor").mkdir()
        (fx / "cursor/x.glsl").write_text("const int STAGE = -1;\nvoid mainImage(out vec4 c, in vec2 p) { c = vec4(0.0); }\n")
        (fx / "cheap.glsl").write_text(CHEAP.replace("// Power", "// ghostty-fx-cursor: cursor/x.glsl\n// Power", 1)
                                       + "const bool FIZZ = true; // bubbles\nconst int STAGE = -1;\n")
        self.fx("power", "ac")
        self.fx("cheap")
        conf = lambda: (self.config / "fx.conf").read_text()
        self.fx("parts", "STAGE=1,FIZZ=false")
        self.assertIn("custom-shader = fx-run/cursor%2Fx-STAGE-1.glsl", conf())
        self.assertIn("const int STAGE = 1;", (self.config / "fx-run/cursor%2Fx-STAGE-1.glsl").read_text())
        self.fx("parts", "FIZZ=false")  # none the cursor has: it runs as it is
        self.assertIn("custom-shader = shaders/fx/cursor/x.glsl", conf())

    def test_parts_hold_across_versions(self):
        # pushed before FIZZ was a part: switched off there, it changes nothing
        (self.fx_dir / "cheap.glsl").write_text(CHEAP + "const bool FIZZ = true; // bubbles\nconst bool FAR = true;\n")
        then = {"cheap.glsl": CHEAP + "const bool FAR = true;\n"}
        with patch.dict(self.main.__globals__, pushed_text=then.get):
            self.fx("cheap")
            self.fx("parts", "FIZZ=false,FAR=false")
            self.assertEqual(self.fx("version").splitlines()[-1],
                             "Parts: without fizz (not in this version), without far")
            self.assertEqual(self.state()["version"], "pushed")
            text = (self.config / "fx-run/cheap-pushed-FIZZ-false-FAR-false.glsl").read_text()
            self.assertIn("const bool FAR = false;", text)
            self.assertEqual(self.fx("version").splitlines()[-1], "Parts: without fizz, far")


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

    def test_styles_where_a_family_has_several_widths(self):
        (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("; cask", "; styles Cn Rg, Cn Bd; cask"))
        self.fx("own")
        for line in ('font-style = "Cn Rg"', 'font-style-bold = "Cn Bd"', 'font-style-italic = "Cn Rg"', 'font-style-bold-italic = "Cn Bd"'):
            self.assertIn(line, self.conf().splitlines())
        self.fx("plain")
        self.assertNotIn("font-style", self.conf())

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
        self.fx("parts", "FONT_EM=1")  # nothing about the font: no window touched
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

    def test_a_font_that_comes_with_the_shaders_is_installed(self):
        (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("cask font-some", "file fonts/Some.ttf"))
        (self.fx_dir / "fonts").mkdir()
        (self.fx_dir / "fonts/Some.ttf").write_bytes(b"letters")
        there = Path.home() / "Library/Fonts/Some.ttf"
        self.main.__globals__["font_installed"] = lambda family: there.exists()
        asked = []  # macOS knows the bold face at the third time of asking
        self.main.__globals__["face_installed"] = lambda name: asked.append((name, len(self.did))) or len(asked) > 2
        self.fx("own")
        self.assertEqual(there.read_bytes(), b"letters")
        self.assertIn('font-family = "Some Mono"', self.conf())
        # a bold face that comes later follows, and what is there stays
        (self.fx_dir / "fonts/Some-Bold.ttf").write_bytes(b"bold letters")
        there.write_bytes(b"the same letters")
        self.fx("own")
        self.assertEqual(there.with_name("Some-Bold.ttf").read_bytes(), b"bold letters")
        self.assertEqual(there.read_bytes(), b"the same letters")
        # Ghostty reads its config after that: before, it would thicken the regular face
        self.assertEqual([name for name, _ in asked], ["Some-Bold"] * 3)
        self.assertEqual(len({did for _, did in asked}), 1)
        # once there, neither is copied or waited for again
        there.with_name("Some-Bold.ttf").write_bytes(b"the same bold")
        self.fx("own")
        self.assertEqual(there.with_name("Some-Bold.ttf").read_bytes(), b"the same bold")
        self.assertEqual(len(asked), 3)

    def test_a_font_installed_from_elsewhere_gets_no_copy(self):
        (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("cask font-some", "file fonts/Some.ttf"))
        (self.fx_dir / "fonts").mkdir()
        for name in ("Some.ttf", "Some-Bold.ttf"):
            (self.fx_dir / "fonts" / name).write_bytes(b"letters")
        self.fx("own")
        self.assertIn('font-family = "Some Mono"', self.conf())
        self.assertEqual(list((Path.home() / "Library/Fonts").glob("Some*")), [])

    def test_fonts_install_gets_what_is_missing(self):
        (self.fx_dir / "own.glsl").write_text(OWN_FONT)
        (self.fx_dir / "twin.glsl").write_text(OWN_FONT)  # one cask for two
        (self.fx_dir / "ships.glsl").write_text(OWN_FONT.replace("Some Mono", "Ship").replace("cask font-some", "file fonts/Ship.ttf"))
        (self.fx_dir / "fonts").mkdir()
        (self.fx_dir / "fonts/Ship.ttf").write_bytes(b"letters")
        there, known = Path.home() / "Library/Fonts/Ship.ttf", set()
        self.main.__globals__["font_installed"] = lambda family: there.exists() if family == "Ship" else family in known
        self.main.__globals__["wait_until"] = lambda found: None
        self.assertIn("missing", self.fx("own"))
        brew = subprocess.run
        brew.reset_mock()
        with self.assertRaisesRegex(ValueError, "still missing: Some Mono"):  # brew failed
            self.fx("fonts", "install")
        self.assertEqual([call[0][0] for call in brew.call_args_list], [["brew", "install", "--cask", "font-some"]])
        self.assertTrue(there.exists())
        brew.side_effect = lambda command, **_: known.add("Some Mono") if command[0] == "brew" else brew.return_value
        self.assertIn("All 3 preset fonts", self.fx("fonts", "install"))
        self.assertIn('font-family = "Some Mono"', self.conf())  # the preset at hand has it
        brew.reset_mock()
        self.fx("fonts", "install")
        brew.assert_not_called()
        known.clear()
        brew.side_effect = FileNotFoundError
        with self.assertRaisesRegex(ValueError, "no Homebrew"):
            self.fx("fonts", "install")

    def test_the_cursor_shader_gets_the_fonts_proportions(self):
        (self.fx_dir / "cursor").mkdir(exist_ok=True)
        (self.fx_dir / "cursor/c.glsl").write_text("const vec2 FONT_EM = vec2(0.6, 1.32);\nvoid mainImage() {}\n")
        (self.fx_dir / "own.glsl").write_text(OWN_FONT.replace("// ghostty-fx-font", "// ghostty-fx-cursor: cursor/c.glsl\n// ghostty-fx-font"))
        self.fx("own")
        path = re.search(r"custom-shader = (fx-run/\S*own-font.glsl)", self.conf())
        self.assertIn("FONT_EM = vec2(0.54, 1.0);", (self.config / path[1]).read_text())
        self.fx("fonts", "off")
        self.assertIn("custom-shader = shaders/fx/cursor/c.glsl", self.conf())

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

    def test_the_desktop_follows_unless_off_or_measuring(self):
        (self.fx_dir / "costly.glsl").write_text("// ghostty-fx-wallpaper: wallpapers/costly\n// ghostty-fx-accent: pink\n" + COSTLY)
        module = self.main.__globals__["ghostty_fx_desktop"]
        with patch("subprocess.Popen") as start, patch.object(module.Desktop, "behind", return_value=True) as behind:
            self.fx("costly")
            folder, accent = behind.call_args[0]
            self.assertEqual((folder.name, accent, start.call_count), ("costly", "pink", 1))
            with patch.dict(os.environ, {"GHOSTTY_FX_MEASURING": "on"}):
                self.fx("costly")
            self.assertEqual(start.call_count, 1)
            with patch.object(module.Desktop, "lock"), patch.object(module.Desktop, "show") as show:
                self.fx("desktop", "off")
                show.assert_called_once_with(None, None)
            self.fx("costly")
            self.assertEqual(behind.call_args[0], (None, None))

    def test_a_wallpaper_is_picked_or_they_take_turns(self):
        folder = self.main.__globals__["own_wallpapers"] / "costly"
        self.fx("costly")
        self.assertIn("No pictures", self.fx("wallpaper", "next"))
        folder.mkdir(parents=True)
        for name in ("a b.png", "c.jpg"):
            (folder / name).touch()
        module = self.main.__globals__["ghostty_fx_desktop"]
        with patch.object(module.Desktop, "lock"), patch.object(module.Desktop, "show") as show:
            shown = lambda: [path.name for path in show.call_args[0][0]]
            self.assertIn("Another at each switch", self.fx("wallpaper"))
            show.assert_not_called()
            for args, names in (("next", ["a b.png"]), ("next", ["c.jpg"]), ("next", ["a b.png"]), ("prev", ["c.jpg"]),
                                ("a b.png", ["a b.png"]), ("auto", ["a b.png", "c.jpg"]), ("prev", ["c.jpg"])):
                self.fx("wallpaper", args)
                self.assertEqual(shown(), names, args)
            self.assertIn("* c.jpg", self.fx("wallpaper"))
            with self.assertRaises(ValueError):
                self.fx("wallpaper", "d.png")
            (folder / "c.jpg").unlink()  # the one picked is gone: the others
            self.fx("desktop")
            self.assertEqual(shown(), ["a b.png"])


if __name__ == "__main__":
    unittest.main()
