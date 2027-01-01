"""A preset's colors in the running programs, and in those started later.

A preset may bring a theme: a table of colors by Catppuccin's names
(shaders/fx/themes). ghostty-fx puts its part for Ghostty into fx.conf
(ghostty_lines) and has Look carry the rest over. Nothing is known about the
apps' configs but the normal look's colors: each is replaced wherever an app
holds it, and put back later.

- tmux: in the options of every running server, and in the fzf options that
  its popups inherit. What was there is kept in fx-theme/state.json.
- nvim: Catppuccin with another palette, in every running one (nvim-look.lua),
  and over it a color scheme's own highlights, where the preset brings one.
- fish: a universal variable, ghostty_fx_colors, names a script to source,
  "off" takes it back. Every open shell sees it change, if its config has the
  function for it (see "Themes" in README.md).
- Files that apps read as they start: copies, for the "file" and "look"
  lines of ~/.config/ghostty/fx-colors. A running btop reads its again.
- bat and delta: the themes in bat's cache, which both read, built from those in
  bat's config folder.

What starts later reads fx-theme/: nvim.lua, for nvim's config to run,
colors.json, for scripts with colors of their own, and fish's variable. A new
tmux server calls "ghostty-fx theme" from its config.

Hammerspoon starts ghostty-fx with the system's Python (3.9), a bare PATH and
no language set.
"""

import contextlib
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import threading
import time

NVIM = Path(__file__).resolve().parent / "nvim-look.lua"
# Ghostty's 16 colors, as Catppuccin's own terminal themes assign them, but for
# the bright red and green: diff tools that have only these 16 (difftastic) draw
# removed and added text in them
ANSI = ("surface1 red green yellow blue pink teal subtext1 "
        "overlay1 removed_text added_text yellow blue pink teal text").split()
FISH = {
    "normal": "text", "command": "marked", "param": "flamingo", "keyword": "mauve", "quote": "green",
    "redirection": "pink", "end": "peach", "comment": "overlay1", "error": "red", "gray": "overlay0",
    "selection": "bg selection", "search_match": "bg menu", "option": "green", "operator": "pink",
    "escape": "maroon", "autosuggestion": "overlay0", "cancel": "red", "cwd": "yellow", "user": "teal",
    "host": "blue", "host_remote": "green", "status": "red",
    "pager_progress": "overlay0", "pager_prefix": "pink", "pager_completion": "text", "pager_description": "overlay0",
    # the entry picked in the menu is on search_match's color, where overlay0 is too dim
    "pager_selected_completion": "bold menu_text", "pager_selected_prefix": "bold menu_text",
    "pager_selected_description": "text",
}
# Of the other 240 those that apps without colors of their own (tig) draw bars with, as
# the 16 have none for it: a selected line, and what changed in an added or removed one.
SLOTS = {60: "selection", 22: "added_part", 52: "removed_part"}
# What a theme's "cursive" line may name beside those: file names in lsd and ls, by
# their key in LS_COLORS, and the folder in the prompt of fish's Pure
CURSIVE_FILES = {"folder": "di", "link": "ln", "program": "ex"}
CURSIVE_PROMPT = {"prompt": "pure_color_primary"}
# How long Ghostty takes from the reload to its first frame in the new look, in
# seconds; all else draws at once and waits for it. About 40 ms, and 170 where
# macOS compiles the shader for the first time.
LAG, FIRST_LAG = 0.03, 0.16


def program(name):
    """Where a program is, also with the bare PATH Hammerspoon has."""
    more = ["/opt/homebrew/bin", "/usr/local/bin", str(Path.home() / ".local/bin")]
    return shutil.which(name, path=os.pathsep.join([os.environ.get("PATH", ""), *more]))


def read(path):
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return None


def write(path, text):
    """Write a file in one go."""
    fd, name = tempfile.mkstemp(dir=path.parent)
    with os.fdopen(fd, "w", encoding="utf-8") as file:
        file.write(text)
    if path.exists():
        shutil.copymode(path, name)
    os.replace(name, path)


# ---------- the tables ----------

QUIET = 0.27  # the luminance of tmux's CPU and date icons, at most: about as bright as the tabs' numbers


def lines(text):
    return [line.split() for line in text.splitlines() if line.strip() and not line.startswith("#")]


def parse_theme(text):
    """A preset's table: name -> color. What of tmux's bar it leaves out: the
    session name is green like its icon, the CPU's and the date's icons are its
    yellow and sapphire, toned down. Warnings are its yellow, errors its red, and
    what lies between them is halfway. The entry picked in a menu is halfway
    between a panel and a selection, its text the normal one."""
    theme = {}
    for words in lines(text):
        if words[0] in ("cursive", "code", "list"):
            continue
        if len(words) != 2 or not re.fullmatch(r"[0-9a-f]{6}", words[1]) or words[0] in theme:
            raise ValueError(f"not a line of a theme (name, color): {' '.join(words)}")
        theme[words[0]] = words[1]
    if "green" in theme:
        theme.setdefault("session", theme["green"])
    for name, source in (("cpu", "yellow"), ("date", "sapphire")):
        if source in theme and "surface0" in theme:
            theme.setdefault(name, quiet(theme[source], theme["surface0"]))
    if "yellow" in theme and "red" in theme:
        warning, error = theme.setdefault("warning", theme["yellow"]), theme.setdefault("error", theme["red"])
        theme.setdefault("high", mix(warning, error, 50))
    if "surface0" in theme and "selection" in theme:
        theme.setdefault("menu", mix(theme["surface0"], theme["selection"], 50))
    if "text" in theme:
        theme.setdefault("menu_text", theme["text"])
    return theme


def parse_code(text):
    """What bat and delta draw code in where that is not the name's color, from a
    table's lines "code NAME COLOR": name -> color."""
    found = {}
    for words in lines(text):
        if words[0] == "code":
            if len(words) != 3 or not re.fullmatch(r"[0-9a-f]{6}", words[2]) or words[1] in found:
                raise ValueError(f"not a line about code (code NAME COLOR): {' '.join(words)}")
            found[words[1]] = words[2]
    return found


LISTED = ("folder", "small", "medium", "large")


def parse_list(text):
    """The colors of lsd's folders and of its file sizes, where they are not the
    names' (blue; green, yellow and peach), from a table's lines "list NAME COLOR"."""
    found = {}
    for words in lines(text):
        if words[0] == "list":
            if len(words) != 3 or words[1] not in LISTED or not re.fullmatch(r"[0-9a-f]{6}", words[2]) or words[1] in found:
                raise ValueError(f"not a line about lists (list {'|'.join(LISTED)} COLOR): {' '.join(words)}")
            found[words[1]] = words[2]
    return found


# In lsd's lists the names are brightest, then size and age; permissions, owner, group
# and git matter less. How bright each may be, as a share of the dimmer of a folder's
# and a plain file's name: more a big file and what git has to say, least what says
# nothing (no permission, nothing for git).
DIM = {"": 0.38, "size": 0.55, "size small": 0.42, "size medium": 0.64, "size large": 0.9, "date hour-old": 0.75, "date day-old": 0.62, "date older": 0.5,
       "user": 0.38, "group": 0.32, "permission no-access": 0.28, "git-status": 0.7,
       "git-status default": 0.28, "git-status unmodified": 0.28, "git-status ignored": 0.28}
# A size's three colors (up to KB, MB, and from GB on) are the preset's own, told
# apart at a glance, in tones the other columns leave free.
SIZES = ("small", "medium", "large")
# Age is one color, stronger the more recent: how gray each step is, in percent. lsd
# has these three, and says "an hour ago" on both sides of the first.
AGES = {"hour-old": 0, "day-old": 45, "older": 90}
VIVID = 70  # how far apart the newest one's red, green and blue are, at least, if the theme has such a color
NEAR = 8  # how far off marked text's line from the background, in steps of 255


def marks(theme, scheme):
    """The colors of marked text: the theme's, and that of functions in nvim."""
    function = json.loads(scheme or "{}").get("Function", {}).get("fg", "")[1:]
    return [color for color in (theme.get("marked"), function) if color]


def like_marked(color, marked, ground):
    """Whether it is marked text's color blended with the background, as in the soft
    edges of its letters: an effect would light it up."""
    ground, marked, at = ([int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in (ground, marked, color))
    line, off = ([c - g for c, g in zip(end, ground)] for end in (marked, at))
    share = sum(a * b for a, b in zip(line, off)) / sum(a * a for a in line)
    # at half coverage, the least an effect takes: a letter's own edges come closer to the line
    return share > 0.3 and sum((a - share * b) ** 2 for a, b in zip(off, line)) ** 0.5 / share / 2 < NEAR


def colorful(color):
    channels = [int(color[i:i + 2], 16) for i in (0, 2, 4)]
    return max(channels) - min(channels)


def in_list(section, key, color, theme, names):
    """A color of one of lsd's columns, by these rules. names: how bright those are."""
    if section in ("size", "date"):
        seen = names * (DIM[f"date {key}"] - 0.02 if key in AGES else DIM["size small"] - 0.02)
        color = lit(color, seen)
    return dimmed(color, theme["base"], names * DIM.get(f"{section} {key}", DIM.get(section, DIM[""])))


def listing(text, theme, listed, marked=()):
    """lsd's color file, in the look's colors, by these rules. marked: what none may look like."""
    names = min(luminance(listed.get("folder", theme["blue"])), luminance(theme["text"]))
    section, out, owner = "", [], re.search(r"""^user: *["']?#([0-9a-fA-F]{6})""", text, re.M)
    looks_marked = lambda color: any(like_marked(color, mark, theme["base"]) for mark in marked)
    step = lambda color, key: in_list("date", key, mix(color, theme["subtext0"], AGES[key]), theme, names)
    # age's color: the more colorful of the two recent ones, or one of the theme's where
    # they are pale, if none of its steps looks marked
    ages = sorted(re.findall(r"""^ +(?:hour|day)-old: *["']?#([0-9a-fA-F]{6})""", text, re.M), key=colorful, reverse=True)
    ages += [theme[name] for name in ("peach", "yellow", "pink", "mauve", "green", "teal") if ages and name in theme]
    fit = [color for color in ages if not any(looks_marked(step(color, key)) for key in AGES)] or ages
    vivid = lambda color: colorful(step(color, "hour-old"))
    age = next((color for color in fit if vivid(color) >= VIVID), max(fit, key=vivid, default=None))
    for line in text.split("\n"):
        if found := re.fullmatch(r"""( *)([\w-]+):(?: *["']?#([0-9a-fA-F]{6})["']?)? *""", line):
            indent, key, color = found.groups()
            section = section if indent else key
            if color:
                if section == "size" and key in SIZES:
                    color = listed.get(key, color)
                if section in ("user", "group"):  # they belong together: one tint, little of it
                    color = mix(theme["subtext0"], owner[1] if owner else color, 30)
                elif section == "date" and key in AGES:
                    color = mix(age or color, theme["subtext0"], AGES[key])
                # the grayer, the less like marked text
                tries = [in_list(section, key, mix(color, theme["subtext0"], gray), theme, names) for gray in range(0, 101, 10)]
                line = f'{indent}{key}: "#{next((new for new in tries if not looks_marked(new)), tries[-1])}"'
        out.append(line)
    return "\n".join(out)


def parse_cursive(text):
    """What the shell draws in italics, from a table's line "cursive NAME...": for
    fonts whose italics are a hand of their own."""
    names = [name for words in lines(text) if words[0] == "cursive" for name in words[1:]]
    unknown = [name for name in names if name not in {**FISH, **CURSIVE_FILES, **CURSIVE_PROMPT}]
    if unknown:
        raise ValueError(f"nothing in the shell to draw cursive: {' '.join(unknown)}")
    return names


def mix(a, b, percent):
    return "".join(f"{round(int(a[i:i + 2], 16) + (int(b[i:i + 2], 16) - int(a[i:i + 2], 16)) * percent / 100):02x}"
                   for i in (0, 2, 4))


def luminance(color):
    """0 to 1, as contrast is worked out from."""
    r, g, b = (int(color[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return sum(k * (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4) for k, c in ((0.2126, r), (0.7152, g), (0.0722, b)))


def lit(color, least):
    """A color as much brighter as it takes: itself up to its full strength, and
    only then toward white, which washes it out."""
    channels = [int(color[i:i + 2], 16) for i in (0, 2, 4)]
    full = "".join(f"{round(value * 255 / max(*channels, 1)):02x}" for value in channels)
    steps = [(a, b, percent) for a, b in ((color, full), (full, "ffffff")) for percent in range(101)]
    return next((new for step in steps if luminance(new := mix(*step)) >= least), "ffffff")


def dimmed(color, ground, limit):
    """A color as far toward the ground as it takes to be no brighter than that."""
    return next(toned for percent in range(101) if luminance(toned := mix(color, ground, percent)) <= limit or percent == 100)


def quiet(color, panel):
    """A color as far toward the panel as it takes to be no brighter than QUIET.
    Never quite the color itself: a config read again is told by its colors."""
    return next(toned for percent in range(5, 101) if luminance(toned := mix(color, panel, percent)) <= QUIET or percent == 100)


def normal(table):
    """The normal look's own colors as a theme, without marked text: the first
    of each name, as Catppuccin Mocha is before Macchiato."""
    theme = {}
    for words in lines(table):
        if len(words) == 2:
            theme.setdefault(words[1], words[0])
    theme.pop("marked", None)
    return theme


def swaps(theme, *sources):
    """What becomes of each color of the normal look: old -> new, from the lines
    "color name [percent name]" of the sources."""
    new = {}
    for words in lines("\n".join(sources)):
        if words[0] in ("file", "look"):
            continue
        if not re.fullmatch(r"[0-9a-f]{6}", words[0]) or not (len(words) == 2 or len(words) == 4 and words[2].isdigit()):
            raise ValueError(f"not a line of colors (color, name [percent name]): {' '.join(words)}")
        missing = [name for name in words[1::2] if name not in theme]
        if missing:
            raise ValueError(f"the theme has no color {missing[0]}, for {words[0]}")
        new[words[0]] = theme[words[1]] if len(words) == 2 else mix(theme[words[1]], theme[words[3]], int(words[2]))
    return new


def menu_options(theme):
    """What fzf's options get at their end: the line picked as in fish's menu, and
    the frame, for which fzf takes a gray of its own, in no theme: some presets
    take it for marked text. This is about as bright."""
    return f" --color=bg+:#{theme['menu']},fg+:#{theme['menu_text']},border:#{mix(theme['surface2'], theme['overlay0'], 50)}" if theme else ""


MENU_OPTIONS = re.compile(r" --color=bg\+:#\w{6},fg\+:#\w{6},border:#\w{6}$")


def distinct(theme):
    """The theme with no color twice: one that two names share is a step off in
    blue for the second, which nobody sees. Else a tmux config read again in the
    look would get the wrong one back (Unknown Pleasures' text is its teal)."""
    found = {}
    for name in sorted(theme, key=lambda name: (name != "marked", name != "text")):  # these stay as they are
        color, blue = theme[name], int(theme[name][4:], 16)
        steps = sorted(range(256), key=lambda value: abs(value - blue))
        found[name] = next(new for new in (color[:4] + f"{value:02x}" for value in steps) if new not in found.values())
    return found


def files(own):
    """The lines about files in one's own colors, as (kind, from, to, words):
    "file FROM TO", a copy in the look's colors, where after TO words may
    follow, each before what it becomes in a look; "look FROM TO", which is
    empty in the normal look."""
    found = []
    for words in lines(own):
        if words[0] in ("file", "look"):
            if len(words) < 3 or len(words) % 2 == 0:
                raise ValueError(f"not a line about a file (file FROM TO [WORD NEW]...): {' '.join(words)}")
            source, to = (Path(word).expanduser() for word in words[1:3])
            found.append((words[0], source, to, list(zip(words[3::2], words[4::2]))))
    return found


def copy(kind, text, swap, words):
    """What such a file has in the look."""
    if not swap:
        return "" if kind == "look" else text
    for word, new in words:
        text = text.replace(word, new)
    return replace(text, swap)


def merged(own, given, now):
    """One's own text with what an app changed in the copy it was given: the
    lines it left alone as they were, also where two differ only in colors that
    are one in the look."""
    own, given, now = (text.split("\n") for text in (own, given, now))
    origin, found = dict(zip(given, own)), []
    for kind, start, end, first, last in difflib.SequenceMatcher(None, given, now, autojunk=False).get_opcodes():
        found += own[start:end] if kind == "equal" else [origin.get(line, line) for line in now[first:last]]
    return "\n".join(found)


def replace(text, swap):
    """The text with each color replaced, written as #rrggbb."""
    if not swap:
        return text
    return re.sub("#(" + "|".join(swap) + r")\b", lambda m: "#" + swap[m[1].lower()], text, flags=re.I)


def ghostty_lines(theme):
    """The theme as Ghostty settings."""
    theme = {"selection": theme["surface1"], **theme}  # one pushed before themes had it
    return [f"background = #{theme['base']}", f"foreground = #{theme['text']}",
            f"selection-background = #{theme['selection']}", f"selection-foreground = #{theme['text']}",
            *(f"palette = {i}=#{theme[name]}" for i, name in [*enumerate(ANSI), *SLOTS.items()])]


# ---------- tmux ----------

SCOPES = ("-s", "-g", "-gw")
ENVIRONMENT = "FZF_DEFAULT_OPTS"  # what popups inherit from the server


def tmux(socket, *args):
    # -u: without a language set it would print _ for every icon
    out = subprocess.run([program("tmux"), "-u", "-S", socket, *args], capture_output=True, encoding="utf-8", timeout=3)
    if out.returncode:
        raise ValueError(out.stderr.strip())
    return out.stdout


def tmux_sockets():
    if not program("tmux"):
        return []
    folder = Path(os.environ.get("TMUX_TMPDIR") or "/tmp") / f"tmux-{os.getuid()}"
    return sorted(str(path) for path in folder.glob("*") if path.is_socket())


def tmux_options(socket, wanted):
    """The server's options, raw, whose line matches: [scope, name, value]."""
    found = []
    for scope in SCOPES:
        names = [line.split(" ", 1)[0] for line in tmux(socket, "show-options", scope).splitlines() if wanted.search(line)]
        if names:  # all in one go; one by one takes half a second
            values = tmux(socket, *[arg for name in names for arg in ("show-options", scope + "v", name, ";")][:-1]).splitlines()
            if len(values) != len(names):  # one has several lines
                values = [tmux(socket, "show-options", scope + "v", name)[:-1] for name in names]
            found += [[scope, name, value] for name, value in zip(names, values)]
    with contextlib.suppress(ValueError):  # not set
        found.append(["env", ENVIRONMENT, tmux(socket, "show-environment", "-g", ENVIRONMENT)[:-1].partition("=")[2]])
    return found


def tmux_set(socket, options):
    """In as few commands as tmux takes (16 KB each), so the bar is drawn once."""
    args, size = [], 0
    for scope, name, value in options:
        # a ; at the end would end the command
        command = [*(("set-environment", "-g") if scope == "env" else ("set-option", scope)), "--", name, re.sub(r";$", r"\;", value)]
        length = sum(len(arg.encode()) + 1 for arg in command) + 2
        if args and size + length > 15000:
            tmux(socket, *args)
            args, size = [], 0
        args += [";"] * bool(args) + command
        size += length
    if args:
        tmux(socket, *args)


def tmux_plan(socket, known, swap, back, menus=""):
    """What to set in a server for the new look: its entry for the state, or
    None where there is nothing to do. An option counts as changed by us while
    it still has a value we gave it; else its config was read again, and what
    it has now is its own. Its own can hold the theme's colors: those a config
    works out from options still in the theme, in an option it did not have
    before too, and the fzf colors of the themed shell it was started from.
    back turns them into the normal ones. menus is what fzf's options get (menu_options)."""
    pid = tmux(socket, "display-message", "-p", "#{pid}").strip()
    known = known if known and known["pid"] == pid else dict(pid=pid, options=[])
    ours = {(scope, name): (was, given) for scope, name, was, given in known["options"]}
    colors = {*swap, *back}
    options = []
    for scope, name, value in tmux_options(socket, re.compile("#(" + "|".join(colors) + r")\b", re.I)) if colors else []:
        was, given = ours.get((scope, name), (None, []))
        if value not in given:
            was = replace(value, back) if ours or scope == "env" else value
            was = MENU_OPTIONS.sub("", was) if scope == "env" else was
        new = replace(was, swap) + (menus if scope == "env" else "")
        if new != value or new != was:
            options.append([scope, name, was, [value, new]])
    return dict(pid=pid, options=options) if options else None


# ---------- nvim ----------

# In a headless nvim of its own, one per nvim, so that one that hangs holds up
# nobody: has the nvim prepare, and on a line on stdin switch. One that waits in
# a prompt would answer only after it: it is told to follow then, on its own.
CLIENT = r"""
local ok, channel = pcall(vim.fn.sockconnect, "pipe", arg[1], { rpc = true })
if not ok then return print("gone") end
local code, colors = io.open(arg[2]):read("*a"), io.open(arg[3]):read("*a")
local function ask(step) return vim.rpcrequest(channel, "nvim_exec_lua", code, { step, colors }) end
if vim.rpcrequest(channel, "nvim_get_mode").blocking then
  vim.rpcnotify(channel, "nvim_exec_lua", code, { "follow", colors })
  vim.wait(200) -- until it is sent
  return print("follows later")
end
local ready = ask("prepare")
print(ready) io.stdout:flush()
if ready == "ready" and io.read() then print(ask("go")) end
"""


def nvim_sockets():
    if not program("nvim"):
        return []
    run = os.environ.get("XDG_RUNTIME_DIR")
    folder = Path(run or tempfile.gettempdir())
    return sorted(str(path) for path in folder.glob("nvim.*.0" if run else "nvim.*/*/nvim.*.0") if path.is_socket())


class Nvims:
    def __init__(self, swap, scheme):
        self.folder = Path(tempfile.mkdtemp(prefix="ghostty-fx-"))
        (self.folder / "client.lua").write_text(CLIENT, encoding="utf-8")
        (self.folder / "colors").write_text(nvim_colors(swap, scheme), encoding="utf-8")
        # its own socket out of the way of those looked for
        self.clients = [subprocess.Popen(
            [program("nvim"), "--clean", "--headless", "--listen", f"{self.folder}/{number}", "-l",
             f"{self.folder}/client.lua", socket, str(NVIM), f"{self.folder}/colors"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8")
            for number, socket in enumerate(nvim_sockets())]

    def ready(self):
        end = time.monotonic() + 2
        said = [(client, line(client, end)) for client in self.clients]
        self.waiting = [client for client, what in said if what == "ready"]

    def go(self):
        for client in self.waiting:
            tell(client)

    def finish(self):
        end = time.monotonic() + 3
        for client in self.waiting:
            line(client, end)
        for client in self.clients:
            client.kill()
            client.communicate()
        shutil.rmtree(self.folder, ignore_errors=True)


def line(client, end):
    """The client's next line; it is ended where that takes too long."""
    timer = threading.Timer(max(end - time.monotonic(), 0.01), client.kill)
    timer.start()
    said = client.stdout.readline().strip()
    timer.cancel()
    return said


def tell(client):
    with contextlib.suppress(OSError):  # gone
        client.stdin.write("go\n")
        client.stdin.flush()


def nvim_colors(swap, scheme):
    colors = dict(swap={"#" + old: "#" + new for old, new in swap.items()}, scheme=json.loads(scheme or "{}"))
    return json.dumps(colors) if swap else ""


def nvim_script(swap, scheme):
    """For a new nvim's config to run, once its colorscheme is set."""
    return ("-- Written by ghostty-fx: the colors of the look that is on\n"
            f"local look = loadfile({json.dumps(str(NVIM))})\n"
            f"if look then look('start', [==[{nvim_colors(swap, scheme)}]==]) end\n")


# ---------- fish ----------

def fish_script(theme, swap, cursive=(), listed=None):
    """For one shell, to be sourced there: the colors of its command line, and
    in the variables other programs take theirs from."""
    colors = []
    for role, name in FISH.items():
        value = ("--background=" if name.startswith("bg ") else "") + theme[name.split()[-1]] + (" --bold" if name.startswith("bold ") else "") + (" --italics" if role in cursive else "")
        variable = f"fish_pager_color_{role[6:]}" if role.startswith("pager_") else f"fish_color_{role}"
        colors.append(f"    __ghostty_fx_set {variable} {value}")
    # in one word, as a control sequence, which Pure takes too: its own setup, read
    # again in a shell with the look on, fails at a color of two
    colors += [f"""    set -q {name}; and functions -q _pure_set_color; and not string match -q -- '*'(set_color --italics) "${name}"
    and __ghostty_fx_set {name} (_pure_set_color {name})(set_color --italics)""" for word, name in CURSIVE_PROMPT.items() if word in cursive]
    files = "|".join(key for word, key in CURSIVE_FILES.items() if word in cursive)
    # after the 0 that vivid starts each with, as that ends italics
    slanted = files and ("\n    set -q LS_COLORS; and __ghostty_fx_set LS_COLORS (string replace -ar -- "
                         f"'(^|:)({files})=(0;)?(3;)?' '$1$2=${{3}}3;' $LS_COLORS)")
    decimal = lambda color: ";".join(str(int(color[i:i + 2], 16)) for i in (0, 2, 4))
    folders = listed and "folder" in listed and ("\n    set -q LS_COLORS; and __ghostty_fx_set LS_COLORS (string replace -r -- "
                                                 f"'(^|:)di=[^:]*' '${{1}}di=0;38;2;{decimal(listed['folder'])}' $LS_COLORS)")
    hexes = " ".join(f"'#{old}' '#{new}'" for old, new in swap.items())
    decimals = " ".join(f"'2;{decimal(old)}' '2;{decimal(new)}'" for old, new in swap.items())
    return f"""# Written by ghostty-fx. For the shell at hand: source {{this file}} [off]
if test "$argv[1]" = off
    for saved in (set -gn | string match '__ghostty_fx_was_*')
        set -l name (string replace __ghostty_fx_was_ '' $saved)
        if test -n "$$saved"
            set -g $name $$saved
        else # it was not set
            set -eg $name
        end
        set -e $saved
    end
else
    function __ghostty_fx_set
        set -q __ghostty_fx_was_$argv[1]; or set -g __ghostty_fx_was_$argv[1] $$argv[1]
        set -g $argv[1] $argv[2..]
    end
    # each pair's first color by its second; one that is not there costs nothing
    function __ghostty_fx_swap
        set -l value $$argv[1]
        for i in (seq 2 2 (count $argv))
            set -l new (math $i + 1)
            string match -q "*$argv[$i]*" -- "$value"; and set value (string replace -a -- $argv[$i] $argv[$new] $value)
        end
        __ghostty_fx_set $argv[1] $value
    end
{chr(10).join(colors)}
    set -q FZF_DEFAULT_OPTS; and __ghostty_fx_swap FZF_DEFAULT_OPTS {hexes}
    set -q FZF_DEFAULT_OPTS; and __ghostty_fx_set FZF_DEFAULT_OPTS "$FZF_DEFAULT_OPTS{menu_options(theme)}"
    set -q LS_COLORS; and __ghostty_fx_swap LS_COLORS {decimals}{folders or ""}{slanted}
    functions -e __ghostty_fx_set __ghostty_fx_swap
end
"""


class Fishes:
    """Tells every open fish at once. The one that sets the variable starts
    ahead, as that takes longest."""

    def __init__(self, script):
        change = "set -U ghostty_fx_colors $argv[1]" if script else "set -Ue ghostty_fx_colors"
        fish = program("fish")
        self.client = fish and subprocess.Popen(
            [fish, "-c", f"echo ready; read -l line; {change}", str(script or "")],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, encoding="utf-8")

    def ready(self):
        if self.client:
            line(self.client, time.monotonic() + 2)

    def go(self):
        if self.client:
            tell(self.client)

    def finish(self):
        if self.client:
            try:
                self.client.communicate(timeout=3)
            except (subprocess.TimeoutExpired, OSError, ValueError):
                self.client.kill()
                self.client.wait()


# ---------- bat, delta ----------

class Bat:
    """The themes in bat's cache, built anew from those in its config folder,
    with the look's colors. Left alone without such a cache."""

    def __init__(self, swap):
        self.client = None
        source = Path(os.environ.get("BAT_CONFIG_DIR") or Path.home() / ".config/bat") / "themes"
        self.cache = Path(os.environ.get("BAT_CACHE_PATH") or Path.home() / ".cache/bat") / "themes.bin"
        if not program("bat") or not source.is_dir() or not self.cache.is_file():
            return
        self.folder = Path(tempfile.mkdtemp(prefix="ghostty-fx-"))
        (self.folder / "from/themes").mkdir(parents=True)
        for theme in source.glob("**/*.tmTheme"):
            with contextlib.suppress(OSError, UnicodeError):  # one bat can't read either
                (self.folder / "from/themes" / theme.name).write_text(replace(theme.read_text(encoding="utf-8"), swap), encoding="utf-8")
        self.client = subprocess.Popen(
            [program("bat"), "cache", "--build", "--source", f"{self.folder}/from", "--target", f"{self.folder}/to"],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def ready(self):
        """Nothing waits for it: it shows in what runs next."""

    go = ready

    def finish(self):
        if not self.client:
            return
        try:
            if self.client.wait(timeout=5) == 0:
                fresh = self.cache.with_name("themes.bin.new")
                shutil.copyfile(self.folder / "to/themes.bin", fresh)
                os.replace(fresh, self.cache)
        except (subprocess.TimeoutExpired, OSError):
            self.client.kill()
            self.client.wait()
        shutil.rmtree(self.folder, ignore_errors=True)


# ---------- the switch ----------

class NoLook:
    """In place of a Look that could not be made: the programs stay as they are."""

    def reloaded(self):
        """Nothing follows Ghostty."""

    finish = reloaded


class Look:
    """Brings the running programs into a theme (None: the normal look), in
    three steps: made, all is prepared, and nothing shows; reloaded(), once
    Ghostty was told to reload, has them change as it does; finish() waits
    for that.

    tables are the text of the normal look's table and of one's own colors,
    scheme that of nvim's own highlights for the theme.
    Without anything to do (the theme is on already, and not again) no program
    is asked."""

    def __init__(self, config, theme, tables, shader="", again=False, scheme="", cursive=(), code=None, listed=None):
        if theme:
            theme = {"selection": theme["surface1"], "menu": theme["surface1"], "menu_text": theme["text"], **theme}  # one pushed before themes had them
        self.folder = config / "fx-theme"
        self.state_file = self.folder / "state.json"
        self.state = json.loads(read(self.state_file) or '{"theme": null, "back": {}, "tmux": {}}')
        self.swap = swaps(theme, *tables) if theme else {}
        self.bars = swaps(distinct(theme), *tables) if theme else {}  # tmux's
        fish = fish_script(theme, self.swap, cursive, listed) if theme else ""
        # with the script, so that open shells follow when only that is another
        told = json.dumps([fish, theme, self.swap, tables[1], scheme, *([cursive] if cursive else []), *([code] if code else []), *([listed] if listed else [])]) if theme else ""
        tag = hashlib.sha256(told.encode()).hexdigest()[:8] if theme else None
        self.scheme, self.timer, self.theme, self.listed = scheme, None, theme, listed if theme and listed else {}
        self.normal = normal(tables[0])
        self.busy = self.state["theme"] != tag or bool(again and theme)
        if not self.busy:
            return
        self.folder.mkdir(exist_ok=True)
        self.tag = tag
        self.lag = self.first(shader)
        script = self.folder / f"{tag}.fish"
        if theme:
            write(script, fish)
        coded = {words[0]: code[words[1]] for words in lines(tables[0]) if words[1] in (code or {})}
        # they take a moment to start: side by side
        self.others = [Nvims(self.swap, scheme), Fishes(script if theme else None), Bat({**self.swap, **coded})]
        # silent: servers that don't answer now, whose own options stay known for the next switch
        self.servers, self.silent = {}, {}
        for socket in tmux_sockets():
            known = self.state["tmux"].get(socket)
            try:
                plan = tmux_plan(socket, known, self.bars, self.state["back"], menu_options(theme))
                if plan:
                    self.servers[socket] = plan
            except subprocess.TimeoutExpired:
                if known:
                    self.silent[socket] = known
            except ValueError:  # no server there any more
                pass
        self.files = self.copies(files(tables[1]))
        # before anything changes: what was there. Cut short, the next switch
        # finds neither theme on and does it all
        self.save(theme="?")
        for other in self.others:
            other.ready()

    def first(self, shader):
        """How long Ghostty will take: longer for a shader it has not shown yet."""
        seen = self.folder / "shaders"
        known = (read(seen) or "").split()
        mark = hashlib.sha256(shader.encode()).hexdigest()[:16]
        if mark in known:
            return LAG
        write(seen, "\n".join([*known[-99:], mark]) + "\n")
        return FIRST_LAG if shader else LAG

    def copies(self, wanted):
        """What to write, by file. An app may have saved settings in its copy
        since (hunk, opencode): the lines it changed go into the file the copy
        is from, unless that has changed too. lsd saves nothing, and its copy is
        dimmed in every look."""
        before = json.loads(read(self.folder / "colors.json") or "{}")
        written, self.marks, found = self.state.get("files", {}), {}, {}
        mark = lambda text: hashlib.sha256(text.encode()).hexdigest()[:16]
        for kind, source, to, words in wanted:
            text, there = read(source), read(to)
            if text is None:
                continue
            was = written.get(str(to))
            if kind == "file" and "lsd" not in to.parts and was and there is not None and mark(there) != was[1] and mark(text) == was[0]:
                text = merged(text, copy(kind, text, before, words), there)
                write(source.resolve(), text)  # not a link to it
            found[to] = copy(kind, text, self.swap, words)
            if "lsd" in to.parts:  # in the normal look too
                found[to] = listing(found[to], self.theme or self.normal, self.listed, marks(self.theme or {}, self.scheme))
            self.marks[str(to)] = [mark(text), mark(found[to])]
        return found

    def save(self, theme):
        # after a switch cut short nobody knows who wrote a copy
        self.state.update(theme=theme, tmux={**self.silent, **self.servers}, files={} if theme == "?" else self.marks)
        # from the theme's colors to the normal ones, Catppuccin's first in the
        # table; from those of the theme before too during the switch, and while
        # a silent server still has them
        back = {}
        for old, new in self.bars.items():
            back.setdefault(new, old)
        self.state["back"] = {**self.state["back"], **back} if theme == "?" or self.silent else back
        write(self.state_file, json.dumps(self.state, indent=1) + "\n")

    def reloaded(self):
        if self.busy and not self.timer:
            self.timer = threading.Timer(self.lag, self.show)
            self.timer.start()

    def show(self):
        """The visible part, all at once."""
        bars = [threading.Thread(target=self.bar, args=server) for server in self.servers.items()]
        for other in self.others:
            other.go()
        for bar in bars:
            bar.start()
        # and for what starts from now on
        for name, text in (("nvim.lua", nvim_script(self.swap, self.scheme)), ("colors.json", json.dumps(self.swap))):
            if self.swap:
                write(self.folder / name, text)
            elif (self.folder / name).exists():
                (self.folder / name).unlink()
        for to, text in self.files.items():
            with contextlib.suppress(OSError):
                to.parent.mkdir(parents=True, exist_ok=True)
                if read(to) != text:
                    write(to, text)
        if any("btop" in str(to) for to in self.files):
            subprocess.run(["pkill", "-USR2", "-U", str(os.getuid()), "-x", "btop"], capture_output=True)
        for bar in bars:
            bar.join()

    def bar(self, socket, server):
        try:
            tmux_set(socket, [[scope, name, given[-1]] for scope, name, _, given in server["options"]])
        except subprocess.TimeoutExpired:
            self.silent[socket] = server
        except ValueError:  # gone
            pass

    def finish(self):
        if not self.busy:
            return
        self.reloaded()
        self.timer.join()
        for other in self.others:
            other.finish()
        if not self.swap:
            self.servers = {}
        self.save(self.tag)
