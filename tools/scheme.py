#!/usr/bin/env python3
"""Give a preset the colors of a Neovim color scheme.

uv run --with moderngl --with numpy --with pillow tools/scheme.py PRESET PLUGIN SCHEME MARKED
  such as: ... tools/scheme.py crt-game ~/tmp/kanagawa.nvim kanagawa-dragon b87848
  --into FOLDER   writes there, to try colors: the presets keep theirs

PLUGIN is a clone of the scheme's repository, MARKED the color for marked text, as
it is sent (chosen by eye, as the preset changes it); where the scheme uses it as
well, marked text gets one a few steps off. Writes into shaders/fx/themes, or FOLDER:
- <preset>.json: the scheme's own highlights, all it sets, for nvim
- <preset>: the table for all other apps, by Catppuccin's names, taken from
  those highlights (NAMES)
- <preset>-license.txt: the scheme's license, and where it is from

A preset that changes brightness (FITS) gets other colors than the scheme has:
those that its shader turns into the scheme's. Functions get a blue of their own,
a few steps off, for the preset's MARKERS table; its lines are printed.
"""

import argparse
import gc
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import moderngl
import numpy as np
from PIL import Image, ImageDraw, ImageFont

import shader

# Presets that change brightness: the font, and how much more than the exact
# inverse to send for text and for panels, by eye, as that looks too dim.
FITS = {"crt-game": ("MotherSlabFX.ttf", 1.45, 1.2)}
# What the shell draws in italics too, where the font's are a hand of its own
# (parse_cursive() in lib/ghostty_fx_look.py)
CURSIVE = {"aurora": "comment autosuggestion keyword command folder link prompt"}
# lsd's folders, a darker blue in every preset where the scene allows one, and its file sizes
# (up to KB, MB, from GB on): three tones of the scene, easy to tell apart,
# that age and folders do not have. Acid shows no blue, but what is brighter stands out
LISTS = {"aoc": {"small": "00cc00", "medium": "ffd24d", "large": "ff6b6b"},
         "clawd": {"small": "9ece6a", "medium": "e0af68", "large": "ff9e64"},
         "singularity": {"folder": "7c9fd6", "small": "9a8f88", "medium": "e0a566", "large": "ff7a4a"},
         "unknown-pleasures": {"small": "8a9a7b", "medium": "a292a3", "large": "c4746e"},
         "rain": {"small": "6a9589", "medium": "938aa9", "large": "d27e99"},
         "aurora": {"small": "6cc85e", "medium": "c792ea", "large": "ff5874"},
         "abyss": {"small": "5f9ea0", "medium": "a093c7", "large": "e27878"},
         "night-garden": {"folder": "7099dc", "small": "7fb08a", "medium": "c4a7e7", "large": "eb6f92"},
         "crt-color": {"folder": "8fb2e6", "small": "5fb48a", "medium": "d8b25f", "large": "e37170"},
         "watcher": {"small": "7d8593", "medium": "f1a05e", "large": "ff6e5e"},
         "crt-game": {"folder": "3f5580", "small": "53544a", "medium": "8a7350", "large": "8a4040"},
         "bloom": {"folder": "6c9bf2", "small": "7d7599", "medium": "d27fd8", "large": "ff8f7a"},
         "synthwave": {"folder": "6a9bf0", "small": "a65fd0", "medium": "fc199a", "large": "ff8b39"},
         "tetromino": {"small": "be95ff", "medium": "ff7eb6", "large": "ff9d5c"},
         "demo": {"folder": "6f9ccc", "small": "8ec07c", "medium": "d3869b", "large": "fb4934"},
         "vhs": {"folder": "4a84ea", "small": "29d398", "medium": "fad070", "large": "ff8a4a"},
         "thermal": {"small": "70747a", "medium": "b0b4b8", "large": "f2f4f8"},
         "acid": {"folder": "a8ccff", "small": "ae81ff", "medium": "fd971f", "large": "ff5a8c"}}
# In tmux's bar, what is not as parse_theme() in lib/ghostty_fx_look.py has it: name -> color
# of the theme. Acid's green is marked text's, and Game CRT's too dim to stand out and its
# yellow too bright; Thermal Camera shows brightness alone, so what is urgent is hot
BAR = {"acid": {"session": "teal", "date": "peach"}, "crt-game": {"session": "yellow", "cpu": "peach"},
       "thermal": {"warning": "peach", "error": "text"}}
BRIGHT = {"crt-amber": "green", "matrix": "green"}  # the picked entry's text, where bold is not enough
# behind the entry picked in a menu, where halfway between these two is not it
MENU = {"surface0": ("matrix", "watcher", "crt-color", "crt-amber"),
        "selection": ("unknown-pleasures", "abyss", "night-garden", "synthwave", "tetromino", "thermal", "acid")}
ALARMS = 4  # the contrast of a warning on a bar's block, at least
MARK_STEPS = 9  # of blue, so that the shader tells functions and marked text from all else in their color
FUNCTIONS = ("Function @function @function.call @function.method @function.method.call @method @method.call "
             "@lsp.type.function @lsp.type.method").split()

# Where the other apps' colors come from: a group's color, one of the 16 of the
# terminal, or a mix ("a 25 b": 25% of the way from a to b). With "a | b", b is
# for schemes without a.
NAMES = {
    "text": "Normal.fg", "subtext1": "text 30 subtext0", "subtext0": "text 40 overlay1",
    "overlay2": "Comment.fg 35 text", "overlay1": "Comment.fg", "overlay0": "LineNr.fg",
    "base": "Normal.bg", "mantle": "base 50 crust", "crust": "NormalFloat.bg",
    "surface0": "base 50 surface1", "surface1": "CursorLine.bg", "surface2": "surface1 45 overlay0",
    "red": "term1", "green": "term2", "yellow": "term3", "blue": "term4", "pink": "term5", "teal": "term6",
    "mauve": "@keyword.fg | Keyword.fg", "peach": "Constant.fg", "sky": "Special.fg", "maroon": "red 40 text",
    "flamingo": "red 60 text", "rosewater": "red 80 text", "sapphire": "blue 30 surface2", "lavender": "blue 50 text",
    "type": "Type.fg", "heading": "Title.fg",
    "removed_text": "term9", "added_text": "term10",
    "removed": "base 20 red", "removed_part": "base 42 red", "added": "base 20 green", "added_part": "base 42 green",
}
# for schemes that set no colors for the terminal: 1 to 6, the bright ones the same
TERMINAL = ["DiagnosticError.fg", "String.fg", "DiagnosticWarn.fg", "Function.fg", "Statement.fg", "DiagnosticInfo.fg"]
# where a scheme needs another choice than NAMES, or a color of its own that no group has
CHOICES = {
    "kanagawa-dragon": {"subtext0": "@variable.parameter.fg"},
    # sky and sapphire: the times in lsd, not in the yellow of the names beside them
    "fluoromachine": {"green": "#72f1b8", "added_text": "#72f1b8", "sky": "#76bac9", "sapphire": "#7fa9b2"},
    # its bright colors, as in nvim, and the times in its gray
    "gruvbox": {"red": "#fb4934", "green": "#b8bb26", "yellow": "#fabd2f", "blue": "#83a598", "pink": "#d3869b", "teal": "#8ec07c",
                "sapphire": "#a89984"},
    # these set no colors for the terminal, and their strings are no green: a diff's lines looked alike
    "horizon": {"red": "#e95678", "green": "#29d398", "yellow": "#fab795", "blue": "#26bbd9", "pink": "#ee64ac", "teal": "#59c5c7",
                "removed_text": "#e95678", "added_text": "#29d398"},
    "monokai_ristretto": {"green": "#adda78", "added_text": "#adda78", "blue": "#85dacc"},
    "monokai": {"green": "#a6e22e", "added_text": "#a6e22e"},
    # for Thermal Camera, where bright is hot: lsd's columns (owner, group, dates, dashes) cooler than its file names
    "carbonfox": {"mauve": "#8f74c4", "lavender": "#6a6c94", "teal": "#4f8fa6", "sky": "#5580a0", "sapphire": "#4f6a94",
                  "maroon": "#9c6a80", "subtext0": "#808387", "green": "#5fd894", "yellow": "#4fd6d4", "red": "#ff7ab0"},
    "synthwave84": {"green": "#72f1b8", "added_text": "#72f1b8", "red": "#fe4450", "removed_text": "#fe4450"},
    # see-through by itself; Srcery, Aura and Ashen leave their floating windows to nvim
    "solarized-osaka": {"base": "#001419", "sapphire": "overlay1"},
    "srcery": {"crust": "#1c1b19", "sapphire": "overlay1"}, "aura-dark": {"crust": "#1c1a26", "sapphire": "overlay1"},
    "ashen": {"crust": "#1c1c1c", "sapphire": "overlay1", "green": "#7f9f74", "added_text": "#8fb584"},
    "zenburn": {"red": "#e37170", "green": "#9fc59f", "removed_text": "#e37170", "added_text": "#9fc59f", "sapphire": "overlay1"},
    # the times in lsd in the comments' gray, not in the names' color
    **{name: {"sapphire": "overlay1"} for name in ("vesper", "mellow", "jellybeans", "dracula", "ayu-dark", "terafox",
                                                   "embark", "duskfox", "eldritch")},
    "night-owl": {"sapphire": "overlay1", "red": "#ef5350"},  # its own terminal's red: the other is dark on the night
}
# groups that a scheme leaves hard to tell apart, for nvim alone
HIGHLIGHTS = {
    "fluoromachine": {  # docstrings were keywords; hits, selection and the cursor's line one violet
        "@string.documentation": {"fg": "#9a86cf"}, "CursorLine": {"bg": "#362c4d"}, "Visual": {"bg": "#5a4390"},
        "Search": {"bg": "#861f62", "fg": "#ffffff"}, "CurSearch": {"bg": "#ff8b39", "fg": "#262335"},
        "IncSearch": {"link": "CurSearch"}, "Substitute": {"bg": "#fe4450", "fg": "#262335"},
        "LspReferenceText": {"bg": "#463465"}, "LspReferenceRead": {"bg": "#463465"}, "LspReferenceWrite": {"bg": "#463465"},
    },
    # docstrings calmer; the selection apart from the cursor's line, search hits clearer
    "tokyonight-night": {"@string.documentation": {"fg": "#89a77a"}, "Visual": {"bg": "#364a82"}},
    "iceberg": {"@string.documentation": {"fg": "#6c929b"}, "Visual": {"bg": "#3a4468"}},
    "oxocarbon": {"@string.documentation": {"fg": "#9a82c4"}},
    "gruvbox": {"@string.documentation": {"fg": "#a3a55a"}},
    "kanso-ink": {"CursorLine": {"bg": "#292d34"}},  # Unknown Pleasures blackens what is nearer to the background
    "rose-pine-moon": {"Visual": {"bg": "#4f4a70"}},  # the selection was the cursor's line
    # Rain, VHS, Thermal Camera and Acid (28 December 2026): docstrings nearer to the
    # comments, the selection apart from the cursor's line, search hits clearer
    "kanagawa-wave": {"@string.documentation": {"fg": "#87996b"}, "Visual": {"bg": "#34497a"},
                      "CurSearch": {"bg": "#ff9e3b", "fg": "#1f1f28"}, "IncSearch": {"link": "CurSearch"}},
    "ayu-mirage": {"@string.documentation": {"fg": "#a3b985"}, "Visual": {"bg": "#33486a"}, "CursorLine": {"bg": "#2a3142"},
                   "Search": {"bg": "#5a4a70", "fg": "#ffffff"}},
    "nordic": {"@string.documentation": {"fg": "#7f9480"}, "CursorLine": {"bg": "#2e3440"}, "Visual": {"bg": "#434c5e"},
               "Search": {"bg": "#5e81ac", "fg": "#eceff4"}},
    "horizon": {"@string.documentation": {"fg": "#a5877c"}, "Visual": {"bg": "#443c5c"}, "CursorLine": {"bg": "#2a2c38"},
                "Search": {"bg": "#7a3f56", "fg": "#ffffff"}, "CurSearch": {"bg": "#e4a88a", "fg": "#1c1e26"},
                "IncSearch": {"link": "CurSearch"}},
    "vague": {"@string.documentation": {"fg": "#a98f7f"}, "Visual": {"bg": "#3d4658"},
              "CurSearch": {"bg": "#e8b589", "fg": "#141415"}, "IncSearch": {"link": "CurSearch"}},
    "monokai_ristretto": {"@string.documentation": {"fg": "#bda476"}, "Search": {"bg": "#7a5c3a", "fg": "#ffffff"}},
    "monokai": {"@string.documentation": {"fg": "#b5b28a"}, "Visual": {"bg": "#4a5163"}, "Search": {"bg": "#6e6640", "fg": "#ffffff"}},
    "melange": {"@string.documentation": {"fg": "#9598b4"}, "Visual": {"bg": "#5a4a3e"}},
    "carbonfox": {"@string.documentation": {"fg": "#5a9c74"}, "CursorLine": {"bg": "#262626"}, "Visual": {"bg": "#3a4a63"}},
    "nightfox": {"@string.documentation": {"fg": "#7a9590"}, "Visual": {"bg": "#3d5a80"}},
    "everforest": {"@string.documentation": {"fg": "#93a07f"}},
    "embark": {"@string.documentation": {"fg": "#bfb49e"}, "CursorLine": {"bg": "#2d2a48"}, "Visual": {"bg": "#514a7c"},
               "Search": {"bg": "#7a5670", "fg": "#ffffff"}},
    "cyberdream": {"CursorLine": {"bg": "#282b31"}, "Visual": {"bg": "#2c3f5e"}},
    "dracula": {"@string.documentation": {"fg": "#bfc58c"}, "Visual": {"bg": "#5a5f86"}},
    "moonfly": {"Visual": {"bg": "#3a4560"}},
    "sonokai": {"@string.documentation": {"fg": "#b7a672"}, "Visual": {"bg": "#4f5566"}, "Search": {"bg": "#4f6a3c", "fg": "#ffffff"}},
    # Singularity, Aurora, Color CRT, Watcher and Bloom (29 December 2026): the same
    "vesper": {"@string.documentation": {"fg": "#7fa89c"}, "Delimiter": {"fg": "#a0a0a0"}, "CursorLine": {"bg": "#232323"}, "Visual": {"bg": "#3d4650"},
               "Search": {"bg": "#6b5238", "fg": "#ffffff"},
               "CurSearch": {"bg": "#ffc799", "fg": "#101010"}, "IncSearch": {"link": "CurSearch"}},
    "ashen": {"@string.documentation": {"fg": "#a06a60"}, "CursorLine": {"bg": "#262626"}, "Visual": {"bg": "#43383a"},
              "Search": {"bg": "#5c3a2a", "fg": "#ffffff"}, "NormalFloat": {"bg": "#1c1c1c"}},
    "mellow": {"@string.documentation": {"fg": "#7b9482"}, "CursorLine": {"bg": "#232326"}, "Visual": {"bg": "#3b3b48"},
               "Search": {"bg": "#5a4a3c", "fg": "#ffffff"}},
    "night-owl": {"@string.documentation": {"fg": "#a08f72", "italic": True}, "CursorLine": {"bg": "#0e2a40"}, "Visual": {"bg": "#2a4a68"},
                  "Search": {"bg": "#1f5a78", "fg": "#ffffff"}},
    "terafox": {"@string.documentation": {"fg": "#6f8f8c"}, "Visual": {"bg": "#3a5a5f"}, "Search": {"bg": "#4f7a70", "fg": "#ffffff"},
                "CurSearch": {"bg": "#fda47f", "fg": "#152528"}, "IncSearch": {"link": "CurSearch"}},
    "solarized-osaka": {"@string.documentation": {"fg": "#4f8580"}, "Visual": {"bg": "#0f4a5c"},
                        "Search": {"bg": "#5a4a10", "fg": "#ffffff"}, "Normal": {"fg": "#9eabac", "bg": "#001419"}},
    "jellybeans": {"@string.documentation": {"fg": "#8f9a78"}, "CursorLine": {"bg": "#2a2a2a"}, "Visual": {"bg": "#404a5c"},
                   "Search": {"bg": "#6a3f55", "fg": "#ffffff"}},
    "srcery": {"@string.documentation": {"fg": "#8a9a5a"}, "CursorLine": {"bg": "#2a2826"}, "Visual": {"bg": "#4a443c"},
               "Search": {"bg": "#5f4a12", "fg": "#ffffff"},
               "CurSearch": {"bg": "#fbb829", "fg": "#121110"}, "IncSearch": {"link": "CurSearch"}, "NormalFloat": {"bg": "#1c1b19"}},
    "zenburn": {"@string.documentation": {"fg": "#a98a86"}, "CursorLine": {"bg": "#4a4a4a"}, "Visual": {"bg": "#4a6060"},
                "Delimiter": {"fg": "#a8a8a0"}, "StatusLine": {"bg": "#353535", "fg": "#dcdccc"}, "StatusLineNC": {"bg": "#353535", "fg": "#9f9f8f"}},
    "ayu-dark": {"@string.documentation": {"fg": "#87a353"}, "CursorLine": {"bg": "#1a2029"}, "Visual": {"bg": "#24435e"},
                 "Search": {"bg": "#5a4a78", "fg": "#ffffff"}},
    "bamboo": {"@string.documentation": {"fg": "#8fa07c"}, "CursorLine": {"bg": "#32352f"}, "Visual": {"bg": "#45505a"},
               "Search": {"bg": "#6a5c34", "fg": "#ffffff"}},
    "evergarden": {"@string.documentation": {"fg": "#93b5ad"}, "CursorLine": {"bg": "#2f383d"}, "Visual": {"bg": "#435057"},
                   "Search": {"bg": "#4f6a62", "fg": "#ffffff"}},
    "eldritch": {"@string.documentation": {"fg": "#b5b886"}, "Visual": {"bg": "#5a3a6a"}, "Search": {"bg": "#5560a0", "fg": "#ffffff"}},
    "aura-dark": {"@string.documentation": {"fg": "#6fae98"}, "CursorLine": {"bg": "#23212e"}, "Visual": {"bg": "#3d375e"},
                  "Search": {"bg": "#6b5530", "fg": "#ffffff"},
                  "CurSearch": {"bg": "#ffca85", "fg": "#15141b"}, "IncSearch": {"link": "CurSearch"}, "NormalFloat": {"bg": "#1c1a26"},
                  # its cursor was the background's color
                  "Cursor": {"bg": "#a277ff", "fg": "#15141b"},
                  "StatusLine": {"bg": "#1c1a26", "fg": "#edecee"}, "StatusLineNC": {"bg": "#1c1a26", "fg": "#8e8e8f"}},
    "synthwave84": {"@string.documentation": {"fg": "#b5805c"}, "CursorLine": {"bg": "#34294f"}, "Visual": {"bg": "#463465"},
                    "Search": {"bg": "#1f5a7a", "fg": "#ffffff"}},
    "duskfox": {"@string.documentation": {"fg": "#8a9a80"}, "Visual": {"bg": "#4f4870"}},
}
# presets whose scene is as gray as comments: those this much nearer to the text, in percent
LIFTS = {"unknown-pleasures": 30}
# presets whose glow brightens patches of a middling color, and the text on them away:
# those (a diff's lines, search hits) this much nearer to the background, in percent
SINKS = {"bloom": 45}
COMMENTS = 3.2  # contrast that comments have at least, on an added line of a diff
SYNTAX = set("Boolean Character Conditional Constant Define Delimiter Exception Float Function Identifier Include "
             "Keyword Label Macro Number Operator PreCondit PreProc Repeat Special SpecialChar Statement StorageClass "
             "String Structure Tag Type Typedef".split())
PANELS = {"base", "mantle", "crust", "surface0", "surface1", "surface2", "removed", "removed_part", "added", "added_part"}

CAPTURE = r"""
vim.opt.rtp:prepend(vim.env.PLUGIN)
vim.o.termguicolors = true
vim.cmd.colorscheme(vim.env.SCHEME)
local hex = function(v) return ("#%06x"):format(v) end
local groups = vim.api.nvim_get_hl(0, {})
for _, hl in pairs(groups) do
  hl.cterm, hl.ctermfg, hl.ctermbg, hl.default = nil, nil, nil, nil
  for _, key in ipairs({ "fg", "bg", "sp" }) do if type(hl[key]) == "number" then hl[key] = hex(hl[key]) end end
end
local term = {}
for i = 0, 15 do term[i + 1] = vim.g["terminal_color_" .. i] end
io.stdout:write(vim.json.encode({ groups = groups, term = term }))
"""


def capture(plugin, scheme):
    """What a scheme sets, in an nvim with nothing else: its groups and terminal colors."""
    with tempfile.TemporaryDirectory() as home:
        script = Path(home) / "capture.lua"
        script.write_text(CAPTURE)
        env = os.environ | dict(PLUGIN=str(plugin), SCHEME=scheme, **{f"XDG_{kind}_HOME": home for kind in ("CONFIG", "DATA", "STATE", "CACHE")})
        done = subprocess.run(["nvim", "--clean", "--headless", "-l", script], env=env, capture_output=True, text=True, check=True)
    found = json.loads(done.stdout)
    # an empty table arrives as a list; some schemes link a group to itself, which sets nothing
    return {name: hl if hl and hl.get("link") != name else {} for name, hl in sorted(found["groups"].items())}, [color[1:].lower() for color in found["term"]]


def resolved(groups, name):
    hl = groups.get(name, {})
    while "link" in hl:
        hl = groups.get(hl["link"], {})
    return hl


def table(scheme, groups, term, marked):
    """The other apps' colors, as they are to look."""
    mix, names = shader.switcher()["looks"].mix, NAMES | CHOICES.get(scheme, {})

    def color(what):
        for choice in what.split(" | "):
            if found := one(choice):
                return found
        raise SystemExit(f"the scheme has no {what}: give another in CHOICES")

    def one(what):
        a, *more = what.split()
        if more:
            return mix(color(a), color(more[1]), int(more[0]))
        if a in names:
            return color(names[a])
        if a.startswith("#"):
            return a[1:]
        if a.startswith("term"):
            number = int(a[4:])
            return term[number] if len(term) == 16 else color(TERMINAL[number % 8 - 1])
        name, _, key = a.rpartition(".")
        return resolved(groups, name).get(key, "")[1:].lower()
    return {**{name: color(name) for name in shader.theme_names() - {"marked", "selection", "menu", "menu_text", "session", "cpu", "date", "warning", "high", "error"}}, "marked": marked}


def contrast(a, b):
    def light(color):
        parts = [int(color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        return sum(k * (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for k, v in zip((0.2126, 0.7152, 0.0722), parts))
    dark, bright = sorted((light(a), light(b)))
    return (bright + 0.05) / (dark + 0.05)


def readable(groups, colors, keep=()):
    """Comments lighter where they would be lost in a diff, in nvim as well; not those to keep."""
    mix, was = shader.switcher()["looks"].mix, colors["overlay1"]
    step = next(p for p in range(0, 101, 2) if contrast(mix(was, colors["text"], p), colors["added"]) >= COMMENTS)
    for name, more in (("overlay1", 0), ("overlay2", 25), ("subtext0", 50), ("subtext1", 75)):
        if name in keep:
            continue
        colors[name] = max(colors[name], mix(mix(was, colors["text"], step), colors["text"], more), key=lambda c: contrast(c, colors["base"]))
    # bat, delta and fish have theirs in this one, nvim only line numbers of its own
    colors["overlay0"] = next(c for p in range(0, 101, 2) if contrast(c := mix(colors["overlay0"], colors["overlay1"], p), colors["added"]) >= COMMENTS * 0.88)
    for hl in groups.values():
        if hl.get("fg", "").lower() == "#" + was:
            hl["fg"] = "#" + colors["overlay1"]


def alarms(groups, colors):
    """Warnings and errors as in nvim, readable on the bars' blocks; none where the
    scheme leaves them to nvim, or they are the yellow and red anyway."""
    mix, found = shader.switcher()["looks"].mix, {}
    enough = min(ALARMS, contrast(colors["blue"], colors["surface0"]))  # a dim scheme's are dim as well
    for name, group, nvims, same in (("warning", "DiagnosticWarn", "fce094", "yellow"), ("error", "DiagnosticError", "ffc0b9", "red")):
        color = resolved(groups, group).get("fg", "")[1:].lower()
        color = colors[same] if color in ("", nvims) else color
        color = next(c for p in range(0, 101, 2) if contrast(c := mix(color, "ffffff", p), colors["surface0"]) >= enough)
        if color != colors[same]:
            found[name] = color
    return found


def lift(groups, colors, percent):
    """Comments nearer to the text."""
    mix, was = shader.switcher()["looks"].mix, "#" + colors["overlay1"]
    for name in ("overlay1", "overlay2"):
        colors[name] = mix(colors[name], colors["text"], percent)
    for hl in groups.values():
        if hl.get("fg", "").lower() == was:
            hl["fg"] = "#" + colors["overlay1"]


def sink(groups, colors, percent):
    """Patches behind text nearer to the background."""
    mix = shader.switcher()["looks"].mix
    for name in ("removed", "removed_part", "added", "added_part"):
        colors[name] = mix(colors[name], colors["base"], percent)
    if bg := resolved(groups, "Search").get("bg"):
        groups["Search"] = {"bg": "#" + mix(bg[1:].lower(), colors["base"], percent), "fg": "#ffffff"}


def cursor(preset, groups):
    """nvim's cursor in the preset's color, where it names one: its cursor
    shader knows the cursor by it."""
    named = dict(re.findall(r"^// ghostty-fx-config: cursor-(color|text) = (#\w+)$", (shader.SHADERS / f"fx/{preset}.glsl").read_text(), re.M))
    if "color" in named:
        groups["Cursor"] = {"bg": named["color"], "fg": named.get("text", groups["Normal"]["bg"])}
        groups["lCursor"] = groups["TermCursor"] = {"link": "Cursor"}


def flat(groups):
    """Words of code without a box behind them, which some schemes fake a glow with."""
    for name, hl in groups.items():
        if name in SYNTAX or name.startswith(("@", "Treesitter")) and not name.startswith(("@markup", "@text", "@diff", "@comment")):
            hl.pop("bg", None)


# ---------- the fit ----------

P3 = np.array([[0.8224621, 0.1775380, 0.0], [0.0331941, 0.9668058, 0.0], [0.0170827, 0.0723974, 0.9105199]])


def from_p3(p):
    """Display P3 (0..1) as an sRGB hex color."""
    linear = np.where(p <= 0.04045, p / 12.92, ((p + 0.055) / 1.055) ** 2.4)
    rgb = np.clip(np.linalg.solve(P3, linear), 0, 1)
    rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - 0.055)
    return "".join(f"{round(v * 255):02x}" for v in rgb)


class Fit:
    """What to send for a color to come out of a preset's last stage: panels as
    flat areas, text as letters on the background, near the screen's middle."""

    SIZE, CELL, ACROSS, SPOTS = (2200, 1485), 150, 8, 40

    def __init__(self, preset, background):
        font, self.text, self.panel = FITS[preset]
        self.preset, self.context = preset, moderngl.create_standalone_context(require=410)
        self.context.gc_mode = "context_gc"
        cursor = argparse.Namespace(cursor="block", time=0.0, age=1000.0, move=(0, 0))
        _, self.values = shader.synthetic(cursor, scale=2, preset=preset)
        self.values["iResolution"] = (*self.SIZE, 1)
        for name in ("iCurrentCursor", "iPreviousCursor"):  # out of the way
            self.values[name] = (-4000.0, -4000.0, *self.values[name][2:])
        face = ImageFont.truetype(str(shader.SHADERS / "fx/fonts" / font), 36)
        letters = Image.new("L", (self.CELL, self.CELL))
        for i, word in enumerate(("theme", "for x", "join")):
            ImageDraw.Draw(letters).text((14, 12 + i * 44), word, font=face, fill=255)
        self.letters = np.asarray(letters, np.float32) / 255
        target = self.p3([background])
        self.base = target[0] * 0.45
        for _ in range(60):
            self.base = np.clip(self.base + (target[0] - self.shown(np.array([self.base]), True)[0]) * 0.3, 0.01, 1)

    @staticmethod
    def p3(colors):
        return np.array([[v / 255 for v in shader.display_p3(color)] for color in colors])

    def shown(self, sent, panels):
        width, height = self.SIZE
        image = np.ones((height, width, 4), np.float32)
        image[..., :3], image[..., 3] = self.base, 254 / 255
        spots = [(500 + i % self.ACROSS * self.CELL, 370 + i // self.ACROSS * self.CELL) for i in range(len(sent))]
        mask = self.letters[..., None]
        for (x, y), color in zip(spots, sent):
            spot = image[y:y + self.CELL, x:x + self.CELL]
            spot[..., :3] = color if panels else self.base * (1 - mask) + color * mask
        self.values["iBackgroundColor"] = tuple(self.base)
        chain = shader.Chain(self.context, shader.stages(self.preset)[-1:], self.SIZE, self.values)
        source = self.context.texture(self.SIZE, 4, (image * 255 + 0.5).astype(np.uint8).tobytes())
        out = np.frombuffer(chain.render(source, 3.0, cursor_age=1000.0).read(), np.uint8).reshape(height, width, 4)[..., :3] / 255
        found = []
        for x, y in spots:
            spot = out[y:y + self.CELL, x:x + self.CELL]
            found.append(spot[35:-35, 35:-35].reshape(-1, 3).mean(0) if panels else spot[self.letters > 0.97].mean(0))
        # or graphics memory runs out, and later pictures come back black
        del chain, source
        gc.collect()
        self.context.gc()
        return np.array(found)

    def __call__(self, colors, panels=False):
        """color -> the one to send."""
        found, lift = {color: [] for color in colors}, self.panel if panels else self.text
        # each in three spots, as the screen is darker toward its edges
        rounds = [colors[turn:] + colors[:turn] for turn in (0, 13, 27)]
        for some in (order[at:at + self.SPOTS] for order in rounds for at in range(0, len(colors), self.SPOTS)):
            target = self.p3(some)
            sent = target * 0.45
            step = np.where(target < 0.2, 0.3, 0.4)
            for _ in range(60):
                sent = np.clip(sent + (target - self.shown(sent, panels)) * step, 0.02, 1)
            for color, value in zip(some, sent):
                found[color].append(value)
        for color, values in found.items():
            hexed = from_p3(np.mean(values, 0))
            found[color] = "".join(f"{min(255, round(int(hexed[i:i + 2], 16) * lift)):02x}" for i in (0, 2, 4))
        return found


def fitted(preset, groups, colors):
    """Both with the colors to send."""
    fit = Fit(preset, colors["base"])
    of = lambda *keys: {hl[key][1:].lower() for hl in groups.values() for key in keys if key in hl}
    text = fit(sorted(of("fg", "sp") | {color for name, color in colors.items() if name not in PANELS | {"marked"}}))
    panel = fit(sorted(of("bg") | {colors[name] for name in PANELS}), panels=True)
    groups = {name: {key: "#" + (panel if key == "bg" else text)[value[1:].lower()] if key in ("fg", "bg", "sp") else value
                     for key, value in hl.items()} for name, hl in groups.items()}
    colors = {name: (panel if name in PANELS else text)[color] for name, color in colors.items() if name != "marked"} | {
        "marked": colors["marked"]}
    return groups, colors


def apart(color, others):
    """The color, or the nearest one off in blue that none of the others is close to."""
    parts = lambda c: [int(c[i:i + 2], 16) for i in (0, 2, 4)]
    red, green, blue = parts(color)
    near = [b for r, g, b in map(parts, others) if abs(r - red) < MARK_STEPS and abs(g - green) < MARK_STEPS]
    steps = sorted(range(-blue, 256 - blue), key=lambda step: (abs(step), -step))
    return color[:4] + f"{blue + next(s for s in steps if all(abs(blue + s - b) >= MARK_STEPS for b in near)):02x}"


def drawn(groups, colors):
    """All colors text can have, but the marked one."""
    return {hl["fg"][1:].lower() for hl in groups.values() if "fg" in hl} | {color for name, color in colors.items() if name != "marked"}


def mark_functions(groups, colors):
    """Functions' color a few steps off in blue; that, and what it was."""
    was = resolved(groups, "Function")["fg"][1:].lower()
    now = apart(was, drawn(groups, colors) | {was})
    for name in FUNCTIONS:
        hl = resolved(groups, name)
        if hl.get("fg", "").lower() == "#" + was:
            groups[name] = {**hl, "fg": "#" + now}
    return now, was


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("preset", "plugin", "scheme", "marked"):
        parser.add_argument(name, metavar=name.upper())
    parser.add_argument("--into", type=Path, metavar="FOLDER", default=shader.SHADERS / "fx/themes")
    args = parser.parse_args()
    preset, plugin, scheme, marked = args.preset, Path(args.plugin).expanduser().resolve(), args.scheme, args.marked
    themes = args.into.expanduser().resolve()
    if not re.fullmatch(r"[0-9a-f]{6}", marked):
        parser.error(f"MARKED is a color as in b87848, not {marked}")
    groups, term = capture(plugin, scheme)
    colors = table(scheme, groups, term, marked)
    if scheme != "kanagawa-dragon":
        readable(groups, colors, keep=[name for name, color in CHOICES.get(scheme, {}).items() if color.startswith("#")])
        flat(groups)
    lift(groups, colors, LIFTS.get(preset, 0))
    groups.update(HIGHLIGHTS.get(scheme, {}))
    if preset in SINKS:
        sink(groups, colors, SINKS[preset])
    cursor(preset, groups)
    if preset in FITS:
        groups, colors = fitted(preset, groups, colors)
    function, plain = mark_functions(groups, colors)
    colors["marked"] = apart(marked, drawn(groups, colors))
    bar = alarms(groups, colors) | {name: shader.switcher()["looks"].quiet(colors[source], colors["surface0"]) if name in ("cpu", "date") else colors[source]
           for name, source in BAR.get(preset, {}).items()}
    colors["selection"] = resolved(groups, "Visual")["bg"][1:].lower()
    colors.update({"menu": colors[name] for name, presets in MENU.items() if preset in presets})
    if preset in BRIGHT:
        colors["menu_text"] = colors[BRIGHT[preset]]
    git = lambda *args: subprocess.run(["git", "-C", plugin, *args], capture_output=True, text=True, check=True).stdout.strip()
    where, commit = git("remote", "get-url", "origin"), git("rev-parse", "--short", "HEAD")
    themes.mkdir(parents=True, exist_ok=True)
    license = next(path for path in sorted(plugin.iterdir()) if path.name.lower().startswith(("licen", "copying")))
    (themes / f"{preset}-license.txt").write_text(f"{preset} and {preset}.json: {scheme}, from {where} ({commit})\n\n{license.read_text()}")
    (themes / f"{preset}.json").write_text("{\n" + ",\n".join(f"{json.dumps(name)}: {json.dumps(hl, sort_keys=True)}" for name, hl in groups.items()) + "\n}\n")
    order = shader.theme_names(ordered=True)
    (themes / preset).write_text(
        f"# {scheme} ({where}, see {preset}-license.txt), as\n# tools/scheme.py took it: written by that, with {preset}.json for nvim."
        + (" The preset\n# brightens what it shows, so the colors here are darker than they look." if preset in FITS else "")
        + "\n" + "".join(f"{name} {({**colors, **bar})[name]}\n" for name in order if name in colors or name in bar)
        + "".join(f"list {name} {color}\n" for name, color in LISTS.get(preset, {}).items())
        + (f"cursive {CURSIVE[preset]}\n" if preset in CURSIVE else ""))
    print("For the preset's MARKERS table, and what each imitates:")
    for name, color in (("marked", colors["marked"]), ("functions", function), ("a plain function", plain), ("peach", colors["peach"])):
        print(f"    vec3({', '.join(f'{v:.2f}' for v in shader.display_p3(color))}), // #{color} {name}")


if __name__ == "__main__":
    main()
