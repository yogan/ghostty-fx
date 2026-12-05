import importlib.util
import io
import json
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
            rig.args.presets = [names[key] for key in campaign.schedule(cases, 1)[0]]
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
                    campaign.run(SimpleNamespace(output_dir=home / "out"), [], [])
                inventory.assert_not_called()
                launch.assert_not_called()
            self.assertFalse((home / "out").exists())

    def test_all_chains_from_actual_baseline_and_checkout_in_scratch_only(self):
        from subprocess import check_output

        cases = campaign.cases_for([])
        # every preset, twice where it has accents, and icy
        shader = campaign.shader()
        self.assertEqual(
            len(cases),
            sum(1 + shader.has_accents(p) for p in shader.available()) + 1,
        )
        prefix = campaign.git("rev-parse", "--show-prefix")

        def old(path):
            return check_output(
                ["git", "show", f"{campaign.BASELINE}:{prefix}{path}"],
                cwd=campaign.ROOT,
                text=True,
            )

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
                    preset = key.split("/")[0]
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
                self.assertEqual(len(set(names.values())), 2 * len(cases) + 1)
            self.assertEqual(list(fx.iterdir()), [])

    def test_paired_differences_not_difference_of_medians(self):
        cases = [("icy", "single")]
        names = {"off": "off", "icy/single/old": "a", "icy/single/new": "b"}
        raw = dict(
            display="builtin",
            source="battery",
            rounds={
                name: [dict(gpu=v) for v in values]
                for name, values in [
                    ("off", [1000, 1000, 2000]),
                    ("a", [500, 5000, 4000]),
                    ("b", [4000, 3000, 1000]),
                ]
            },
        )
        (row,) = campaign.summarize(raw, cases, names, 3, "builtin")
        self.assertEqual((row["old_w"], row["new_w"], row["saved_w"]), (2, 2, 2))
        self.assertEqual(row["saved_range_w"], [-3.5, 3])
        self.assertEqual(row["rounds"][0]["old_w"], -0.5)
        for bad in [
            [],
            [dict(gpu=float("nan"))] * 3,
            [dict(gpu=None)] * 3,
            [dict(gpu=-1)] * 3,
        ]:
            raw["rounds"]["off"] = bad
            with self.assertRaises(ValueError):
                campaign.summarize(raw, cases, names, 3, "builtin")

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
            self.assertEqual(run["median"]["off"], dict(gpu=1000, cpu=300, mac=None, active=31, clock=338))
            self.assertEqual(shader.power_run(dest)["median"]["matrix:ACCENTS=false"]["gpu"], 1200)
            # a comparison from before samples were kept: GPU power only, still loadable
            record["cases"] = [case("matrix", "plain", [1200, 1300, 1000], False)]
            source.write_text(json.dumps(record))
            with redirect_stdout(io.StringIO()):
                campaign.profile(source, dest)
            self.assertIsNone(shader.power_run(dest)["median"]["off"]["active"])
            # each case must report the same effects-off rounds
            other = case("matrix", "accents", [2000, 2100, 1900], False)
            other["rounds"][0]["off_mw"] = 1
            record["cases"].append(other)
            source.write_text(json.dumps(record))
            with self.assertRaisesRegex(ValueError, "disagree"):
                campaign.profile(source, dest)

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

    def test_run_publishes_complete_unique_results_and_cleans_up_on_failure(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as mocks:
            home = Path(temp)
            root = home / ".config/ghostty"
            fx = root / "shaders/fx"
            fx.mkdir(parents=True)
            (fx.parent / "manga_frozen.glsl").write_text("new cursor")
            cases = [("icy", "single")]
            order = campaign.schedule(cases, 2)
            args = SimpleNamespace(
                setup="builtin", rounds=2, seconds=3, settle=2, output_dir=home,
                baseline="76a09572",
            )
            screens = [
                dict(builtin=True, name="Panel <test>", resolution="3024 x 1964")
            ]
            for target, attr, value in [
                (campaign, "ROOT", root),
                (campaign, "FX", fx),
                (Path, "home", lambda: home),
            ]:
                mocks.enter_context(patch.object(target, attr, value))
            mocks.enter_context(patch.object(campaign.os, "geteuid", return_value=501))
            mocks.enter_context(
                patch.object(campaign, "display_inventory", return_value=screens)
            )
            mocks.enter_context(
                patch.object(campaign, "git", side_effect=lambda *args: args[-1])
            )
            mocks.enter_context(
                patch.object(
                    campaign.subprocess, "check_output", return_value="old cursor"
                )
            )
            output = mocks.enter_context(redirect_stdout(io.StringIO()))
            incomplete = False

            def measure(command, **kwargs):
                self.assertEqual(command[:2], ["sudo", "-n"])
                i = command.index("--json") + 1
                path = Path(command[i])
                off, old, new, off_again, new_again, old_again = command[i + 1 :]
                self.assertEqual((off, old, new), (off_again, old_again, new_again))
                self.assertEqual((fx / (old + ".glsl")).read_text(), "old cursor")
                self.assertEqual((fx / (new + ".glsl")).read_text(), "new cursor")
                raw = dict(
                    display="builtin",
                    source="ac",
                    machine="test",
                    date="2026-12-05",
                    rounds={arm: [dict(gpu=500)] * 2 for arm in (off, old, new)},
                )
                if incomplete:
                    raw["rounds"][new].pop()
                else:
                    raw["rounds"][new] = [dict(gpu=450), dict(gpu=650)]
                path.write_text(json.dumps(raw))
                child = MagicMock()
                child.__enter__.return_value.wait.return_value = 0
                return child

            mocks.enter_context(
                patch.object(campaign.subprocess, "Popen", side_effect=measure)
            )
            for _ in range(2):
                campaign.run(args, cases, order)
            paths = sorted(home.glob("builtin/*/comparison.json"))
            self.assertEqual(len(paths), 2)
            for path in paths:
                record = json.loads(path.read_text())
                self.assertEqual(record["order"], order)
                self.assertEqual(record["cases"][0]["saved_range_w"], [-0.15, 0.05])
                html = path.with_suffix(".html").read_text()
                for expected in [
                    "Mixed / noisy",
                    'scope="row"',
                    'scope="col"',
                    "GPU watts across 2 paired rounds",
                    "Panel &lt;test&gt;",
                    "-0.150 to +0.050",
                    "-0.050",
                    "76a09572",
                ]:
                    self.assertIn(expected, html)
                self.assertIn("open ", output.getvalue())
                self.assertIn(str(path.with_suffix(".html")), output.getvalue())
            incomplete = True
            with self.assertRaisesRegex(ValueError, "incomplete"):
                campaign.run(args, cases, order)
            self.assertEqual(sorted(home.glob("builtin/*/comparison.json")), paths)
            self.assertEqual(
                sorted(home.glob("builtin/*/comparison.html")),
                [p.with_suffix(".html") for p in paths],
            )
            self.assertEqual(list(fx.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
