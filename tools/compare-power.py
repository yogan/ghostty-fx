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
import inspect
from html import escape
import json
import math
import os
from pathlib import Path
import re
import shlex
import shutil
from statistics import median
import subprocess
import sys
import tempfile
import textwrap
import time


ROOT = Path(__file__).resolve().parents[1]
FX = ROOT / "shaders/fx"
# the old side of every pair, unless --baseline names another revision: what
# is pushed (the branch's upstream), as presets count as released only once
# pushed; HEAD where the branch has none
BASELINE = "@{u}"


def released():
    """The revision whose presets count as released: the upstream, else HEAD."""
    try:
        return subprocess.check_output(["git", "rev-parse", "--verify", "-q", "@{u}"],
                                       cwd=ROOT, text=True, stderr=subprocess.DEVNULL).strip()
    except subprocess.CalledProcessError:
        return "HEAD"
SETUPS = ("auto", "builtin", "external", "dual-external", "both")
SWITCH = re.compile(r"^const bool ACCENTS = (true|false);", re.M)
CURSOR = re.compile(r"^// ghostty-fx-cursor:\s*([^\s]+)[ \t]*$", re.M)


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def presets():
    """Every preset in the switcher's order, then icy: the default cursor alone."""
    return [*shader().available(), "icy"]


def offered(preset):
    """What a preset offers to run (see bin/ghostty-fx, variants), by the
    variant's id, the full effect first: each as a case, (name, mode). The
    modes are of the marked text: accents (it stands out; the name is in kept runs) or single (the
    preset marks none), and plain for the variant that leaves it out."""
    full = "accents" if shader().has_accents(preset) else "single"
    return {
        v.id: (preset, full) if not v.changes
        else (preset, "plain") if v.changes == "ACCENTS=false"
        else (f"{preset}:{v.changes}", full)
        for v in shader().variants_of(preset)
    }


def is_kept(case):
    """Whether a case is a preset or a variant it offers, whose figures are
    kept; any other set of constants is an experiment (is_variant)."""
    preset = case[0].partition(":")[0]
    return not is_variant(case[0]) or preset in presets() and case in offered(preset).values()


def spec_of(case):
    """A kept case as the profiles name it: matrix/plain is matrix:ACCENTS=false."""
    return case[0] + (":ACCENTS=false" if case[1] == "plain" else "")


def parse_spec(spec):
    """A --presets entry as its cases: a preset with every variant it offers,
    or the one of it with constants set, as shader.py measure takes them
    ("abyss:COMB=false,SURGE=false"): the name (the preset and its changes but
    ACCENTS) in each mode the preset offers, with ACCENTS=false only plain."""
    preset, _, changes = spec.partition(":")
    if changes and not re.fullmatch(r"\w+=[\w.+-]+(,\w+=[\w.+-]+)*", changes):
        raise ValueError(f"not a preset or a variant (preset:NAME=value,...): {spec!r}")
    if preset not in presets():
        raise ValueError(f"unknown preset '{preset}' in {spec}; choose from: {', '.join(presets())}")
    kept = [c for c in changes.split(",") if c and c != "ACCENTS=false"]
    if preset == "icy":
        if kept:
            raise ValueError("icy has no variants")
        return [("icy", "single")]
    if not changes:
        return list(offered(preset).values())
    if kept:
        shader().with_constants(shader().SHADERS.joinpath("fx", preset + ".glsl").read_text(), ",".join(kept), preset)
    plain_only = "ACCENTS=false" in changes.split(",")
    if plain_only and not shader().has_accents(preset):
        raise ValueError(f"{preset} has no marked text to switch off")
    name = preset + (":" + ",".join(kept) if kept else "")
    if plain_only:
        return [(name, "plain")]
    of = offered(preset).values()
    full = next(iter(of))[1]
    return [(name, "plain")] * ((preset, "plain") in of) + [(name, full)]


def is_variant(case_name):
    """Whether a case has constants set."""
    return ":" in case_name


def cases_for(chosen):
    """Each preset with the variants it offers, or the ones named."""
    return list(dict.fromkeys(case for spec in chosen or presets() for case in parse_spec(spec)))


@cache
def shader():
    sys.path.insert(0, str(ROOT / "tools"))
    import shader as module

    return module


def fingerprint(text):
    return hashlib.sha256(text.encode()).hexdigest()


def code_fingerprint(text):
    """A shader's hash without its comments and spacing: what the GPU runs. The
    headers' power lines and other comments change without changing the cost.
    The font a preset brings does change it, and counts."""
    return fingerprint(shader().switcher()["code"](text))


def compile_chain(read, preset, mode, save_cursor):
    """Copy the revision's declared stages, including cursor-stage ACCENTS
    switches; for a variant ("preset:NAME=value,..."), the effect with those
    constants set."""
    preset, _, changes = preset.partition(":")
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
        if changes:  # a cursor's, where it shares them
            text = shader().with_constants(text, changes, preset) if final else shader().with_shared(text, changes)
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
                code_sha256=code_fingerprint(text),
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


def display_inventory():
    """The active displays; macOS now and then answers with none, for a moment."""
    for attempt in range(5):
        if attempt:
            time.sleep(2)
        if screens := list_displays():
            break
    return screens


def list_displays():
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
    """The kind of display a setup measures on. builtin also with monitors
    attached: the run then moves Ghostty onto the panel, as both does."""
    external = sum(not s["builtin"] for s in screens)
    if setup == "builtin" and any(s["builtin"] for s in screens):
        return "builtin"
    if (
        (setup == "external" and external >= 1)
        or (setup == "dual-external" and external == 2)
    ):
        return "external" if external else "builtin"
    raise ValueError(
        f"{setup}: detected {external} external among {len(screens)} active displays: {screens}"
    )


class NotInBaseline(ValueError):
    pass


def has_constants(read, preset):
    """Whether a revision's effect declares the constants a case sets: a
    variant added since has none there."""
    preset, _, changes = preset.partition(":")
    if not changes:
        return True
    text = read(f"shaders/fx/{preset}.glsl")
    return all(re.search(rf"^const \w+ {re.escape(change.partition('=')[0])} = ", text, re.M)
               for change in changes.split(","))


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
            try:
                if side == "old" and not has_constants(read, preset):
                    continue  # a new variant: measured on its own
                text, chains[key] = compile_chain(read, preset, mode, save_cursor)
            except NotInBaseline:
                continue  # a new preset: measured on its own
            # a file name ghostty-fx takes while measuring: [a-z0-9-] only
            stem = re.sub(r"[^a-z0-9]+", "-", preset.lower()).strip("-")
            path = stage_dir / f"{stem}-{mode}-{side}.glsl"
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


# Ghostty's windows move between the displays through Hammerspoon (it has the
# accessibility access); each line of a saved layout: id x y w h.
HS_SAVE = """local app = hs.application.get("com.mitchellh.ghostty")
assert(app, "Ghostty is not running")
local out = {}
for _, w in ipairs(app:allWindows()) do
  if not w:isMinimized() then
    assert(not w:isFullScreen(), "a Ghostty window is in full screen: leave it first")
    local f = w:frame()
    out[#out + 1] = string.format("%d %.1f %.1f %.1f %.1f", w:id(), f.x, f.y, f.w, f.h)
  end
end
print(table.concat(out, "\\n"))"""
HS_TO_BUILTIN = """local panel
for _, s in ipairs(hs.screen.allScreens()) do
  if s:name():match("^Built") then panel = s end
end
assert(panel, "the built-in display is not active: open the lid")
local front = hs.window.focusedWindow()
for _, w in ipairs(hs.application.get("com.mitchellh.ghostty"):allWindows()) do
  if not w:isMinimized() then w:moveToScreen(panel, false, true, 0) end
end
if front then front:focus() end
print("ok")"""
HS_RESTORE = """local front = hs.window.focusedWindow()
for line in ([[%s]]):gmatch("[^\\n]+") do
  local id, x, y, w, h = line:match("(%%d+) (%%S+) (%%S+) (%%S+) (%%S+)")
  local win = hs.window.get(tonumber(id))
  if win then win:setFrame(hs.geometry.rect(tonumber(x), tonumber(y), tonumber(w), tonumber(h)), 0) end
end
if front then front:focus() end
print("ok")"""


# Before measuring on a display: the window Ghostty has in front at that
# display's font size (fitFont in hammerspoon/ghostty_fx.lua: the size the
# Ghostty config binds for a Retina or a 1x screen, see display_font_sizes()
# in shader.py) and maximized, so a run sees the same grid.
HS_FIT = """local app = hs.application.get("com.mitchellh.ghostty")
local w = app:focusedWindow() or app:mainWindow()
assert(w, "no Ghostty window")
w:focus()
require("ghostty_fx").fitFont(w)
w:maximize(0)
print("ok")"""
# One font size step in the window in front: "=" larger, "-" smaller.
HS_ZOOM = """local app = hs.application.get("com.mitchellh.ghostty")
local w = app:focusedWindow() or app:mainWindow()
if w then w:focus() end
hs.eventtap.keyStroke({"cmd"}, "%s", 0, app)
print("ok")"""
# The app of the topmost window.
HS_TOP = """local w = hs.window.orderedWindows()[1]
print(w and w:application():bundleID() or "none")"""
SCENE = ROOT / "tools/measure-scene"


def tmux(*args):
    return subprocess.check_output(["tmux", *args], text=True).strip()


def open_scene():
    """A tmux window of its own, with fixed content: nvim on the scene's code
    (read-only, the cursor on the p of `def parse`), and beside it a listing
    (fixed text) over the run's own progress, live (follow). Returns it and the
    window to go back to."""
    if not os.environ.get("TMUX"):
        raise ValueError("run inside tmux: the run opens its own window there (or pass --no-scene)")
    back = tmux("display", "-p", "#{window_id}")
    hold = lambda name: f"sh -c 'cat {shlex.quote(str(SCENE / name))}; exec tail -f /dev/null'"
    editor = tmux(
        "new-window", "-d", "-P", "-F", "#{pane_id}", "-n", "fx-measure", "-c", str(SCENE),
        "nvim -R -n -i NONE '+call cursor(20, 5)' scene.py",
    )
    window = tmux("display", "-p", "-t", editor, "#{window_id}")
    right = tmux("split-window", "-d", "-h", "-l", "45%", "-P", "-F", "#{pane_id}", "-t", editor, hold("lsd.txt"))
    follow = shlex.join([sys.executable, str(Path(__file__).resolve()), "follow"])
    tmux("split-window", "-d", "-v", "-l", "60%", "-t", right, follow)
    tmux("select-pane", "-t", editor)
    tmux("select-window", "-t", window)
    return window, back


# measure's lines (see say in shader.py), as follow and the FX page sort them
LOG_SAMPLE = re.compile(
    r"^(\d+)\s+(.+?)\s+GPU\s+(\d+) mW\s+CPU\s+\d+ mW\s+GPU busy\s+(\d+)%\s+GPU clock\s+\d+ MHz(.*)$")
LOG_QUIET = re.compile(r"^quiet check, effects off: GPU (\d+) mW(?:; GPU time also used by (.*))?$")
LOG_SETUP = re.compile(r"^on (AC power|battery), (?:the )?(.+?)(?: only)?$")
LOG_STRETCH = re.compile(r"^\d+ s to settle, then ")
LOG_PAUSE = "paused: the step under way is left out"


def progress_view(m, width, height, now):
    """The run's progress (fx-measure.js, as the FX page reads it) as a small
    dashboard for a terminal pane: a title line, its readings as a table (each
    against the round's effects-off reading before it), the step under way,
    and at the foot a bar, where the run is, the time left and when it ends at
    that pace; while paused, why, in place of where it is."""
    def minutes(v):
        v = round(v)
        return f"{v} min" if v < 60 else f"{v // 60}:{v % 60:02d} h"

    def fit(text, room):
        return text if len(text) <= room else text[: max(0, room - 1)] + "…"

    def spread(left, right, room):
        """left and right on one line of room cells; left gives way first."""
        if len(left) + 2 + len(right) > room:
            left = fit(left, max(0, room - 2 - len(right)))
        return left, " " * max(1, room - len(left) - len(right)), right

    bold, dim, green, gold, red, off = (
        "\033[1m", "\033[38;5;245m", "\033[38;2;166;227;161m", "\033[38;2;249;226;175m",
        "\033[38;2;243;139;168m", "\033[0m")
    track = "\033[38;2;69;71;90m"
    running = bool(m.get("running")) and now - (m.get("updated") or 0) < 90
    away = m.get("paused") if running else None
    step, per, total, done = m.get("step"), m.get("per") or 25, m.get("total") or 0, m.get("done") or 0
    into = min(now - (m.get("step_started") or now), per) if step and not away else 0
    # an earlier run's lines stay in the file until the next starts: not shown
    lines = m.get("lines", []) if running else []

    # the title: what runs where, and the one rule while it does
    def setup(found):
        return ["monitors" if "external" in found[2] else "built-in", "AC" if found[1] == "AC power" else "battery"]

    setups = [setup(f) for line in lines if (f := LOG_SETUP.match(line))]
    where = setups[-1] if setups else []
    title = " · ".join(["GPU power", *where]) if running else "GPU power · waiting for the run"
    hint = "keep Ghostty and fx-measure in front" if running else ""
    if len(title) + 2 + len(hint) > width:
        hint = "keep in front" if running and len(title) + 15 <= width else ""
    a, gap, b = spread(title, hint, width)
    head = [f"{bold}{green if running else dim}{a}{off}{gap}{dim}{b}{off}", f"{track}{'─' * width}{off}"]

    # the readings: round, step, GPU, against effects off, busy
    wide = width >= 52
    num = 23 if wide else 9  # the columns right of the step
    name = max(8, width - 4 - num)

    def row(rnd, label, rest, color=""):
        return f"{color}{rnd:>2}  {fit(label, name):<{name}}{rest}{off if color else ''}"

    def rule(label):
        """a run's part on one display, as a labeled rule (with --setup both)"""
        label = fit(label, width - 6)
        return f"{track}── {off}{label}{track} {'─' * max(0, width - 4 - len(label))}{off}"

    # with both displays, each one's readings under a rule naming it
    body, base, shown = [], None, None
    several = len({tuple(w) for w in setups}) > 1
    for line in lines:
        if (found := LOG_SETUP.match(line)) and setup(found) != shown:
            # measure says where it runs at each stretch: a new rule only when that changes
            shown = setup(found)
            if several:
                body.append(rule(" · ".join(shown)))
            base = None
            continue
        if found := LOG_SAMPLE.match(line):
            rnd, label, gpu, busy, note = found[1], found[2], int(found[3]), int(found[4]), found[5].strip()
            if label == "off":
                base = gpu
            delta = "" if label == "off" or base is None else f"{round((gpu - base) / 1000, 2) + 0.0:+.2f} W"  # + 0.0: no -0.00
            rest = f"{gpu:>6} mW" + (f" {delta:>8} {busy:>3}%" if wide else "")
            body.append(row(rnd, label + (" (left out)" if note else ""), rest, dim if note else ""))
        elif found := LOG_QUIET.match(line):
            apps = f", also {found[2]}" if found[2] else ""
            body.append(f"{dim}{fit(f'    quiet check: {found[1]} mW with effects off{apps}', width)}{off}")
        elif LOG_STRETCH.match(line) or line == LOG_PAUSE or LOG_SETUP.match(line):
            # pauses and the stretches after them: the foot says while paused,
            # and the step left out is measured again
            continue
        else:
            body += [f"{dim}{w}{off}" for w in textwrap.wrap(line, width, subsequent_indent="  ")]
    if step and running:
        state = "paused" if away else (f"measuring {int(into):>2}/{per:g} s" if wide else f"{int(into):>2}/{per:g} s")
        body.append(row(m.get("round") or "", step, f"{state:>{num}}", gold if away else green))
    if step and running or any(LOG_SAMPLE.match(l) for l in lines):
        cols = f"{'GPU':>9}" + (f" {'vs off':>8} {'busy':>4}" if wide else "")
        assert len(cols) == num
        head.append(dim + row("", "step", cols) + off)

    # the foot: bar, then where the run is and the time left, on one line
    foot = []
    if running and total:
        # a thin line, as a cell's full block leaves the taller rows' gaps
        share = min(1.0, done / total)
        pct = f" {share * 100:.0f}%"
        filled = round((width - len(pct)) * share)
        foot.append(f"{green}{'━' * filled}{track}{'━' * (width - len(pct) - filled)}{off}{dim}{pct}{off}")
        left = (total - done) * (per + 1.5) - into
        end = time.strftime("%H:%M", time.localtime(now + left))
        rest = f"{minutes(max(1, left / 60))} left" + ("" if away else f" · ends {end}")
        if away:
            where_now = f"‖ paused: {away}"
        else:
            where_now = f"round {m.get('round')}/{m.get('rounds')} · {done + 1}/{total}" if step else "starting"
        a, gap, b = spread(where_now, rest, width)
        foot.append(f"{gold if away else ''}{a}{off}{gap}{b}")
    elif running:
        foot.append(f"{dim}starting{off}")

    room = max(0, height - len(head) - len(foot) - (1 if foot else 0))
    body = body[-room:] if room else []
    return head + body + [""] * (room - len(body)) + ([f"{track}{'─' * width}{off}"] if foot else []) + foot


def follow():
    """The run's progress in a terminal pane (the scene's lower right): redrawn
    when it changes, at most once a second."""
    path = Path.home() / ".config/ghostty/fx-measure.js"
    shown = None
    sys.stdout.write("\033[?25l")
    try:
        while True:
            try:
                m = json.loads(path.read_text().removeprefix("ghosttyFxMeasure(").rstrip().removesuffix(");"))
            except (OSError, ValueError):
                m = {}
            size = shutil.get_terminal_size()
            lines = progress_view(m, max(20, size.columns), max(4, size.lines), time.time())
            text = "\033[H" + "\033[K\n".join(lines) + "\033[K\033[J"
            if text != shown:
                sys.stdout.write(text)
                sys.stdout.flush()
                shown = text
            time.sleep(1)
    finally:
        sys.stdout.write("\033[?25h")


def scene_fingerprint():
    """The scene as a run sees it: its layout (open_scene) and its files."""
    parts = [inspect.getsource(open_scene)]
    parts += [f.name + f.read_text() for f in sorted(SCENE.iterdir()) if f.is_file()]
    return fingerprint("\n".join(parts))[:16]


# measure's exit when the run pauses it (--pause-file)
PAUSED = 75


def seated(scene):
    """None while the run can measure: Ghostty in front, the screen unlocked
    and, with the scene, its tmux window the one shown; else why not. With the
    pointer on another Mac, macOS at times has Universal Control in front here,
    which has no windows: fine while Ghostty's is still the topmost."""
    def out(*command):
        return subprocess.run(command, capture_output=True, text=True, timeout=4).stdout.strip()

    session = out("/usr/sbin/ioreg", "-n", "Root", "-d1")
    if re.search(r'CGSSessionScreenIsLocked"\s*=\s*(?:Yes|true)', session):
        return "the screen is locked"
    if subprocess.run(["/usr/bin/pgrep", "-x", "ScreenSaverEngine"], capture_output=True).returncode == 0:
        return "the screen saver runs"
    front = out("/usr/bin/lsappinfo", "front")
    # macOS 27 prints the whole record (bundleID="…", the name first in quotes);
    # before, only the key: "CFBundleIdentifier"="…", "LSDisplayName"="…"
    bundle = re.search(
        r'(?:"CFBundleIdentifier"|bundleID)="([^"]*)"',
        out("/usr/bin/lsappinfo", "info", "-only", "bundleid", front),
    )
    if bundle and bundle[1] == "com.apple.universalcontrol":
        try:
            if hammerspoon(HS_TOP).splitlines()[-1:] != ["com.mitchellh.ghostty"]:
                return "the pointer is on another Mac and Ghostty not the topmost window here"
        except ValueError as err:
            return str(err)
    elif not bundle or bundle[1] != "com.mitchellh.ghostty":
        name = out("/usr/bin/lsappinfo", "info", "-only", "name", front)
        app = re.search(r'^"([^"]+)" ASN:|="([^"]*)"', name)
        return f"{(app[1] or app[2]) if app else 'another app'} is in front"
    if scene:
        shown = out("tmux", "display", "-p", "-t", scene[0], "#{window_active} #{session_attached}")
        if shown.split()[:1] != ["1"] or shown.split()[1:] == ["0"]:
            name = out("tmux", "display", "-p", "#{window_name}")
            return f"tmux shows {name or 'another window'}, not fx-measure"
    return None


def mark_progress(**changes):
    """The run's state for the FX page (fx-measure.js, which measure writes
    while it samples): paused, and why, or ended."""
    progress = Path.home() / ".config/ghostty/fx-measure.js"
    try:
        data = json.loads(progress.read_text().removeprefix("ghosttyFxMeasure(").rstrip().removesuffix(");"))
    except (OSError, ValueError):
        data = dict(lines=[], done=0, total=0)
    data.update(changes, updated=time.time())
    progress.parent.mkdir(parents=True, exist_ok=True)
    tmp = progress.with_name(progress.name + ".tmp")
    tmp.write_text(f"ghosttyFxMeasure({json.dumps(data)});\n")
    tmp.replace(progress)


def wait_seated(scene, pause):
    """Hold the run while it cannot measure, and say so, in the terminal and on
    the FX page; back once it can again for two seconds in a row."""
    shown, good = None, 0
    while good < 2:
        reason = seated(scene)
        if reason is None:
            good += 1
        else:
            good = 0
            pause.touch()
            if reason != shown:
                print(f"\r\033[KPaused: {reason}. It continues once fx-measure is back in front.", flush=True)
                shown = reason
            mark_progress(running=True, paused=reason, step=None)
        time.sleep(1)
    if shown:
        print("Continuing.", flush=True)
        mark_progress(running=True, paused=None)


def client_grid():
    """The terminal's size in cells, as tmux sees the window the run is in."""
    return tmux("display", "-p", "#{client_width}x#{client_height}")


def restore_windows(layout):
    """Ghostty's windows back to their saved frames, checked: macOS limits a
    window on its way to another display to the size of the one it leaves, so a
    frame may need setting again once it is there. Whether all are back."""
    def frames(text):
        return {f[0]: [float(v) for v in f[1:]] for f in map(str.split, text.splitlines()) if len(f) == 5}

    want = frames(layout)
    for _ in range(6):
        try:
            hammerspoon(HS_RESTORE % layout)
            time.sleep(0.5)
            now = frames(hammerspoon(HS_SAVE))
        except ValueError as err:
            print(err, file=sys.stderr)
            continue
        if all(abs(a - b) <= 2 for w in want.keys() & now.keys() for a, b in zip(want[w], now[w])):
            # a window on another screen gets that screen's font size a moment
            # later (ghostty_fx.lua); tmux then takes the new grid
            time.sleep(1.5)
            return True
    print("Ghostty's windows are not back at their size from before the run.", flush=True)
    return False


def normal_font(cleanup):
    """Effects off while the run fits the windows and notes the scene's grid,
    if the preset in use brings a font of its own; back at the end. The scene
    is laid out in the normal font: ghostty-fx gives each preset measured its
    own, in every window, and takes it away again."""
    conf = Path.home() / ".config/ghostty/fx.conf"
    text = conf.read_text() if conf.is_file() else ""
    preset = shader().selection(text)
    if not preset or not shader().switcher()["font_lines"](text):
        return
    switch = [str(ROOT / "bin/ghostty-fx")]
    subprocess.run([*switch, "off"], check=True, capture_output=True)
    time.sleep(1)  # tmux takes the new grid

    def back():
        subprocess.run([*switch, preset], capture_output=True)
        time.sleep(1)

    cleanup.callback(back)


def restore_font(saved):
    """The run set each display's font size (HS_FIT): step it back until the
    terminal has the width in cells it had before."""
    want = int(saved.split("x")[0])
    last = None
    for _ in range(24):
        cols = int(client_grid().split("x")[0])
        if cols == want:
            return
        step = "-" if cols < want else "="
        if last and step != last:
            break  # between two sizes: the frame differs a little
        hammerspoon(HS_ZOOM % step)
        last = step
        time.sleep(0.4)
    print(f"Font size: the terminal is {client_grid()} cells, it was {saved} before the run.", flush=True)


def close_scene(window, back):
    for args in (("select-window", "-t", back), ("kill-window", "-t", window)):
        subprocess.run(["tmux", *args], capture_output=True)


def hammerspoon(script):
    hs = next((p for p in ("/opt/homebrew/bin/hs", "/usr/local/bin/hs") if Path(p).exists()), "hs")
    try:
        # without a stdin: hs waits for an open one to end
        out = subprocess.run(
            [hs, "-c", script], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=20
        )
    except subprocess.TimeoutExpired:
        raise ValueError("Hammerspoon did not answer within 20 s") from None
    if out.returncode or "error" in out.stderr.lower() or "assert" in out.stdout.lower():
        raise ValueError(f"Hammerspoon: {(out.stderr or out.stdout).strip()}")
    return out.stdout.strip()


def resolve_setup(setup, screens):
    """auto: every kind of display there is: both with the built-in display and
    a monitor, else the one kind (the two monitors as dual-external)."""
    if setup != "auto":
        return setup
    external = sum(not s["builtin"] for s in screens)
    panel = any(s["builtin"] for s in screens)
    if panel and external:
        return "both"
    if external:
        return "dual-external" if external == 2 else "external"
    return "builtin"


def phases_for(setup, screens):
    """The displays to measure on, in order: (display, setup name for the run's folder)."""
    if setup != "both":
        return [(validate_display(setup, screens), setup)]
    external = sum(not s["builtin"] for s in screens)
    panel = any(s["builtin"] for s in screens)
    if not panel or not external:
        raise ValueError(
            f"both: needs the built-in display (lid open) and an external one; detected {screens}"
        )
    return [("external", "dual-external" if external == 2 else "external"), ("builtin", "builtin")]


def sweep_plan(cases, count):
    """Per round, the pairs in order, reversed on alternate rounds."""
    forward = [f"{p}/{m}" for p, m in cases]
    return [list(reversed(forward)) if n % 2 else list(forward) for n in range(count)]


def segment_results(state, display, arms, shaders):
    """What the segments of a display measured: {(round, case): dict(off, old, new)},
    a pair counting only when all its arms and an effects-off reading before them
    came in the same segment, and its shaders (per case, both sides' hashes) are
    still what they were: a preset edited since a stop is measured again."""
    done = {}
    for meta_path in sorted(state.glob(f"{display}-*.json")):
        meta = json.loads(meta_path.read_text())
        steps = meta["steps"]
        part = meta_path.with_suffix(".jsonl")
        entries = []
        if part.exists():
            for line in part.read_text().splitlines():
                try:
                    entries.append(json.loads(line))
                except json.JSONDecodeError:
                    break  # a line cut off by an interruption
        ref, got = None, {}
        for step, entry in zip(steps, entries):
            if step == "off":
                ref = entry["sample"]
                continue
            n, case, arm = step
            if entry["sample"] is None or ref is None:
                continue
            if meta["shaders"].get(case) != shaders[case]:
                continue
            got.setdefault((n, case), dict(off=ref))[arm] = entry["sample"]
        for key, value in got.items():
            if all(a in value for a in arms[key[1]]):
                value.setdefault("old", value["new"])
                done[key] = value
    return done


def gpu_of(sample, what):
    """A sample's GPU power, which must be a reading: finite and not negative."""
    gpu = sample.get("gpu") if isinstance(sample, dict) else None
    if type(gpu) not in (int, float) or not math.isfinite(gpu) or gpu < 0:
        raise ValueError(f"{what}: invalid GPU sample {gpu!r}")
    return gpu


def rows_for(cases, done, count):
    """Per case, its rounds paired: each arm against the effects-off reading
    before it, and the medians of those differences (not a difference of
    medians)."""
    rows = []
    for preset, mode in cases:
        key = f"{preset}/{mode}"
        rounds = []
        for n in range(count):
            arms = done[(n, key)]
            ref, old, new = (gpu_of(arms[a], f"{key} round {n + 1} {a}") for a in ("off", "old", "new"))
            rounds.append(
                dict(
                    samples=dict(off=arms["off"], old=arms["old"], new=arms["new"]),
                    off_mw=ref,
                    old_mw=old,
                    new_mw=new,
                    old_w=(old - ref) / 1000,
                    new_w=(new - ref) / 1000,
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


def run(args, cases, wanted=None):
    """wanted: per display, the cases to measure there (default: all of them)."""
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
    if args.scene and not os.environ.get("TMUX"):
        raise ValueError("run inside tmux: the run opens its own window there (or pass --no-scene)")
    for preset in dict.fromkeys(p.partition(":")[0] for p, _ in cases):
        font = shader().preset_font(preset)
        if font and not shader().switcher()["has_font"](font):
            raise ValueError(f"{preset} is measured in its font {font['family']}, which is not installed ({font['cask'] or font['file']})")
    before = display_inventory()
    phases = phases_for(args.setup, before)
    baseline, head, prefix = (
        released() if args.baseline == BASELINE else git("rev-parse", args.baseline),
        git("rev-parse", "HEAD"),
        git("rev-parse", "--show-prefix"),
    )

    @cache
    def old(path):
        try:
            return subprocess.check_output(
                ["git", "show", f"{baseline}:{prefix}{path}"],
                cwd=ROOT, text=True, stderr=subprocess.DEVNULL,
            )
        except subprocess.CalledProcessError:
            raise NotInBaseline(f"{path} is not in {args.baseline}")

    @cache
    def new(path):
        return (ROOT / path).read_text()

    reference = "shaders/manga_frozen.glsl"
    ref_hash = fingerprint(new(reference))
    sources = dict(old=old, new=new)
    root = args.output_dir.expanduser().resolve()
    with ExitStack() as cleanup:
        names, chains = stage_cases(FX, cleanup, cases, sources)
        # a pair whose two sides run the same shaders is measured once, as is a
        # preset the baseline lacks
        sha = lambda key: [c["configured_sha256"] for c in chains.get(key) or []]
        arms = {
            f"{p}/{m}": ("new",) if sha(f"{p}/{m}/old") in ([], sha(f"{p}/{m}/new")) else ("old", "new")
            for p, m in cases
        }
        want = {
            display: [f"{p}/{m}" for p, m in (wanted or {}).get(display, cases)]
            for display, _ in phases
        }
        plan = sweep_plan(cases, args.rounds)
        # A stopped run resumes where the same command meets the same conditions:
        # machine, displays, cases and the timing. Each segment keeps the shaders
        # it ran, on both sides: a preset edited since is measured again, the
        # others still count.
        shaders = {f"{p}/{m}": [sha(f"{p}/{m}/old"), sha(f"{p}/{m}/new")] for p, m in cases}
        conditions = dict(
            machine=shader().chip(),
            setup=args.setup,
            displays=before,
            # AC and battery readings never mix in one comparison
            source=shader().power_source(),
            rounds=args.rounds,
            seconds=args.seconds,
            settle=args.settle,
            reference=ref_hash,
            # the scene: a run never resumes onto another layout or content
            scene=scene_fingerprint() if args.scene else None,
            cases=cases,
            wanted=want,
        )
        key = fingerprint(json.dumps(conditions, sort_keys=True))[:16]
        state = root / ".resume" / key
        state.mkdir(parents=True, exist_ok=True)
        (state / "conditions.json").write_text(json.dumps(conditions, indent=1) + "\n")
        remaining = {
            display: [
                (n, case)
                for n, sweep in enumerate(plan)
                for case in sweep
                if case in want[display]
                and (n, case) not in segment_results(state, display, arms, shaders)
            ]
            for display, _ in phases
        }
        total = sum(len(want[d]) * args.rounds for d, _ in phases)
        left = sum(map(len, remaining.values()))
        if left < total:
            print(f"Resuming: {total - left} of {total} pairs measured before; {left} to go.", flush=True)
        layout_path = state / "layout.txt"
        if not layout_path.exists():
            layout_path.write_text(hammerspoon(HS_SAVE) + "\n")
        layout = layout_path.read_text().strip()
        moved, astray = [], []

        def put_back():
            if moved:
                astray[:] = [] if restore_windows(layout) else [True]
                moved.clear()

        if args.scene and any(remaining.values()):
            # the font size before HS_FIT, kept from the first start of a resumed run
            grid_path = state / "font-grid.txt"
            if not grid_path.exists():
                grid_path.write_text(client_grid() + "\n")
            grid_before = grid_path.read_text().strip()
            # by the grid's width, so only in a window as wide as before
            cleanup.callback(lambda: astray or restore_font(grid_before))
            normal_font(cleanup)

        cleanup.callback(put_back)
        scene = None
        if args.scene and any(remaining.values()):
            scene = open_scene()
            cleanup.callback(close_scene, *scene)
            time.sleep(2)  # nvim starting
        grids = {}
        first = True
        # while it exists, measure stops (see seated): kept beside the run's state
        pause = state / "pause"
        pause.unlink(missing_ok=True)
        run_id = state.name + "-" + str(os.getpid())
        cleanup.callback(mark_progress, running=False, paused=None, step=None)

        def steps_for(todo):
            steps, last = [], None
            for n, case in todo:
                if n != last:
                    steps.append("off")
                    last = n
                # the sides swap on alternate rounds, as the sweep reverses
                steps.extend([n, case, arm] for arm in (arms[case][::-1] if n % 2 else arms[case]))
            return steps

        steps_done = 0
        # a fresh start for the FX page: an earlier run's lines and time left
        # would otherwise show until the first sample (while it waits, paused)
        mark_progress(running=True, run=run_id, paused=None, step=None, lines=[], round=0, done=0,
                      total=sum(len(steps_for(remaining[d])) for d, _ in phases),
                      per=args.settle + args.seconds, started=time.time())
        for index, (display, _) in enumerate(phases):
            todo = remaining[display]
            if not todo:
                continue
            # onto the panel, the monitors left attached (as in a both run)
            if display == "builtin" and any(not s["builtin"] for s in before):
                hammerspoon(HS_TO_BUILTIN)
                moved.append(True)
                time.sleep(3)
            elif moved:
                put_back()
                time.sleep(3)
            if scene:
                if not moved:
                    moved.append(True)  # maximized: its frame goes back afterwards
                # the grid only as shown: tmux resizes a window in the
                # background (aggressive-resize) only once it is in front again
                while True:
                    wait_seated(scene, pause)
                    hammerspoon(HS_FIT)
                    time.sleep(3)
                    if seated(scene) is None:
                        break
                grids[display] = tmux("display", "-p", "-t", scene[0], "#{window_width}x#{window_height}")
                before_grid = [
                    json.loads(m.read_text()).get("grid") for m in state.glob(f"{display}-*.json")
                ]
                if any(g and g != grids[display] for g in before_grid):
                    raise ValueError(
                        f"the scene is {grids[display]} cells on the {display} display, "
                        f"the stopped run's was {before_grid[0]}: font size or window changed"
                    )
                print(f"Scene on the {display} display: {grids[display]} cells.", flush=True)
            # stretches, until every pair is in: a pause (Ghostty or the scene's
            # window not in front) ends one, and the next measures what is left
            # after an effects-off reading of its own
            while True:
                todo = [k for k in remaining[display] if k not in segment_results(state, display, arms, shaders)]
                if not todo:
                    break
                wait_seated(scene, pause)
                pause.unlink(missing_ok=True)
                if scene and grids.get(display):
                    # windows may have moved meanwhile: the scene as it was
                    hammerspoon(HS_FIT)
                    time.sleep(1)
                    now = tmux("display", "-p", "-t", scene[0], "#{window_width}x#{window_height}")
                    if now != grids[display]:
                        raise ValueError(f"the scene is {now} cells now, {grids[display]} before: font size changed")
                steps = steps_for(todo)
                later = sum(len(steps_for(remaining[d])) for d, _ in phases[index + 1:])
                number = len(list(state.glob(f"{display}-*.json")))
                meta = state / f"{display}-{number:03d}.json"
                meta.write_text(json.dumps(dict(steps=steps, grid=grids.get(display), shaders=shaders)) + "\n")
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
                    "--display",
                    display,
                    "--pause-file",
                    str(pause),
                    "--in-run",
                    run_id,
                    "--progress",
                    f"{steps_done},{steps_done + len(steps) + later}",
                    "--partial",
                    str(meta.with_suffix(".jsonl")),
                    *([] if first else ["--no-quiet-check"]),
                    *(
                        "off" if step == "off" else names[f"{step[1]}/{step[2]}"]
                        for step in steps
                    ),
                ]
                first = False
                print(
                    f"Sampling on the {'built-in' if display == 'builtin' else 'external'} display: "
                    f"{len(todo)} pairs. Switching away from Ghostty or the fx-measure window pauses, "
                    "coming back continues; Ctrl-C stops, and the same command resumes.",
                    flush=True,
                )
                with subprocess.Popen(command) as proc:
                    interrupted = False
                    while True:
                        try:
                            code = proc.wait(timeout=1)
                            break
                        except subprocess.TimeoutExpired:
                            # away from the scene: measure drops the step under way
                            try:
                                away = seated(scene)
                            except subprocess.TimeoutExpired:
                                continue  # macOS slow to answer: ask again next time
                            if not pause.exists() and away is not None:
                                pause.touch()
                        except KeyboardInterrupt:
                            interrupted = True
                entries = meta.with_suffix(".jsonl")
                steps_done += len(entries.read_text().splitlines()) if entries.exists() else 0
                if interrupted or code == 130:
                    put_back()
                    print("Stopped; run the same command again to resume.", flush=True)
                    raise SystemExit(130)
                if code not in (0, PAUSED):
                    raise ValueError(f"measurement did not complete (exit {code}); the same command resumes")
                if display_inventory() != before or fingerprint((ROOT / reference).read_text()) != ref_hash:
                    raise ValueError("display topology or effects-off reference changed; discarding run")
                if shader().power_source() != conditions["source"]:
                    raise ValueError("the Mac changed between AC and battery; plug it back as it was, "
                                     "and the same command resumes")
                if code == 0 and [k for k in todo if k not in segment_results(state, display, arms, shaders)] == todo:
                    raise ValueError("a stretch measured no pair; the same command resumes")
        put_back()
        raw_source = shader().power_source()

    for display, setup in phases:
        done = segment_results(state, display, arms, shaders)
        mine = [c for c in cases if f"{c[0]}/{c[1]}" in want[display]]
        if not mine:
            continue
        rows = rows_for(mine, done, args.rounds)
        record = dict(
            schema_version=1,
            setup=setup,
            display=display,
            displays=before,
            machine=conditions["machine"],
            source=raw_source,
            date=datetime.now().date().isoformat(),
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
            order=[
                ["off", *(f"{c}/{a}" for c in sweep if c in want[display] for a in (arms[c][::-1] if n % 2 else arms[c]))]
                for n, sweep in enumerate(plan)
            ],
            single_arm=sorted(k for k, v in arms.items() if v == ("new",) and k in want[display]),
            # the measuring scene's tmux grid on this display, cells (None without it)
            scene=next(
                (json.loads(m.read_text()).get("grid") for m in state.glob(f"{display}-*.json")),
                None,
            ),
            cases=rows,
        )
        output = root / setup
        output.mkdir(parents=True, exist_ok=True)
        timestamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        dest = Path(tempfile.mkdtemp(dir=output, prefix=timestamp + "-")) / "comparison.json"
        publish(dest, json.dumps(record, indent=2, allow_nan=False) + "\n")
        report = dest.with_suffix(".html")
        publish(report, comparison_html(record))
        print(f"Open this run: {shlex.join(['open', str(report)])}")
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
    for f in state.iterdir():
        f.unlink()
    state.rmdir()


def cycles(sample):
    """The GPU's work in a reading, in millions of cycles a second: the share of
    time it was busy times its clock. Power follows how each Mac's governor
    clocks for a load; cycles compare the load itself."""
    active, clock = sample.get("active"), sample.get("clock")
    if isinstance(active, (int, float)) and isinstance(clock, (int, float)):
        return round(active / 100 * clock, 1)
    return None


def profile(source, dest, keep=None):
    """Write profile_record(source) to dest; with keep, only those presets
    (and effects off)."""
    record = profile_record(source) | dict(battery_wh=shader().battery_wh())
    if keep:
        keep = set(keep)
        for field in ("rounds", "median", "extra", "chains", "codes", "baseline"):
            record[field] = {s: v for s, v in record[field].items() if s == "off" or s.split(":")[0] in keep}
    dest.write_text(json.dumps(record, indent=1, allow_nan=False) + "\n")
    print(f"{dest}: {record['display']}, {record['source']}, {len(record['extra'])} presets and off")


def profile_record(source):
    """A run's new arms and their effects-off readings, as a measure --power --json
    profile that shader.py page and headers read beside the full runs.

    Each preset's extra GPU power, busy share and cycles are the median over its
    rounds of new minus the effects-off reading before it: a resumed run took
    effects off again after each stop, so cases may have different ones. The
    chains record which shaders were measured, to tell a changed preset."""
    record = json.loads(source.read_text())
    if record.get("schema_version") != 1 or not record.get("cases"):
        raise ValueError(f"{source}: not a compare-power comparison")
    fields = ("gpu", "cpu", "mac", "active", "clock", "cycles")

    def full(sample):
        return {k: sample.get(k) for k in fields[:-1]} | dict(cycles=cycles(sample))

    rounds, extra, chains, codes, offs, baseline = {}, {}, {}, {}, [], {}
    for case in record["cases"]:
        this = (case["preset"], case["mode"])
        if case["preset"] == "icy" or not is_kept(this):
            continue  # the cursor effects-off runs, not a preset of its own; an experiment
        spec = spec_of(this)
        pairs = []
        for r in case["rounds"]:
            # older comparisons kept only GPU power
            samples = r.get("samples") or dict(
                off=dict(gpu=r["off_mw"]), new=dict(gpu=r["new_mw"])
            )
            pairs.append((full(samples["off"]), full(samples["new"]), full(samples.get("old") or samples["new"])))
        for off, _, _ in pairs:
            if off not in offs:
                offs.append(off)
        rounds[spec] = [new for _, new, _ in pairs]

        def costs(arm):
            def delta(key):
                values = [
                    ran[key] - off[key]
                    for off, ran in ((p[0], p[arm]) for p in pairs)
                    if isinstance(ran[key], (int, float)) and isinstance(off[key], (int, float))
                ]
                return round(median(values), 1) if values else None

            out = {k: delta(k) for k in ("gpu", "active", "cycles")}
            # how far the rounds spread: one at or below effects off is noise
            gpu = [p[arm]["gpu"] - p[0]["gpu"] for p in pairs]
            out["gpu_range"] = [round(min(gpu), 1), round(max(gpu), 1)]
            return out

        extra[spec] = costs(1)
        key = f"{case['preset']}/{case['mode']}"
        measured = record.get("chains", {}).get(f"{key}/new")
        if measured:
            chains[spec] = [c["configured_sha256"] for c in measured]
            # comments aside: a header rewrite after the run leaves it measured,
            # also where the run measured changes not committed
            codes[spec] = [c.get("code_sha256") for c in measured]
        # where the baseline ran other shaders (an edited preset), its own arm,
        # from the same rounds: what the edit changes
        old = record.get("chains", {}).get(f"{key}/old")
        if old and measured and [c["configured_sha256"] for c in old] != chains[spec]:
            baseline[spec] = costs(2) | dict(chains=[c["configured_sha256"] for c in old])
    rounds["off"] = offs

    def middle(samples, key):
        values = [s[key] for s in samples if isinstance(s[key], (int, float))]
        return median(values) if values else None

    return dict(
                date=record["date"],
                machine=record["machine"],
                battery_wh=None,  # profile() reads the battery as it is now
                source=record["source"],
                display=record["display"],
                # new arms of a paired comparison; only GPU power if it predates samples
                paired=dict(run=str(source), baseline=record["baseline_revision"]),
                scene=record.get("scene"),
                # the commit the measured shaders are from, unless the chains differ
                revision=record.get("new_head"),
                rounds=rounds,
                median={
                    spec: {k: middle(samples, k) for k in fields}
                    for spec, samples in rounds.items()
                },
                # per preset, paired: new minus its own effects off, median of the rounds
                extra=extra,
                chains=chains,
                codes=codes,
                # per edited preset: the baseline's arm, as extra, with its chains
                baseline=baseline,
    )


def spec_case(spec):
    """A profile's spec as a case (spec_of): matrix:ACCENTS=false is matrix/plain."""
    preset = spec.split(":")[0]
    if spec.endswith(":ACCENTS=false"):
        return preset, "plain"
    return spec, "accents" if shader().has_accents(preset) else "single"


def chain_hashes(read, case):
    """The configured stage hashes of a case's chain, as a revision has them, or
    None where that revision lacks one of its files."""
    try:
        _, chain = compile_chain(read, *case, lambda text: "cursor/measured.glsl")
    except (ValueError, OSError, subprocess.CalledProcessError):
        return None
    return dict(
        configured=[c["configured_sha256"] for c in chain],
        code=[c["code_sha256"] for c in chain],
    )


def at_revision(revision):
    prefix = git("rev-parse", "--show-prefix")

    @cache
    def read(path):
        try:
            return subprocess.check_output(
                ["git", "show", f"{revision}:{prefix}{path}"],
                cwd=ROOT, text=True, stderr=subprocess.DEVNULL,
            )
        except subprocess.CalledProcessError:
            raise ValueError(f"{path} is not in {revision}")

    return read


def newest(run):
    """How runs order, newest first when reversed: by day; within it, paired
    profiles by their run's start (in its folder's name), so a run of the edited
    presets leads the full one before it; then the largest."""
    stamp = re.search(r"\d{8}T\d{6}Z", (run.get("paired") or {}).get("run", ""))
    return run["date"][:10], stamp[0] if stamp else "", len(run["median"])


def measured(machine):
    """Per display, per case: the newest profile of this machine that has it and
    the hashes of the shaders it measured. Profiles from before chains were kept
    give the paired run's baseline, else the last commit of their day: an
    estimate, marked so."""
    here = ROOT / "tools"
    runs = [json.loads(p.read_text()) | dict(path=p) for p in here.glob("power*.json")]
    runs = [r for r in runs if r["machine"] == machine]
    runs.sort(key=newest, reverse=True)
    found, lead = {}, {}
    for run in runs:
        # as shader.py's machine_runs fills a display's newest run: from runs on
        # the same power source only
        if lead.setdefault(run["display"], run["source"]) != run["source"]:
            continue
        # the revision whose shaders the run measured: recorded, or its baseline,
        # or the last commit of its day
        revision = (
            run.get("revision")
            or (run.get("paired") or {}).get("baseline")
            or git("rev-list", "-1", f"--before={run['date'][:10]} 23:59:59", "HEAD")
        )
        read = at_revision(revision)
        for spec in run["median"]:
            if spec.split(":")[0] not in shader().available():
                continue  # off, blank, or a preset no longer there
            case = spec_case(spec)
            if case in found.setdefault(run["display"], {}):
                continue
            recorded = run.get("chains", {}).get(spec)
            there = chain_hashes(read, case)
            if recorded is None:
                hashes = there
            elif there and there["configured"] == recorded:
                hashes = there
            else:  # measured from changes not committed: as recorded
                code = (run.get("codes") or {}).get(spec)
                hashes = dict(configured=recorded, code=code if code and None not in code else None)
            found[run["display"]][case] = dict(
                profile=run["path"].name,
                date=run["date"][:10],
                # when its paired run started, to tell later runs (trials) from it
                stamp=newest(run)[1],
                hashes=hashes,
                exact=recorded is not None,
            )
    return found


# Release candidates: presets on this branch, stacked on main below the other
# candidates, whose code differs from what is pushed (new or edited there).
RC_BRANCH = "fx-rc"


@cache
def candidates():
    """The presets that are release candidates: on RC_BRANCH, as code not yet
    released (released()); none without that branch."""
    try:
        rc = git("rev-parse", "--verify", "-q", f"refs/heads/{RC_BRANCH}")
    except subprocess.CalledProcessError:
        return frozenset()
    then, there = at_revision(released()), at_revision(rc)
    found = set()
    for preset in shader().available():
        full = next(iter(offered(preset).values()))
        on_rc = chain_hashes(there, full)
        if on_rc is None:
            continue
        pushed = chain_hashes(then, full)
        if pushed is None or pushed["code"] != on_rc["code"]:
            found.add(preset)
    return frozenset(found)


def trials(machine, presets=None):
    """Per display, per case of the release candidates (or presets): the newest
    paired run in tools/paired-runs that measured it after its base (the newest
    profile with it, see measured), not kept as a profile yet. Each with the
    figures as a profile would give them (gpu, active, cycles: over effects off),
    the run, its date, and stale: the code has changed since it ran."""
    presets = candidates() if presets is None else set(presets)
    if not presets:
        return {}
    base, tree = measured(machine), (lambda path: (ROOT / path).read_text())
    runs = sorted((ROOT / "tools/paired-runs").glob("*/*/comparison.json"),
                  key=lambda p: p.parent.name, reverse=True)
    # what the preset offers now: an old run of a preset that has lost (or
    # gained) marked text is no trial of it
    now_offered = {case for p in presets for case in offered(p).values()}
    out, seen, records = {}, set(), {}
    for path in runs:
        try:
            record = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if record.get("machine") != machine or record.get("schema_version") != 1:
            continue
        display, stamp = record["display"], path.parent.name[:16]
        for case in record.get("cases", []):
            key = (case["preset"], case["mode"])
            if key not in now_offered or (display, key) in seen:
                continue
            seen.add((display, key))  # the newest run only, kept or not
            had = base.get(display, {}).get(key)
            if had and (record["date"][:10], stamp) <= (had["date"], had.get("stamp", "")):
                continue  # that run, or one before it: the base already
            spec = spec_of(key)
            prof = records.get(path) or records.setdefault(path, profile_record(path))
            e = prof["extra"].get(spec)
            if not e:
                continue
            off = prof["median"]["off"].get("active")
            code = prof["codes"].get(spec)
            now = chain_hashes(tree, key)
            out.setdefault(display, {})[key] = dict(
                gpu=e["gpu"], cycles=e.get("cycles"), gpu_range=e.get("gpu_range"),
                active=None if None in (off, e.get("active")) else round(off + e["active"]),
                run=str(path.relative_to(ROOT)), date=record["date"][:10],
                stale=not (now and code and now["code"] == code),
            )
    return out


def preset_kind(preset):
    """candidate (a release candidate, see candidates()), existing, modified
    (changed since pushed, committed or not) or new (not pushed yet), against
    the released revision (released())."""
    if preset in candidates():
        return "candidate"
    head, tree = at_revision(released()), (lambda path: (ROOT / path).read_text())
    full = next(iter(offered(preset).values()))
    then = chain_hashes(head, full)
    if then is None:
        return "new"
    # comments don't count: a header rewrite leaves a preset as it was
    now = chain_hashes(tree, full)
    return "existing" if now and then["code"] == now["code"] else "modified"


def steps(cases):
    """How many readings a round takes for cases (preset, mode) on one display:
    two where the pushed shaders differ from the ones there now (the edit and
    what it changes), else one, as run pairs them."""
    then, tree = at_revision(released()), (lambda path: (ROOT / path).read_text())
    count = 0
    for case in cases:
        old = chain_hashes(then, case)
        count += 2 if old and old["configured"] != (chain_hashes(tree, case) or {}).get("configured") else 1
    return count


def run_minutes(steps, displays, rounds=3, seconds=20, settle=5):
    """How long a run takes at most: each round takes every step (a reading),
    and effects off once per display (the defaults are run's)."""
    return rounds * (steps + displays) * (seconds + settle) / 60


def gaps(machine, displays=("external", "builtin"), read=None):
    """Per display, each case's state against this machine's profiles: measured
    (the shaders measured are the ones there now, or in read's revision),
    changed, maybe changed (no record of what was measured, and the estimate
    differs) or missing."""
    tree = read or (lambda path: (ROOT / path).read_text())
    found = measured(machine)
    table = {}
    for display in displays:
        rows = table[display] = {}
        for case in cases_for(None):
            if case[0] == "icy":
                continue
            seen = found.get(display, {}).get(case)
            now = chain_hashes(tree, case)
            if seen is None:
                state = "missing"
            elif seen["hashes"] and now and (
                seen["hashes"]["configured"] == now["configured"]
                or seen["hashes"]["code"] == now["code"]
            ):
                state = "measured"
            else:
                state = "changed" if seen["exact"] else "maybe changed"
            rows[case] = dict(state=state, **(seen or {}))
    return table


def print_trials(machine, presets=None):
    """The release candidates' trials beside their base profiles, in W over effects off."""
    tried, base = trials(machine, presets), measured(machine)
    if not tried:
        print(f"{machine}: no trials" + ("" if candidates() or presets else f" (no release candidates: nothing on {RC_BRANCH} that is not pushed)"))
        return
    for display, cases in tried.items():
        for (preset, mode), t in sorted(cases.items()):
            spec = spec_of((preset, mode))
            had = base.get(display, {}).get((preset, mode))
            was = None
            if had:
                was = (json.loads((ROOT / "tools" / had["profile"]).read_text()).get("extra", {}).get(spec) or {}).get("gpu")
            delta = "" if was is None else f"  {'▲ +' if t['gpu'] > was else '▼ −'}{abs(t['gpu'] - was) / 1000:.2f} W ({(t['gpu'] - was) / was * 100:+.0f}%)" if was else ""
            print(f"{display:9} {preset + '/' + mode:24} trial {t['gpu'] / 1000:5.2f} W"
                  + (f"  base {was / 1000:5.2f} W ({had['date']})" if was is not None else "  no base") + delta
                  + ("  STALE: code changed since" if t["stale"] else "") + f"  [{t['run']}]")


BASE_REF = "refs/fx-base/{}"


def measured_commit(path, presets):
    """A commit holding the code a paired run measured of presets: the commit
    it ran on where that is what it measured, else a snapshot of the tree as it
    is now where that is (a run of changes not committed); None otherwise."""
    record = json.loads(path.read_text())
    keys = [k for k in record.get("chains", {}) if k.endswith("/new") and k.split("/")[0].split(":")[0] in presets]

    def matches(read):
        for key in keys:
            preset, mode, _ = key.split("/")
            there = chain_hashes(read, (preset, mode))
            if not there or there["configured"] != [c["configured_sha256"] for c in record["chains"][key]]:
                return False
        return bool(keys)

    head = record.get("new_head")
    if head and matches(at_revision(head)):
        return head
    if matches(lambda rel: (ROOT / rel).read_text()):
        env = {**os.environ, "GIT_INDEX_FILE": tempfile.mktemp()}
        subprocess.run(["git", "read-tree", "HEAD"], cwd=ROOT, env=env, check=True)
        subprocess.run(["git", "add", "-A", "shaders/fx"], cwd=ROOT, env=env, check=True)
        tree = subprocess.check_output(["git", "write-tree"], cwd=ROOT, env=env, text=True).strip()
        return subprocess.check_output(["git", "commit-tree", tree, "-p", "HEAD", "-m", "fx-base: shaders as measured"],
                                       cwd=ROOT, text=True).strip()
    return None


def keep(machine, presets, name):
    """Profile the presets' newest trials, per display, as
    tools/power-<display>-<date>-<chip>-<name>.json (only those presets):
    they become the base the next trials compare against."""
    tried = trials(machine, presets)
    chip = machine.split()[0].lower()
    if not tried:
        raise ValueError(f"no trials of {', '.join(presets)} to keep")
    # every profile to write, checked before any is: a file that holds
    # another run is someone's kept figures, never replaced
    plan = []
    for display, cases in tried.items():
        for run in sorted({t["run"] for t in cases.values()}):
            date = json.loads((ROOT / run).read_text())["date"][:10]
            dest = ROOT / "tools" / f"power-{display}-{date}-{chip}-{name}.json"
            ran = {p.split(":")[0] for (p, _), t in cases.items() if t["run"] == run}
            plan.append((display, cases, run, dest, ran))
    dests = [d for *_, d, _ in plan]
    taken = sorted({str(d.relative_to(ROOT)) for d in dests if dests.count(d) > 1} | {
        str(d.relative_to(ROOT)) for _, _, run, d, _ in plan
        if d.exists() and (ROOT / json.loads(d.read_text()).get("paired", {}).get("run", "")).resolve() != (ROOT / run).resolve()
    })
    if taken:
        raise ValueError(f"would replace the kept figures of another run in {', '.join(taken)}; "
                         "keep under another --name")
    for display, cases, run, dest, ran in plan:
        stale = [f"{p}/{m}" for (p, m), t in cases.items() if t["stale"] and p.split(":")[0] in ran]
        if stale:
            print(f"{display}: keeping figures of code changed since: {', '.join(stale)}")
        profile(ROOT / run, dest, keep=ran)
        # the code the new base measured, for the page and ghostty-fx to
        # switch to (a release candidate's base version); a local ref
        commit = measured_commit(ROOT / run, ran)
        for preset in sorted(ran):
            if commit:
                git("update-ref", BASE_REF.format(preset), commit)
                print(f"{BASE_REF.format(preset)}: {commit[:8]}")
            else:
                print(f"{preset}: the code this run measured is neither its commit nor the tree now; no base version to switch to")


# About the most an everyday preset should add on the built-in display; the
# FX page turns a figure yellow from there, red from FAR_OVER_W.
BUDGET_W = 3.0
FAR_OVER_W = 8.0
DISPLAY_LABELS = {"external": "Monitors", "builtin": "Built-in", "dual-external": "Two monitors"}


def summary(machine, since):
    """The runs whose folders start at or after since (a UTC stamp such as
    20261218T190000Z) as an ntfy message, (title, body): per display, each
    measured preset's GPU power over effects off, against the figures kept
    before (what the FX page showed) and, for an edited preset, its pushed
    version from the same rounds, with a verdict against BUDGET_W. None when
    no run of this machine ended since."""
    profiles = []
    for prof_path in (ROOT / "tools").glob("power*.json"):
        try:
            kept = json.loads(prof_path.read_text())
        except (OSError, ValueError):
            continue
        if kept.get("machine") == machine:
            profiles.append(kept | dict(path=prof_path))
    profiles.sort(key=newest, reverse=True)

    def kept_run(kept):
        run = (kept.get("paired") or {}).get("run")
        return run and (ROOT / run).resolve()

    def before(path, display, spec):
        """The newest kept figure of spec on display from another run: what the
        page showed before this run was kept, (W, date) or None."""
        for kept in profiles:
            if kept["display"] == display and spec in kept.get("extra", {}) and kept_run(kept) != path.resolve():
                gpu = kept["extra"][spec].get("gpu")
                if gpu is not None:
                    return gpu / 1000, kept["date"][:10]
        return None

    kept_now = True
    paths = sorted((p for p in (ROOT / "tools/paired-runs").glob("*/*/comparison.json")
                    if p.parent.name[:16] >= since), key=lambda p: p.parent.name)
    order = list(DISPLAY_LABELS)
    sections, names = {}, []
    for path in paths:
        try:
            record = json.loads(path.read_text())
            prof = profile_record(path)
        except (OSError, ValueError):
            continue
        if record.get("machine") != machine:
            continue
        display = record["display"]
        kept_now = kept_now and any(kept_run(k) == path.resolve() for k in profiles)
        lines = sections.setdefault(display, [])
        for spec, e in sorted(prof["extra"].items()):
            if e.get("gpu") is None:
                continue
            case = spec_case(spec)
            preset = case[0].split(":")[0]
            name = shader().label(ROOT / "shaders/fx" / f"{preset}.glsl")
            if name not in names:
                names.append(name)
            of = offered(preset)
            if len(of) > 1:  # which of its variants; one it no longer offers by its spec
                ids = {c: id for id, c in of.items()}
                name += " · " + next((v.name for v in shader().variants_of(preset) if v.id == ids.get(case)), spec.partition(":")[2])
            gpu = e["gpu"] / 1000
            low, high = (e.get("gpu_range") or [None, None])
            line = f"{name} +{gpu:.2f} W"  # what it adds
            if low is not None and low <= 0:
                line += " (within noise)"
            if gpu >= FAR_OVER_W:
                line += ", far over budget"
            elif gpu >= BUDGET_W:
                line += f", over the {BUDGET_W:g} W budget" if display == "builtin" else f", over {BUDGET_W:g} W"
            elif display == "builtin":
                line += ", within budget"

            def against(label, was, when=""):
                diff = gpu - was
                if abs(diff) < 0.1:
                    verdict = "about the same"
                else:
                    verdict = "better" if diff < 0 else "worse"
                pct = f" ({diff / was * 100:+.0f}%)" if was > 0.05 else ""
                return f"; {label} {was:.2f} W{when}: {diff:+.2f} W{pct}, {verdict}"

            pushed = (prof.get("baseline") or {}).get(spec)
            if pushed and pushed.get("gpu") is not None:
                line += against("pushed", pushed["gpu"] / 1000)
            had = before(path, display, spec)
            if had:
                line += against("was", had[0], f" ({had[1][5:]})")
            elif not pushed:
                line += "; first figure"
            lines.append(line)
    if not sections:
        return None
    body = []
    for display in sorted(sections, key=lambda d: order.index(d) if d in order else len(order)):
        body.append(f"{DISPLAY_LABELS.get(display, display)}:")
        body += [f"- {line}" for line in sections[display]] or ["- nothing measured"]
    body.append("Kept on the FX page." if kept_now else "Not on the FX page until kept (/fx-measure).")
    title = f"Ghostty FX measured: {', '.join(names)}" if names else "Ghostty FX measurement finished"
    return title, "\n".join(body)


def print_variants(machine, chosen=None):
    """Per display, the newest run with variants (of the chosen presets): each
    variant in W over effects off beside its preset in the same run and mode,
    and what leaving its part out saves, in watts and GPU cycles."""
    bases = {p.partition(":")[0] for p in chosen or []}
    runs = sorted((ROOT / "tools/paired-runs").glob("*/*/comparison.json"),
                  key=lambda p: p.parent.name, reverse=True)
    shown = set()
    for path in runs:
        try:
            record = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if record.get("machine") != machine or record.get("schema_version") != 1 or record["display"] in shown:
            continue
        cases = record.get("cases", [])
        if not any(is_variant(c["preset"]) and (not bases or c["preset"].partition(":")[0] in bases) for c in cases):
            continue
        shown.add(record["display"])

        def figures(case):
            rounds = case["rounds"]
            delta = lambda key: median(cycles(r["samples"]["new"]) - cycles(r["samples"]["off"]) for r in rounds) \
                if all(cycles(r["samples"][a]) is not None for r in rounds for a in ("new", "off")) else None
            return case["new_w"], [r["new_w"] for r in rounds], delta("cycles")

        whole = {(c["preset"], c["mode"]): figures(c) for c in cases if not is_variant(c["preset"])}
        print(f"{record['display']}, {record['date']} [{path.relative_to(ROOT)}]")
        print(f"  {'case':38} {'W over off':>10} {'rounds':>18} {'cycles M/s':>11}   saved")
        for c in cases:
            name, mode = c["preset"], c["mode"]
            if bases and name.partition(":")[0] not in bases:
                continue
            w, each, cyc = figures(c)
            line = f"  {name + '/' + mode:38} {w:10.2f} {' '.join(f'{x:.2f}' for x in each):>18} {cyc or 0:11.0f}"
            full = whole.get((name.partition(":")[0], mode))
            if is_variant(name) and full:
                line += f"   {full[0] - w:+.2f} W" + (f", {full[2] - cyc:+.0f} M/s" if None not in (full[2], cyc) else "")
            print(line)
    if not shown:
        print(f"{machine}: no runs with variants" + (f" of {', '.join(sorted(bases))}" if bases else ""))


def print_gaps(machine, table):
    kinds = {p: preset_kind(p) for p in dict.fromkeys(c[0].split(":")[0] for t in table.values() for c in t)}
    displays = list(table)
    print(f"{machine}: what the profiles hold for the shaders there now")
    print(f"{'preset/mode':26} {'kind':9} " + " ".join(f"{d:22}" for d in displays))
    for case in next(iter(table.values())):
        cells = []
        for d in displays:
            row = table[d][case]
            cells.append(f"{row['state']:13} {row.get('date', '')[5:]:5}".ljust(22))
        print(f"{case[0] + '/' + case[1]:26} {kinds[case[0].split(':')[0]]:9} " + " ".join(cells))


def wanted_cases(machine, displays):
    """For --fill: per display, the cases without a measurement of the shaders there now."""
    table, tried = gaps(machine, displays), trials(machine)
    fresh = lambda d, c: c in tried.get(d, {}) and not tried[d][c]["stale"]
    return {d: [c for c, row in rows.items() if row["state"] != "measured" and not fresh(d, c)]
            for d, rows in table.items()}


def fill_cases(cases, found):
    """For --fill: per display, the cases asked for that it lacks (found), and
    every experiment asked for: it is never kept, so none is ever found."""
    return {d: [c for c in cases if c in lacking or not is_kept(c)] for d, lacking in found.items()}


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("command", choices=["plan", "run", "profile", "gaps", "follow", "trials", "keep", "variants", "summary"])
    parser.add_argument(
        "--setup",
        choices=SETUPS,
        default="auto",
        help="auto (default): both with the built-in display and a monitor, else what is there; "
        "external: any monitor (the panel may also be active); dual-external: exactly two monitors, "
        "kept apart in a folder of their own",
    )
    parser.add_argument(
        "--presets",
        nargs="+",
        metavar="PRESET",
        help="default: all, and icy (the default cursor alone); each with the variants it offers. "
        "Or one with constants set, as shader.py measure takes them: abyss:JELLIES=false for that variant "
        "alone, abyss:COMB=false for an experiment (compared by the variants command, never kept)",
    )
    parser.add_argument(
        "--baseline",
        default=BASELINE,
        help="revision for the old side (default @{u}: what is pushed, so every change "
        "not pushed yet, committed or not; HEAD without an upstream)",
    )
    parser.add_argument(
        "--no-scene",
        dest="scene",
        action="store_false",
        help="measure what the screen shows, instead of opening the fixed scene in a tmux window",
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
    parser.add_argument(
        "--machine", help="gaps, trials, keep: whose profiles (default: this Mac)"
    )
    parser.add_argument(
        "--name", help="keep: the profiles' name suffix (tools/power-<display>-<date>-<chip>-<name>.json)"
    )
    parser.add_argument(
        "--since", help="summary: the runs whose folders start at or after this UTC stamp (20261218T190000Z)"
    )
    parser.add_argument(
        "--fill",
        action="store_true",
        help="plan, run: per display, only the presets this Mac has no measurement of as they are now",
    )
    args = parser.parse_args()
    if args.command == "follow":
        return follow()
    if args.command == "gaps":
        machine = args.machine or shader().chip()
        return print_gaps(machine, gaps(machine))
    if args.command == "summary":
        if not args.since:
            parser.error("summary needs --since")
        found = summary(args.machine or shader().chip(), args.since)
        if not found:
            sys.exit(f"no runs since {args.since}")
        print("\n".join(found))
        return
    if args.command == "variants":
        return print_variants(args.machine or shader().chip(), args.presets)
    if args.command in ("trials", "keep") and args.presets and any(":" in p for p in args.presets):
        parser.error(f"{args.command} takes presets: the variants they offer come along (the variants command compares the others)")
    if args.command == "trials":
        return print_trials(args.machine or shader().chip(), args.presets)
    if args.command == "keep":
        if not args.presets or not args.name:
            parser.error("keep needs --presets and --name")
        return keep(args.machine or shader().chip(), args.presets, args.name)
    if args.command == "profile":
        if not args.comparison or not args.output:
            parser.error("profile needs --comparison and --output")
        return profile(args.comparison, args.output)
    if args.setup == "auto":
        args.setup = resolve_setup("auto", display_inventory())
        print(f"Setup: {args.setup}, as the displays connected now allow.", flush=True)
    if args.rounds < 2 or args.seconds < 1 or args.settle < 1:
        parser.error("need at least two paired rounds and positive seconds/settle")
    cases = cases_for(args.presets)
    wanted = None
    if args.fill:
        machine = shader().chip()
        displays = [d for d, _ in phases_for(args.setup, display_inventory())]
        wanted = fill_cases(cases, wanted_cases(machine, displays))
        cases = [c for c in cases if any(c in w for w in wanted.values())]
        for d, w in wanted.items():
            print(f"{d}: {len(w)} without a measurement of the shaders there now"
                  + (": " + ", ".join(f"{p}/{m}" for p, m in w) if w else ""))
        if not cases:
            print(f"Nothing to fill: {machine} has every preset measured as it is now.")
            return
    pairs = sum(len(w) for w in wanted.values()) if wanted else len(cases) * (2 if args.setup == "both" else 1)
    count = sum(steps(w) for w in wanted.values()) if wanted else steps(cases) * (2 if args.setup == "both" else 1)
    minutes = run_minutes(count, 2 if args.setup == "both" else 1, args.rounds, args.seconds, args.settle)
    print(
        f"{args.setup}: {args.rounds} rounds of {pairs} pairs + off"
        + f"; at most {minutes:.1f} minutes (presets the same as pushed are measured once, the others twice).\n"
        + ", ".join(f"{p}/{m}" for p, m in cases),
        flush=True,
    )
    if args.command == "run":
        run(args, cases, wanted)

if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        # outside the sampling too (while paused, setting up): the run's
        # cleanup has run, the samples so far are kept
        print("\nStopped; run the same command again to resume.", flush=True)
        sys.exit(130)
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
