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
        self.assertEqual(merged["extra"]["matrix"]["acc"], 1600)  # its own off
        self.assertIsNone(merged["active"]["matrix"]["acc"])
        self.assertEqual(merged["extra"]["thermal"]["acc"], 8000)  # older, its own off
        self.assertEqual(merged["active"]["thermal"]["acc"], 80)


class PageTests(unittest.TestCase):
    def test_page_contains_matched_lit_and_plain_chains(self):
        with (
            tempfile.TemporaryDirectory() as home,
            patch.dict(os.environ, {"HOME": home}),
        ):
            output = Path(home) / "page.html"
            args = SimpleNamespace(json=[], battery_wh=70, light_w=7.2, output=output)
            with (
                patch.object(
                    shader.subprocess,
                    "run",
                    side_effect=AssertionError("unexpected subprocess"),
                ),
                redirect_stdout(io.StringIO()),
            ):
                shader.page(args)
            chains = json.loads(
                re.search(r"^const CHAINS = (.+);$", output.read_text(), re.M)[1]
            )
        for key in ("matrix", "crt-game", "crt-amber"):
            lit, plain = chains[key]["stages"], chains[key + "~"]["stages"]
            self.assertEqual(len(lit), 2)
            for source in lit:
                self.assertIn("const bool ACCENTS = true;", source)
            self.assertEqual(plain, [shader.without_accents(source) for source in lit])
        self.assertEqual(chains["vhs"]["stages"][0], chains["vhs~"]["stages"][0])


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
            (self.fx / name).write_bytes((shader.SHADERS / "fx" / name).read_bytes())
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
                    "GHOSTTY_FX_ACCENTS": "",
                    "GHOSTTY_FX_MEASURING": "",
                },
            )
        )
        self.switch = runpy.run_path(
            str(Path(shader.__file__).resolve().parents[3] / "bin/ghostty-fx")
        )["main"]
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
        for mode in ("off", "on", "off", "on"):
            self.switch(["accents", mode])
            sources = self.configured_sources()
            self.assertEqual(len(sources), 2)
            if mode == "on":
                self.assertEqual(
                    list(sources),
                    ["shaders/fx/cursor/glyphs.glsl", "shaders/fx/matrix.glsl"],
                )
            else:
                self.assertTrue(all(path.startswith("fx-run/") for path in sources))
            toggle = "true" if mode == "on" else "false"
            self.assertTrue(
                all(
                    f"const bool ACCENTS = {toggle};" in text
                    for text in sources.values()
                )
            )
        self.switch(["vhs"])
        self.switch(["accents", "off"])
        self.assertEqual(
            list(self.configured_sources()),
            ["shaders/fx/cursor/glitch.glsl", "fx-run/vhs-no-accents.glsl"],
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
        self.assertIsNone(merged[0]["extra"]["matrix"]["acc"])
        run["source"] = "battery"
        second.write_text(json.dumps(run))
        self.assertEqual(shader.power_runs(paths)[0][0]["extra"]["matrix"]["acc"], 0)
        run["machine"] = "other"
        second.write_text(json.dumps(run))
        with self.assertRaisesRegex(SystemExit, "cannot combine"):
            shader.power_runs(paths)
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
