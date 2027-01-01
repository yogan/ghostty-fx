import io
import json
import os
import re
import runpy
import sys
import tempfile
import unittest
from contextlib import ExitStack, redirect_stdout
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import shader


class DisplayTests(unittest.TestCase):
    def test_asks_again_when_macos_names_no_display(self):
        answers = [SimpleNamespace(stdout=""), SimpleNamespace(
            stdout="  Resolution: 3024 x 1964\n  Connection Type: Internal\n")]
        with patch.object(shader.subprocess, "run", side_effect=answers), patch("time.sleep"):
            self.assertEqual(shader.displays(), "builtin")
        with patch.object(shader.subprocess, "run", return_value=answers[0]), patch("time.sleep"):
            with self.assertRaises(ValueError):
                shader.displays()


class FontTests(unittest.TestCase):
    def test_a_preset_with_a_font_has_its_own_sizes(self):
        config = "font-size = 22\nkeybind = f17=set_font_size:17\nkeybind = f18=set_font_size:22\n"
        with patch.object(shader, "ghostty_config", lambda: config):
            self.assertEqual(shader.display_font_sizes(), dict(builtin=17, external=22))
            self.assertEqual(shader.display_font_sizes("icy"), dict(builtin=17, external=22))
            self.assertEqual(shader.display_font_sizes("crt-amber"), dict(builtin=22, external=28.5))

    def test_check_takes_the_scale_from_the_presets_font(self):
        self.assertEqual(list(shader.scale_mismatches()), [])
        small = dict(family="X", cask="", file="", sizes={2: 15.0, 1: 28.5, "projector": None})
        font = lambda preset: small if preset == "crt-amber" else None
        with patch.object(shader, "preset_font", font):
            found = list(shader.scale_mismatches())
        self.assertEqual(len(found), 1)
        self.assertIn("Retina at 15 pt", found[0])


class RunsTests(unittest.TestCase):
    def test_newest_run_leads_and_older_runs_fill_its_gaps(self):
        def run(date, specs, active):
            median = {k: dict(gpu=gpu, active=active) for k, gpu in specs.items()}
            return dict(date=date, machine="test", battery_wh=70, source="battery",
                        display="builtin", median=median,
                        rounds={k: [v, v] for k, v in median.items()})

        older = run("2026-12-04", dict(off=1000, matrix=11000, thermal=9000, vhs=3000), 80)
        newer = run("2026-12-05", dict(off=1200, matrix=2800), None)
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "power-builtin.json").write_text(json.dumps(older))
            (Path(tmp) / "power-builtin-2026-12-05.json").write_text(json.dumps(newer))
            with patch.object(shader, "__file__", str(Path(tmp) / "shader.py")):
                (merged,), _ = shader.power_runs([])
        self.assertEqual(merged["date"].isoformat(), "2026-12-05")
        self.assertEqual(merged["extra"]["matrix"]["full"], 1600)  # its own off
        self.assertIsNone(merged["active"]["matrix"]["full"])
        self.assertEqual(merged["extra"]["thermal"]["full"], 8000)  # older, its own off
        self.assertEqual(merged["active"]["thermal"]["full"], 80)

    @staticmethod
    def profile(machine, date, display, specs):
        median = {k: dict(gpu=gpu, active=50) for k, gpu in specs.items()}
        return dict(date=date, machine=machine, battery_wh=70, source="ac", display=display,
                    median=median, rounds={k: [v, v] for k, v in median.items()})

    def test_each_machine_fills_only_from_its_own_runs(self):
        files = {
            "power-external.json": self.profile("M4 Pro", "2026-12-04", "external", dict(off=1000, matrix=2000, thermal=5000)),
            "power-builtin.json": self.profile("M4 Pro", "2026-12-04", "builtin", dict(off=1000, matrix=9000)),
            "power-external-m5.json": self.profile("M5 Pro", "2026-12-06", "external", dict(off=900, matrix=1500)),
            # a later presets-only run of the same machine and display fills in
            "power-external-m5-vhs.json": self.profile("M5 Pro", "2026-12-05", "external", dict(off=800, vhs=1800)),
        }
        with tempfile.TemporaryDirectory() as tmp:
            for name, data in files.items():
                (Path(tmp) / name).write_text(json.dumps(data))
            with patch.object(shader, "__file__", str(Path(tmp) / "shader.py")):
                machines = shader.power_machines([])
                with self.assertRaises(SystemExit):
                    shader.power_runs([])  # two machines: one must be named
                runs, machine = shader.power_runs([], "M4 Pro")
        self.assertEqual(list(machines), ["M5 Pro", "M4 Pro"])  # newest first
        (m5,) = machines["M5 Pro"]
        self.assertEqual((m5["machine"], m5["display"]), ("M5 Pro", "external"))
        self.assertEqual(m5["extra"]["matrix"]["full"], 600)
        self.assertEqual(m5["extra"]["vhs"]["full"], 1000)  # its own later run
        self.assertIsNone(m5["extra"]["thermal"]["full"])  # not the M4's
        self.assertEqual(machine, "M4 Pro")
        self.assertEqual([r["display"] for r in runs], ["external", "builtin"])
        self.assertEqual(runs[0]["extra"]["thermal"]["full"], 4000)

    def test_headers_give_each_machine_its_lines(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fx = root / "shaders/fx"
            fx.mkdir(parents=True)
            (fx / "order").write_text("matrix\n")
            (fx / "matrix.glsl").write_text(
                "// ghostty-fx: Matrix\n"
                "// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):\n"
                "// external 1.00 W.\nvoid main() {}\n"
            )
            tools = root / "tools"
            tools.mkdir()
            for name, data in {
                "power-external.json": self.profile("M4 Pro", "2026-12-04", "external", dict(off=1000, matrix=3000)),
                "power-external-m5.json": self.profile("M5 Pro", "2026-12-06", "external", dict(off=1000, matrix=1500)),
                # under what the run tells from effects off (0.1 W built-in): a bound
                "power-builtin.json": self.profile("M4 Pro", "2026-12-04", "builtin", dict(off=1000, matrix=1050)),
            }.items():
                (tools / name).write_text(json.dumps(data))
            with (
                patch.object(shader, "__file__", str(tools / "shader.py")),
                patch.object(shader, "SHADERS", root / "shaders"),
                redirect_stdout(io.StringIO()),
            ):
                shader.headers(SimpleNamespace(json=[], machine=None))
                both = (fx / "matrix.glsl").read_text()
                shader.headers(SimpleNamespace(json=[], machine="M5 Pro"))
                one = (fx / "matrix.glsl").read_text()
        # a pair of lines per machine, the newest first, the earlier lines replaced
        self.assertEqual(both.count("// Power"), 2)
        self.assertLess(both.index("M5 Pro, December 2026"), both.index("M4 Pro, December 2026"))
        self.assertIn("// external 0.50 W.", both)
        self.assertIn("// external 2.00 W; built-in <0.1 W.", both)
        self.assertEqual(one.count("// Power"), 1)
        self.assertIn("M5 Pro, December 2026", one)

    def test_headers_date_each_preset_by_its_own_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fx, tools = root / "shaders/fx", root / "tools"
            fx.mkdir(parents=True)
            tools.mkdir()
            (fx / "order").write_text("matrix\nvhs\n")
            for preset in ("matrix", "vhs"):
                (fx / f"{preset}.glsl").write_text(f"// ghostty-fx: {preset}\nvoid main() {{}}\n")
            for name, data in {
                "power-external.json": self.profile("M5 Pro", "2026-12-31", "external", dict(off=1000, matrix=2000, vhs=3000)),
                "power-external-later.json": self.profile("M5 Pro", "2027-01-01", "external", dict(off=1000, vhs=1500)),
            }.items():
                (tools / name).write_text(json.dumps(data))
            with (
                patch.object(shader, "__file__", str(tools / "shader.py")),
                patch.object(shader, "SHADERS", root / "shaders"),
                redirect_stdout(io.StringIO()),
            ):
                shader.headers(SimpleNamespace(json=[], machine=None))
            self.assertIn("M5 Pro, December 2026", (fx / "matrix.glsl").read_text())
            self.assertIn("M5 Pro, January 2027", (fx / "vhs.glsl").read_text())


def only_git(run):
    def checked(cmd, *args, **kwargs):
        if cmd[0] != "git":
            raise AssertionError(f"unexpected subprocess: {cmd}")
        return run(cmd, *args, **kwargs)

    return checked


class LookTests(unittest.TestCase):
    def test_scenes_mark_text_in_the_colors_every_preset_detects(self):
        # drawn in the theme's hex, marked text goes unseen by the effects
        marks, theme = shader.look_colors()
        self.assertEqual(len(marks), 5)
        self.assertEqual(len(theme), 5)
        for path in (shader.SHADERS / "fx").glob("*.glsl"):
            text = path.read_text()
            own, scheme = shader.preset_theme(text), path.parent / f"themes/{path.stem}.json"
            if own and scheme.is_file():  # its theme's, and nvim's functions
                colors = own["marked"], json.loads(scheme.read_text())["Function"]["fg"][1:]
                expected = [tuple(round(v) for v in shader.display_p3(color)) for color in colors]
            else:
                expected = marks
            for found in re.findall(r"vec3\(([\d.]+), ([\d.]+), ([\d.]+)\), // #\w+ = ", text):
                self.assertIn(tuple(round(float(v)) for v in found), expected, path.name)


    def test_a_comparison_stays_open_until_released_or_dropped(self):
        digest = shader.code_digest
        now = (shader.SHADERS / "fx" / "rain.glsl").read_text()
        trial = {"preset": "rain", "changes": "", "tried": digest(now)}
        unreleased, released = (lambda name: "older code"), (lambda name: now)
        self.assertEqual(shader.look_state(trial, unreleased), "open")
        self.assertEqual(shader.look_state(trial, released), "released")
        # kept figures rewrite the // Power header: still the code that was tried
        self.assertEqual(shader.look_state(trial, lambda name: "// Power (new figures)\n" + now), "released")
        self.assertEqual(shader.look_state({**trial, "tried": digest("given up")}, unreleased), "gone")
        self.assertEqual(shader.look_state({"title": "from before"}, unreleased), "gone")
        # a switch still in the shader is open; once gone, so is its trial
        switch = re.search(r"^const bool (\w+) = true;", now, re.M)[1]
        variant = shader.with_constants(now, f"{switch}=false", "rain")
        self.assertEqual(shader.look_state(
            {"preset": "rain", "changes": f"{switch}=false", "tried": digest(variant)}, unreleased), "open")
        self.assertEqual(shader.look_state(
            {"preset": "rain", "changes": "NO_SUCH=false", "tried": digest("x")}, unreleased), "gone")


class PageTests(unittest.TestCase):
    def test_page_contains_matched_lit_and_plain_chains(self):
        with (
            tempfile.TemporaryDirectory() as home,
            patch.dict(os.environ, {"HOME": home}),
        ):
            output = Path(home) / "page.html"
            args = SimpleNamespace(json=[], battery_wh=70, light_w=7.2, output=output)
            with (
                # git only: what the profiles measured against the shaders there now
                patch.object(shader.subprocess, "run", side_effect=only_git(shader.subprocess.run)),
                patch.object(shader, "chip", return_value="M4 Pro"),
                redirect_stdout(io.StringIO()),
            ):
                shader.page(args)
            chains = json.loads(
                re.search(r"^const CHAINS = (.+);$", output.read_text(), re.M)[1]
            )
            data = json.loads(
                re.search(r"^const DATA = (.+);$", output.read_text(), re.M)[1]
            )
        # every machine's figures, each with its own runs and battery
        self.assertEqual(data["this_machine"], "M4 Pro")
        self.assertIn("M4 Pro", data["machines"])
        for figures in data["machines"].values():
            self.assertTrue(figures["runs"])
            self.assertGreater(figures["battery_wh"], 0)
            for r in figures["runs"]:
                self.assertIn(r["display"], ("external", "builtin"))
        for key in ("matrix", "crt-game", "crt-amber"):
            lit, plain = chains[key]["stages"], chains[key + "~plain"]["stages"]
            self.assertEqual(len(lit), 2)
            for source in lit:
                self.assertIn("const bool ACCENTS = true;", source)
            self.assertEqual(plain, [shader.without_accents(source) for source in lit])
        self.assertEqual(chains["vhs"]["stages"][0], chains["vhs~plain"]["stages"][0])


class MeasureTests(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        home = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        self.config = home / ".config/ghostty"
        self.fx = self.config / "shaders/fx"
        self.fx.mkdir(parents=True)
        (self.fx / "order").write_text("matrix\n")
        (self.fx / "cursor").mkdir()
        for name in (
            "matrix.glsl",
            "cursor/glyphs.glsl",
            "vhs.glsl",
            "cursor/glitch.glsl",
        ):
            # without its theme, whose switch asks programs that are not faked here
            text = (shader.SHADERS / "fx" / name).read_text()
            (self.fx / name).write_text(re.sub(r"// ghostty-fx-(?:theme|font):.*\n", "", text))
        for name in ("blank.glsl", "zz-measure-0.glsl"):
            (self.fx / name).write_text("existing")
        self.files = {p: p.read_bytes() for p in self.fx.rglob("*") if p.is_file()}
        self.state = self.config / "fx.conf"
        self.last = self.config / "fx.last"
        self.output = home / "record.json"
        self.output.write_text("previous complete run")
        self.front = "Ghostty"
        self.power_text = (
            "**** Processor usage ****\nCPU Power: 300 mW\nGPU Power: 101 mW\n"
            "**** GPU usage ****\nGPU Power: 100 mW\nGPU HW active residency: 15.0%\n"
            "GPU HW active frequency: 800 MHz\n"
        )
        self.args = SimpleNamespace(
            power=True,
            quiet_check=False,
            rounds=1,
            seconds=1,
            settle=0,
            presets=["blank", "matrix:ACCENTS=false"],
            json=self.output,
        )
        self.awake = MagicMock()
        self.awake.__enter__.return_value = self.awake
        stack.enter_context(
            patch.dict(
                os.environ,
                {
                    "HOME": str(home),
                    "SUDO_USER": "",
                    "GHOSTTY_FX_VARIANT": "",
                    "GHOSTTY_FX_MEASURING": "",
                },
            )
        )
        self.switch = runpy.run_path(
            str(Path(shader.__file__).resolve().parents[1] / "bin/ghostty-fx")
        )["main"]
        # nothing in git here: each preset has one version
        self.switch.__globals__["pushed_text"] = lambda relative: None
        self.switch.__globals__["base_rev"] = lambda name: None
        self.measured_chains = []
        stack.enter_context(patch.object(shader, "SHADERS", self.fx.parent))
        stack.enter_context(patch("os.geteuid", return_value=0))
        stack.enter_context(
            patch.object(shader.subprocess, "run", side_effect=self.run_command)
        )
        stack.enter_context(
            patch.object(shader.subprocess, "Popen", side_effect=self.start_process)
        )
        self.sleep = stack.enter_context(patch("time.sleep"))
        self.display = stack.enter_context(
            patch.object(shader, "displays", return_value="builtin")
        )
        self.source = stack.enter_context(
            patch.object(shader, "power_source", return_value="battery")
        )
        stack.enter_context(patch.object(shader, "chip", return_value="test"))
        stack.enter_context(patch.object(shader, "battery_wh", return_value=None))
        stack.enter_context(redirect_stdout(io.StringIO()))

    def run_command(self, cmd, **kwargs):
        if cmd[0] == "pkill":
            return SimpleNamespace(returncode=0)
        if cmd[0] == "osascript":
            return SimpleNamespace(stdout=self.front)
        if cmd[0] == "powermetrics":
            kwargs["stdout"].write(self.power_text)
            return
        self.assertEqual(Path(cmd[-2]).name, "ghostty-fx")
        env = dict(item.split("=", 1) for item in cmd[:-2] if "=" in item)
        with patch.dict(os.environ, env):
            self.switch([cmd[-1]])
        if env and cmd[-1] != "off":
            self.measured_chains.append(self.configured_sources())

    def configured_sources(self):
        names = re.findall(r"^custom-shader = (.+)$", self.state.read_text(), re.M)
        return {name: (self.config / name).read_text() for name in names}

    def start_process(self, cmd, **kwargs):
        if cmd[0] == "caffeinate":
            return self.awake
        self.assertEqual(cmd[0], "powermetrics")
        kwargs["stdout"].write(self.power_text)
        return MagicMock(returncode=0, **{"poll.return_value": 0})

    def assert_clean(self):
        self.assertEqual(
            self.files, {p: p.read_bytes() for p in self.fx.rglob("*") if p.is_file()}
        )
        script = (self.config / "fx-measure.js").read_text()
        self.assertFalse(
            json.loads(script.removeprefix("ghosttyFxMeasure(").removesuffix(");\n"))[
                "running"
            ]
        )

    def test_complete_run_from_off(self):
        self.last.write_bytes(b"previous\n")
        self.assertEqual(shader.measure(self.args), 0)
        self.assertEqual(self.last.read_bytes(), b"previous\n")
        self.assertEqual(self.state.read_text(), "")
        record = json.loads(self.output.read_text())
        self.assertEqual(list(record["median"]), self.args.presets)
        self.assertEqual(record["median"]["blank"]["gpu"], 100)
        self.assertIsNone(record["median"]["blank"]["mac"])
        self.awake.terminate.assert_called_once()
        plain = self.measured_chains[-1]
        self.assertEqual(len(plain), 2)
        self.assertTrue(
            all("const bool ACCENTS = false;" in source for source in plain.values())
        )
        self.assert_clean()

    def test_switcher_swaps_paired_stages_and_keeps_unpaired_cursor(self):
        self.switch(["matrix"])
        for mode in ("plain", "full", "plain", "full"):
            self.switch(["variant", mode])
            sources = self.configured_sources()
            self.assertEqual(len(sources), 2)
            if mode == "full":
                self.assertEqual(
                    list(sources),
                    ["shaders/fx/cursor/glyphs.glsl", "shaders/fx/matrix.glsl"],
                )
            else:
                self.assertTrue(all(path.startswith("fx-run/") for path in sources))
            toggle = "true" if mode == "full" else "false"
            self.assertTrue(
                all(
                    f"const bool ACCENTS = {toggle};" in text
                    for text in sources.values()
                )
            )
        self.switch(["vhs"])
        self.switch(["variant", "plain"])
        self.assertEqual(
            list(self.configured_sources()),
            ["shaders/fx/cursor/glitch.glsl", "fx-run/vhs-ACCENTS-false.glsl"],
        )

    def test_bench_compile_failure_keeps_other_files(self):
        existing = self.fx / "zz-bench-0.glsl"
        existing.write_text("existing")
        args = SimpleNamespace(scale=1, image=None, presets=[], frames=1)
        image = MagicMock(size=(1, 1))
        gl = MagicMock()
        compile_stage = gl.create_standalone_context.return_value.program
        modules = {"moderngl": gl, "PIL": MagicMock()}
        with (
            patch.dict(sys.modules, modules),
            patch.object(shader, "synthetic", return_value=(image, {})),
        ):
            for preset, toggle in (
                ("matrix", "true"),
                ("matrix:ACCENTS=false", "false"),
            ):
                args.presets = [preset]
                compile_stage.reset_mock()
                compile_stage.side_effect = [
                    MagicMock(),
                    RuntimeError("compile failed"),
                ]
                with self.assertRaisesRegex(RuntimeError, "compile failed"):
                    shader.bench(args)
                sources = [
                    call.kwargs["fragment_shader"]
                    for call in compile_stage.call_args_list
                ]
                self.assertEqual(len(sources), 2)
                self.assertTrue(
                    all(
                        f"const bool ACCENTS = {toggle};" in source
                        for source in sources
                    )
                )
        self.assertEqual(existing.read_text(), "existing")

    def test_quiet_check_interrupt_restores_selection_and_absent_last(self):
        self.state.write_text("# ghostty-fx selected: matrix\n")
        self.args.quiet_check = True
        self.sleep.side_effect = KeyboardInterrupt
        with self.assertRaises(KeyboardInterrupt):
            shader.measure(self.args)
        self.assertEqual(shader.selection(self.state.read_text()), "matrix")
        self.assertFalse(self.last.exists())
        self.assertEqual(self.output.read_text(), "previous complete run")
        self.assert_clean()

    def test_import_only_combines_compatible_measurements(self):
        self.args.presets = ["off"]
        shader.measure(self.args)
        second = self.output.with_name("supplement.json")
        run = json.loads(self.output.read_text())
        for field in ("median", "rounds"):
            run[field]["matrix"] = run[field]["off"]
        run["source"] = "ac"
        second.write_text(json.dumps(run))
        paths = [self.output, second]
        merged, machine = shader.power_runs(paths)
        self.assertEqual(machine, "test")
        self.assertIsNone(merged[0]["extra"]["matrix"]["full"])
        run["source"] = "battery"
        second.write_text(json.dumps(run))
        self.assertEqual(shader.power_runs(paths)[0][0]["extra"]["matrix"]["full"], 0)
        run["machine"] = "other"
        second.write_text(json.dumps(run))
        # another machine's readings stay its own: one must be named, and
        # never fill this one's
        with self.assertRaisesRegex(SystemExit, "pick one with --machine"):
            shader.power_runs(paths)
        self.assertIsNone(shader.power_runs(paths, "test")[0][0]["extra"]["matrix"]["full"])
        run["median"]["off"]["gpu"] = None
        second.write_text(json.dumps(run))
        with self.assertRaisesRegex(SystemExit, "invalid GPU readings"):
            shader.power_run(second)

    def test_corrupt_or_mixed_runs_do_not_overwrite(self):
        for reason in ("missing", "quiet", "display", "source", "frontmost"):
            with self.subTest(reason=reason):
                self.args.quiet_check = reason == "quiet"
                self.front = "Finder" if reason == "frontmost" else "Ghostty"
                self.display.side_effect = (
                    ["builtin", "external"] if reason == "display" else None
                )
                self.source.side_effect = (
                    ["battery", "ac"] if reason == "source" else None
                )
                with patch.object(
                    self,
                    "power_text",
                    "" if reason in ("missing", "quiet") else self.power_text,
                ):
                    with self.assertRaises(SystemExit):
                        shader.measure(self.args)
                self.assertEqual(self.output.read_text(), "previous complete run")
                self.assert_clean()
