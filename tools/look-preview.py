#!/usr/bin/env python3
"""Real screenshots of presets: every app in one, or color schemes and fonts on a
page to pick from.

uv run --with pillow --with pyobjc-framework-Quartz --with pyobjc-framework-CoreText --with fonttools tools/look-preview.py apps clawd
  apps PRESET...     every app (fish, nvim, glsl, markdown, delta, git dshow, bat,
                     hunk, btop, Claude's statusline) in each preset as it is now,
                     in every variant it offers, or one of them (clawd:skating):
                     single pictures and overview.png with all, about 20 seconds
                     per variant (--out FOLDER: elsewhere than beside the FX page)
  bold PRESET...     bold, italic and marked text in each preset, at the monitors' size
                     and the built-in display's, as far as such displays are there:
                     bold.png, for what tools/bold.py asks to look at
  shoot GROUP.json   take the pictures that are missing or whose preset, theme or
                     font changed, and write the page, which fills up meanwhile
                     (--only PRESET, repeatable; --again: all of them anew;
                     --windows N: presets side by side, 3 unless given)
  page GROUP.json    only the page, from the pictures there are
  check GROUP.json   only what is wrong with the group, its themes and fonts

GROUP.json, its paths relative to it:
  {"title": "Looks, group 2", "out": "~/somewhere/looks-group-2",
   "presets": [{"id": "synthwave", "name": "Synthwave", "time": 12,
     "colors": [{"id": "tokyonight", "name": "Tokyo Night", "theme": "variants/tokyonight",
                 "tag": "recommended", "note": "a few words"}],
     "fonts": [{"id": "maple", "name": "Maple Mono", "family": "Maple Mono", "size": 17,
                "files": ["fonts/MapleMono-Regular.ttf"]}]}]}
"time" is the second at which the scene stands still ("rest", for a scene that
follows the cursor: how many seconds that has been still by then), "theme" a folder with what
tools/scheme.py wrote (<preset>, <preset>.json, <preset>-license.txt), "size" the
points on a 2x display. A font without "files" is an installed one; the others are
registered for this login only, while the pictures are taken. The preset as it is
is on the page for comparison only; "now": {"color": NAME, "font": NAME} names it.
Fonts and schemes that another preset has already are marked by themselves.

Everything runs in homes of its own (/private/tmp/fx-look: ~/env and ~/dotfiles as
committed, this checkout's shaders as they are), a Ghostty window for each preset
(for apps one in all) that comes to the front for a moment as it opens, its title
naming what it shows. The real Ghostty, tmux and nvim
get no signal. While the screen is locked or asleep it waits, as Ghostty draws
nothing then. A font that crashes Ghostty is named and left out. Changes to
~/env, ~/dotfiles or bin/ and lib/ alone don't count as changed: --again.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import struct
import subprocess
import sys
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
WORK = Path("/private/tmp/fx-look")
GHOSTTY = "/Applications/Ghostty.app/Contents/MacOS/ghostty"
CELLS = (104, 35)  # a window of about 1048x865 points without its title bar, in the normal font
TITLE_BAR = 33  # points, cut off
SCENE = 5  # raise it when what the pictures show changes: all are taken again
# on the page to pick from: its buttons and keys are the tmux tabs in the pictures,
# by name and number, fish always the first
APPS = [(app, app) for app in ("fish", "nvim", "glsl", "delta", "status")]
# every app: "apps" takes them all
EVERY = [("fish", "fish"), ("nvim", "nvim, search"), ("visual", "nvim, selection"), ("glsl", "nvim, GLSL"), ("md", "nvim, markdown"),
         ("delta", "git diff (delta)"), ("dshow", "git dshow"), ("bat", "bat"), ("hunk", "hunk"), ("btop", "btop"),
         ("tig", "tig"), ("tigshow", "tig show"), ("status", "Claude's statusline, git status")]
# The tmux windows: the folder in the test home, and the command. nvims stay open
# through a switch, as the user's do; the others are started anew in each look, as
# what is printed keeps its colors.
NVIMS = {"nvim": ("repo", "nvim +100 lib/ghostty_fx_look.py"), "visual": ("repo", "nvim +60 lib/ghostty_fx_look.py"),
         "glsl": ("repo", "nvim +120 shaders/fx/crt-amber.glsl"), "md": ("repo", "nvim README.md")}
PRINTS = {"delta": ("repo", "git diff"), "dshow": ("env", "git dshow HEAD; sleep 99999"),
          "bat": ("repo", "bat --paging=always -r 60:110 tools/shader.py"), "hunk": ("repo", "hunk diff"), "btop": ("repo", "btop"),
          "tig": ("repo", "tig"), "tigshow": ("repo", "tig show HEAD~1"),
          # not on the first line, where it would be cut off
          "status": ("repo", "printf '\\n\\n'; node ~/env/.claude/hooks/statusline.js < ~/status.json; printf '\\n\\n\\n'; git status; git branch -a; sleep 99999")}
# bold, italic, colored and marked text, as bold letters run together first in m, w and e
SAMPLE = r"""printf '\n \033[1mFonts:\033[0m regular text, and \033[1mbold words\033[0m in it\n
 \033[1mSome women may swim, 8 Beagles #@%%&\033[0m
 \033[1;3mSome women may swim, 8 Beagles\033[0m
 \033[3mSome women may swim, 8 Beagles\033[0m
 Some women may swim, 8 Beagles
 (\033[1;33mmain\033[0m, \033[1;32mlooks\033[0m, \033[1;31morigin/main\033[0m)\n'; sleep 99999"""
SWATCH = "base text mauve blue green peach red yellow".split()
CURSOR = re.compile(r"^// ghostty-fx-cursor:\s*(\S+)", re.M)
FONT_LINE, THEME_LINE = (re.compile(rf"^// ghostty-fx-{kind}:.*\n", re.M) for kind in ("font", "theme"))
# these reach the real desktop, whatever the home
DESKTOP_LINES = re.compile(r"^// ghostty-fx-(?:wallpaper|accent):.*\n", re.M)


class Stopped(Exception):
    pass


class WindowGone(Exception):
    """The test window's Ghostty ended: with code 0 somebody closed it."""

    def __init__(self, code):
        super().__init__(f"Ghostty ended with code {code}")
        self.crashed = code != 0


stop = threading.Event()


def pause(seconds):
    if stop.wait(seconds):
        raise Stopped


def say(*words):
    print(time.strftime("%H:%M:%S"), *words, flush=True)


# ---------- the group ----------

def read_group(path):
    """The group with absolute paths; what cannot work stops it here."""
    path = Path(path).resolve()
    group, errors = json.loads(path.read_text()), []

    def where(name):
        return (path.parent / Path(name).expanduser()).resolve()

    group["out"] = where(group["out"])
    seen = set()
    for preset in group["presets"]:
        key = preset["id"]
        if key in seen:
            errors.append(f"{key} is there twice")
        seen.add(key)
        preset.setdefault("name", key)
        if not (ROOT / f"shaders/fx/{key}.glsl").is_file():
            errors.append(f"no preset {key}")
        if not isinstance(preset.get("time"), (int, float)):
            errors.append(f"{key} needs a time")
        for kind in ("colors", "fonts"):
            ids = [entry["id"] for entry in preset.setdefault(kind, [])]
            for entry in ids:
                if not re.fullmatch(r"[a-z0-9]+", entry) or entry == "now" or ids.count(entry) > 1:
                    errors.append(f"{key}: {entry} is no id (a-z and 0-9, once, not now)")
        for color in preset["colors"]:
            color["theme"] = where(color["theme"])
            missing = [name for name in (key, f"{key}.json", f"{key}-license.txt") if not (color["theme"] / name).is_file()]
            if missing:
                errors.append(f"{key}, {color['id']}: no {', '.join(missing)} in {color['theme']}")
        for font in preset["fonts"]:
            font["files"] = [where(name) for name in font.get("files", [])]
            if not font.get("family") or not isinstance(font.get("size"), (int, float)):
                errors.append(f"{key}, {font['id']}: needs a family and a size")
            errors += [f"{key}, {font['id']}: no file {file}" for file in font["files"] if not file.is_file()]
    if errors:
        raise SystemExit("\n".join(errors))
    return group


def font_fault(data):
    """What in a font file is known to crash Ghostty, or None. An SVG table
    without a single picture did, in Eirian (Ghostty 1.4.0)."""
    if data[:4] == b"ttcf":
        starts = struct.unpack(f">{struct.unpack('>I', data[8:12])[0]}I", data[12:12 + 4 * struct.unpack(">I", data[8:12])[0]])
    else:
        starts = (0,)
    for start in starts:
        for i in range(struct.unpack(">H", data[start + 4:start + 6])[0]):
            tag, _, offset, length = struct.unpack(">4sIII", data[start + 12 + 16 * i:start + 28 + 16 * i])
            if tag != b"SVG ":
                continue
            table = data[offset:offset + length]
            entries = struct.unpack(">I", table[2:6])[0] if len(table) >= 6 else 0
            if not entries or len(table) < entries + 2 or not struct.unpack(">H", table[entries:entries + 2])[0]:
                return "its SVG table is empty, which crashes Ghostty: use a copy without that table"
    return None


def faulty_fonts(group):
    """(preset, font) -> what is wrong with the font's files."""
    return {(preset["id"], font["id"]): fault for preset in group["presets"] for font in preset["fonts"]
            for file in font["files"] if (fault := font_fault(file.read_bytes()))}


# ---------- a preset's copy ----------

def frozen(text, second, rest=None):
    """A shader whose scene stands still at that second, its cursor at rest, for
    that many seconds if given."""
    lines = text.splitlines(keepends=True)
    at = next((i for i, line in enumerate(lines) if line.strip() and not line.startswith("//")), len(lines))
    return "".join([*lines[:at], f"#define iTime {float(second)}\n#define iTimeCursorChange {-1000.0 if rest is None else float(second - rest)}\n", *lines[at:]])


def proportions(font):
    """A letter's width and a line's height in em, as Ghostty takes them from
    the font's file."""
    from fontTools.ttLib import TTFont
    with TTFont(font["files"][0] if font["files"] else installed(font["family"]), fontNumber=0) as file:
        em, rows, sizes = file["head"].unitsPerEm, file["hhea"], file["OS/2"]
        height = rows.ascent - rows.descent + rows.lineGap
        if sizes.fsSelection & 1 << 7 or not height:  # it asks for these
            height = sizes.sTypoAscender - sizes.sTypoDescender + sizes.sTypoLineGap
        return file["hmtx"][file.getBestCmap()[ord("M")]][0] / em, height / em


def installed(family):
    import CoreText
    font = CoreText.CTFontCreateWithName(family, 12, None)
    return CoreText.CTFontCopyAttribute(font, CoreText.kCTFontURLAttribute).path()


def fitted(text, font):
    """A shader that works out sizes from the font's, with another font's. The
    points that tell the displays apart lie between its two sizes, less and
    more the room that tools/shader.py check asks for."""
    width, height = proportions(font)
    text = re.sub(r"^const vec2 FONT_EM = [^;]+;", f"const vec2 FONT_EM = vec2({width:.4g}, {height:.4g});", text, flags=re.M)
    return re.sub(r"^const float CURSOR_HEIGHT_1X = [\d.]+ \* FONT_EM\.y;",
                  f"const float CURSOR_HEIGHT_1X = {1.1 * font['size'] - 0.7:.1f} * FONT_EM.y;", text, flags=re.M)


def marking(text, preset, theme):
    """A stage that finds marked text by its color (MARKERS), looking for a
    theme's: marked text's, and that of nvim's functions."""
    import shader
    table = shader.switcher()["looks"].parse_theme((theme / preset).read_text())
    marks = table["marked"], json.loads((theme / f"{preset}.json").read_text())["Function"]["fg"][1:]
    text = re.sub(r"^const int MARKER_COUNT = \d+;", f"const int MARKER_COUNT = {len(marks)};", text, flags=re.M)
    for name, colors in (("MARKERS", marks), ("MIMICS", (table["peach"], table["blue"]))):
        rows = ", ".join("vec3({:.2f}, {:.2f}, {:.2f})".format(*shader.display_p3(color)) for color in colors)
        text = re.sub(rf"^const vec3 {name}\[MARKER_COUNT\] = vec3\[\]\(\n.*?^\);", f"const vec3 {name}[MARKER_COUNT] = vec3[]({rows});", text, flags=re.M | re.S)
    return text


def dressed(text, preset, color=None, font=None):
    """The preset with another theme and font, None for its own."""
    add = ""
    if font:
        text = FONT_LINE.sub("", text)
        add += f"// ghostty-fx-font: {font['family']}; 2x {font['size']:g} pt; 1x {round(font['size'] * 2.6) / 2:g} pt; cask font-x\n"
    if color:
        text = THEME_LINE.sub("", text)
        add += f"// ghostty-fx-theme: themes/{preset}\n"
    first, rest = DESKTOP_LINES.sub("", text).split("\n", 1)
    return f"{first}\n{add}{rest}"


def sources(preset):
    """The preset's shader and its cursor stage: path below shaders/fx -> text."""
    main = f"{preset['id']}.glsl"
    text = (ROOT / "shaders/fx" / main).read_text()
    return {main: text} | {name: (ROOT / "shaders/fx" / name).read_text() for name in CURSOR.findall(text)}


def pairs(preset):
    """The preset as it is, to compare with, then each choice of colors with each
    font, all colors of a font after another; its own where there is no choice."""
    offered = [(color, font) for font in preset["fonts"] or [None] for color in preset["colors"] or [None]]
    return [(None, None), *(pair for pair in offered if pair != (None, None))]


def scheme_of(file):
    """(scheme, repository) that tools/scheme.py took a theme from, or None."""
    found = re.match(r"# (\S+) \((https?://[^\s,]+)", file.read_text())
    return found.groups() if found else None


def used(preset):
    """What the other presets have: font family -> their names, and
    (name, scheme, repository) of each with a real scheme."""
    import shader
    families, schemes = {}, []
    for path in sorted((ROOT / "shaders/fx").glob("*.glsl")):
        if path.stem == preset:
            continue
        text = path.read_text()
        for family in re.findall(r"^// ghostty-fx-font:\s*([^;\n]+)", text, re.M):
            families.setdefault(family.strip(), []).append(shader.label(path))
        for theme in re.findall(r"^// ghostty-fx-theme:\s*(\S+)", text, re.M):
            if found := scheme_of(ROOT / "shaders/fx" / theme):
                schemes.append((shader.label(path), *found))
    return families, schemes


def pair_name(preset, color, font):
    return "-".join((preset["id"], color["id"] if color else "now", font["id"] if font else "now"))


def inputs(preset, color, font, texts=None):
    """A code for all of the group's that a pair's pictures depend on."""
    code = hashlib.sha256(json.dumps([SCENE, CELLS, preset["time"], *([preset["rest"]] if "rest" in preset else []), texts or sources(preset)], sort_keys=True).encode())
    if color:
        for file in (preset["id"], f"{preset['id']}.json"):
            code.update((color["theme"] / file).read_bytes())
    else:
        for theme in re.findall(r"^// ghostty-fx-theme:\s*(\S+)", (texts or sources(preset))[f"{preset['id']}.glsl"], re.M):
            for file in (theme, f"{theme}.json"):
                if (path := ROOT / "shaders/fx" / file).is_file():
                    code.update(path.read_bytes())
    if font:
        code.update(json.dumps([font["family"], font["size"]]).encode())
        for file in font["files"]:
            code.update(file.read_bytes())
    return code.hexdigest()[:16]


# ---------- the page ----------

class Page:
    """The folder with the page: its pictures, and what each was taken from."""

    def __init__(self, group):
        self.group, self.out, self.lock = group, group["out"], threading.Lock()
        self.record_file = self.out / "shots.json"
        self.record = json.loads(self.record_file.read_text()) if self.record_file.is_file() else {}
        self.faults = faulty_fonts(group)
        self.wanted = {pair_name(p, c, f): inputs(p, c, f, texts) for p in group["presets"]
                       for texts in [sources(p)] for c, f in pairs(p)}

    def files(self, pair):
        return [self.out / "shots" / f"{pair}-{app}.webp" for app, _ in APPS]

    def done(self, pair):
        return self.record.get(pair, {}).get("inputs") == self.wanted[pair] and all(f.is_file() for f in self.files(pair))

    def add(self, pair, pictures):
        """A pair's pictures, app -> image, all at once."""
        for (app, _), file in zip(APPS, self.files(pair)):
            pictures[app].save(file, quality=82, method=2)
        with self.lock:
            self.record[pair] = dict(inputs=self.wanted[pair], taken=int(time.time()))
            self.write_data()

    def fault(self, preset, font, what):
        with self.lock:
            self.faults[preset, font] = what
            self.write_data()

    def data(self):
        themes, presets = ROOT / "shaders/fx/themes", []

        def swatch(file):
            table = {}
            for words in (line.split() for line in file.read_text().splitlines() if line and line[0] != "#"):
                if len(words) == 2:  # "color name" in Catppuccin's table, whose first is Mocha
                    name, color = words if re.fullmatch(r"[0-9a-f]{6}", words[1]) else words[::-1]
                    table.setdefault(name, "#" + color)
            return [table.get(name, "#000000") for name in SWATCH]

        def entry(it, **more):
            return dict(id=it["id"], name=it.get("name", it["id"]), tag=it.get("tag", ""), note=it.get("note", ""), **more)

        for preset in self.group["presets"]:
            own = re.search(r"^// ghostty-fx-theme:\s*themes/(\S+)", sources(preset)[f"{preset['id']}.glsl"], re.M)
            names, (families, schemes) = preset.get("now", {}), used(preset["id"])
            now = dict(id="now", tag="", note="", used=[])
            now_color = dict(now, name=names.get("color", "Catppuccin"), sw=swatch(themes / (own[1] if own else "catppuccin")))
            now_font = dict(now, name=names.get("font", "JetBrains Mono"), css="ui-monospace, monospace")
            fonts, colors = [], []
            for font in preset["fonts"]:
                family = f"f-{font['id']}" if font["files"] else font["family"]
                fonts.append(entry(font, css=f'"{family}", monospace', used=families.get(font["family"], [])))
                if fault := self.faults.get((preset["id"], font["id"])):
                    fonts[-1]["note"] = fault
            for color in preset["colors"]:
                file = color["theme"] / preset["id"]
                scheme, home = scheme_of(file) or (None, None)
                colors.append(entry(color, sw=swatch(file), used=[name for name, other, _ in schemes if other == scheme]))
                # another of the same family is no reason against it, but good to know
                near = [f"{name} has {other}." for name, other, where in schemes if where == home and other != scheme]
                colors[-1]["note"] = " ".join(filter(None, [colors[-1]["note"], *near]))
            presets.append(dict(id=preset["id"], name=preset["name"], now=dict(color=now_color, font=now_font),
                                colors=colors or [now_color], fonts=fonts or [now_font]))
        shots = {pair: self.record[pair]["taken"] for pair in self.wanted if self.done(pair)}
        left_out = sum(pair not in shots and font is not None and (p["id"], font["id"]) in self.faults
                       for p in self.group["presets"] for c, font in pairs(p) for pair in [pair_name(p, c, font)])
        return dict(title=self.group["title"], key=f"looks {self.out.name}", apps=[dict(id=a, name=n) for a, n in APPS],
                    presets=presets, shots=shots, total=len(self.wanted) - left_out)

    def write_data(self):
        for file, text in ((self.record_file, json.dumps(self.record, indent=1, sort_keys=True) + "\n"),
                           (self.out / "data.js", f"group({json.dumps(self.data(), ensure_ascii=False)});\n")):
            new = file.with_name(file.name + ".new")
            new.write_text(text)
            os.replace(new, file)

    def write(self):
        (self.out / "shots").mkdir(parents=True, exist_ok=True)
        (self.out / "fonts").mkdir(exist_ok=True)
        css = {}
        for font in (font for preset in self.group["presets"] for font in preset["fonts"] if font["files"]):
            file = font["files"][0]
            shutil.copyfile(file, self.out / "fonts" / file.name)
            css[font["id"]] = f'@font-face {{ font-family: "f-{font["id"]}"; src: url("fonts/{file.name}"); }}\n'
        (self.out / "fonts.css").write_text("".join(css.values()))
        shutil.copyfile(Path(__file__).with_suffix(".html"), self.out / "index.html")
        for pair in self.record.keys() - self.wanted.keys():  # no longer in the group
            for file in self.files(pair):
                file.unlink(missing_ok=True)
            del self.record[pair]
        self.write_data()


# ---------- the Mac ----------

def awake():
    """Neither locked nor asleep: Ghostty draws."""
    import Quartz
    session = Quartz.CGSessionCopyCurrentDictionary() or {}
    return not session.get("CGSSessionScreenIsLocked") and not Quartz.CGDisplayIsAsleep(Quartz.CGMainDisplayID())


def wait_awake(settle=5):
    if awake():
        return
    say("the screen is locked or asleep: waiting")
    while not awake():
        pause(3)
    pause(settle)
    say("going on")


def pixels_per_point():
    """Of the main display, where the test windows open."""
    import Quartz
    mode = Quartz.CGDisplayCopyDisplayMode(Quartz.CGMainDisplayID())
    return round(Quartz.CGDisplayModeGetPixelWidth(mode) / Quartz.CGDisplayModeGetWidth(mode))


def display_scales():
    """Of the displays that are on: 1 for monitors, 2 for Retina."""
    import Quartz
    modes = [Quartz.CGDisplayCopyDisplayMode(display) for display in Quartz.CGGetActiveDisplayList(16, None, None)[1]]
    return sorted({round(Quartz.CGDisplayModeGetPixelWidth(mode) / Quartz.CGDisplayModeGetWidth(mode)) for mode in modes})


def move(pid, scale):
    """A test window onto a display of that scale. Hammerspoon may move windows."""
    script = (f"local w = hs.application.applicationForPID({pid}):mainWindow() "
              f"for _, s in ipairs(hs.screen.allScreens()) do if s:currentMode().scale == {scale} then w:moveToScreen(s, true, true, 0) break end end "
              "return w:screen():currentMode().scale")
    done = subprocess.run(["hs", "-c", script], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=20)
    if done.stdout.strip() not in (f"{scale}", f"{scale}.0"):
        raise SystemExit(f"the test window did not move to the other display: {(done.stderr or done.stdout).strip()}")


def sized(config, scale):
    """A Ghostty config whose font size is the one Hammerspoon would set there
    (its F17 key for 2x displays, F18 for others): in here nobody presses them."""
    size = re.search(rf"^\s*keybind\s*=\s*{'f17' if scale > 1 else 'f18'}=set_font_size:([\d.]+)", config, re.M)
    return re.sub(r"^(\s*font-size\s*=).*$", rf"\g<1> {size[1]}", config, flags=re.M) if size else config


def window_of(pid):
    """(id, width in points) of a process's window on screen, or None."""
    import Quartz
    for window in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, Quartz.kCGNullWindowID) or []:
        if window["kCGWindowOwnerPID"] == pid and window["kCGWindowLayer"] == 0 and window["kCGWindowBounds"]["Width"] > 500:
            return int(window["kCGWindowNumber"]), float(window["kCGWindowBounds"]["Width"])
    return None


def front(pid=None):
    """The app in front, or puts one there."""
    process = "first process whose " + ("frontmost is true" if pid is None else f"unix id is {pid}")
    what = f"unix id of {process}" if pid is None else f"set frontmost of ({process}) to true"
    out = subprocess.run(["osascript", "-e", f'tell application "System Events" to {what}'], capture_output=True, text=True).stdout.strip()
    return int(out) if out.isdigit() else None


class Fonts:
    """The group's font files, registered for this login only."""

    def __init__(self):
        self.files = []

    def _call(self, name, file):
        import CoreText
        from Foundation import NSURL
        done = getattr(CoreText, name)(NSURL.fileURLWithPath_(str(file)), CoreText.kCTFontManagerScopeSession, None)
        return done[0] if isinstance(done, tuple) else done

    def add(self, files):
        self.files += [file for file in dict.fromkeys(files) if self._call("CTFontManagerRegisterFontsForURL", file)]

    @staticmethod
    def known(family):
        """macOS has the font; asked for one it lacks, it gives another."""
        import CoreText
        return CoreText.CTFontCopyFamilyName(CoreText.CTFontCreateWithName(family, 12, None)) == family

    def remove(self):
        while self.files:
            self._call("CTFontManagerUnregisterFontsForURL", self.files.pop())


def command_of(pid):
    return subprocess.run(["ps", "-p", str(pid), "-o", "command="], capture_output=True, text=True).stdout


# ---------- a test home ----------

def run(*args, **more):
    return subprocess.run([str(arg) for arg in args], check=True, **more)


class Home:
    """A home with the user's tmux, fish and nvim as committed, a copy of this
    checkout's shaders, and one Ghostty window on a tmux of its own."""

    VERSION = 4

    def __init__(self, folder, apps=APPS, scale=None):
        self.folder, self.home, self.fx = folder, folder / "home", folder / "fx"
        self.apps, self.scale = [app for app, _ in apps], scale  # None: the main display's
        self.process = self.window = self.last = None

    def make(self):
        """Builds it, unless there is one of the same commits."""
        real = Path.home()
        repos = {"env": real / "env", "dotfiles": real / "dotfiles", "repo": ROOT}
        heads = [run("git", "-C", path, "rev-parse", "HEAD", capture_output=True, text=True).stdout.strip() for path in repos.values()]
        stamp, marker = json.dumps([self.VERSION, *heads]), self.folder / "made"
        if not marker.is_file() or marker.read_text() != stamp:
            # nvim keeps a file's whole path as one name ("/" as "%2f"), 255 at most
            if len(str(self.home).replace("/", "%2f")) > 90:
                raise SystemExit(f"{self.home} is too long for nvim")
            shutil.rmtree(self.folder, ignore_errors=True)
            for part in (".config/ghostty", ".local/share", ".tmux", "bin"):
                (self.home / part).mkdir(parents=True)
            jobs = [["git", "clone", "-q", path, self.home / name] for name, path in repos.items()]
            jobs += [["cp", "-c", "-R", real / part, self.home / part] for part in (".local/share/nvim", ".tmux/plugins")]
            with ThreadPoolExecutor() as pool:
                list(pool.map(lambda job: run(*job), jobs))
            self._configure()
            marker.write_text(stamp)
        self._copy_shaders()

    def _configure(self):
        home, config = self.home, self.home / ".config"
        # Copilot would fetch 1 GB with npx at the first start of nvim
        plugins = home / "dotfiles/nvim/lua/plugins/coding.lua"
        text, count = re.subn(r'^(\s*)"github/copilot\.vim",$', r"\g<0> lazy = true,", plugins.read_text(), flags=re.M)
        if not count:
            raise SystemExit(f"Copilot is not off: see {plugins}")
        plugins.write_text(text)
        # what belongs to the real shell only
        for name in "claude-last-session fnm ghcup lmstudio opam rancher ssh-agent".split():
            (home / f"env/.config/fish/conf.d/{name}.fish").unlink(missing_ok=True)
        # hunk's extensions lie outside these repos: it would say so on its last line
        for file in (home / "env/.config/hunk").glob("*.toml"):
            file.write_text(re.sub(r"^\[extensions\]\npaths = .*\n?", "", file.read_text(), flags=re.M))
        # something for git diff to show
        sample = home / "repo/lib/ghostty_fx_look.py"
        sample.write_text("".join(line.replace("theme", "look", 1) for line in sample.read_text().splitlines(keepends=True)))
        for app in ("bat", "btop", "fish", "hunk", "lsd"):
            (config / app).symlink_to(home / "env/.config" / app)
        (config / "nvim").symlink_to(home / "dotfiles/nvim")
        for name in (".tmux.conf", ".gitconfig", ".tigrc"):
            (home / name).symlink_to(home / "env" / name)
        for name in ("config", "fx-colors"):
            (config / "ghostty" / name).symlink_to(home / "env/.config/ghostty" / name)
        (config / "ghostty/shaders").symlink_to(self.fx / "shaders")
        (config / "ghostty/fx.desktop").write_text("off\n")  # the wallpaper and accent color are the real ones
        (home / "bin/ghostty-fx").symlink_to(self.fx / "bin/ghostty-fx")
        (home / "bin/batless.fish").symlink_to(home / "env/bin/batless.fish")
        # what Claude tells its statusline
        (home / "status.json").write_text(json.dumps(dict(
            model=dict(display_name="Opus"), workspace=dict(current_dir=f"{home}/repo", project_dir=f"{home}/repo"),
            cwd=f"{home}/repo", session_id="x", context_window=dict(used_percentage=42, remaining_percentage=58))))
        # found nothing: so ghostty-fx in here signals no real program, and the
        # statusline gets no login from the keychain to ask for the account's usage
        (self.folder / "stub").mkdir()
        for name in ("pgrep", "pkill", "security"):
            stub = self.folder / "stub" / name
            stub.write_text("#!/bin/sh\nexit 1\n")
            stub.chmod(0o755)
        script = self.folder / "in.sh"
        paths = f"{self.folder}/stub:{home}/bin:/opt/homebrew/bin:/usr/bin:/bin"
        script.write_text(
            f"#!/bin/sh\nexec env -i HOME={home} PATH={paths} TMUX_TMPDIR={self.folder}/tmp TMPDIR={self.folder}/tmp"
            " TERM=${TERM:-xterm-ghostty} TERMINFO=/Applications/Ghostty.app/Contents/Resources/terminfo"
            f' COLORTERM=truecolor LANG=en_US.UTF-8 USER={os.environ["USER"]} SHELL=/opt/homebrew/bin/fish "$@"\n')
        script.chmod(0o755)
        (self.folder / "tmp").mkdir()
        self.run("bat", "cache", "--build")
        # compiles its color scheme: two that start at once would write the same file
        self.run("nvim", "--headless", "-c", "qa")

    def _copy_shaders(self):
        """This checkout's as they are now; an aborted run's go with the old copy."""
        shutil.rmtree(self.fx, ignore_errors=True)
        self.fx.mkdir()
        for part in ("bin", "lib", "shaders"):
            run("cp", "-c", "-R", ROOT / part, self.fx / part)

    def run(self, *args, check=True):
        return subprocess.run([str(self.folder / "in.sh"), *map(str, args)], check=check, capture_output=True, text=True, stdin=subprocess.DEVNULL)

    def tmux(self, *args, check=True):
        return self.run("tmux", "-L", "fx", *args, check=check)

    def switch(self, name, variant="full"):
        done = self.run("env", f"GHOSTTY_FX_VARIANT={variant}", "/usr/bin/python3", self.fx / "bin/ghostty-fx", name, check=False)
        if done.returncode:
            raise SystemExit(f"ghostty-fx {name}: {(done.stderr or done.stdout).strip()}")

    def open(self, opening):
        """A new window, from the plain state, behind the one in front."""
        self.close()
        self._copy_shaders()
        self.switch("off")
        repo, own = self.home / "repo", self.home / "env/.config/ghostty/config"
        own.write_text(sized(own.read_text(), self.scale or pixels_per_point()))
        for path in repo.iterdir():  # so that lsd's ages stay the same during a run
            os.utime(path, (time.time() - 3 * 86400 - 3600,) * 2)
        self.tmux("new-session", "-d", "-s", "fx", "-n", "fish", "-x", CELLS[0], "-y", CELLS[1], "-c", repo, "fish")
        nvims = [app for app in self.apps if app in NVIMS]
        for app in self.apps:
            if app != "fish":  # the first window
                folder, command = NVIMS.get(app) or (PRINTS[app][0], "sleep 99999")
                self.tmux("new-window", "-d", "-n", app, "-c", self.home / folder, command)
        pause(4)
        self._check_nvims(len(nvims))
        self.tmux("send-keys", "-t", "nvim", "/theme", "Enter")
        if "visual" in nvims:
            self.tmux("send-keys", "-t", "visual", "V", "8j")
        self._title("FX test")
        config = self.home / ".config/ghostty"
        (config / "window").write_text(
            f"config-file = {config}/config\ncommand = {self.folder}/in.sh tmux -L fx attach\nmaximize = false\n"
            f"window-width = {CELLS[0]}\nwindow-height = {CELLS[1]}\nwindow-save-state = never\n"
            "quit-after-last-window-closed = true\nconfirm-close-surface = false\n")
        with opening:  # one at a time, or the app in front would be another test window
            wait_awake()
            before = front()
            self.process = subprocess.Popen([GHOSTTY, "--config-default-files=false", f"--config-file={config}/window"],
                                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            leftovers("add", pid=self.process.pid)
            try:
                until, asked = time.monotonic() + 10, False
                while not self.window and time.monotonic() < until:
                    self.alive()
                    self.window = window_of(self.process.pid)
                    if not asked and time.monotonic() > until - 9:  # no window before the app was in front
                        front(self.process.pid)
                        asked = True
                    pause(0.1)
            finally:
                if before:
                    front(before)
        pause(1)
        if self.scale and self.scale != pixels_per_point():
            move(self.process.pid, self.scale)
            pause(1.5)
        return self.window

    def _check_nvims(self, count):
        """Each has its color scheme, or the pictures would show none."""
        until = time.monotonic() + 10
        while True:
            names = [self.run("nvim", "--server", path, "--remote-expr", "get(g:, 'colors_name', '')", check=False).stdout
                     for path in (self.folder / "tmp").glob("nvim.*/*/nvim.*.0")]
            if sum(name.startswith("catppuccin") for name in names) >= count:
                return
            if time.monotonic() > until:
                raise SystemExit(f"nvim came up without its color scheme: {names}")
            pause(0.5)

    def alive(self):
        if self.process.poll() is not None:
            raise WindowGone(self.process.returncode)

    def close(self):
        """Only its own: the Ghostty it started, the tmux server on its socket."""
        if self.process and self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(5)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()
        self.process = self.window = None
        if (self.folder / "in.sh").is_file():
            self.tmux("kill-server", check=False)

    def wear(self, preset, texts, color, font):
        """The window in a pair of the page."""
        main, fx = f"{preset['id']}.glsl", self.fx / "shaders/fx"
        self.switch("off")
        for name, text in texts.items():
            text = frozen(text, preset["time"], preset.get("rest"))
            if font:
                text = fitted(text, font)
            if color:
                text = marking(text, preset["id"], color["theme"])
            (fx / name).write_text(dressed(text, preset["id"], color, font) if name == main else text)
        for suffix in ("", ".json", "-license.txt"):
            source = (color["theme"] if color else ROOT / "shaders/fx/themes") / (preset["id"] + suffix)
            (fx / "themes" / source.name).unlink(missing_ok=True)
            if source.is_file():
                shutil.copyfile(source, fx / "themes" / source.name)
        self.switch(preset["id"])
        self._show(", ".join(["FX pick: " + preset.get("name", preset["id"]), *(entry.get("name", entry["id"]) if entry else "now" for entry in (color, font))]))

    def wear_own(self, preset, variant, title):
        """The window in a preset as this checkout has it."""
        self.switch("off")
        self.switch(preset, variant)
        self._show(f"FX test: {title}")

    def _show(self, title):
        """What was switched to, in the window, under that title and the app's name."""
        self.alive()
        self.process.send_signal(signal.SIGUSR2)  # reads its config again
        self._title(title)
        self.tmux("send-keys", "-t", "fish", "C-c")
        for app in self.apps:
            if app in PRINTS and app != "status":
                self._print(app)
        pause(0.1)
        self.tmux("send-keys", "-t", "fish", "C-e", "C-u")
        pause(0.1)
        self.tmux("send-keys", "-t", "fish", "clear; lsd -la; git log --oneline --graph -6", "Enter")
        pause(1.2)
        self.tmux("send-keys", "-t", "fish", 'git commit --amend -m "a quoted text" # comment')
        if "btop" in self.apps:  # and hunk: they take longer to draw
            pause(1)

    def _title(self, title):
        self.tmux("set-option", "-g", "set-titles", "on", ";", "set-option", "-g", "set-titles-string", title.replace("#", "##") + " · #W")

    def _print(self, app):
        folder, command = PRINTS[app]
        self.tmux("respawn-window", "-k", "-t", app, "-c", self.home / folder, command)

    def picture(self, tries=40):
        """The window now. One equal to the picture before was not drawn anew."""
        from PIL import Image
        file = self.folder / "shot.png"
        for _ in range(tries):
            wait_awake()
            self.alive()
            file.unlink(missing_ok=True)
            subprocess.run(["screencapture", "-x", "-o", f"-l{self.window[0]}", str(file)], capture_output=True)
            if file.is_file() and awake():
                with Image.open(file) as opened:
                    image = opened.convert("RGB")
                width = (window_of(self.process.pid) or self.window)[1]  # smaller while it opened
                if image.width % round(width):  # shrunken, as in Mission Control
                    pause(0.4)
                    continue
                code = hashlib.md5(image.tobytes()).digest()
                if code != self.last:
                    self.last = code
                    return image.crop((0, round(TITLE_BAR * image.width / width), image.width, image.height))
            pause(0.4)
        raise TimeoutError("the window does not draw")

    def pictures(self):
        shots = {}
        for app in self.apps:
            self.tmux("select-window", "-t", app)
            pause(0.45)
            if app == "status":  # only now has its pane the size of the font: narrower, its lines wrap
                self._print(app)
                pause(0.8)
            shots[app] = self.picture()
        return shots


def leftovers(what, pid=None, fonts=None):
    """What a run that was killed would leave behind, kept in a file: "add" to
    it, or "clear" it, ending what is still there and is certainly ours."""
    file = WORK / "running.json"
    with leftovers.lock:
        left = json.loads(file.read_text()) if file.is_file() else dict(pids=[], fonts=[])
        if what == "add":
            left["pids"] += [pid] if pid else []
            left["fonts"] += fonts or []
            file.write_text(json.dumps(left))
            return
        for pid in left["pids"]:
            if f"--config-file={WORK}/" in command_of(pid):
                os.kill(pid, signal.SIGTERM)
        if left["fonts"]:
            left_fonts = Fonts()
            left_fonts.files = [Path(name) for name in left["fonts"]]
            left_fonts.remove()
        file.unlink(missing_ok=True)


leftovers.lock = threading.Lock()


# ---------- a run ----------

def shoot_preset(preset, todo, home, page, opening, problems):
    """The pairs of a preset, in a window of its own."""
    texts, todo, bad, closed, crashes = sources(preset), list(todo), set(), 0, {}
    while todo:
        color, font = todo[0]
        if font and font["id"] in bad:
            todo.pop(0)
            continue
        pair = pair_name(preset, color, font)
        try:
            if not home.window or home.process.poll() is not None:
                if not home.open(opening):
                    raise WindowGone(0)
            home.wear(preset, texts, color, font)
            page.add(pair, home.pictures())
        except (WindowGone, TimeoutError) as error:
            home.close()
            if isinstance(error, WindowGone) and not error.crashed:
                closed += 1
                if closed == 4:
                    problems.append(f"{preset['name']}: its window did not stay open, {len(todo)} pairs left")
                    return
                say(f"{preset['name']}: no window, or somebody closed it: opening it again")
                continue
            if font and isinstance(error, WindowGone):
                bad.add(font["id"])
                page.fault(preset["id"], font["id"], "Crashes Ghostty.")
                problems.append(f"{preset['name']}: Ghostty crashes with the font {font['name'] if 'name' in font else font['family']} ({error}, at {pair}): left out")
                say(problems[-1])
                continue
            crashes[pair] = crashes.get(pair, 0) + 1
            if crashes[pair] == 2:
                problems.append(f"{pair}: {error}, twice: left out")
                say(problems[-1])
                todo.pop(0)
            continue
        closed = 0
        todo.pop(0)
        say(f"{pair}, {len(todo)} to go for {preset['name']}")


@contextmanager
def session():
    """The one run at a time that may open windows; gives the fonts to add to."""
    WORK.mkdir(exist_ok=True)
    import shader
    if shader.measuring():
        raise SystemExit("a measuring run is going: no test windows until it is done")
    guard = open(WORK / "lock", "w")
    try:
        fcntl.flock(guard, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        raise SystemExit("another look-preview is running")
    leftovers("clear")
    fonts = Fonts()
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, lambda *_: stop.set())
    # ends with this process, however that ends
    caffeinate = subprocess.Popen(["caffeinate", "-dims", "-w", str(os.getpid())])
    try:
        yield fonts
    finally:
        fonts.remove()
        leftovers("clear")
        caffeinate.terminate()
        guard.close()


def shoot(group, only, again, windows):
    page, problems = Page(group), []
    for name in only:
        if name not in [preset["id"] for preset in group["presets"]]:
            raise SystemExit(f"no {name} in the group")
    if again:
        for preset in group["presets"]:
            for pair in (pair_name(preset, *pair) for pair in pairs(preset) if not only or preset["id"] in only):
                page.record.pop(pair, None)
    page.write()
    homes = []
    with session() as fonts:
        try:
            files = [file for preset in group["presets"] for font in preset["fonts"]
                     if (preset["id"], font["id"]) not in page.faults for file in font["files"]]
            leftovers("add", fonts=[str(file) for file in files])
            fonts.add(files)
            jobs = []
            for preset in group["presets"]:
                for font in preset["fonts"]:
                    key = (preset["id"], font["id"])
                    if key in page.faults or not fonts.known(font["family"]):
                        if key not in page.faults:
                            page.fault(*key, "macOS does not know this font.")
                        problems.append(f"{preset['name']}: {font.get('name', font['family'])} left out: {page.faults[key]}")
                        say(problems[-1])
                todo = [(color, font) for color, font in pairs(preset) if not page.done(pair_name(preset, color, font))
                        and not (font and (preset["id"], font["id"]) in page.faults)]
                if todo and (not only or preset["id"] in only):
                    jobs.append((preset, todo))
            count = sum(len(todo) for _, todo in jobs)
            say(f"{count * len(APPS)} pictures to take" + (f" of {len(jobs)} presets" if count else ""), "for", page.out / "index.html")
            if jobs:
                pixels_per_point()  # pyobjc looks functions up at first use, which two threads must not do at once
            opening, free = threading.Lock(), [Home(WORK / str(i + 1)) for i in range(min(windows, len(jobs)))]
            homes += free

            def work(job):
                home = free.pop()
                try:
                    home.make()
                    shoot_preset(*job, home, page, opening, problems)
                except Stopped:
                    pass
                except BaseException as error:  # the other presets go on
                    if not stop.is_set():
                        problems.append(f"{job[0]['name']}: {error}")
                        say(problems[-1])
                finally:
                    home.close()
                    free.append(home)

            with ThreadPoolExecutor(max(1, len(homes))) as pool:
                list(pool.map(work, jobs))
        finally:
            for home in homes:
                home.close()
    missing = sum(not page.done(pair) for pair in page.wanted)
    say("stopped," if stop.is_set() else "done,", f"{(len(page.wanted) - missing) * len(APPS)} of {len(page.wanted) * len(APPS)} pictures on {page.out / 'index.html'}")
    for problem in problems:
        print("-", problem)
    return bool(problems) or stop.is_set()


def overview(rows, file):
    """All pictures of a run at half their size, a block for each look:
    rows are (title, [(what, picture)])."""
    from PIL import Image, ImageDraw, ImageFont
    across, gap = 4, 12
    big, small = (ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", size) for size in (40, 24))
    width, height = (max(getattr(picture, side) for _, shots in rows for _, picture in shots) // 2 for side in ("width", "height"))
    heights = [70 + -(-len(shots) // across) * (height + 36 + gap) for _, shots in rows]
    out = Image.new("RGB", (across * (width + gap) + gap, sum(heights)), (45, 45, 45))
    draw, top = ImageDraw.Draw(out), 0
    for (title, shots), tall in zip(rows, heights):
        draw.text((gap, top + 14), title, font=big, fill="white")
        for i, (what, picture) in enumerate(shots):
            x, y = gap + i % across * (width + gap), top + 70 + i // across * (height + 36 + gap)
            draw.text((x, y + 2), what, font=small, fill=(255, 212, 120))
            out.paste(picture.resize((picture.width // 2, picture.height // 2)), (x, y + 34))
        top += tall
    out.save(file)


def apps(names, out):
    """Every app in the presets asked for, one window for all."""
    import shader
    asked = [(preset, variant, shader.titled(preset, variant)) for preset, variant in shader.asked(names)]
    out = Path(out).expanduser().resolve() if out else shader.LOOK_DIR.parent / "apps"
    out.mkdir(parents=True, exist_ok=True)
    rows, problems, fonts = [], [], Fonts()
    with session():
        home = Home(WORK / "1", EVERY)
        try:
            # those that come with the shaders, which nobody may have installed yet
            fonts.add([file for preset, *_ in asked if (font := shader.preset_font(preset))
                       for file in shader.switcher()["font_files"](font, shader.SHADERS / "fx")
                       if not (Path.home() / "Library/Fonts" / file.name).exists()])
            home.make()
            for preset, variant, title in asked:
                for last in (False, True):
                    try:
                        if not home.window and not home.open(threading.Lock()):
                            raise WindowGone(0)
                        home.wear_own(preset, variant.id, title)
                        shots = home.pictures()
                        break
                    except (WindowGone, TimeoutError) as error:
                        home.close()
                        if last:
                            problems.append(f"{title}: {error}, twice: left out")
                else:
                    continue
                for app, picture in shots.items():
                    picture.save(out / f"{preset}-{variant.id}-{app}.png")
                rows.append((title, [(label, shots[app]) for app, label in EVERY]))
                say(title)
        except Stopped:
            problems.append("stopped")
        finally:
            home.close()
            fonts.remove()
    if rows:
        overview(rows, out / "overview.png")
        print(out / "overview.png")
    for problem in problems:
        print("-", problem)
    return bool(problems)


def bold(names, out):
    """SAMPLE in each preset, a window for each kind of display side by side."""
    import shader
    from PIL import Image, ImageDraw, ImageFont
    names = [preset for preset in dict.fromkeys(name.partition(":")[0] for name in names)]
    out = Path(out).expanduser().resolve() if out else shader.LOOK_DIR.parent / "bold"
    out.mkdir(parents=True, exist_ok=True)
    scales, shots, problems, opening, fonts = display_scales(), {}, [], threading.Lock(), Fonts()
    pixels_per_point()  # as in shoot()

    def work(scale):
        home = Home(WORK / str(scale), [("fish", "fish"), ("nvim", "nvim")], scale)
        try:
            home.make()
            home.open(opening)
            for preset in names:
                # ghostty-fx sets the main display's size: here both are this one's
                file, font = home.fx / f"shaders/fx/{preset}.glsl", shader.preset_font(preset)
                if font:
                    size = font["sizes"][scale]
                    file.write_text(re.sub(r"^(// ghostty-fx-font: [^;]+; )2x [\d.]+ pt; 1x [\d.]+ pt", rf"\g<1>2x {size:g} pt; 1x {size:g} pt",
                                           file.read_text(), flags=re.M))
                home.wear_own(preset, "full", f"bold in {shader.label(ROOT / f'shaders/fx/{preset}.glsl')}")
                home.tmux("kill-window", "-t", "sample", check=False)
                home.tmux("new-window", "-d", "-n", "sample", "sh", "-c", SAMPLE)
                home.tmux("select-window", "-t", "sample")
                pause(1.2)
                shots[preset, scale] = home.picture()
        except (Stopped, WindowGone, TimeoutError, SystemExit, subprocess.SubprocessError) as error:
            problems.append(f"{scale}x: {error!r}")
        finally:
            home.close()

    with session():
        try:
            fonts.add([file for preset in names if (font := shader.preset_font(preset))
                       for file in shader.switcher()["font_files"](font, shader.SHADERS / "fx")
                       if not (Path.home() / "Library/Fonts" / file.name).exists()])
            with ThreadPoolExecutor(len(scales)) as pool:
                list(pool.map(work, scales))
        finally:
            fonts.remove()
    wide, tall, head = 1000, 520, 40
    sheet = Image.new("RGB", ((wide + 10) * len(scales), (tall + head) * len(names)), (45, 45, 45))
    draw, face = ImageDraw.Draw(sheet), ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 26)
    for (preset, scale), picture in shots.items():
        x, y = scales.index(scale) * (wide + 10), names.index(preset) * (tall + head)
        draw.text((x + 8, y + 5), f"{preset}, " + ("built-in" if scale > 1 else "monitor, twice its size"), font=face, fill=(255, 212, 120))
        grow = 2 if scale == 1 else 1
        sheet.paste(picture.crop((0, 0, wide // grow, tall // grow)).resize((wide, tall), Image.NEAREST), (x, y + head))
    sheet.save(out / "bold.png")
    print(out / "bold.png")
    for problem in problems + [f"no display for {what}" for scale, what in ((1, "the monitors' size"), (2, "the built-in size")) if scale not in scales]:
        print("-", problem)
    return bool(problems)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=("apps", "bold", "shoot", "page", "check"))
    parser.add_argument("names", nargs="+", metavar="PRESET | GROUP.json")
    parser.add_argument("--out", metavar="FOLDER")
    parser.add_argument("--only", action="append", default=[], metavar="PRESET")
    parser.add_argument("--again", action="store_true")
    parser.add_argument("--windows", type=int, choices=range(1, 5), default=3)
    args = parser.parse_args()
    if args.command == "apps":
        return apps(args.names, args.out)
    if args.command == "bold":
        return bold(args.names, args.out)
    if len(args.names) > 1:
        parser.error("one GROUP.json")
    group = read_group(args.names[0])
    if args.command == "shoot":
        return shoot(group, args.only, args.again, args.windows)
    if args.command == "page":
        Page(group).write()
        print(group["out"] / "index.html")
        return 0
    faults = faulty_fonts(group)
    for (preset, font), fault in faults.items():
        print(f"{preset}, {font}: {fault}")
    print(f"{sum(len(pairs(preset)) for preset in group['presets']) * len(APPS)} pictures in all")
    return bool(faults)


if __name__ == "__main__":
    sys.exit(main())
