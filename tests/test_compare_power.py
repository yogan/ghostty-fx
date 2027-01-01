import importlib.util
import io
import json
import subprocess
import tempfile
import unittest
from contextlib import ExitStack, redirect_stdout
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock, patch


spec = importlib.util.spec_from_file_location(
    "compare_power", Path(__file__).resolve().parents[1] / "tools/compare-power.py"
)
campaign = importlib.util.module_from_spec(spec)
spec.loader.exec_module(campaign)
FULL = SimpleNamespace(id="full", name="Full", changes="")
PLAIN = SimpleNamespace(id="plain", name="Plain", changes="ACCENTS=false")


class CompareTests(unittest.TestCase):
    def test_real_measure_switches_private_chains_and_shows_readable_progress(self):
        # Share the live sampler's fake home, switcher, and powermetrics process.
        from test_measure import MeasureTests, shader

        rig = MeasureTests()
        self.addCleanup(rig.doCleanups)
        rig.setUp()
        progress = rig.config / "fx-measure.js"
        progress.write_text("previous legacy run")
        original = shader.available()
        cases = [("matrix", "plain")]
        with ExitStack() as cleanup:
            read = lambda path: (rig.config / path).read_text()
            names, chains = campaign.stage_cases(
                rig.fx, cleanup, cases, dict(old=read, new=read)
            )
            self.assertEqual(shader.available(), original)
            arm = names["matrix/plain/new"]
            with self.assertRaisesRegex(ValueError, "unknown effect"):
                rig.switch([arm])
            # one round: effects off, then each arm right after its mate
            rig.args.presets = ["off", *(names[f"{p}/{m}/{side}"] for p, m in cases for side in ("old", "new"))]
            self.assertEqual(shader.measure(rig.args), 0)
            self.assertEqual(len(rig.measured_chains), 2)
            self.assertTrue(all(len(chain) == 2 for chain in rig.measured_chains))
            # The FX page shows the paired run's progress, by name and in its own rounds.
            shown = json.loads(
                progress.read_text().removeprefix("ghosttyFxMeasure(").rstrip().removesuffix(");")
            )
            self.assertFalse(shown["running"])
            self.assertEqual((shown["done"], shown["total"], shown["rounds"]), (3, 3, 1))
            self.assertNotIn(".paired-", json.dumps(shown))
            self.assertTrue(any("matrix/plain old" in line for line in shown["lines"]))
            self.assertNotIn(".paired-", (rig.config / "fx-state.js").read_text())
            authoritative = rig.config / "power-test.json"
            authoritative.write_text("legacy profile")
            rig.args.json = authoritative
            with (
                patch.object(shader, "__file__", str(rig.config / "shader.py")),
                self.assertRaisesRegex(SystemExit, "cannot replace"),
            ):
                shader.measure(rig.args)
            self.assertEqual(authoritative.read_text(), "legacy profile")
            rig.args.json = rig.output
            (rig.config / ".ghostty-fx-lab").mkdir()
            with self.assertRaisesRegex(SystemExit, "finish the review"):
                shader.measure(rig.args)
            self.assertEqual(len(rig.measured_chains), 2)

    def test_variants_stage_with_their_constants_set(self):
        import re
        self.assertEqual(
            campaign.cases_for(["abyss:ACCENTS=false", "abyss:COMB=false,ACCENTS=false", "abyss:SURGE=false"]),
            [("abyss", "plain"), ("abyss:COMB=false", "plain"),
             ("abyss:SURGE=false", "accents")],
        )
        with self.assertRaisesRegex(ValueError, "NOPE"):
            campaign.cases_for(["abyss:NOPE=false"])
        with self.assertRaisesRegex(ValueError, "unknown preset"):
            campaign.cases_for(["nope:COMB=false"])
        with self.assertRaisesRegex(ValueError, "not a preset or a variant"):
            campaign.cases_for(["abyss:ACCENTS=false abyss:SURGE=false"])
        read = lambda path: (campaign.ROOT / path).read_text()
        with tempfile.TemporaryDirectory() as temp, ExitStack() as cleanup:
            fx = Path(temp)
            cases = [("abyss", "plain"), ("abyss:COMB=false", "plain")]
            names, chains = campaign.stage_cases(fx, cleanup, cases, dict(new=read))
            name = names["abyss:COMB=false/plain/new"]
            # a name ghostty-fx selects while measuring
            self.assertRegex(name, r"^\.paired-[a-z0-9_]+/[a-z0-9-]+-(plain|accents|single)-(old|new)$")
            text = (fx / (name + ".glsl")).read_text()
            self.assertRegex(text, re.compile(r"^const bool COMB = false;", re.M))
            self.assertRegex(text, re.compile(r"^const bool ACCENTS = false;", re.M))
            self.assertNotEqual(chains["abyss:COMB=false/plain/new"], chains["abyss/plain/new"])
        # a preset with what it offers; an offered variant's figures are kept, others' not
        self.assertEqual(campaign.cases_for(["abyss", "vhs", "rain"]),
                         [("abyss", "accents"), ("abyss:JELLIES=false", "accents"),
                          ("vhs", "accents"), ("vhs", "plain"), ("rain", "accents")])
        self.assertTrue(campaign.is_kept(("abyss:JELLIES=false", "accents")))
        self.assertFalse(campaign.is_kept(("abyss:COMB=false", "accents")))
        for case in campaign.cases_for(None)[:-1]:
            self.assertEqual(campaign.spec_case(campaign.spec_of(case)), case)
        self.assertTrue(campaign.is_variant("abyss:COMB=false"))
        self.assertFalse(campaign.is_variant("abyss"))

    def test_lab_marker_blocks_before_any_sampling_or_setup(self):
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            config = home / ".config/ghostty"
            config.mkdir(parents=True)
            (config / ".ghostty-fx-lab").mkdir()
            with (
                patch.object(Path, "home", return_value=home),
                patch.object(campaign, "display_inventory") as inventory,
                patch.object(campaign.subprocess, "Popen") as launch,
            ):
                with self.assertRaisesRegex(ValueError, "finish the review"):
                    campaign.run(SimpleNamespace(output_dir=home / "out"), [])
                inventory.assert_not_called()
                launch.assert_not_called()
            self.assertFalse((home / "out").exists())

    def test_a_font_is_part_of_the_code_measured(self):
        text = "// ghostty-fx: X\n// ghostty-fx-font: {}; cask {}\nvoid main() {{}}\n"
        was = campaign.code_fingerprint(text.format("IBM 3270; 2x 22 pt; 1x 28.5 pt", "font-3270"))
        self.assertEqual(was, campaign.code_fingerprint(text.format("IBM 3270; 2x 22 pt;  1x 28.5 pt", "renamed")))
        self.assertNotEqual(was, campaign.code_fingerprint(text.format("IBM 3270; 2x 22 pt; 1x 28 pt", "font-3270")))
        # without a font as ever, so that kept figures stay current
        plain = "// ghostty-fx: X\nvoid  main() {}\n"
        self.assertEqual(campaign.code_fingerprint(plain), campaign.fingerprint("void main() {}"))

    def test_a_missing_font_stops_a_run_at_the_start(self):
        fake = SimpleNamespace(preset_font=lambda preset: dict(family="No Such Font", cask="font-none", file=""),
                               switcher=lambda: dict(has_font=lambda font: False))
        with tempfile.TemporaryDirectory() as tmp, patch.object(campaign, "shader", lambda: fake), \
                patch.object(Path, "home", lambda: Path(tmp)), patch.object(campaign, "display_inventory") as inventory:
            fx = Path(tmp) / ".config/ghostty/shaders/fx"
            fx.mkdir(parents=True)
            with patch.object(campaign, "FX", fx), self.assertRaisesRegex(ValueError, "font-none"):
                campaign.run(SimpleNamespace(scene=False), [("x", "single")])
            inventory.assert_not_called()

    def test_all_chains_from_actual_baseline_and_checkout_in_scratch_only(self):
        from subprocess import DEVNULL, CalledProcessError, check_output

        cases = campaign.cases_for([])
        # every preset with each variant it offers, and icy
        shader = campaign.shader()
        self.assertEqual(
            len(cases),
            sum(len(shader.variants_of(p)) for p in shader.available()) + 1,
        )
        prefix = campaign.git("rev-parse", "--show-prefix")

        def old(path):
            try:
                return check_output(
                    ["git", "show", f"{campaign.BASELINE}:{prefix}{path}"],
                    cwd=campaign.ROOT,
                    text=True,
                    stderr=DEVNULL,
                )
            except CalledProcessError:  # a new preset, as run takes it
                raise campaign.NotInBaseline(path)

        with tempfile.TemporaryDirectory() as temp:
            fx = Path(temp)
            with ExitStack() as cleanup:
                names, chains = campaign.stage_cases(
                    fx,
                    cleanup,
                    cases,
                    dict(old=old, new=lambda p: (campaign.ROOT / p).read_text()),
                )
                for key, chain in chains.items():
                    mode = key.split("/")[1]
                    text = (fx / (names[key] + ".glsl")).read_text()
                    stages = [
                        (fx / cursor).read_text()
                        for cursor in campaign.CURSOR.findall(text)
                    ] + [text]
                    self.assertEqual(len(stages), len(chain))
                    preset = key.split("/")[0].split(":")[0]
                    if preset != "icy" and "// ghostty-fx-cursor:" in (
                        campaign.FX / f"{preset}.glsl"
                    ).read_text():
                        self.assertGreaterEqual(len(stages), 2)
                    for stage in stages:
                        if switches := campaign.SWITCH.findall(stage):
                            self.assertEqual(
                                switches, ["false" if mode == "plain" else "true"]
                            )
                    for stage, entry in zip(stages[:-1], chain[:-1]):
                        self.assertEqual(
                            campaign.fingerprint(stage), entry["configured_sha256"]
                        )
                # both sides of each case, a new preset's new side only, and off
                new = sum(f"{p}/{m}/old" not in chains for p, m in cases)
                self.assertEqual(len(set(names.values())), 2 * len(cases) - new + 1)
            self.assertEqual(list(fx.iterdir()), [])

    def test_a_variant_new_since_the_baseline_is_measured_on_its_own(self):
        new = lambda path: (campaign.ROOT / path).read_text()
        old = lambda path: new(path).replace("const int SCENE", "const int OTHER")
        with tempfile.TemporaryDirectory() as temp, ExitStack() as cleanup:
            _, chains = campaign.stage_cases(
                Path(temp), cleanup, [("clawd", "accents"), ("clawd:SCENE=1", "accents")], dict(old=old, new=new))
        self.assertEqual(sorted(chains), ["clawd/accents/new", "clawd/accents/old", "clawd:SCENE=1/accents/new"])

    def test_paired_differences_not_difference_of_medians(self):
        reading = lambda gpu: dict(gpu=gpu)
        offs, olds, news = [1000, 1000, 2000], [500, 5000, 4000], [4000, 3000, 1000]
        done = {
            (n, "icy/single"): dict(off=reading(offs[n]), old=reading(olds[n]), new=reading(news[n]))
            for n in range(3)
        }
        (row,) = campaign.rows_for([("icy", "single")], done, 3)
        self.assertEqual((row["old_w"], row["new_w"], row["saved_w"]), (2, 2, 2))
        self.assertEqual(row["saved_range_w"], [-3.5, 3])
        self.assertEqual(row["rounds"][0]["old_w"], -0.5)
        for bad in [float("nan"), None, -1, "1"]:
            done[(1, "icy/single")]["off"] = dict(gpu=bad)
            with self.assertRaises(ValueError):
                campaign.rows_for([("icy", "single")], done, 3)

    def test_profile_is_new_arms_against_their_off(self):
        from test_measure import shader

        def sample(gpu, active=None):
            return dict(gpu=gpu, cpu=300, mac=None, active=active, clock=338)

        def case(preset, mode, news, with_samples=True):
            rounds = []
            for i, (off, new) in enumerate(zip([1000, 1100, 900], news)):
                row = dict(off_mw=off, old_mw=9999, new_mw=new)
                if with_samples:
                    row["samples"] = dict(
                        off=sample(off, 30 + i), old=sample(9999), new=sample(new, 50)
                    )
                rounds.append(row)
            return dict(preset=preset, mode=mode, rounds=rounds)

        record = dict(
            schema_version=1, date="2026-12-05", machine="test", source="ac",
            display="external", baseline_revision="abc",
            cases=[case("matrix", "plain", [1200, 1300, 1000]),
                   case("matrix", "accents", [2000, 2100, 1900]),
                   case("icy", "single", [500, 500, 500])],
        )
        with tempfile.TemporaryDirectory() as tmp, patch.object(shader, "battery_wh", return_value=70.0):
            source, dest = Path(tmp) / "comparison.json", Path(tmp) / "power-x.json"
            source.write_text(json.dumps(record))
            with redirect_stdout(io.StringIO()):
                campaign.profile(source, dest)
            run = json.loads(dest.read_text())
            self.assertEqual(set(run["median"]), {"off", "matrix", "matrix:ACCENTS=false"})
            self.assertEqual(run["median"]["matrix"]["gpu"], 2000)
            self.assertEqual(run["median"]["off"]["gpu"], 1000)
            self.assertEqual(run["median"]["off"]["active"], 31)
            # paired: each round's new minus its own off, then the median
            self.assertEqual(run["extra"]["matrix"]["gpu"], 1000)
            self.assertEqual(run["extra"]["matrix:ACCENTS=false"]["gpu"], 200)
            self.assertEqual(run["extra"]["matrix"]["active"], 19)
            self.assertEqual(run["extra"]["matrix"]["cycles"], round((50 - 31) / 100 * 338, 1))
            self.assertEqual(run["median"]["matrix"]["cycles"], 169.0)
            self.assertEqual(shader.power_run(dest)["extra"]["matrix:ACCENTS=false"]["gpu"], 200)
            # a resumed run: cases took effects off at different times
            later = case("matrix", "accents", [2500, 2600, 2400])
            for i, r in enumerate(later["rounds"]):
                r["samples"]["off"]["gpu"] = 1500 + i
            record["cases"][1] = later
            record["chains"] = {"matrix/accents/new": [dict(configured_sha256="aa")]}
            source.write_text(json.dumps(record))
            with redirect_stdout(io.StringIO()):
                campaign.profile(source, dest)
            run = json.loads(dest.read_text())
            self.assertEqual(run["extra"]["matrix"]["gpu"], 1000)  # against 1500, not 1000
            self.assertEqual(len(run["rounds"]["off"]), 6)
            self.assertEqual(run["chains"], {"matrix": ["aa"]})
            self.assertEqual(run["baseline"], {})  # the same shaders on both sides
            # edited: the baseline ran other shaders, so its arm is kept, from the same rounds
            record["chains"]["matrix/accents/old"] = [dict(configured_sha256="bb")]
            source.write_text(json.dumps(record))
            with redirect_stdout(io.StringIO()):
                campaign.profile(source, dest)
            run = json.loads(dest.read_text())
            self.assertEqual(run["baseline"]["matrix"]["gpu"], 9999 - 1501)
            self.assertEqual(run["baseline"]["matrix"]["chains"], ["bb"])
            # a comparison from before samples were kept: GPU power only, still loadable
            record["cases"] = [case("matrix", "plain", [1200, 1300, 1000], False)]
            source.write_text(json.dumps(record))
            with redirect_stdout(io.StringIO()):
                campaign.profile(source, dest)
            self.assertIsNone(shader.power_run(dest)["median"]["off"]["active"])

    def test_dual_external_requires_two_external_screens(self):
        panel = dict(
            _name="Color LCD",
            _spdisplays_pixels="3024 x 1964",
            spdisplays_display_type="spdisplays_built-in-liquid-retina-xdr",
        )
        dell = dict(_name="DELL", _spdisplays_pixels="2560 x 1440")
        report = dict(
            SPDisplaysDataType=[
                dict(
                    spdisplays_ndrvs=[
                        panel,
                        dell,
                        dict(dell, spdisplays_online="spdisplays_no"),
                    ]
                )
            ]
        )
        with patch.object(
            campaign.subprocess, "check_output", return_value=json.dumps(report)
        ):
            screens = campaign.display_inventory()
        self.assertEqual([s["builtin"] for s in screens], [True, False])
        with self.assertRaises(ValueError):
            campaign.validate_display("dual-external", screens)
        self.assertEqual(
            campaign.validate_display("dual-external", screens + [screens[1]]),
            "external",
        )
        # the panel with a monitor attached: the run moves Ghostty onto it
        self.assertEqual(campaign.validate_display("builtin", screens), "builtin")
        with self.assertRaises(ValueError):
            campaign.validate_display("builtin", screens[1:])

    def rig(self, mocks, home, setup="builtin"):
        root = home / ".config/ghostty"
        fx = root / "shaders/fx"
        fx.mkdir(parents=True)
        (fx.parent / "manga_frozen.glsl").write_text("new cursor")
        args = SimpleNamespace(
            setup=setup, rounds=2, seconds=3, settle=2, output_dir=home, baseline="76a09572",
            scene=False,
        )
        screens = [dict(builtin=True, name="Panel <test>", resolution="3024 x 1964")]
        if setup == "both":
            screens.append(dict(builtin=False, name="Monitor", resolution="2560 x 1440"))
        sampler = SimpleNamespace(chip=lambda: "test", power_source=lambda: "ac", preset_font=lambda preset: None,
                                  switcher=campaign.shader().switcher)
        for target, attr, value in [
            (campaign, "ROOT", root),
            (campaign, "FX", fx),
            (Path, "home", lambda: home),
            (campaign, "shader", lambda: sampler),
            (campaign.time, "sleep", lambda _: None),
        ]:
            mocks.enter_context(patch.object(target, attr, value))
        mocks.enter_context(patch.object(campaign.os, "geteuid", return_value=501))
        # Ghostty and the scene in front throughout, unless a test says otherwise
        self.away = []
        mocks.enter_context(patch.object(campaign, "seated", side_effect=lambda scene: self.away.pop(0) if self.away else None))
        mocks.enter_context(patch.object(campaign, "display_inventory", return_value=screens))
        mocks.enter_context(patch.object(campaign, "git", side_effect=lambda *a: a[-1]))
        mocks.enter_context(
            patch.object(campaign.subprocess, "check_output", return_value="old cursor")
        )
        moves = []
        mocks.enter_context(
            patch.object(
                campaign,
                "hammerspoon",
                side_effect=lambda script: moves.append(script) or "7 0 0 10 10",
            )
        )
        return args, fx, moves

    @staticmethod
    def specs(command):
        """The steps a measure command runs: everything after its options."""
        i = command.index("--partial") + 2
        while command[i].startswith("--"):
            i += 1
        return command[command.index("--partial") + 1], command[i:]

    def test_run_publishes_complete_unique_results(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as mocks:
            home = Path(temp)
            args, fx, _ = self.rig(mocks, home)
            output = mocks.enter_context(redirect_stdout(io.StringIO()))

            def measure(command, **kwargs):
                self.assertEqual(command[:2], ["sudo", "-n"])
                path, steps = self.specs(command)
                off, old, new, off_again, new_again, old_again = steps
                self.assertEqual((off, old, new), (off_again, old_again, new_again))
                self.assertEqual((fx / (old + ".glsl")).read_text(), "old cursor")
                self.assertEqual((fx / (new + ".glsl")).read_text(), "new cursor")
                gpu = {off: [500, 500], old: [500, 500], new: [450, 650]}
                with open(path, "a") as part:
                    for step in steps:
                        part.write(json.dumps(dict(spec=step, sample=dict(gpu=gpu[step].pop(0)))) + "\n")
                child = MagicMock()
                child.__enter__.return_value.wait.return_value = 0
                return child

            mocks.enter_context(patch.object(campaign.subprocess, "Popen", side_effect=measure))
            campaign.run(args, [("icy", "single")])
            [path] = sorted(home.glob("builtin/*/comparison.json"))
            record = json.loads(path.read_text())
            self.assertEqual(record["cases"][0]["saved_range_w"], [-0.15, 0.05])
            html = path.with_suffix(".html").read_text()
            for expected in ["Panel &lt;test&gt;", "-0.150 to +0.050", "76a09572"]:
                self.assertIn(expected, html)
            self.assertIn(str(path.with_suffix(".html")), output.getvalue())
            self.assertEqual(list(fx.iterdir()), [])
            self.assertFalse(any((home / ".resume").iterdir()))

    def test_stopped_run_resumes_with_only_what_is_left(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as mocks:
            home = Path(temp)
            args, fx, moves = self.rig(mocks, home, setup="both")
            mocks.enter_context(redirect_stdout(io.StringIO()))
            calls = []

            def measure(command, **kwargs):
                path, steps = self.specs(command)
                display = command[command.index("--display") + 1]
                calls.append((display, steps, "--no-quiet-check" in command))
                stop = len(calls) == 1
                with open(path, "a") as part:
                    for step in steps[:2] if stop else steps:
                        part.write(json.dumps(dict(spec=step, sample=dict(gpu=600))) + "\n")
                child = MagicMock()
                child.__enter__.return_value.wait.return_value = 130 if stop else 0
                return child

            mocks.enter_context(patch.object(campaign.subprocess, "Popen", side_effect=measure))
            with self.assertRaises(SystemExit):
                campaign.run(args, [("icy", "single")])
            # stopped after effects off and the first arm: that pair is not complete
            campaign.run(args, [("icy", "single")])
            first, *rest = calls
            self.assertEqual(first[0], "external")
            self.assertEqual(len(first[1]), 6)
            # resumed on the external display: both rounds again, each after effects off
            self.assertEqual(rest[0][0], "external")
            self.assertEqual(len(rest[0][1]), 6)
            self.assertEqual(rest[1][0], "builtin")
            self.assertEqual(len(calls), 3)
            # only the run's first stretch checks that the GPU is quiet
            self.assertEqual([c[2] for c in calls], [False, False, True])
            self.assertEqual(len(list(home.glob("*/*/comparison.json"))), 2)
            # windows went to the built-in display and back, then were checked
            self.assertTrue(any("Built" in m for m in moves))
            self.assertEqual(moves[-2].count("setFrame"), 1)
            self.assertEqual(moves[-1], campaign.HS_SAVE)

    def test_a_resumed_run_measures_an_edited_preset_again(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as mocks:
            home = Path(temp)
            args, fx, _ = self.rig(mocks, home)
            args.rounds = 1
            mocks.enter_context(redirect_stdout(io.StringIO()))
            hashes = {"icy": "one", "zenburn": "one"}

            def staged(folder, cleanup, cases, sources):
                keys = [f"{p}/{m}/{side}" for p, m in cases for side in ("old", "new")]
                return ({k: k.replace("/", "-") for k in keys},
                        {k: [dict(configured_sha256=hashes[k.split("/")[0]] + k[-3:])] for k in keys})

            mocks.enter_context(patch.object(campaign, "stage_cases", side_effect=staged))
            calls = []

            def measure(command, **kwargs):
                path, steps = self.specs(command)
                calls.append(steps)
                stop = len(calls) == 1
                with open(path, "a") as part:
                    # stopped before the last arm: icy is complete, zenburn is not
                    for step in steps[:-1] if stop else steps:
                        part.write(json.dumps(dict(spec=step, sample=dict(gpu=600))) + "\n")
                child = MagicMock()
                child.__enter__.return_value.wait.return_value = 130 if stop else 0
                return child

            mocks.enter_context(patch.object(campaign.subprocess, "Popen", side_effect=measure))
            cases = [("icy", "single"), ("zenburn", "single")]
            with self.assertRaises(SystemExit):
                campaign.run(args, cases)
            hashes["zenburn"] = "two"
            campaign.run(args, cases)
            self.assertEqual(calls[1], ["off", "zenburn-single-old", "zenburn-single-new"])

    def test_a_resumed_run_drops_samples_of_edited_shaders(self):
        with tempfile.TemporaryDirectory() as temp:
            state = Path(temp)
            steps = ["off"] + [[0, case, arm] for case in ("a/single", "b/single") for arm in ("old", "new")]
            shaders = {"a/single": [["1"], ["2"]], "b/single": [["1"], ["2"]]}
            (state / "external-000.json").write_text(json.dumps(dict(steps=steps, shaders=shaders)))
            (state / "external-000.jsonl").write_text(
                "".join(json.dumps(dict(sample=dict(gpu=1))) + "\n" for _ in steps))
            arms = {case: ("old", "new") for case in shaders}
            self.assertEqual(len(campaign.segment_results(state, "external", arms, shaders)), 2)
            edited = shaders | {"b/single": [["1"], ["3"]]}
            self.assertEqual(list(campaign.segment_results(state, "external", arms, edited)), [(0, "a/single")])

    def test_displays_asked_again_when_macos_names_none(self):
        with patch.object(campaign.time, "sleep"), \
                patch.object(campaign, "list_displays", side_effect=[[], [dict(builtin=True)]]) as asked:
            self.assertEqual(campaign.display_inventory(), [dict(builtin=True)])
            self.assertEqual(asked.call_count, 2)

    def test_away_from_the_scene_pauses_and_continues(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as mocks:
            home = Path(temp)
            args, fx, moves = self.rig(mocks, home)
            output = mocks.enter_context(redirect_stdout(io.StringIO()))
            calls = []

            def measure(command, **kwargs):
                path, steps = self.specs(command)
                calls.append((steps, command[command.index("--progress") + 1]))
                pause = Path(command[command.index("--pause-file") + 1])
                first = len(calls) == 1
                with open(path, "a") as part:
                    # the first stretch: effects off and one arm, then Claude in front
                    for step in steps[:2] if first else steps:
                        part.write(json.dumps(dict(spec=step, sample=dict(gpu=600))) + "\n")
                if first:
                    self.away[:] = ["Claude is in front", "Claude is in front"]
                child = MagicMock()
                child.__enter__.return_value.wait.side_effect = (
                    [subprocess.TimeoutExpired("measure", 1), 75] if first else [0])
                return child

            mocks.enter_context(patch.object(campaign.subprocess, "Popen", side_effect=measure))
            campaign.run(args, [("icy", "single")])
            self.assertEqual(len(calls), 2)
            # the second stretch: both rounds again, each after effects off; the
            # progress counts on from the first one's two steps
            self.assertEqual(len(calls[1][0]), 6)
            self.assertEqual([c[1] for c in calls], ["0,6", "2,8"])
            self.assertIn("Paused: Claude is in front", output.getvalue())
            self.assertIn("Continuing.", output.getvalue())
            self.assertEqual(len(list(home.glob("*/*/comparison.json"))), 1)
            page = (home / ".config/ghostty/fx-measure.js").read_text()
            self.assertIn('"running": false', page)

    def test_fill_measures_only_what_each_display_lacks(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as mocks:
            home = Path(temp)
            args, fx, moves = self.rig(mocks, home, setup="both")
            mocks.enter_context(redirect_stdout(io.StringIO()))
            # a preset the baseline lacks: measured on its own
            missing = subprocess.CalledProcessError(128, "git show")
            mocks.enter_context(patch.object(
                campaign.subprocess, "check_output",
                side_effect=lambda cmd, **kw: (_ for _ in ()).throw(missing) if "fresh" in cmd[-1] else "old cursor",
            ))
            (fx / "fresh.glsl").write_text("new cursor")
            calls = []

            def measure(command, **kwargs):
                path, steps = self.specs(command)
                calls.append((command[command.index("--display") + 1], steps))
                with open(path, "a") as part:
                    for step in steps:
                        part.write(json.dumps(dict(spec=step, sample=dict(gpu=600))) + "\n")
                child = MagicMock()
                child.__enter__.return_value.wait.return_value = 0
                return child

            mocks.enter_context(patch.object(campaign.subprocess, "Popen", side_effect=measure))
            cases = [("icy", "single"), ("fresh", "single")]
            campaign.run(args, cases, dict(external=[("fresh", "single")], builtin=[("icy", "single")]))
            self.assertEqual([d for d, _ in calls], ["external", "builtin"])
            external, builtin = (steps for _, steps in calls)
            self.assertEqual(len(external), 4)  # off and fresh's new arm, twice
            self.assertTrue(all("fresh-single-new" in s for s in external if s != "off"))
            self.assertTrue(all("icy" in s for s in builtin if s != "off"))
            records = {json.loads(p.read_text())["display"]: json.loads(p.read_text())
                       for p in home.glob("*/*/comparison.json")}
            self.assertEqual([c["preset"] for c in records["external"]["cases"]], ["fresh"])
            self.assertEqual(records["external"]["single_arm"], ["fresh/single"])
            self.assertEqual([c["preset"] for c in records["builtin"]["cases"]], ["icy"])

    def test_fill_keeps_the_variants_asked_for(self):
        cases = [("a", "single"), ("a:SKY=0", "single"), ("b", "single")]
        found = dict(builtin=[("b", "single")], external=[])
        self.assertEqual(campaign.fill_cases(cases, found),
                         dict(builtin=[("a:SKY=0", "single"), ("b", "single")],
                              external=[("a:SKY=0", "single")]))

    def test_gaps_tell_measured_changed_and_missing(self):
        # one preset (a, plain): measured from a tree not committed (its chain
        # unlike the revision's), then its header rewritten (configured hash
        # new, code the same); b changed since; c never measured
        tree = {("a", "plain"): dict(configured=["a2"], code=["A"]),
                ("b", "plain"): dict(configured=["b2"], code=["B2"]),
                ("c", "plain"): dict(configured=["c1"], code=["C"])}
        then = {("a", "plain"): dict(configured=["a0"], code=["A0"]),
                ("b", "plain"): dict(configured=["b1"], code=["B"])}

        def profile(source, specs, codes=True):
            return dict(machine="M5 Pro", display="builtin", source=source, date="2026-12-07",
                        revision="r1", median={s: {} for s in specs},
                        chains={s: [s[0] + "1"] for s in specs},
                        **(dict(codes={s: [s[0].upper()] for s in specs}) if codes else {}))

        def gaps(*runs):
            with tempfile.TemporaryDirectory() as td:
                root = Path(td)
                (root / "tools").mkdir()
                for i, run in enumerate(runs):
                    (root / f"tools/power-{i}.json").write_text(json.dumps(run))
                fake = SimpleNamespace(available=lambda: ["a", "b", "c"], has_accents=lambda p: False)
                hashes = lambda read, case: (then if read == "rev" else tree).get(case)
                with patch.object(campaign, "ROOT", root), patch.object(campaign, "shader", lambda: fake), \
                        patch.object(campaign, "cases_for", lambda _: list(tree)), \
                        patch.object(campaign, "at_revision", lambda rev: "rev"), \
                        patch.object(campaign, "chain_hashes", hashes):
                    table = campaign.gaps("M5 Pro", ("builtin",), read="tree")
                return {c[0]: row["state"] for c, row in table["builtin"].items()}

        self.assertEqual(gaps(profile("ac", ["a:ACCENTS=false", "b:ACCENTS=false"])),
                         dict(a="measured", b="changed", c="missing"))
        # a profile from before code hashes were kept: only the full hash tells
        self.assertEqual(gaps(profile("ac", ["a:ACCENTS=false"], codes=False))["a"], "changed")
        # an older profile on the other power source fills nothing
        newer = profile("ac", ["b:ACCENTS=false"])
        older = profile("battery", ["a:ACCENTS=false"]) | dict(date="2026-12-06")
        self.assertEqual(gaps(newer, older)["a"], "missing")

    def test_trials_are_runs_after_the_base_not_kept_yet(self):
        # a release candidate (a, plain): its base profile from run T1; run T0
        # before it is no trial, run T2 after it is, stale once the code changes
        def comparison(stamp, gpu, code):
            sample = lambda g: dict(gpu=g, cpu=1, mac=1, active=50.0, clock=1000.0)
            return dict(schema_version=1, machine="M5 Pro", display="builtin", source="ac",
                        date="2026-12-12", baseline_revision="b", new_head="h",
                        chains={"a/plain/new": [dict(configured_sha256="x", code_sha256=code)]},
                        cases=[dict(preset="a", mode="plain", rounds=[
                            dict(samples=dict(off=sample(1000), new=sample(1000 + gpu))) for _ in range(3)])])

        def trials(code_now):
            with tempfile.TemporaryDirectory() as td:
                root = Path(td)
                (root / "tools").mkdir()
                runs = dict(T0=(500, "A0"), T1=(700, "A1"), T2=(900, "A2"))
                for i, (stamp, (gpu, code)) in enumerate(runs.items()):
                    d = root / f"tools/paired-runs/builtin/20261212T1{i}0000Z-x"
                    d.mkdir(parents=True)
                    (d / "comparison.json").write_text(json.dumps(comparison(stamp, gpu, code)))
                base = dict(machine="M5 Pro", display="builtin", source="ac", date="2026-12-12",
                            revision="r", median={"a:ACCENTS=false": {}}, chains={"a:ACCENTS=false": ["A1"]},
                            codes={"a:ACCENTS=false": ["A1"]}, extra={"a:ACCENTS=false": dict(gpu=700)},
                            paired=dict(run="tools/paired-runs/builtin/20261212T110000Z-x/comparison.json"))
                (root / "tools/power-builtin-base.json").write_text(json.dumps(base))
                fake = SimpleNamespace(available=lambda: ["a"], has_accents=lambda p: True, variants_of=lambda p: [FULL, PLAIN], battery_wh=lambda: 70)
                hashes = lambda read, case: dict(configured=[code_now], code=[code_now])
                with patch.object(campaign, "ROOT", root), patch.object(campaign, "shader", lambda: fake), \
                        patch.object(campaign, "cases_for", lambda _: [("a", "plain")]), \
                        patch.object(campaign, "at_revision", lambda rev: "rev"), \
                        patch.object(campaign, "candidates", lambda: frozenset({"a"})), \
                        patch.object(campaign, "chain_hashes", hashes):
                    return campaign.trials("M5 Pro"), campaign.wanted_cases("M5 Pro", ("builtin",))

        found, wanted = trials("A2")
        t = found["builtin"][("a", "plain")]
        self.assertEqual((t["gpu"], t["stale"]), (900, False))
        self.assertIn("20261212T120000Z", t["run"])
        # measured as it is now by its trial: --fill leaves it out
        self.assertEqual(wanted["builtin"], [])
        found, wanted = trials("A3")
        self.assertTrue(found["builtin"][("a", "plain")]["stale"])
        self.assertEqual(wanted["builtin"], [("a", "plain")])

    def test_keep_takes_modes_the_preset_has_and_replaces_no_other_run(self):
        # a, without accents now: its run T1 (single) is a trial; an older run
        # T0 from when it had accents is none; a profile of another run, named
        # as T1's would be, stays as it is
        def comparison(mode, code):
            sample = lambda g: dict(gpu=g, cpu=1, mac=1, active=50.0, clock=1000.0)
            return dict(schema_version=1, machine="M5 Pro", display="builtin", source="ac",
                        date="2026-12-13", baseline_revision="b", new_head="h", scene="150x36",
                        chains={f"a/{mode}/new": [dict(path="a.glsl", configured_sha256="x", code_sha256=code)]},
                        cases=[dict(preset="a", mode=mode, rounds=[
                            dict(samples=dict(off=sample(1000), new=sample(1700))) for _ in range(3)])])

        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            (root / "tools").mkdir()
            for stamp, mode in (("20261213T080000Z-x", "accents"), ("20261213T230000Z-x", "single")):
                d = root / "tools/paired-runs/builtin" / stamp
                d.mkdir(parents=True)
                (d / "comparison.json").write_text(json.dumps(comparison(mode, "A1")))
            other = root / "tools/power-builtin-2026-12-13-m5-a.json"
            other.write_text(json.dumps(dict(
                machine="M5 Pro", display="builtin", source="ac", date="2026-12-10", revision="r",
                median={"a": {}}, chains={"a": ["A0"]}, codes={"a": ["A0"]}, extra={"a": dict(gpu=9000)},
                paired=dict(run=str(root / "tools/paired-runs/builtin/20261210T000000Z-y/comparison.json")))))
            before = other.read_text()
            fake = SimpleNamespace(available=lambda: ["a"], has_accents=lambda p: False, variants_of=lambda p: [FULL], battery_wh=lambda: 70)
            hashes = lambda read, case: dict(configured=["A1"], code=["A1"])
            with patch.object(campaign, "ROOT", root), patch.object(campaign, "shader", lambda: fake), \
                    patch.object(campaign, "cases_for", lambda _: [("a", "single")]), \
                    patch.object(campaign, "at_revision", lambda rev: "rev"), \
                    patch.object(campaign, "chain_hashes", hashes), \
                    patch.object(campaign, "measured_commit", lambda *_: None), \
                    redirect_stdout(io.StringIO()):
                self.assertEqual(list(campaign.trials("M5 Pro", ["a"])["builtin"]), [("a", "single")])
                with self.assertRaises(ValueError):
                    campaign.keep("M5 Pro", ["a"], "a")
                self.assertEqual(other.read_text(), before)
                campaign.keep("M5 Pro", ["a"], "lean")
            kept = sorted(p.name for p in (root / "tools").glob("power-*.json"))
            self.assertEqual(kept, ["power-builtin-2026-12-13-m5-a.json", "power-builtin-2026-12-13-m5-lean.json"])
            self.assertIn("20261213T230000Z", json.loads((root / "tools" / kept[1]).read_text())["paired"]["run"])

    def test_code_fingerprint_ignores_comments_and_spacing(self):
        a = "// Power: external 0.48 W\nfloat x = 1.0; /* note */\n"
        b = "// Power: external 0.00 W\nfloat  x = 1.0;\n"
        self.assertEqual(campaign.code_fingerprint(a), campaign.code_fingerprint(b))
        self.assertNotEqual(campaign.code_fingerprint(a), campaign.code_fingerprint("float x = 2.0;"))

    def test_measures_on_with_the_pointer_on_another_mac(self):
        front, top = ["com.apple.universalcontrol"], ["com.mitchellh.ghostty"]

        def run(command, **kwargs):
            out = {"lsappinfo": f'"App" ASN:0x0-0x1: (in front)\n    bundleID="{front[0]}"'}
            return SimpleNamespace(stdout=out.get(command[0].rsplit("/", 1)[1], ""), returncode=1)

        with ExitStack() as mocks:
            mocks.enter_context(patch.object(campaign.subprocess, "run", side_effect=run))
            mocks.enter_context(patch.object(campaign, "hammerspoon", side_effect=lambda _: top[0]))
            self.assertIsNone(campaign.seated(None))
            top[0] = "com.apple.Safari"  # Ghostty may be covered
            self.assertIn("topmost", campaign.seated(None))
            front[0] = "com.apple.Safari"
            self.assertEqual(campaign.seated(None), "App is in front")
            front[0] = "com.mitchellh.ghostty"
            self.assertIsNone(campaign.seated(None))

    def test_windows_go_back_until_their_frames_are_right(self):
        # the width stays the panel's until the window is on the monitor
        widths, tries = [1512, 2560], []

        def hs(script):
            if script == campaign.HS_SAVE:
                return f"77 -0.0 30.0 {widths[min(len(tries), 2) - 1]:.1f} 1410.0\n80 0.0 0.0 9.0 9.0"
            tries.append(script)
            return "ok"

        layout = "77 0.0 30.0 2560.0 1410.0\n78 5.0 5.0 100.0 100.0"  # 78 closed since
        with ExitStack() as mocks:
            mocks.enter_context(patch.object(campaign, "hammerspoon", side_effect=hs))
            mocks.enter_context(patch.object(campaign.time, "sleep", lambda _: None))
            self.assertTrue(campaign.restore_windows(layout))
            self.assertEqual(len(tries), 2)
            widths[1], output = 1512, mocks.enter_context(redirect_stdout(io.StringIO()))
            self.assertFalse(campaign.restore_windows(layout))
            self.assertIn("not back", output.getvalue())

    def test_font_size_steps_back_to_the_grid_before_the_run(self):
        sizes = {0: 213, 1: 204, 2: 196}  # zoom steps above the config's size
        zoom, keys = [0], []

        def hs(script):
            keys.append(script.split('"cmd"}, "')[1][0])
            zoom[0] += 1 if keys[-1] == "=" else -1
            return "ok"

        with ExitStack() as mocks:
            mocks.enter_context(patch.object(campaign, "client_grid", lambda: f"{sizes[zoom[0]]}x48"))
            mocks.enter_context(patch.object(campaign, "hammerspoon", side_effect=hs))
            mocks.enter_context(patch.object(campaign.time, "sleep", lambda _: None))
            campaign.restore_font("196x43")
            self.assertEqual(keys, ["=", "="])
            output = mocks.enter_context(redirect_stdout(io.StringIO()))
            campaign.restore_font("200x43")  # between two steps: stops, says so
            self.assertEqual(keys, ["=", "=", "-"])
            self.assertIn("200x43", output.getvalue())

if __name__ == "__main__":
    unittest.main()


class SummaryTests(unittest.TestCase):
    def test_summary_gives_watts_against_kept_figures_and_budget(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            run = root / "tools/paired-runs/builtin/20261218T200000Z-abc"
            run.mkdir(parents=True)
            (run / "comparison.json").write_text(json.dumps(dict(machine="M5 Pro", display="builtin")))
            old = root / "tools/paired-runs/builtin/20261201T000000Z-old"
            old.mkdir(parents=True)
            (old / "comparison.json").write_text(json.dumps(dict(machine="M5 Pro", display="builtin")))
            kept = dict(machine="M5 Pro", display="builtin", median={},
                        paired=dict(run=str(old / "comparison.json")))
            (root / "tools/power-builtin.json").write_text(
                json.dumps(kept | dict(date="2026-12-16", extra={"night-garden": dict(gpu=3600.0)}))
            )
            prof = dict(
                extra={
                    "night-garden": dict(gpu=3100.0, gpu_range=[3000.0, 3300.0]),
                    "unknown-pleasures": dict(gpu=1700.0, gpu_range=[1650.0, 1720.0]),
                },
                baseline={},
            )
            names = {"night-garden": "Night Garden", "unknown-pleasures": "Unknown Pleasures"}
            with patch.object(campaign, "ROOT", root), \
                    patch.object(campaign, "profile_record", return_value=prof) as record, \
                    patch.object(campaign, "spec_case", side_effect=lambda s: (s, "single")), \
                    patch.object(campaign, "shader", return_value=SimpleNamespace(
                        label=lambda p: names[p.stem], has_accents=lambda p: False, variants_of=lambda p: [FULL])):
                title, body = campaign.summary("M5 Pro", "20261218T190000Z")
                self.assertIsNone(campaign.summary("M5 Pro", "20261219T000000Z"))
                record.assert_called_once()  # the old run is left out
                # once kept, still against the figures before it
                (root / "tools/power-builtin-new.json").write_text(json.dumps(
                    kept | dict(date="2026-12-18", paired=dict(run=str(run / "comparison.json")),
                                extra={"night-garden": dict(gpu=3100.0)})))
                _, after = campaign.summary("M5 Pro", "20261218T190000Z")
        self.assertEqual(title, "Ghostty FX measured: Night Garden, Unknown Pleasures")
        self.assertIn("Built-in:\n", body)
        self.assertIn("- Night Garden +3.10 W, over the 3 W budget; was 3.60 W (12-16): -0.50 W (-14%), better", body)
        self.assertIn("- Unknown Pleasures +1.70 W, within budget; first figure", body)
        self.assertIn("Not on the FX page until kept", body)
        self.assertIn("was 3.60 W (12-16): -0.50 W (-14%), better", after)
        self.assertIn("Kept on the FX page.", after)
