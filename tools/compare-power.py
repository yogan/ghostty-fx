"""Compare whole Ghostty shader chains on the same live workload (GPU power only).

From Ghostty, keep typical marked text visible, leave the cursor idle, and keep
windows, external displays and power source fixed. Close other GPU workloads.
Example: sudo -v, then python3 tools/watch-power.py --setup dual-external
profile writes a run's new chains as a tools/power-*.json for shader.py page and headers.
The orchestrator runs as you; only shader.py measure runs through sudo -n.
"""

import argparse
from contextlib import ExitStack
from datetime import datetime, timezone
from functools import cache
import hashlib
from html import escape
import json
import math
import os
from pathlib import Path
import re
import shlex
from statistics import median
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
FX = ROOT / "shaders/fx"
# the old side of every pair, unless --baseline names another revision
BASELINE = "HEAD"
SETUPS = ("builtin", "external", "dual-external")
SWITCH = re.compile(r"^const bool ACCENTS = (true|false);", re.M)
CURSOR = re.compile(r"^// ghostty-fx-cursor:\s*([^\s]+)[ \t]*$", re.M)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def presets():
    """Every preset in the switcher's order, then icy: the default cursor alone."""
    return [*shader().available(), "icy"]


def cases_for(chosen):
    """Each preset with and without accents where it has them, else once."""
    return [
        (p, mode)
        for p in dict.fromkeys(chosen or presets())
        for mode in (
            ("plain", "accents")
            if p != "icy" and shader().has_accents(p)
            else ("single",)
        )
    ]


@cache
def shader():
    sys.path.insert(0, str(ROOT / "tools"))
    import shader as module

    return module


def fingerprint(text):
    return hashlib.sha256(text.encode()).hexdigest()


def compile_chain(read, preset, mode, save_cursor):
    """Copy the revision's declared stages, including cursor-stage ACCENTS switches."""
    effect = (
        "shaders/manga_frozen.glsl" if preset == "icy" else f"shaders/fx/{preset}.glsl"
    )
    chain = []

    def stage(path, *, final=False):
        original = read(path)
        switches = SWITCH.findall(original)
        if len(switches) > 1 or (final and bool(switches) != (mode != "single")):
            raise ValueError(f"{path}: unexpected ACCENTS declaration for {mode}")
        text = original
        if switches:
            text = SWITCH.sub(
                "const bool ACCENTS = " + ("false;" if mode == "plain" else "true;"),
                text,
            )
        chain.append(
            dict(
                path=path,
                source_sha256=fingerprint(original),
                configured_sha256=fingerprint(text),
            )
        )
        return text

    def cursor(match):
        path = match[1]
        if not re.fullmatch(r"cursor/[\w-]+\.glsl", path):
            raise ValueError(f"{effect}: unexpected cursor path: {path}")
        return "// ghostty-fx-cursor: " + save_cursor(stage(f"shaders/fx/{path}"))

    # Record chain in rendering order. Hash before relocating cursor references.
    original = read(effect)
    cursors = [cursor(match) for match in CURSOR.finditer(original)]
    if original.count("// ghostty-fx-cursor:") != len(cursors):
        raise ValueError(f"{effect}: malformed cursor directive")
    text = stage(effect, final=True)
    replacements = iter(cursors)
    return CURSOR.sub(lambda _: next(replacements), text), chain


def schedule(cases, count):
    """Each arm immediately follows its mate; reverse the sweep on alternate rounds."""
    forward = [f"{p}/{mode}/{side}" for p, mode in cases for side in ("old", "new")]
    return [["off", *(reversed(forward) if n % 2 else forward)] for n in range(count)]


def display_inventory():
    report = subprocess.check_output(
        ["system_profiler", "SPDisplaysDataType", "-json"], text=True
    )
    screens = []
    for gpu in json.loads(report)["SPDisplaysDataType"]:
        for screen in gpu.get("spdisplays_ndrvs", []):
            if screen.get("spdisplays_online") == "spdisplays_no":
                continue
            resolution = screen.get("_spdisplays_pixels") or screen.get(
                "spdisplays_resolution"
            )
            if not resolution:
                raise ValueError("display has no reported resolution")
            kind = screen.get("spdisplays_display_type", "").lower()
            connection = screen.get("spdisplays_connection_type", "").lower()
            screens.append(
                dict(
                    name=screen["_name"],
                    display_id=screen.get("_spdisplays_displayID"),
                    resolution=resolution,
                    mode=screen.get("_spdisplays_resolution")
                    or screen.get("spdisplays_resolution"),
                    builtin=(
                        "built-in" in kind
                        or "internal" in connection
                        or screen.get("spdisplays_builtin") == "spdisplays_yes"
                    ),
                )
            )
    return screens


def validate_display(setup, screens):
    external = sum(not s["builtin"] for s in screens)
    if (
        (setup == "builtin" and len(screens) == 1 and not external)
        or (setup == "external" and external >= 1)
        or (setup == "dual-external" and external == 2)
    ):
        return "external" if external else "builtin"
    raise ValueError(
        f"{setup}: detected {external} external among {len(screens)} active displays: {screens}"
    )


def summarize(raw, cases, names, count, expected_display):
    if raw["display"] != expected_display or raw["source"] not in ("ac", "battery"):
        raise ValueError("measure reported unexpected display or power source")
    readings = raw["rounds"]
    if set(readings) != set(names.values()):
        raise ValueError("measure returned unexpected or missing cases")
    for name, samples in readings.items():
        if len(samples) != count or not all(
            type(s.get("gpu")) in (float, int)
            and math.isfinite(s["gpu"])
            and s["gpu"] >= 0
            for s in samples
        ):
            raise ValueError(f"{name}: incomplete or invalid GPU samples")
    rows = []
    for preset, mode in cases:
        key = f"{preset}/{mode}"
        rounds = []
        for i, ref in enumerate(readings["off"]):
            arms = {side: readings[names[f"{key}/{side}"]][i] for side in ("old", "new")}
            old, new = arms["old"]["gpu"], arms["new"]["gpu"]
            rounds.append(
                dict(
                    # every reading of the step (GPU busy, clock, CPU), for profile
                    samples=dict(off=ref, **arms),
                    off_mw=ref["gpu"],
                    old_mw=old,
                    new_mw=new,
                    old_w=(old - ref["gpu"]) / 1000,
                    new_w=(new - ref["gpu"]) / 1000,
                    saved_w=(old - new) / 1000,
                )
            )
        savings = [r["saved_w"] for r in rounds]
        rows.append(
            dict(
                preset=preset,
                mode=mode,
                rounds=rounds,
                old_w=median(r["old_w"] for r in rounds),
                new_w=median(r["new_w"] for r in rounds),
                saved_w=median(savings),
                saved_range_w=[min(savings), max(savings)],
            )
        )
    return rows


def stage_cases(fx, cleanup, cases, sources):
    stage_dir = Path(
        cleanup.enter_context(tempfile.TemporaryDirectory(dir=fx, prefix=".paired-"))
    )
    names, chains = {"off": "off"}, {}

    def save_cursor(text):
        with tempfile.NamedTemporaryFile(
            dir=stage_dir, suffix=".glsl", mode="w", delete=False
        ) as tmp:
            tmp.write(text)
            return str(Path(tmp.name).relative_to(fx))

    for preset, mode in cases:
        for side, read in sources.items():
            key = f"{preset}/{mode}/{side}"
            text, chains[key] = compile_chain(read, preset, mode, save_cursor)
            path = stage_dir / f"{preset}-{mode}-{side}.glsl"
            path.write_text(text)
            names[key] = str(path.relative_to(fx).with_suffix(""))
    return names, chains


def comparison_html(record):
    rows = []
    for row in record["cases"]:
        low, high = row["saved_range_w"]
        if low > 0:
            direction = "Lower in every round"
        elif high < 0:
            direction = "Higher in every round"
        elif low == high:
            direction = "No observed change"
        else:
            direction = "Mixed / noisy"
        rows.append(f"""<tr><th scope="row">{escape(row["preset"])} / {escape(row["mode"])}</th>
<td>{row["old_w"]:.3f}</td><td>{row["new_w"]:.3f}</td><td>{row["saved_w"]:+.3f}</td>
<td>{low:+.3f} to {high:+.3f}</td><td>{direction}</td></tr>""")
    screens = "; ".join(
        f"{s['name']} ({s.get('mode') or s['resolution']})" for s in record["displays"]
    )
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ghostty GPU power · {escape(record["setup"])} · {escape(record["date"])}</title>
<style>body{{max-inline-size:75rem;margin:1rem auto;padding:0 1rem;line-height:1.5}}
section{{overflow-x:auto}}table{{border-collapse:collapse;font-variant-numeric:tabular-nums}}
th,td{{padding:.35em .75em;border-bottom:1px solid;text-align:end}}th:first-child,td:last-child{{text-align:start}}
caption{{text-align:start;font-weight:bold}}code{{overflow-wrap:anywhere}}</style></head>
<body><main><h1>Ghostty GPU power</h1>
<p>{escape(record["date"])} · {escape(record["machine"])} · {escape(record["source"].upper())} · {escape(record["setup"])}: {escape(screens)}</p>
<p>Old: <code>{escape(record["baseline_revision"])}</code>. New: working tree at <code>{escape(record["new_head"])}</code>.</p>
<section tabindex="0" aria-labelledby="caption"><table><caption id="caption">GPU watts across {record["rounds"]} paired rounds</caption>
<thead><tr><th scope="col">Preset / mode</th><th scope="col">Old W</th><th scope="col">New W</th>
<th scope="col">Saved W</th><th scope="col">Saved W range</th><th scope="col">New GPU draw</th></tr></thead>
<tbody>{"".join(rows)}</tbody></table></section>
<p>Old and new show median GPU watts above the same round’s effects-off reading.
Positive savings mean lower draw: the median of old minus new within each pair.
The range shows individual rounds, not a confidence interval. Mixed / noisy means the range includes zero and a nonzero difference.</p>
<p>Idle cursor, animation always on for both arms. These readings apply to this workload and display setup;
they do not measure whole-Mac power or battery life.</p></main></body></html>\n"""


def publish(path, text):
    """Expose a complete result at once; never replace a prior file."""
    with tempfile.NamedTemporaryFile(
        dir=path.parent, mode="w", encoding="utf-8", delete=False
    ) as tmp:
        try:
            tmp.write(text)
            tmp.flush()
            os.link(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def run(args, cases, order):
    config = Path.home() / ".config/ghostty"
    if os.path.lexists(config / ".ghostty-fx-lab"):
        raise ValueError(
            "Ghostty FX lab review owns fx.conf; finish the review before measuring"
        )
    if os.geteuid() == 0:
        raise ValueError("run as your login user after sudo -v")
    if FX.resolve() != (config / "shaders/fx").resolve():
        raise ValueError(
            "the active Ghostty shader directory is not linked to this checkout"
        )
    before = display_inventory()
    display = validate_display(args.setup, before)
    baseline, head, prefix = (
        git("rev-parse", args.baseline),
        git("rev-parse", "HEAD"),
        git("rev-parse", "--show-prefix"),
    )

    @cache
    def old(path):
        try:
            return subprocess.check_output(
                ["git", "show", f"{baseline}:{prefix}{path}"], cwd=ROOT, text=True
            )
        except subprocess.CalledProcessError:
            raise ValueError(
                f"{path} is not in {args.baseline}: pick a --baseline that has it, "
                "or leave the preset out"
            )

    @cache
    def new(path):
        return (ROOT / path).read_text()

    reference = "shaders/manga_frozen.glsl"
    ref_hash = fingerprint(new(reference))
    sources = dict(old=old, new=new)
    output = args.output_dir.expanduser().resolve() / args.setup
    output.mkdir(parents=True, exist_ok=True)
    with ExitStack() as cleanup:
        names, chains = stage_cases(FX, cleanup, cases, sources)
        raw_dir = Path(
            cleanup.enter_context(tempfile.TemporaryDirectory(prefix="ghostty-paired-"))
        )
        raw_path = raw_dir / "samples.json"
        command = [
            "sudo",
            "-n",
            sys.executable,
            str(ROOT / "tools/shader.py"),
            "measure",
            "--power",
            "--seconds",
            str(args.seconds),
            "--settle",
            str(args.settle),
            "--rounds",
            "1",
            "--json",
            str(raw_path),
            *(names[arm] for sweep in order for arm in sweep),
        ]
        print(
            "Sampling. Keep Ghostty in front with unchanged content; Ctrl-C cancels.",
            flush=True,
        )
        # measure shares this terminal: in a paired run it draws only its
        # progress line, in place (it also feeds the FX page's progress), so
        # nothing scrolls between arms; a failure's reason lands above.
        # Ctrl-C reaches both processes. Wait for measure to restore fx.conf
        # before unlinking stages, even if the user interrupts that wait.
        with subprocess.Popen(command) as proc:
            interrupted = False
            while True:
                try:
                    code = proc.wait()
                    break
                except KeyboardInterrupt:
                    interrupted = True
        if interrupted:
            raise SystemExit(130)
        if code or not raw_path.is_file():
            raise ValueError(f"measurement did not complete (exit {code}); see above")
        if (
            display_inventory() != before
            or fingerprint((ROOT / reference).read_text()) != ref_hash
        ):
            raise ValueError(
                "display topology or effects-off reference changed; discarding run"
            )
        raw = json.loads(raw_path.read_text())
        rows = summarize(raw, cases, names, args.rounds, display)

    record = dict(
        schema_version=1,
        setup=args.setup,
        display=display,
        displays=before,
        machine=raw["machine"],
        source=raw["source"],
        date=raw["date"],
        baseline_revision=baseline,
        new_head=head,
        new_source="working tree; see per-stage SHA-256",
        chains=chains,
        reference=dict(preset="off", path=reference, sha256=ref_hash),
        units="GPU mW absolute; old/new W above same-round off; saved W = paired old minus new",
        workload="idle cursor; presets including standalone icy forced to animation=always",
        rounds=args.rounds,
        seconds=args.seconds,
        settle=args.settle,
        order=order,
        cases=rows,
    )
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    dest = (
        Path(tempfile.mkdtemp(dir=output, prefix=timestamp + "-")) / "comparison.json"
    )
    publish(dest, json.dumps(record, indent=2, allow_nan=False) + "\n")
    report = dest.with_suffix(".html")
    publish(report, comparison_html(record))
    print(
        f"Open this run: {shlex.join(['open', str(report)])}"
    )
    print(
        f"{dest}\nGPU W above same-round off; saved = paired old minus new\n"
        "preset/mode                old     new   saved    min..max saved W"
    )
    for row in rows:
        low, high = row["saved_range_w"]
        print(
            f"{row['preset'] + '/' + row['mode']:24} {row['old_w']:6.2f} {row['new_w']:7.2f} "
            f"{row['saved_w']:+7.2f}    {low:+.2f}..{high:+.2f}"
        )


def profile(source, dest):
    """A run's new arms and their effects-off readings, as a measure --power --json
    profile that shader.py page and headers read beside the full runs."""
    record = json.loads(source.read_text())
    if record.get("schema_version") != 1 or not record.get("cases"):
        raise ValueError(f"{source}: not a compare-power comparison")
    rounds, keys = {}, set()
    for case in record["cases"]:
        if case["preset"] == "icy":
            continue  # the cursor effects-off runs, not a preset of its own
        spec = case["preset"] + (":ACCENTS=false" if case["mode"] == "plain" else "")
        keys.add(spec)
        offs, news = [], []
        for r in case["rounds"]:
            # older comparisons kept only GPU power
            samples = r.get("samples") or dict(
                off=dict(gpu=r["off_mw"]), new=dict(gpu=r["new_mw"])
            )
            offs.append(samples["off"])
            news.append(samples["new"])
        rounds[spec] = news
        # the same off readings serve every case: each round measured off once
        if rounds.setdefault("off", offs) != offs:
            raise ValueError(f"{source}: cases disagree about effects off")
    fields = ("gpu", "cpu", "mac", "active", "clock")
    full = lambda s: {k: s.get(k) for k in fields}
    rounds = {spec: [full(s) for s in samples] for spec, samples in rounds.items()}

    def middle(samples, key):
        values = [s[key] for s in samples if isinstance(s[key], (int, float))]
        return median(values) if values else None

    dest.write_text(
        json.dumps(
            dict(
                date=record["date"],
                machine=record["machine"],
                battery_wh=shader().battery_wh(),
                source=record["source"],
                display=record["display"],
                # new arms of a paired comparison; only GPU power if it predates samples
                paired=dict(run=str(source), baseline=record["baseline_revision"]),
                rounds=rounds,
                median={
                    spec: {k: middle(samples, k) for k in fields}
                    for spec, samples in rounds.items()
                },
            ),
            indent=1,
            allow_nan=False,
        )
        + "\n"
    )
    print(f"{dest}: {record['display']}, {record['source']}, {len(keys)} presets and off")


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("command", choices=["plan", "run", "profile"])
    parser.add_argument(
        "--setup",
        choices=SETUPS,
        help="dual-external requires exactly two external displays; panel may also be active",
    )
    parser.add_argument(
        "--presets",
        nargs="+",
        choices=presets(),
        help="default: all, and icy (the default cursor alone); both accent modes where supported",
    )
    parser.add_argument(
        "--baseline",
        default=BASELINE,
        help="revision for the old side (default HEAD: the working tree's changes)",
    )
    parser.add_argument("--rounds", type=int, default=3)
    parser.add_argument("--seconds", type=int, default=20)
    parser.add_argument("--settle", type=int, default=5)
    parser.add_argument("--output-dir", type=Path, default=ROOT / "tools/paired-runs")
    parser.add_argument(
        "--comparison", type=Path, help="profile: a run's comparison.json"
    )
    parser.add_argument(
        "--output", type=Path, help="profile: the tools/power-*.json to write"
    )
    args = parser.parse_args()
    if args.command == "profile":
        if not args.comparison or not args.output:
            parser.error("profile needs --comparison and --output")
        return profile(args.comparison, args.output)
    if not args.setup:
        parser.error("--setup is required")
    if args.rounds < 2 or args.seconds < 1 or args.settle < 1:
        parser.error("need at least two paired rounds and positive seconds/settle")
    cases = cases_for(args.presets)
    order = schedule(cases, args.rounds)
    minutes = args.rounds * len(order[0]) * (args.seconds + args.settle) / 60
    print(
        f"{args.setup}: {args.rounds} rounds of {len(cases)} pairs + off; at least {minutes:.1f} minutes.\n"
        + ", ".join(f"{p}/{m}" for p, m in cases),
        flush=True,
    )
    if args.command == "run":
        run(args, cases, order)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
