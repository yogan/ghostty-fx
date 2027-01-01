"""Check Ghostty shaders, render one preset on a synthetic terminal, or measure their GPU cost (see fx/README.md)."""

import argparse
import functools
import json
import hashlib
from contextlib import ExitStack
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time


SHADERS = Path(__file__).resolve().parents[1] / "shaders"
# Ghostty 1.4 shader inputs. Standalone uniforms suffice for both syntax checks and GL previews.
HEADER = """
uniform sampler2D iChannel0;
uniform vec3 iResolution, iChannelResolution[4], iPalette[256];
uniform vec3 iBackgroundColor, iForegroundColor, iCursorColor, iCursorText;
uniform vec3 iSelectionForegroundColor, iSelectionBackgroundColor;
uniform vec4 iCurrentCursor, iPreviousCursor, iCurrentCursorColor, iPreviousCursorColor, iMouse, iDate;
uniform float iTime, iTimeCursorChange, iTimeDelta, iFrameRate, iChannelTime[4], iSampleRate, iTimeFocus;
uniform int iFrame, iCurrentCursorStyle, iPreviousCursorStyle, iCursorVisible, iFocus;
#define CURSORSTYLE_BLOCK 0
#define CURSORSTYLE_BLOCK_HOLLOW 1
#define CURSORSTYLE_BAR 2
#define CURSORSTYLE_UNDERLINE 3
#define CURSORSTYLE_LOCK 4
#define texture2D texture
layout(location = 0) out vec4 result;
#line 1
"""
FOOTER = "\nvoid main() { mainImage(result, gl_FragCoord.xy); }\n"


def ghostty_config():
    """Ghostty's own config (font size, cell height, cursor), "" where there is none."""
    for path in (
        Path.home() / ".config/ghostty/config",
        Path.home() / "Library/Application Support/com.mitchellh.ghostty/config",
    ):
        if path.is_file():
            return path.read_text()
    return ""


def cell_height_mismatches():
    """Shaders mirror adjust-cell-height as CELL_HEIGHT: a message for each that differs.
    A preset's header can set its own, for its cursor stages and parts too."""
    setting = r"adjust-cell-height\s*=\s*(\S*)"
    given = re.findall(rf"^\s*{setting}", ghostty_config(), re.M)
    normal = given[-1] if given else ""  # the last one wins, as in Ghostty
    folder = SHADERS / "fx"
    needs = {}
    for preset in folder.glob("*.glsl"):
        text = preset.read_text()
        own = re.search(rf"^// ghostty-fx-config: {setting}$", text, re.M)
        stages = [folder / name.strip() for line in re.findall(r"^// ghostty-fx-cursor: (.+)$", text, re.M) for name in line.split(";")]
        for path in (preset, *stages, *(folder / preset.stem).glob("*.glsl")):
            needs.setdefault(path, set()).add(own[1] if own else normal)
    for path in sorted(folder.rglob("*.glsl")):
        const = re.search(r"^const float CELL_HEIGHT = ([0-9.]+);", path.read_text(), re.M)
        for value in sorted(needs.get(path, {normal})) if const else ():
            if value and not value.endswith("%"):
                yield f"{path.name}: adjust-cell-height = {value} is in pixels; CELL_HEIGHT needs a percentage"
                continue
            expected = 1 + (float(value[:-1]) / 100 if value else 0)
            if abs(float(const[1]) - expected) > 1e-6:
                yield f"{path.name}: CELL_HEIGHT = {const[1]}, but adjust-cell-height = {value or 'unset'} needs {expected:g}"


def display_p3(hex_color):
    """An sRGB color as Ghostty hands it to shaders: converted to Display P3, 0-255, unrounded."""

    def linear(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    def encode(c):
        c = min(max(c, 0.0), 1.0)
        return 255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055)

    srgb_to_p3 = [
        [0.8224621, 0.1775380, 0.0],
        [0.0331941, 0.9668058, 0.0],
        [0.0170827, 0.0723974, 0.9105199],
    ]
    rgb = [linear(int(hex_color[i : i + 2], 16) / 255) for i in (0, 2, 4)]
    return [encode(sum(m * c for m, c in zip(row, rgb))) for row in srgb_to_p3]


# Words Metal reserves: Ghostty turns shaders into Metal, so a GLSL name like
# these compiles in glslangValidator and OpenGL but fails in Ghostty, which
# then shows a blank, frozen terminal.
METAL_RESERVED = {
    "fragment", "vertex", "kernel", "device", "constant", "thread",
    "threadgroup", "half", "sampler", "texture2d", "metal", "uchar", "ushort",
}


def metal_name_clashes():
    """Functions or variables named with a word Metal reserves."""
    decl = re.compile(r"\b(?:float|int|uint|bool|void|vec[234]|ivec[234]|uvec[234]|bvec[234]|mat[234])\s+(\w+)\b")
    for path in sorted(SHADERS.rglob("*.glsl")):
        code = re.sub(r"//.*", "", path.read_text())
        for name in sorted({m[1] for m in decl.finditer(code)} & METAL_RESERVED):
            yield f"{path.name}: '{name}' is a Metal keyword; Ghostty's Metal compile fails on it"


def struct_ternaries():
    """A ?: choosing between structs: Ghostty takes it, but WebGL refuses it,
    so the FX page shows no preview for the preset. Catches the usual form,
    a struct built on either side; use if/else instead."""
    for path in sorted(SHADERS.rglob("*.glsl")):
        text = path.read_text()
        names = re.findall(r"^\s*struct\s+(\w+)", text, re.M)
        if not names:
            continue
        built = re.compile(r"\?[^;:]*\b(?:" + "|".join(names) + r")\s*\(")
        for n, line in enumerate(text.splitlines(), 1):
            if built.search(line.split("//")[0]):
                yield f"{path.name}:{n}: ?: choosing a struct; WebGL (the FX page) refuses it, use if/else"


def cursor_style_reads():
    """Shaders that read the cursor's size or kind from its style. Ghostty 1.4
    switches the style before the rectangle (nvim's r turns a block into an
    underline): read the rectangle's shape instead, wider than tall being an
    underline. Comparing old and new style to notice a switch is fine."""
    for path in sorted(SHADERS.rglob("*.glsl")):
        for n, line in enumerate(path.read_text().splitlines(), 1):
            code = line.split("//")[0]
            if "CURSORSTYLE_" in code:
                yield (f"{path.name}:{n}: reads the cursor style; use the rectangle's shape "
                       "(the style switches first, see Changing a shader in fx/README.md)")


def marker_mismatches():
    """Presets list the markers of marked text as P3 values: messages for any that are off.

    Each must be what its hex arrives as, and stay a few steps from the theme
    color it imitates, so a half covered pixel of either is still told apart.
    """
    problems = []
    # Some presets classify stems in their cursor stage before sampling the halo.
    for path in sorted((SHADERS / "fx").rglob("*.glsl")):
        rows = re.findall(
            r"vec3\(([\d.]+), ([\d.]+), ([\d.]+)\),? // #([0-9a-f]{6}) = \w+ #([0-9a-f]{6})",
            path.read_text(),
        )
        # the theme colors some presets keep beside them, to tell their blends apart
        for *table, theme in re.findall(
            r"vec3\(([\d.]+), ([\d.]+), ([\d.]+)\),? // #([0-9a-f]{6}) \w+$",
            path.read_text(),
            re.M,
        ):
            p3 = display_p3(theme)
            if any(abs(float(t) - c) > 0.01 for t, c in zip(table, p3)):
                shown = ", ".join(f"{c:.2f}" for c in p3)
                problems.append(
                    f"{path.name}: #{theme} arrives as ({shown}), the table says ({', '.join(table)})"
                )
        for *table, marker, theme in rows:
            p3 = display_p3(marker)
            if any(abs(float(t) - c) > 0.01 for t, c in zip(table, p3)):
                shown = ", ".join(f"{c:.2f}" for c in p3)
                problems.append(
                    f"{path.name}: #{marker} arrives as ({shown}), the table says ({', '.join(table)})"
                )
            apart = max(abs(c - t) for c, t in zip(p3, display_p3(theme)))
            if apart < 4:
                problems.append(
                    f"{path.name}: #{marker} is only {apart:.1f} steps from #{theme}; it needs 4"
                )
    return problems


def font_size():
    """config's font-size, in points (Ghostty's default: 13)."""
    size = re.findall(
        r"^\s*font-size\s*=\s*([0-9.]+)", ghostty_config(), re.M
    )
    return float(size[-1]) if size else 13.0


# The keys hammerspoon/ghostty_fx.lua presses for a window's screen (fitFont):
# the Ghostty config binds each to set_font_size with that screen's size.
FONT_KEYS = {"builtin": "f17", "external": "f18"}


@functools.cache
@functools.cache
@functools.cache
def switcher():
    """What bin/ghostty-fx defines: how it reads a preset, fonts too."""
    import runpy

    return runpy.run_path(str(Path(__file__).resolve().parents[1] / "bin/ghostty-fx"))


def preset_font(preset):
    """The font a preset brings (its "// ghostty-fx-font:" line), or None."""
    path = SHADERS / "fx" / (preset + ".glsl")
    return switcher()["preset_font"](path.read_text()) if path.is_file() else None


def preset_theme(source, read=lambda path: path.read_text()):
    """The colors a preset brings (its "// ghostty-fx-theme:" line), by name;
    None for the normal look's."""
    line = switcher()["THEME"].search(source)
    return switcher()["looks"].parse_theme(read(SHADERS / "fx" / line[1].strip())) if line else None


def listed_colors(preset):
    """What lsd's lists have in a preset: its folders, and any color of its theme
    as dimmed as each column has it."""
    table = SHADERS / "fx/themes" / preset
    if not table.is_file():
        return []
    looks, scheme = switcher()["looks"], table.with_suffix(".json")
    theme, listed = looks.parse_theme(table.read_text()), looks.parse_list(table.read_text())
    names = "text subtext1 subtext0 overlay2 overlay1 overlay0 blue lavender sapphire sky teal green yellow peach maroon red mauve pink flamingo rosewater".split()
    tables = [f"{section or 'user'}:\n  {key or 'other'}: \"#{theme[name]}\"" for column in looks.DIM
              for section, _, key in [column.partition(" ")] for name in names]
    tables += [f'size:\n  {key}: "#{theme["green"]}"' for key in ("small", "medium", "large")]
    marked = looks.marks(theme, scheme.read_text() if scheme.is_file() else "")
    found = [looks.listing(text, theme, listed, marked).partition("#")[2][:6] for text in tables]
    return sorted({*found, *([listed["folder"]] if "folder" in listed else [])})


# What nvim colors on the FX page, by the highlight groups treesitter gives it
NVIM_ROLES = {
    "text": "@variable", "comment": "@comment", "doc": "@string.documentation", "string": "@string",
    "number": "@number", "keyword": "@keyword", "cond": "@keyword.conditional", "type": "@type",
    "builtin": "@type.builtin", "function": "@function.call", "field": "@variable.member", "self": "@variable.builtin",
    "decorator": "@attribute", "operator": "@operator", "punct": "@punctuation.bracket",
    "heading": "@markup.heading", "code": "@markup.raw", "list": "@markup.list",
    "line": "CursorLine", "nr": "LineNr", "line_nr": "CursorLineNr",
}
# where nvim itself links a treesitter group a scheme leaves out
NVIM_LINKS = {
    "@comment": "Comment", "@string": "String", "@number": "Number", "@keyword": "Keyword", "@type": "Type",
    "@function": "Function", "@variable.builtin": "Special", "@variable.member": "Identifier", "@variable": "Normal",
    "@attribute": "Macro", "@operator": "Operator", "@punctuation": "Delimiter", "@markup.heading": "Title",
    "@markup": "Special",
}


def nvim_look(scheme):
    """How a scheme's own highlights (its .json) draw the page's editor: a role
    (NVIM_ROLES) -> fg, bg, bold and italic, as far as it sets them."""
    def resolve(group):
        for _ in range(20):  # links, and "@a.b" standing in for "@a.b.c"
            found = scheme.get(group)
            if found and "link" not in found:
                return found
            group = found["link"] if found else NVIM_LINKS.get(group) or (group.rpartition(".")[0] if group[0] == "@" else "")
            if not group:
                break
        return {}

    keep = ("fg", "bg", "bold", "italic")
    return {role: {k: v for k, v in resolve(group).items() if k in keep and v} for role, group in NVIM_ROLES.items()}


def page_look(text, read=lambda path: path.read_text()):
    """What a preset brings beside its shader, for the FX page: colors, the
    scheme they are from and its nvim highlights, font and accent color."""
    fx, tools = SHADERS / "fx", switcher()
    out = dict(colors=theme_swap(preset_theme(text, read)))
    if line := tools["THEME"].search(text):
        file = line[1].strip()
        if named := re.match(r"# (\S+) \(https://", read(fx / file)):
            out["scheme"] = named[1].replace("-", " ").title()
        try:
            out["nvim"] = nvim_look(json.loads(read(fx / tools["scheme_file"](file))))
        except (OSError, ValueError):  # a table of its own, or one from before
            pass
    if font := tools["preset_font"](text):
        em = tools["FONT_EM"].search(text)
        out["font"] = dict(family=font["family"], em=em[1] if em else tools["NORMAL_EM"],
                           pt=dict(builtin=font["sizes"][2], external=font["sizes"][1]))
    if accent := re.search(r"^// ghostty-fx-accent: (\w+)", text, re.M):
        out["accent"] = accent[1]
    return out


def theme_swap(theme):
    """What becomes of the normal look's colors in a theme: "#old" -> "#new"."""
    table = (SHADERS / "fx/themes/catppuccin").read_text()
    return {"#" + old: "#" + new for old, new in switcher()["looks"].swaps(theme, table).items()} if theme else {}


# names a theme has beside those in the normal look's table, for one's own colors
THEME_MORE = {"heading", "removed", "removed_part", "added", "added_part", "removed_text", "added_text", "selection", "menu", "menu_text"}


# how a preset with a theme finds marked text, by a color's red, green and blue
# in P3: gold in aoc.glsl, blue in cursor/power.glsl, pale in cursor/glyphs.glsl
MARKED_HUE = {
    "aoc": lambda r, g, b: (min(r, g) - b - 2 * abs(r - g)) / 0.504 >= 0.1,
    "crt-amber": lambda r, g, b: b - 0.4 * r > 0.14,
    "matrix": lambda r, g, b: min(r, b) - 0.5 * g > 0.12,
}


def readme_problems():
    """The top README's table: a row for each preset in the rotation here, no
    other (fx-rc and fx-candidates have more presets than main), by its name."""
    fx = SHADERS / "fx"
    table = (SHADERS.parent / "README.md").read_text().partition("| Preset | Look |\n|---|---|\n")[2].partition("\n\n")[0]
    rows = [row.split("|")[1].strip() for row in table.splitlines()]
    names = [re.search(r"^// ghostty-fx: (.+)$", (fx / f"{p}.glsl").read_text(), re.M)[1].strip()
             for p in (fx / "order").read_text().split()]
    for name in sorted(set(rows) ^ set(names)):
        yield f"README.md: its table of presets {'lacks' if name in names else 'has a row too many,'} {name}"


def theme_names(ordered=False):
    """The names a theme gives colors."""
    names = [line.split()[1] for line in (SHADERS / "fx/themes/catppuccin").read_text().splitlines()
             if line and not line.startswith("#")]
    names = list(dict.fromkeys([*names, *sorted(THEME_MORE)]))
    return names if ordered else set(names)


def theme_problems():
    """Presets' themes: each complete, and marked text told from every other
    color by its hue, as the shader does it (MARKED_HUE). Another name may
    have the marked color itself, to show as marked."""
    fx = SHADERS / "fx"
    names = theme_names()
    for preset in available():
        try:
            theme = preset_theme((fx / f"{preset}.glsl").read_text())
        except (OSError, ValueError) as error:
            yield f"{preset}.glsl: its theme: {error}"
            continue
        if theme is None:
            continue
        for name in sorted(names ^ theme.keys()):
            yield f"{preset}.glsl: its theme {'lacks' if name in names else 'has an unknown name,'} {name}"
        # one from an nvim color scheme: the stages list its two marked colors,
        # in a preset that shows marked text at all
        scheme = fx / switcher()["scheme_file"](switcher()["THEME"].search((fx / f"{preset}.glsl").read_text())[1].strip())
        if scheme.is_file():
            listed = "".join(path.read_text() for path in stages(preset))
            if not re.search(r"\bMARKERS\[", listed):
                continue
            for name, color in (("marked", theme["marked"]), ("Function in nvim", json.loads(scheme.read_text())["Function"]["fg"][1:])):
                if f"// #{color} = " not in listed:
                    yield f"{preset}.glsl: MARKERS lacks {name}, #{color}"
        if preset in MARKED_HUE:
            for name, color in theme.items():
                if MARKED_HUE[preset](*(value / 255 for value in display_p3(color))) != (color == theme["marked"]):
                    yield f"{preset}.glsl: {name} #{color} is {'taken' if name != 'marked' else 'not taken'} for marked text"


def desktop_problems():
    """Presets' wallpapers (a picture for the built-in display and one for a
    monitor) and accent colors."""
    fx = switcher()
    for preset in available():
        text = (SHADERS / "fx" / f"{preset}.glsl").read_text()
        wallpaper, accent = fx["WALLPAPER"].search(text), fx["ACCENT"].search(text)
        if accent and accent[1].strip() not in fx["ghostty_fx_desktop"].ACCENTS:
            yield f"{preset}.glsl: macOS has no accent color {accent[1].strip()}"
        if wallpaper:
            folder = SHADERS / "fx" / wallpaper[1].strip()
            if len({round(w / h, 1) for w, h in fx["ghostty_fx_desktop"].sized(folder)}) < 2:
                yield f"{preset}.glsl: {folder} needs a picture for the built-in display and one in 16:9"


def display_font_sizes(preset=None):
    """The font size Ghostty's windows get on each display, in points: the
    built-in (Retina) display's and the external monitors' (1x), a preset's
    own where it brings a font, else from the config's keybinds for FONT_KEYS,
    else its font-size (as without Hammerspoon)."""
    font = preset and preset_font(preset)
    if font:
        return {"builtin": font["sizes"][2], "external": font["sizes"][1]}
    config = ghostty_config()
    sizes = {}
    for display, key in FONT_KEYS.items():
        found = re.findall(
            rf"^\s*keybind\s*=\s*{key}=set_font_size:([0-9.]+)", config, re.M
        )
        sizes[display] = float(found[-1]) if found else font_size()
    return sizes


# Font size steps (Cmd +/-, a point each) pixelScale() must still tell right
# from each display's size: a smaller one on Retina, a larger one on a monitor.
SCALE_SPARE_PT = 2


def scale_of(cursor_height, reference):
    """What pixelScale() makes of a cursor that tall, against CURSOR_HEIGHT_1X."""
    return max(1, math.floor(cursor_height / reference + 0.5))


def scale_mismatches():
    """Every shader with pixelScale() has the same one, and its CURSOR_HEIGHT_1X
    tells the displays apart by the cursor's height (1.32 em, the default
    font's) at the size Ghostty's windows get there: 1 on a monitor, 2 on
    Retina, also SCALE_SPARE_PT steps larger on the one and smaller on the
    other. The same at the sizes of the fonts presets bring, whose line height
    their FONT_EM gives."""
    looks = {None: (display_font_sizes(), 1.32)}
    for preset in available():
        if not preset_font(preset):
            continue
        em = re.search(r"^const vec2 FONT_EM = vec2\([\d.]+, ([\d.]+)\);", stages(preset)[-1].read_text(), re.M)
        if not em:
            yield (f"{preset}.glsl: brings a font, but has no const vec2 FONT_EM, its letters' width and line "
                   "height in em (see Font size per display in fx/README.md)")
            continue
        for path in stages(preset):
            looks[path] = display_font_sizes(preset), float(em[1])
        file = preset_font(preset)["file"]
        if file and not (SHADERS / "fx" / file).is_file():
            yield f"{preset}.glsl: its font's file {file} is missing"
    pattern = re.compile(
        r"^const float CURSOR_HEIGHT_1X = [0-9.]+(?: \* FONT_EM\.y)?;\nfloat pixelScale\(\) \{\n.*?^\}\n",
        re.M | re.S,
    )
    copies = {}
    for path in sorted(SHADERS.rglob("*.glsl")):
        text = path.read_text()
        if "pixelScale()" not in text:
            continue
        found = pattern.search(text)
        if not found:
            yield f"{path.name}: uses pixelScale() but has no CURSOR_HEIGHT_1X and pixelScale() to go with it"
            continue
        # in terms of FONT_EM it is the same but for how many points tell the displays
        # apart, which depends on the font's sizes: about 20 of the normal font's
        same = re.sub(r"[\d.]+ \* FONT_EM\.y;", "26.4;", found[0]).replace("FONT_EM.y / FONT_EM.x", "2.2")
        copies.setdefault(same, []).append(path.name)
        height, by_font = re.search(r"= ([0-9.]+)( \* FONT_EM\.y)?;", found[0]).groups()
        for sizes, em in {id(look): look for look in (looks[None], looks.get(path, looks[None]))}.values():
            monitor = em * (sizes["external"] + SCALE_SPARE_PT)
            retina = em * (sizes["builtin"] - SCALE_SPARE_PT) * 2
            reference = float(height) * (em if by_font else 1)
            if scale_of(monitor, reference) != 1 or scale_of(retina, reference) != 2:
                yield (f"{path.name}: CURSOR_HEIGHT_1X = {reference:g} does not tell a monitor at "
                       f"{sizes['external']:g} pt from Retina at {sizes['builtin']:g} pt, "
                       f"with {SCALE_SPARE_PT} pt to spare")
    if len(copies) > 1:
        yield "pixelScale() differs between " + " and ".join(
            ", ".join(names) for names in copies.values()
        )


def check(files):
    failures = 0
    if not files:
        for problem in cell_height_mismatches():
            print(problem, flush=True)
            failures += 1
        for problem in scale_mismatches():
            print(problem, flush=True)
            failures += 1
        for problem in cursor_style_reads():
            print(problem, flush=True)
            failures += 1
        for problem in metal_name_clashes():
            print(problem, flush=True)
            failures += 1
        for problem in struct_ternaries():
            print(problem, flush=True)
            failures += 1
        for problem in [*marker_mismatches(), *theme_problems(), *desktop_problems(), *readme_problems()]:
            print(problem, flush=True)
            failures += 1
    with tempfile.TemporaryDirectory() as tmp:
        for path in files or sorted(SHADERS.rglob("*.glsl")):
            print(path, flush=True)
            wrapped = Path(tmp) / "check.frag"
            wrapped.write_text(
                "#version 430 core\n" + HEADER + path.read_text() + FOOTER
            )
            failures += (
                subprocess.run(["glslangValidator", str(wrapped)]).returncode != 0
            )
    return int(bool(failures))


def label(path):
    """A preset's name, from its first line."""
    first = path.read_text().split("\n", 1)[0]
    return (
        first.removeprefix("// ghostty-fx:").strip()
        if first.startswith("// ghostty-fx:")
        else path.stem
    )


def stages(preset):
    """The shader files Ghostty runs for a preset, in order: cursors, then the effect."""
    fx = SHADERS / "fx"
    if preset == "off":
        return [SHADERS / "manga_frozen.glsl"]
    effect = fx / (preset + ".glsl")
    cursors = re.findall(r"^// ghostty-fx-cursor: (.+)$", effect.read_text(), re.M)
    return [fx / cursor for cursor in cursors] + [effect]


def stages_of(effect):
    """stages() for an effect file anywhere: its cursors from shaders/fx."""
    cursors = re.findall(r"^// ghostty-fx-cursor: (.+)$", effect.read_text(), re.M)
    return [SHADERS / "fx" / cursor for cursor in cursors] + [effect]


def without_accents(source):
    return re.sub(
        r"^const bool ACCENTS = true;",
        "const bool ACCENTS = false;",
        source,
        flags=re.M,
    )


def stage_sources(paths, effect_text=None, read=None, changes=""):
    """Use the final stage's ACCENTS setting for its paired cursors, also for
    variants, and set the constants in changes, in the cursors those they
    share. read(path), if given, gives the cursors' text (as pushed)."""
    effect = paths[-1].read_text() if effect_text is None else effect_text
    if changes:
        effect = with_constants(effect, changes, paths[-1].stem)
    plain = re.search(r"^const bool ACCENTS = false;", effect, re.M)
    for cursor in paths[:-1]:
        source = read(cursor) if read else cursor.read_text()
        source = without_accents(source) if plain else source
        yield cursor, with_shared(source, changes) if changes else source
    yield paths[-1], effect


def synthetic(args, scale=1, preset=None):
    """A synthetic macOS terminal and the uniforms that go with it, at a pixel
    scale; in a preset's own colors, if it brings a theme."""
    from PIL import Image, ImageColor, ImageDraw, ImageFont

    source = stages(preset)[-1].read_text() if preset else ""
    theme = preset_theme(source)
    swap = theme_swap(theme)
    if theme:  # the cursor, and a panel's
        swap |= {"#80faff": cursor_config(source)["color"], "#212231": "#" + theme["surface0"]}
    shown = lambda color: swap.get(color, color)

    # Row zero is the TOP of the synthetic image, both on upload and readback.
    # Ghostty on macOS reports the cursor's lower-left corner and positive size.
    width, height = 800, 360
    cell_w, cell_h = 10, 23
    x, y = 320, 138
    image = Image.new("RGBA", (width, height))
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 16)
    draw.rectangle((490, 0, width, height), fill=shown("#212231"))
    for pos, text, color in [
        ((20, 24), "# dim comment / mm 505", "#6c7086"),
        ((20, 55), "❯ git log --oneline", "#a6e3a1"),
        ((20, 86), "4c504b5c  cursor on text", "#f9e2af"),
        ((510, 24), "opaque application panel", "#cdd6f4"),
    ]:
        draw.text(pos, text, font=font, fill=shown(color))
    cursor_width = 2 if args.cursor == "bar" else cell_w
    # hollow: a block in a window without focus, as Ghostty draws it (an outline)
    if args.cursor == "hollow":
        draw.rectangle((x, y, x + cursor_width - 1, y + cell_h - 1), outline=shown("#80faff"))
    elif args.cursor != "hidden":
        draw.rectangle((x, y, x + cursor_width - 1, y + cell_h - 1), fill=shown("#80faff"))
    draw.text((x, y), "s: glyph under cursor", font=font, fill=shown("#cdd6f4"))
    if args.cursor == "block":
        draw.text((x, y), "s", font=font, fill=shown("#1e1e2e"))
    if scale != 1:
        image = image.resize((width * scale, height * scale), Image.NEAREST)

    color = (0.50, 0.98, 1.0)
    ground, letters = (0.118, 0.118, 0.180), (0.80, 0.84, 0.96)
    if theme:
        color, ground, letters = (tuple(v / 255 for v in ImageColor.getrgb(shown(name)))
                                  for name in ("#80faff", "#1e1e2e", "#cdd6f4"))
    cursor = (x, y + cell_h, cursor_width, cell_h)
    previous = (
        x - args.move[0] * cell_w,
        cursor[1] - args.move[1] * cell_h,
        *cursor[2:],
    )
    style = 2 if args.cursor == "bar" else 0
    values = dict(
        iResolution=(*image.size, 1),
        iTime=args.time,
        iDate=(2026, 12, 1, args.time % 86400),  # the clock doubles as time of day
        iTimeCursorChange=args.time - args.age,
        iCurrentCursor=tuple(v * scale for v in cursor),
        iPreviousCursor=tuple(v * scale for v in previous),
        iCurrentCursorStyle=style,
        iPreviousCursorStyle=style,
        iCursorVisible=int(args.cursor != "hidden"),
        iCursorColor=color,
        iCurrentCursorColor=(*color, 1),
        iPreviousCursorColor=(*color, 1),
        iForegroundColor=letters,
        iBackgroundColor=ground,
        iCursorText=ground,
        iFocus=int(args.cursor != "hollow"),
        iChannel0=0,
    )
    return image, values


class Chain:
    """A preset's stages compiled for one image size; each stage renders into its own texture."""

    def __init__(self, ctx, paths, size, values, effect_text=None, changes="", read=None):
        # Full-screen triangle, no vertex buffer.
        vertex = """#version 410 core
        void main() { vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                      gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }"""
        self.passes = []
        for path, stage in stage_sources(paths, effect_text, read):
            if changes and path != paths[-1]:
                # a variant's constants the cursor declares too (Tetromino's
                # STAGE, Demo's PART), as ghostty-fx sets them
                stage = with_shared(stage, changes)
            # macOS OpenGL stops at GLSL 4.1. Translate only array initializer syntax for the preview.
            source = re.sub(
                r"const vec3\[(\d+)\] (\w+) = \{(.*?)\};",
                r"const vec3 \2[\1] = vec3[\1](\3);",
                stage,
                flags=re.S,
            )
            program = ctx.program(
                vertex_shader=vertex,
                fragment_shader="#version 410 core\n" + HEADER + source + FOOTER,
            )
            for name, value in values.items():
                if name in program:
                    program[name].value = value
            texture = ctx.texture(size, 4)
            texture.repeat_x = texture.repeat_y = False
            self.passes.append(
                (
                    program,
                    ctx.vertex_array(program, []),
                    texture,
                    ctx.framebuffer([texture]),
                )
            )

    def render(self, source, time=None, cursor_age=None):
        texture = source
        for program, array, output, framebuffer in self.passes:
            if time is not None and "iTime" in program:
                program["iTime"].value = time
            if (
                time is not None
                and cursor_age is not None
                and "iTimeCursorChange" in program
            ):
                program["iTimeCursorChange"].value = time - cursor_age
            texture.use(0)
            framebuffer.use()
            array.render(vertices=3)
            texture = output
        return texture


WEBGL_HEADER = (
    "#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;\n"
    + re.sub(
        r"uniform vec3 iResolution, iChannelResolution\[4\], iPalette\[256\];",
        "uniform vec3 iResolution, iChannelResolution[4];",  # 256 vec3s exceed WebGL's uniform limit
        HEADER.replace("#line 1\n", ""),
    )
)
# GLSL ES converts no int to float on its own: the few places that rely on it
WEBGL_FIXES = [
    ("2*PI", "2.0*PI"),
    ("STRENGTH / 100,", "STRENGTH / 100.0,"),
    ("int(8 *", "int(8.0 *"),
    ("#define COLOR_BLEED   2\n", "#define COLOR_BLEED   2.0\n"),
]


def webgl_source(path, text=None):
    """A shader as WebGL2 runs it (GLSL ES 3.00), from its file or the text given."""
    source = re.sub(
        r"const vec3\[(\d+)\] (\w+) = \{(.*?)\};",
        r"const vec3 \2[\1] = vec3[\1](\3);",
        path.read_text() if text is None else text,
        flags=re.S,
    )
    for old, new in WEBGL_FIXES:
        source = source.replace(old, new)
    return WEBGL_HEADER + source + FOOTER


def cursor_config(text=""):
    """Cursor color, text color and style: Ghostty's config, then a preset's own lines."""
    lines = ghostty_config().splitlines() + re.findall(
        r"^// ghostty-fx-config: (.+)$", text, re.M
    )
    found = dict(color="#ffffff", text="#1e1e2e", style="block")
    for line in lines:
        key, _, value = (part.strip() for part in line.partition("="))
        if key in ("cursor-color", "cursor-text", "cursor-style") and value:
            found[key.removeprefix("cursor-")] = value
    return found


def current_preset():
    """The preset Ghostty runs now, as ghostty-fx selected it, or None."""
    conf = Path.home() / ".config/ghostty/fx.conf"
    return selection(conf.read_text() if conf.is_file() else "")


def selection(fx_conf):
    """The preset ghostty-fx selected, from its fx.conf: on battery, what runs may differ."""
    found = re.findall(r"^# ghostty-fx selected: (\S+)$", fx_conf, re.M) or re.findall(
        r"^custom-shader = shaders/fx/([^/\n]+)\.glsl$", fx_conf, re.M
    )
    return found[-1] if found else None


def battery_wh():
    """The battery's capacity now: its full charge in mAh at 3.86 V per cell, three cells."""
    out = subprocess.run(
        ["ioreg", "-rn", "AppleSmartBattery"], capture_output=True, text=True
    ).stdout
    found = re.search(r'"AppleRawMaxCapacity" = (\d+)', out)
    return int(found.group(1)) * 3 * 3.86 / 1000 if found else None


def chip():
    """The Mac's chip, such as M4 Pro."""
    out = subprocess.run(
        ["sysctl", "-n", "machdep.cpu.brand_string"], capture_output=True, text=True
    ).stdout
    return out.strip().removeprefix("Apple ") or "this Mac"


def power_run(path):
    """A measure --power --json run, with what page and headers need from it."""
    import datetime
    import statistics

    run = json.loads(path.read_text())
    if "off" not in run["median"]:
        raise SystemExit(f"{path}: no samples of 'off', the baseline")
    for spec in run["median"]:
        readings = [*run["rounds"].get(spec, []), run["median"][spec]]
        # GPU busy may be missing (None): a profile from a paired comparison
        # that kept only GPU power
        if len(readings) < 2 or not all(
            isinstance(row.get(key), (int, float)) and math.isfinite(row[key])
            or (key == "active" and row.get(key) is None)
            for row in readings
            for key in ("gpu", "active")
        ):
            raise SystemExit(f"{path}: missing or invalid GPU readings for {spec}")
    if set(run["rounds"]) != set(run["median"]):
        raise SystemExit(f"{path}: missing samples or medians")
    # what the Mac drew over the whole run; older files use NaN for missing readings
    loads = [
        s["mac"]
        for samples in run["rounds"].values()
        for s in samples
        if isinstance(s.get("mac"), (int, float)) and s["mac"] == s["mac"]
    ]
    return dict(
        median=run["median"],
        mac_w=round(statistics.median(loads) / 1000, 1) if loads else 7.0,
        machine=run["machine"],
        date=datetime.date.fromisoformat(run["date"][:10]),
        battery_wh=run["battery_wh"],
        source=run["source"],
        display=run["display"],
        # a paired profile's per-preset costs, each against its own effects off
        extra=run.get("extra", {}),
        chains=run.get("chains", {}),
        # per edited preset, the pushed version (the baseline) from the same rounds
        baseline=run.get("baseline", {}),
        path=path,
    )


def displays():
    """Whether only the built-in panel is active. External displays may omit Connection Type."""
    # macOS now and then answers without any display, for a moment: that ended
    # a run of hours (December 2026), so ask again before giving up
    for attempt in range(5):
        if attempt:
            time.sleep(2)
        out = subprocess.run(
            ["system_profiler", "SPDisplaysDataType"], capture_output=True, text=True
        ).stdout
        screens = re.findall(r"^\s*Resolution: .+$", out, re.M)
        if screens:
            break
    else:
        raise ValueError("could not determine display configuration")
    internal = re.search(
        r"^\s*(?:Connection Type: Internal|Display Type: Built-[Ii]n.*)$", out, re.M
    )
    return "builtin" if len(screens) == 1 and internal else "external"


def power_source():
    """The Mac's current power source, as reported by pmset."""
    out = subprocess.run(
        ["pmset", "-g", "batt"], capture_output=True, text=True, check=True
    ).stdout
    for hint, source in [("'Battery Power'", "battery"), ("'AC Power'", "ac")]:
        if hint in out:
            return source
    raise ValueError("could not determine power source")


def power_machines(paths):
    """Per machine (in the order of its newest run), its runs (from measure
    --power --json), one per display, external first.

    Light or not follows the display: the built-in one, at 120 Hz, keeps the GPU
    far busier than 1440p monitors at 60 Hz, on AC as on battery. With no
    paths, every tools/power*.json: per machine and display the newest run (the
    largest of a day), and older or smaller ones of the same machine that add
    what it lacks (each against its own effects off, as baselines drift); one
    machine's readings never fill another's. Per preset: its extra GPU power
    (mW) and how much of the time the GPU was busy (%), for each variant it
    offers, by its id."""

    here = Path(__file__).parent
    def newest_largest(path):
        # by day; within it a later paired run first (it holds what was edited since)
        run = json.loads(path.read_text())
        stamp = re.search(r"\d{8}T\d{6}Z", (run.get("paired") or {}).get("run", ""))
        return run["date"][:10], stamp[0] if stamp else "", len(run["median"])

    paths = paths or sorted(here.glob("power*.json"), key=newest_largest, reverse=True)
    if not paths:
        raise SystemExit("no power measurement files found")
    loaded = {}
    for path in paths:
        run = power_run(path)
        loaded.setdefault(run["machine"], []).append(run)
    return {machine: machine_runs(runs) for machine, runs in loaded.items()}


def power_runs(paths, machine=None):
    """One machine's runs, as power_machines makes them, and the machine: the
    one named, or the only one the runs are from."""
    machines = power_machines(paths)
    if machine is None:
        if len(machines) > 1:
            raise SystemExit(
                f"runs from {' and '.join(machines)}: pick one with --machine"
            )
        machine = next(iter(machines))
    if machine not in machines:
        raise SystemExit(f"no power readings from {machine} (only {', '.join(machines)})")
    return machines[machine], machine


def machine_runs(loaded):
    """One machine's runs (from power_run, newest first), merged per display."""
    runs = []
    for run in loaded:
        median, base = run["median"], run["median"]["off"]["gpu"]

        # presets no longer installed stay in the run, not here
        def cost(spec):
            # what a preset adds; below the baseline is noise, nothing measurable
            paired = run["extra"].get(spec, {}).get("gpu")
            if paired is not None:
                return max(0, round(paired))
            return max(0, round(median[spec]["gpu"] - base)) if spec in median else None

        def busy(spec):
            found = median.get(spec, {}).get("active")
            return None if found is None else round(found)

        def work(spec):
            """GPU cycles a preset adds, millions a second (busy share x clock)."""
            paired = run["extra"].get(spec, {}).get("cycles")
            if paired is not None:
                return round(paired)
            row, base_row = median.get(spec, {}), median["off"]
            if None in (row.get("active"), row.get("clock"), base_row.get("active"), base_row.get("clock")):
                return None
            return round((row["active"] * row["clock"] - base_row["active"] * base_row["clock"]) / 100)

        extra, active, cycles, pushed = {}, {}, {}, {}
        for key in available():
            specs = {v.id: key + (":" + v.changes if v.changes else "") for v in variants_of(key)}
            extra[key] = {part: cost(spec) for part, spec in specs.items()}
            active[key] = {part: busy(spec) for part, spec in specs.items()}
            cycles[key] = {part: work(spec) for part, spec in specs.items()}
            # the pushed version beside an edited one, from the same rounds
            then = {part: run["baseline"][spec] for part, spec in specs.items() if spec in run["baseline"]}
            if then:
                pushed[key] = {
                    part: dict(gpu=max(0, round(b["gpu"])),
                               # busy as the page shows it: the share of time, effects off's plus the preset's
                               active=None if None in (b.get("active"), busy("off")) else round(busy("off") + b["active"]),
                               cycles=None if b.get("cycles") is None else round(b["cycles"]))
                    for part, b in then.items()
                }
        # what the readings can't tell from effects off (mW): in a paired profile
        # the highest round of any preset whose rounds reach effects off (at
        # least 50 mW). A run whose cheapest round stays above what older
        # profiles assume (0.3 W with the monitors, 0.1 W built-in), such as
        # one of a single costly preset, cannot tell: the run before gives it.
        default = 300 if run["display"] == "external" else 100
        ranges = [e["gpu_range"] for e in run["extra"].values() if e.get("gpu_range")]
        if not ranges:
            floor = default
        elif any(low <= 0 for low, high in ranges):
            floor = max([50] + [high for low, high in ranges if low <= 0])
        else:
            floor = 50 if min(low for low, high in ranges) <= default else None
        runs.append(
            dict(
                floor_mw=None if floor is None else round(floor),
                machine=run["machine"],
                display=run["display"],
                source=run["source"],
                date=run["date"],
                active=active,
                cycles=cycles,
                off_active=busy("off"),
                battery_wh=run["battery_wh"],
                extra=extra,
                # the day each figure is from, as older runs fill in below
                days={key: {part: run["date"].isoformat() for part, mw in parts.items() if mw is not None}
                      for key, parts in extra.items()},
                pushed=pushed,
            )
        )
    merged = {}
    for r in runs:
        first = merged.setdefault(r["display"], r)
        if first is not r and first["source"] == r["source"]:
            if first["floor_mw"] is None:
                first["floor_mw"] = r["floor_mw"]
            for key, parts in r["extra"].items():
                for part, mw in parts.items():
                    if (
                        first["extra"].setdefault(key, {}).get(part) is None
                        and mw is not None
                    ):
                        first["extra"][key][part] = mw
                        first["days"].setdefault(key, {})[part] = r["days"][key][part]
                        first["active"].setdefault(key, {})[part] = (
                            r["active"].get(key, {}).get(part)
                        )
                        first["cycles"].setdefault(key, {})[part] = (
                            r["cycles"].get(key, {}).get(part)
                        )
                        if part in r["pushed"].get(key, {}):
                            first["pushed"].setdefault(key, {})[part] = r["pushed"][key][part]
    for r in merged.values():
        if r["floor_mw"] is None:
            r["floor_mw"] = 50
    return sorted(merged.values(), key=lambda r: r["display"] != "external")


def page(args):
    """The FX page: measured power (from measure --power --json runs, with external
    monitors and on the built-in display) and a live preview of each preset."""

    machines = power_machines(args.json)
    this = chip()
    campaign = load_campaign(args)
    for runs in machines.values():
        for r in runs:
            r["date"] = r["date"].isoformat()
    # every preset, in the switcher's order; one a run did not measure has no number in it
    effects = [
        dict(
            key=key,
            name=label(SHADERS / "fx" / (key + ".glsl")),
            # what it offers, the full effect first (see bin/ghostty-fx)
            variants=[dict(id=v.id, name=v.name, lighter=v.lighter) for v in variants_of(key)],
            # existing, modified (since pushed), new (not pushed yet) or
            # candidate (a release candidate, on compare-power's RC_BRANCH)
            kind=campaign.preset_kind(key) if campaign else "existing",
        )
        for key in available()
    ]

    # compare-power's cases as preset and variant
    case_variant = {case: (key, id) for key in available() for id, case in campaign.offered(key).items()} if campaign else {}

    @functools.cache
    def states(machine):
        """Per display, per preset, per variant: measured, changed, maybe changed,
        missing; and the date of the profile each figure comes from."""
        if not campaign:
            return {}, {}
        table = campaign.gaps(machine)
        out, dates = {}, {}
        for display, rows in table.items():
            for case, row in rows.items():
                preset, part = case_variant[case]
                out.setdefault(display, {}).setdefault(preset, {})[part] = row["state"]
                dates.setdefault(display, {}).setdefault(preset, {})[part] = row.get("date")
        return out, dates

    @functools.cache
    def trials(machine):
        """Per display, per release candidate, per variant: its newest run not
        kept as a profile yet (compare-power's trials), beside the base."""
        if not campaign:
            return {}
        out = {}
        for display, cases in campaign.trials(machine).items():
            for case, t in cases.items():
                preset, part = case_variant[case]
                out.setdefault(display, {}).setdefault(preset, {})[part] = t
        return out

    # Each machine with its own battery; --battery-wh and the battery as it
    # is now stand for this Mac's only.
    data = dict(
        machines={
            machine: dict(
                runs=runs,
                battery_wh=(args.battery_wh if machine == this else None)
                or runs[-1]["battery_wh"]
                or (battery_wh() if machine == this else None)
                or 70.0,
                states=states(machine)[0],
                dates=states(machine)[1],
                trials=trials(machine),
            )
            for machine, runs in machines.items()
        },
        this_machine=this,
        light_w=args.light_w,
        # what the lighter variant must save to start by itself: on battery, and on a dense display
        lighter_w=switcher()["LIGHTER_W"],
        lighter_dense_w=switcher()["LIGHTER_DENSE_W"],
        font_pt=display_font_sizes(),
        font_em=switcher()["NORMAL_EM"],
        cursor=cursor_config(),
        current=current_preset(),
        # what ghostty-fx last did, for the page to follow (a script it loads)
        state_url=(Path.home() / ".config/ghostty/fx-state.js").as_uri(),
        # what measure has done so far, while it runs
        measure_url=(Path.home() / ".config/ghostty/fx-measure.js").as_uri(),
        # the comparisons look has open, per preset (look_overview writes it)
        look_url=(LOOK_DIR / "open.js").as_uri(),
        effects=effects,
    )
    # what is left to do for the new and edited presets, on this Mac: the
    # presets (with their displays) not measured as they are now, and the run
    # that measures just those
    need, cases = {}, []
    for display, presets in data["machines"].get(this, {}).get("states", {}).items():
        for key, parts in presets.items():
            # a release candidate's current trial measures it as it is now
            tried = trials(this).get(display, {}).get(key, {})
            todo = [part for part, state in parts.items()
                    if state != "measured" and not (part in tried and not tried[part]["stale"])]
            if todo:
                need.setdefault(key, []).append(display)
                cases += [campaign.offered(key)[part] for part in todo]
    root = Path(__file__).resolve().parents[1]
    here = ("~/" + str(root.relative_to(Path.home())) if root.is_relative_to(Path.home()) else str(root)) if campaign else None
    data["todo"] = dict(
        presets=need,
        minutes=round(campaign.run_minutes(campaign.steps(cases), len({d for ds in need.values() for d in ds}))) if campaign else None,
        command=f"cd {here} && sudo -v && caffeinate -di python3 tools/watch-power.py --fill",
    ) if need and here else None

    # effects off still runs the default cursor shader, the baseline every effect adds to
    def page_chain(paths, cursor, effect_text=None, read=lambda path: path.read_text(), changes=""):
        return dict(
            **page_look(effect_text or "", read),
            stages=[
                webgl_source(path, source)
                for path, source in stage_sources(paths, effect_text, read, changes)
            ],
            cursor=cursor,
        )

    chains = {"off": page_chain(stages("off"), cursor_config())}
    for e in effects:
        paths = stages(e["key"])
        source = paths[-1].read_text()
        cursor = cursor_config(source)
        chains[e["key"]] = page_chain(paths, cursor, source)
        others = variants_of(e["key"])[1:]
        for v in others:
            chains[f"{e['key']}~{v.id}"] = page_chain(paths, cursor, source, changes=v.changes)
        # an edited preset as pushed too ("@"), to switch between them
        # (with the cursors it named then, as they were then); a release
        # candidate as its base measured it (compare-power's BASE_REF), alike
        base = None
        if e["kind"] == "candidate":
            try:
                base = campaign.git("rev-parse", "--verify", "-q", campaign.BASE_REF.format(e["key"]) + "^{commit}")
                campaign.at_revision(base)(f"shaders/fx/{e['key']}.glsl")
            except (subprocess.CalledProcessError, ValueError):
                base = None
        e["versions"] = "pushed" if e["kind"] == "modified" else "base" if base else None
        if e["versions"]:
            pushed = campaign.at_revision(base or campaign.released())
            then = pushed(f"shaders/fx/{e['key']}.glsl")
            fx = SHADERS / "fx"
            then_paths = [fx / c for c in re.findall(r"^// ghostty-fx-cursor: (.+)$", then, re.M)] + [paths[-1]]
            read = lambda path: pushed(f"shaders/fx/{path.relative_to(fx).as_posix()}")
            chains[e["key"] + "@"] = page_chain(then_paths, cursor_config(then), then, read)
            for v in others:
                # what the older version lacks, it runs whole
                there = switcher()["shared_changes"](then, v.changes)
                chains[f"{e['key']}@~{v.id}"] = page_chain(then_paths, cursor_config(then), then, read, there)
    template = (Path(__file__).parent / "fx-page.html").read_text()
    html = template.replace("/*DATA*/null", json.dumps(data).replace("</", "<\\/")).replace(
        "/*CHAINS*/null", json.dumps(chains).replace("</", "<\\/")
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(html)
    for machine, r in ((m, r) for m, runs in machines.items() for r in runs):
        unmeasured = [
            k + (f" ({part})" if len(v) > 1 else "")
            for k, v in r["extra"].items()
            for part, mw in v.items()
            if mw is None
        ]
        print(
            f"{args.output}: {machine}, {r['display']} display, measured {r['date']}"
            + (f"; not measured: {', '.join(unmeasured)}" if unmeasured else "")
        )


def load_campaign(args):
    """compare-power.py, for what the profiles hold against the shaders there
    now: only for this checkout's presets and its own profiles, else None."""
    tool = Path(__file__).with_name("compare-power.py")
    if args.json or SHADERS.resolve() != Path(__file__).resolve().parents[1] / "shaders" or not tool.is_file():
        return None
    import importlib.util

    spec = importlib.util.spec_from_file_location("compare_power", tool)
    campaign = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(campaign)
    return campaign


def measured_code(preset_text, cursor_text):
    """The code a preset's figures belong to: its own and its cursor shader's,
    comments and spacing aside, and the font it brings, as bin/ghostty-fx
    reads the stamp."""
    code = switcher()["code"]
    both = code(preset_text) + "\n" + code(cursor_text or "")
    return hashlib.sha256(both.encode()).hexdigest()[:8]


def headers(args):
    """Each preset's "// Power" lines, after its ghostty-fx lines: a pair per
    machine (the newest first), from the runs as page reads them, so that
    ghostty-fx takes the figures of the Mac it runs on."""
    import datetime

    machines = power_machines(args.json)
    if args.machine:
        machines = {args.machine: power_runs(args.json, args.machine)[0]}
    # under the run's floor a figure is only a bound, "<0.8 W", as on the page
    watts = lambda mw, floor: (
        "not measured" if mw is None
        else f"<{floor / 1000:.{2 if floor < 95 else 1}f} W" if mw < floor
        else f"{mw / 1000:.{2 if mw < 9995 else 1}f} W"
    )
    place = dict(external="external", builtin="built-in")
    # Each pair stamped with the code it measured ("code <hex>", see
    # measured_code), so ghostty-fx gives an edited preset's versions each
    # their own figures: the code there now, else as pushed, where the
    # profiles measured exactly that on every display of the pair.
    campaign = load_campaign(args)
    if campaign:
        released = campaign.at_revision(campaign.released())
        tables = {m: (campaign.gaps(m, [r["display"] for r in runs]),
                      campaign.gaps(m, [r["display"] for r in runs], released))
                  for m, runs in machines.items()}

    @functools.cache
    def base_of(preset, machine):
        """A new preset's base (compare-power's BASE_REF): its gaps and reader."""
        try:
            rev = campaign.git("rev-parse", "--verify", "-q", campaign.BASE_REF.format(preset) + "^{commit}")
        except subprocess.CalledProcessError:
            return None
        read = campaign.at_revision(rev)
        return campaign.gaps(machine, [r["display"] for r in machines[machine]], read), read

    def stamp(preset, machine):
        if not campaign:
            return ""
        pairs = list(zip(tables[machine], (lambda path: (SHADERS.parent / path).read_text(), released)))
        # a release candidate's figures may be of its base, the code as it was measured
        if base_of(preset, machine):
            pairs.append(base_of(preset, machine))
        for table, read in pairs:
            states = [row["state"] for rows in table.values() for (p, _), row in rows.items() if p == preset]
            if states and all(s == "measured" for s in states):
                try:
                    text = read(f"shaders/fx/{preset}.glsl")
                    cursor = re.search(r"^// ghostty-fx-cursor:(.*)$", text, re.M)
                    return f"; code {measured_code(text, read('shaders/fx/' + cursor.group(1).strip()) if cursor else '')}"
                except (OSError, ValueError):
                    return ""
        return ""

    for preset in available():
        path = SHADERS / "fx" / (preset + ".glsl")
        blocks = []
        for machine, runs in machines.items():
            # the preset's own newest figure, not the machine's: a run may be of one preset
            days = [day for r in runs for day in r["days"].get(preset, {}).values()]
            newest = datetime.date.fromisoformat(max(days)) if days else max(r["date"] for r in runs)
            when = newest.strftime("%B %Y") + stamp(preset, machine)
            parts = []
            for r in runs:
                # the full effect, then each other variant by its name (as ghostty-fx's costs() reads them)
                parts.append(f"{place[r['display']]} " + ", ".join(
                    ("" if v.id == "full" else v.name + " ") + watts(r["extra"][preset][v.id], r["floor_mw"])
                    for v in variants_of(preset)))
            blocks.append(
                f"// Power (GPU over effects off; {machine}, {when}; see fx/README.md, Battery cost):\n"
                f"// {'; '.join(parts)}.\n"
            )
        text = path.read_text()
        # earlier runs' lines
        text = re.sub(r"^// Power \(GPU.*?\n// .*?\n", "", text, flags=re.M)
        head = text.splitlines(keepends=True)
        # the leading block only: a "// ghostty-fx-variants" line may sit by its constants
        last = 0
        while last + 1 < len(head) and head[last + 1].startswith("// ghostty-fx"):
            last += 1
        head.insert(last + 1, "".join(blocks))
        path.write_text("".join(head))
        print(f"{path.name}: " + " | ".join(b.splitlines()[1][3:] for b in blocks))


def preview(args):
    import moderngl as gl
    from PIL import Image

    name, _, changes = args.preset.partition(":")
    image, values = synthetic(args, preset=name)
    ctx = gl.create_standalone_context(require=410)
    source = ctx.texture(image.size, 4, image.convert("RGBa").tobytes())
    source.repeat_x = source.repeat_y = False
    _, text = variant(args.preset)
    output = Chain(ctx, stages(name), image.size, values, text, changes).render(source)
    pixels = Image.frombytes("RGBa", image.size, output.read()).convert("RGBA")
    backdrop = Image.new("RGBA", image.size, "#283342")
    backdrop.alpha_composite(pixels)
    backdrop.convert("RGB").save(args.output)


def bench(args):
    """GPU time per frame of each preset's whole chain, from timer queries."""
    import statistics

    import moderngl as gl
    from PIL import Image

    running = current_preset()
    if running not in (None, "off") and not args.shared and subprocess.run(
            ["pgrep", "-x", "ghostty"], capture_output=True).returncode == 0:
        raise SystemExit(
            f"Ghostty runs {running}, which shares the GPU: bench times then swing by half\n"
            "between runs and rank trims wrongly. Turn effects off for the bench (bin/ghostty-fx off,\n"
            "after asking whoever uses Ghostty; select it again afterwards), or pass --shared.")
    image, values = synthetic(args, scale=args.scale)
    if args.image:
        # A real screenshot is better content; the cursor stays where the synthetic one is.
        image = Image.open(args.image).convert("RGBA")
        values["iResolution"] = (*image.size, 1)
    ctx = gl.create_standalone_context(require=410)
    source = ctx.texture(image.size, 4, image.convert("RGBa").tobytes())
    source.repeat_x = source.repeat_y = False
    presets = args.presets or ["off"] + available()
    width, height = image.size
    chains = {}
    for preset in presets:
        key, text = variant(preset)
        if key == "blank":
            text, paths = BLANK, [SHADERS / "fx" / "blank.glsl"]
        elif text is not None and key.endswith(".glsl"):
            paths = stages_of(Path(key))
        else:
            paths = stages(key.partition(":")[0])
        chains[preset] = Chain(ctx, paths, image.size, values, text, preset.partition(":")[2])

    def time(chain):
        times = []
        for frame in range(args.frames + 5):
            query = ctx.query(time=True)
            with query:
                chain.render(source, args.time + frame / 60, cursor_age=args.age)
            # Read a pixel of every frame: a frame nobody reads may be skipped
            # by the driver, and then measures as nearly free.
            chain.passes[-1][3].read(viewport=(frame % width, 0, 1, 1))
            if frame >= 5:
                times.append(query.elapsed / 1e6)
        return statistics.median(times)

    # rounds: the presets in turn, again and again, so a slow stretch of the
    # GPU falls on all of them; the median of the rounds, and their spread
    rounds = {preset: [] for preset in presets}
    for _ in range(args.rounds):
        for preset in presets:
            rounds[preset].append(time(chains[preset]))
    print(f"{width}x{height} px; median GPU time of {args.frames} frames"
          + (f", median of {args.rounds} rounds (spread: lowest to highest)" if args.rounds > 1 else ""))
    for preset in presets:
        ms = statistics.median(rounds[preset])
        label = Path(preset).name if ".glsl" in preset else preset
        spread = f"   {min(rounds[preset]):.2f}-{max(rounds[preset]):.2f}" if args.rounds > 1 else ""
        print(f"{label:28} {ms:6.2f} ms   {ms * 120 / 10:5.1f}% of a second at 120 fps{spread}")


BLANK = ("// ghostty-fx: Blank\n"
         "void mainImage(out vec4 o, in vec2 f) { o = texture(iChannel0, f / iResolution.xy); }\n")


def variant(spec):
    """A preset, or one with constants changed: "aoc:FAR_TAPS=12,GLOW_FAR=0.1".

    Returns its id and, for a variant, the text of a temporary effect file.
    """
    name, _, changes = spec.partition(":")
    if name.endswith(".glsl"):
        # a shader file outside the tree, such as a trial copy in a scratch folder
        if not Path(name).is_file():
            raise ValueError(f"no shader file '{name}'")
        text = Path(name).read_text()
        return name, with_constants(text, changes, name) if changes else text
    path = SHADERS / "fx" / (name + ".glsl")
    if name in ("blank", "off") and not changes:
        return name, None
    if not path.is_file():
        raise ValueError(f"unknown preset '{name}'")
    if not changes:
        return name, None
    text = with_constants(path.read_text(), changes, name)
    first, rest = text.split("\n", 1)
    return spec, f"{first} [{changes}] (while measuring)\n{rest}"


def with_shared(text, changes):
    """The text with those of the changes set whose constants it declares."""
    shared = [c for c in changes.split(",")
              if re.search(rf"^const \w+ {re.escape(c.partition('=')[0])} = ", text, re.M)]
    return with_constants(text, ",".join(shared)) if shared else text


def with_constants(text, changes, name="shader"):
    """The shader's text with constants set, changes as in "FIZZ=false,FAR=false";
    each must be declared once (const <type> NAME = ...;)."""
    for change in changes.split(","):
        key, _, value = change.partition("=")
        pattern = rf"^(const \w+ {re.escape(key)} = )[^;]+;"
        if len(re.findall(pattern, text, re.M)) != 1 or not value:
            raise ValueError(f"{name}: no single constant {key} to set, or no value")
        text = re.sub(pattern, lambda m: f"{m[1]}{value};", text, flags=re.M)
    return text


# what measure --power accepts as a quiet Mac, with effects off: GPU power in mW
# per display, about twice what a run reads there with effects off (with the
# monitors 500 to 680 mW, on the built-in display at 120 Hz 900 to 1250 mW, in
# the runs of December 2026), and the GPU time of any app besides Ghostty and
# WindowServer, in ms per second
QUIET_GPU = {"external": 1500, "builtin": 2500}
QUIET_APP_GPU = 20.0


def measure(args):
    """Switch presets in the running Ghostty and sample the GPU: utilization, or with
    --power (as root) GPU, CPU and the whole Mac's power and the GPU's clock,
    alternating presets over --rounds."""
    import fcntl
    import pwd
    import statistics

    if not math.isfinite(args.seconds) or args.seconds <= 0 or args.rounds < 1:
        raise SystemExit("--seconds and --rounds must be positive")
    if not math.isfinite(args.settle) or args.settle < 0:
        raise SystemExit("--settle must be nonnegative")
    if args.power and not float(args.seconds).is_integer():
        raise SystemExit("--power needs a whole number of seconds")

    # each preset in full, also where ghostty-fx starts a lighter variant
    # (built-in display, battery) or one is picked; the selection from before is restored as ghostty-fx's
    # saved state says: fx[3:]. The FX page pauses its preview while
    # ghostty-fx says it is measuring.
    fx = [
        "env",
        "GHOSTTY_FX_VARIANT=full",
        "GHOSTTY_FX_MEASURING=on",
        str(Path(__file__).resolve().parents[1] / "bin" / "ghostty-fx"),
    ]
    # powermetrics needs root; Ghostty, its config and System Events are the user's
    user = os.environ.get("SUDO_USER") if os.geteuid() == 0 else None
    if args.power and os.geteuid() != 0:
        raise SystemExit(
            "--power reads powermetrics, which needs root: run it with sudo"
        )
    as_user = ["sudo", "-H", "-u", user] if user else []
    owner = pwd.getpwnam(user) if user else None
    home = Path(owner.pw_dir) if owner else Path.home()

    def save(path, data, mode=0o644):
        tmp = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
        try:
            with tmp:
                tmp.write(data)
                if owner:
                    os.fchown(tmp.fileno(), owner.pw_uid, owner.pw_gid)
                os.fchmod(tmp.fileno(), mode)
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)

    # What the FX page shows while this runs (it loads this as a script):
    # every line printed, and the step under way.
    progress_path = home / ".config/ghostty/fx-measure.js"
    paired = any(spec.startswith(".paired-") for spec in args.presets)

    def label(spec):
        """A paired stage as people read it: crt-amber/plain old, not its temporary path."""
        found = re.fullmatch(
            r"\.paired-[^/]+/(.+)-(plain|accents|single)-(old|new)", spec
        )
        return f"{found[1]}/{found[2]} {found[3]}" if found else spec

    # compare-power.py passes its whole schedule as one round, each of its
    # rounds starting with off: show those rounds, as a person counts them.
    shown_rounds = args.presets.count("off") if paired else args.rounds
    # a stretch of a longer run: its lines so far, and its steps done and in all
    run_id = getattr(args, "in_run", None)
    earlier = []
    if run_id:
        try:
            was = json.loads(progress_path.read_text().removeprefix("ghosttyFxMeasure(").rstrip().removesuffix(");"))
            earlier = was["lines"] if was.get("run") == run_id else []
        except (OSError, ValueError, KeyError):
            pass
    done0, total0 = (int(x) for x in args.progress.split(",")) if getattr(args, "progress", None) else (0, 0)
    progress = dict(
        running=True,
        run=run_id,
        paused=None,
        lines=earlier,
        step=None,
        round=0,
        rounds=shown_rounds,
        done=0,
        total=0,
        per=args.settle + args.seconds,
        started=time.time(),
    )

    def report(line=None, **changes):
        if line is not None:
            progress["lines"].append(line)
        progress.update(changes, updated=time.time())
        save(progress_path, f"ghosttyFxMeasure({json.dumps(progress)});\n".encode())

    # In a terminal, a status line under the output, as the FX page shows it:
    # a bar, the step under way and the time left, redrawn at each step.
    tty = [sys.stdout.isatty()]  # a list, so the end can switch it off

    def status():
        if not tty[0] or not progress["total"]:
            return
        done, total = progress["done"], progress["total"]
        took = time.time() - progress.get("loop_started", time.time())
        here = done - done0  # this stretch's steps
        per = (
            took / here if here > 0 else progress["per"] + 1.5
        )  # switching takes a moment too
        left = round(per * (total - done) / 60)
        filled = round(24 * done / total)
        step = (
            f"{progress['step']}, round {progress['round']}"
            if progress["step"]
            else "starting"
        )
        sys.stdout.write(
            f"\r\033[K{'█' * filled}{'░' * (24 - filled)}  {done}/{total}  {step}  "
            f"{'under a minute' if left < 1 else f'{left} min'} left"
        )
        sys.stdout.flush()

    def say(text=""):
        # A paired run's terminal may be part of the workload: there only the
        # status line, redrawn in place, so nothing scrolls between arms. Its
        # lines still reach the FX page.
        if paired:
            report(text)
            status()
            return
        if tty[0]:
            sys.stdout.write(
                "\r\033[K"
            )  # the status line gives way, and comes back under it
        print(text, flush=True)
        report(text)
        status()

    def utilization():
        out = subprocess.run(
            ["ioreg", "-r", "-d", "1", "-c", "IOAccelerator"],
            capture_output=True,
            text=True,
        ).stdout
        return int(re.search(r'"Device Utilization %"=(\d+)', out).group(1))

    def system_load():
        """What the whole Mac draws, in mW, as its battery controller reports it."""
        out = subprocess.run(
            ["ioreg", "-rn", "AppleSmartBattery"], capture_output=True, text=True
        ).stdout
        found = re.search(r'"SystemLoad"=(\d+)', out)
        return float(found.group(1)) if found else None

    def power(seconds):
        """Medians over the seconds: GPU, CPU and whole-Mac power in mW, the GPU's
        active residency in % and clock in MHz."""
        # into a file, not a pipe: its output fills a pipe within seconds, and
        # powermetrics then waits for it to be read
        with tempfile.TemporaryFile("w+") as report:
            run = subprocess.Popen(
                [
                    "powermetrics",
                    "--samplers",
                    "cpu_power,gpu_power",
                    "-i",
                    "1000",
                    "-n",
                    str(int(seconds)),
                ],
                stdout=report,
                stderr=subprocess.DEVNULL,
                text=True,
            )
            mac = []
            try:
                while run.poll() is None:
                    check_pause()
                    load = system_load()
                    if load is not None:
                        mac.append(load)
                    time.sleep(1.0)
            finally:
                if run.poll() is None:
                    run.kill()
                run.wait()
            if run.returncode:
                raise SystemExit(f"powermetrics exited with status {run.returncode}")
            report.seek(0)
            out = report.read()

        def median(section, pattern):
            # cpu_power also reports GPU Power. Read one value per interval
            # from the sampler that owns the metric, never from its summary in another.
            blocks = re.findall(
                rf"^\*{{4}} {section} \*{{4}}[ \t]*\n(.*?)(?=^\*{{3,}}|\Z)",
                out,
                re.M | re.S,
            )
            if len(blocks) != int(seconds):
                raise SystemExit(
                    f"powermetrics: expected {int(seconds)} {section} sections, got {len(blocks)}"
                )
            values = []
            for block in blocks:
                matches = re.findall("^" + pattern, block, re.M)
                if len(matches) != 1:
                    raise SystemExit(
                        f"powermetrics: expected one {pattern} in {section}, got {len(matches)}"
                    )
                values.append(float(matches[0]))
            return statistics.median(values)

        return dict(
            gpu=median("GPU usage", r"GPU Power: (\d+) mW"),
            cpu=median("Processor usage", r"CPU Power: (\d+) mW"),
            mac=statistics.median(mac) if mac else None,
            active=median("GPU usage", r"GPU HW active residency:\s+([\d.]+)%"),
            clock=median("GPU usage", r"GPU HW active frequency: (\d+) MHz"),
        )

    class Paused(Exception):
        pass

    def check_pause():
        """Stop the step under way while the caller says so (--pause-file)."""
        if getattr(args, "pause_file", None) and args.pause_file.exists():
            raise Paused

    def settle(seconds):
        end = time.monotonic() + seconds
        while (left := end - time.monotonic()) > 0:
            check_pause()
            time.sleep(min(0.5, left))

    def quiet():
        """Whether the Mac is quiet enough to measure, with effects off: the GPU's
        power, and the apps besides Ghostty and WindowServer that use the GPU
        (a browser running a WebGL page keeps it busy without being in front)."""
        with tempfile.TemporaryFile("w+") as report:
            subprocess.run(
                [
                    "powermetrics",
                    "--samplers",
                    "tasks,gpu_power",
                    "--show-process-gpu",
                    "-i",
                    "1000",
                    "-n",
                    "5",
                ],
                stdout=report,
                stderr=subprocess.DEVNULL,
                text=True,
                check=True,
            )
            report.seek(0)
            out = report.read()
        gpu = [float(v) for v in re.findall(r"GPU Power: (\d+) mW", out)]
        busy = {}
        # each sample's task table: name, pid, CPU ms/s, ..., GPU ms/s as the last column
        tables = re.findall(
            r"\*\*\* Running tasks \*\*\*\n(.*?)(?=\n\*\*\*|\Z)", out, re.S
        )
        for line in "\n".join(tables).splitlines():
            found = re.match(r"^(\S.*?)\s+(-?\d+)\s+[\d.]+\s+.*\s([\d.]+)\s*$", line)
            if not found or found.group(1).strip() in ("ALL_TASKS", "DEAD_TASKS"):
                continue
            name = found.group(1).strip()
            if name.lower().startswith(("ghostty", "windowserver")):
                continue
            busy[name] = max(busy.get(name, 0.0), float(found.group(3)))
        loud = sorted(
            ((ms, name) for name, ms in busy.items() if ms > QUIET_APP_GPU),
            reverse=True,
        )
        if not gpu or not tables:
            raise SystemExit("quiet check missing GPU power or task readings")
        return statistics.median(gpu), loud

    def frontmost():
        script = 'tell application "System Events" to name of first process whose frontmost is true'
        return subprocess.run(
            as_user + ["osascript", "-e", script], capture_output=True, text=True
        ).stdout.strip()

    config = progress_path.parent
    if paired and args.json:
        destination = args.json.resolve()
        if destination.parent == Path(__file__).resolve().parent and destination.match(
            "power*.json"
        ):
            raise SystemExit("paired samples cannot replace an FX page power profile")
    with ExitStack() as cleanup:
        # Two measurements must not race each other through the same terminal state.
        lock = os.open(config, os.O_RDONLY)
        cleanup.callback(os.close, lock)
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit("another measurement is running")
        if os.path.lexists(config / ".ghostty-fx-lab"):
            raise SystemExit(
                "Ghostty FX lab review owns fx.conf; finish the review before measuring"
            )

        # "all": the baseline, an effect that changes nothing, then every preset as the switcher orders them
        # each in full, then its other variants
        every = [
            v
            for name in available()
            for v in [name] + [f"{name}:{v.changes}" for v in variants_of(name)[1:]]
        ]
        presets = [
            p
            for spec in args.presets
            for p in (["off", "blank"] + every if spec == "all" else [spec])
        ]
        specs = [variant(spec) for spec in presets]

        state = config / "fx.conf"
        before = selection(state.read_text()) if state.exists() else None
        last = config / "fx.last"
        remembered = last.read_bytes() if last.exists() else None
        last_mode = last.stat().st_mode & 0o777 if remembered is not None else None

        def restore():
            try:
                subprocess.run(
                    as_user + fx[3:] + [before or "off"],
                    check=True,
                    capture_output=True,
                )
            finally:
                if remembered is None:
                    last.unlink(missing_ok=True)
                elif not last.exists() or last.read_bytes() != remembered:
                    save(last, remembered, last_mode)

        temporary = {}

        def temp_shader(text, prefix, folder="shaders/fx"):
            with tempfile.NamedTemporaryFile(
                "w", dir=config / folder, prefix=prefix, suffix=".glsl", delete=False
            ) as tmp:
                path = Path(tmp.name)
                cleanup.callback(path.unlink, missing_ok=True)
                tmp.write(text)
                os.fchmod(tmp.fileno(), 0o644)
            return path

        def shared_cursors(text, changes):
            """The variant's cursors with the constants they declare too set
            (Tetromino's STAGE, Demo's PART), as ghostty-fx runs them."""
            def swap(m):
                plain = (SHADERS / "fx" / m[1].strip()).read_text()
                shared = with_shared(plain, changes)
                if shared == plain:
                    return m[0]
                # beside the cursors, so no preset list takes it for an effect
                path = temp_shader(shared, "zz-measure-", "shaders/fx/cursor")
                return f"// ghostty-fx-cursor: cursor/{path.name}"
            return re.sub(r"^// ghostty-fx-cursor: (.+)$", swap, text, flags=re.M)

        for spec, text in specs:
            if text is not None and ":" in spec and not spec.partition(":")[0].endswith(".glsl"):
                text = shared_cursors(text, spec.partition(":")[2])
            if spec == "blank":
                text = (
                    "// ghostty-fx: Blank (while measuring)\n"
                    "void mainImage(out vec4 o, in vec2 f) { o = texture(iChannel0, f / iResolution.xy); }\n"
                )
            if text is not None and spec not in temporary:
                temporary[spec] = temp_shader(text, "zz-measure-").stem

        # a stretch of a run leaves it running: the run ends it
        cleanup.callback(report, step=None, **({} if run_id else dict(running=False)))
        what = "GPU power and clock" if args.power else "utilization"
        report(done=done0, total=total0 or args.rounds * len(specs))
        say(
            f"{args.settle:g} s to settle, then {args.seconds:g} s of {what} per preset, "
            f"{args.rounds} round(s); keep Ghostty in front"
        )
        results = {spec: [] for spec, _ in specs}
        cleanup.callback(restore)
        if args.power and args.quiet_check:
            subprocess.run(as_user + fx + ["off"], check=True, capture_output=True)
            time.sleep(max(args.settle, 3.0))  # the FX page looks every 2 s
            # three tries, a few seconds apart: a passing spike (a notification,
            # a window settling) does not stop the run
            limit = QUIET_GPU[getattr(args, "display", None) or displays()]
            for attempt in range(3):
                level, loud = quiet()
                apps = ", ".join(f"{name} ({ms:.0f} ms/s)" for ms, name in loud[:5])
                say(
                    f"quiet check, effects off: GPU {level:.0f} mW"
                    + (f"; GPU time also used by {apps}" if apps else "")
                )
                if level <= limit and not loud:
                    break
                if attempt < 2:
                    time.sleep(5)
            else:
                raise SystemExit(
                    f"not quiet enough to measure (GPU over {limit} mW with effects off, or another app "
                    f"using over {QUIET_APP_GPU:g} ms/s of GPU time): close what draws. Windows behind "
                    "Ghostty count too, as its translucent window makes WindowServer redo the blur for "
                    "each of their frames: a video, an animated page, a page with a live preview "
                    "(the FX page holds still while measuring once reloaded), or pass --no-quiet-check"
                )
        source, topology = power_source(), displays()
        # the display Ghostty's windows are on, where several are active: the
        # caller moved them there (compare-power.py run --setup both)
        display = getattr(args, "display", None) or topology
        say(
            f"on {'battery' if source == 'battery' else 'AC power'}, "
            f"{'the built-in display only' if display == 'builtin' else 'with external displays'}"
        )
        awake = cleanup.enter_context(
            subprocess.Popen(["caffeinate", "-d", "-i", "-w", str(os.getpid())])
        )
        cleanup.callback(awake.terminate)
        stopped = paused = False
        try:
            progress["loop_started"] = time.time()
            seen_off = 0
            for round_ in range(args.rounds):
                for spec, _ in specs:
                    seen_off += paired and spec == "off"
                    report(
                        step=label(spec),
                        round=seen_off if paired else round_ + 1,
                        step_started=time.time(),
                    )
                    status()
                    effect = temporary.get(spec, spec)
                    subprocess.run(
                        as_user + fx + [effect], check=True, capture_output=True
                    )
                    switched = state.stat()
                    if selection(state.read_text()) != (
                        None if effect == "off" else effect
                    ):
                        raise SystemExit(
                            f"Ghostty did not select {effect}; discarding run"
                        )
                    settle(args.settle)
                    if args.power:
                        sample = power(args.seconds)
                        line = (
                            f"GPU {sample['gpu']:5.0f} mW   CPU {sample['cpu']:5.0f} mW   "
                            f"GPU busy {sample['active']:3.0f}%   GPU clock {sample['clock']:4.0f} MHz"
                        )
                    else:
                        samples = []
                        end = time.monotonic() + args.seconds
                        while time.monotonic() < end:
                            samples.append(utilization())
                            time.sleep(0.5)
                        sample = dict(utilization=statistics.median(samples))
                        line = f"median {sample['utilization']:4.0f}%   mean {statistics.mean(samples):5.1f}%"
                    front = frontmost()
                    current = state.stat()
                    if (
                        current.st_ino != switched.st_ino
                        or current.st_mtime_ns != switched.st_mtime_ns
                    ):
                        raise SystemExit(
                            "Ghostty selection changed during measurement; discarding mixed run"
                        )
                    if power_source() != source or displays() != topology:
                        raise SystemExit(
                            "power source or display changed during measurement; discarding mixed run"
                        )
                    # Universal Control has no windows: the pointer is on another Mac
                    ok = front.lower().replace(" ", "") in ("ghostty", "universalcontrol")
                    if ok:
                        results[spec].append(sample)
                    if getattr(args, "partial", None):
                        # each step as it ends, so a stopped run keeps what it has
                        # (a step with another app in front without its sample)
                        with open(args.partial, "a") as part:
                            part.write(json.dumps(dict(spec=spec, sample=sample if ok else None)) + "\n")
                    note = (
                        ""
                        if ok
                        else f"   (frontmost was {front}: its drawing may be in it, left out)"
                    )
                    say(f"{progress['round']}  {label(spec):28} {line}{note}")
                    report(done=progress["done"] + 1)
        except Paused:
            stopped = paused = True
            say("paused: the step under way is left out")
        except KeyboardInterrupt:
            stopped = True
            say(
                "stopped: what was measured so far follows"
                + (
                    f", not written to {args.json}, to keep the run there"
                    if args.json
                    else ""
                )
            )
        if tty[0]:
            sys.stdout.write("\r\033[K")
        tty[0] = False  # no status line from here on
        summary = {}
        for spec, samples in results.items():
            if samples:
                summary[spec] = {}
                for key in samples[0]:
                    readings = [s[key] for s in samples if s[key] is not None]
                    summary[spec][key] = (
                        statistics.median(readings) if readings else None
                    )
        if args.rounds > 1:
            say("median over the rounds:")
            for spec in results:
                m = summary.get(spec)
                if not m:
                    say(f"   {spec:28} no samples with Ghostty in front")
                elif args.power:
                    say(
                        f"   {spec:28} GPU {m['gpu']:5.0f} mW   CPU {m['cpu']:5.0f} mW   "
                        f"GPU busy {m['active']:3.0f}%   GPU clock {m['clock']:4.0f} MHz"
                    )
                else:
                    say(f"   {spec:28} {m['utilization']:4.0f}%")
        if args.json and not stopped:
            import datetime

            missing = [
                spec
                for spec in results
                if len(results[spec]) != presets.count(spec) * args.rounds
            ]
            if missing:
                raise SystemExit(
                    f"incomplete run for {', '.join(missing)}; not writing {args.json}"
                )
            record = dict(
                date=datetime.date.today().isoformat(),
                machine=chip(),
                battery_wh=battery_wh(),
                source=source,
                display=display,
                rounds=results,
                median=summary,
            )
            save(
                args.json,
                (json.dumps(record, indent=1, allow_nan=False) + "\n").encode(),
            )
        return 75 if paused else 130 if stopped else 0


def variants_of(name):
    """What a preset offers to run, the full effect first (see bin/ghostty-fx)."""
    return switcher()["variants_in"]((SHADERS / "fx" / (name + ".glsl")).read_text())


# a measuring run itself, not a shell or another pgrep that only names it (as in .githooks/pre-commit)
MEASURING = r"^[^ ]*([Pp]ython[0-9.]*|sudo|uv) .*compare-power[.]py run"


def measuring():
    return subprocess.run(["pgrep", "-f", MEASURING], capture_output=True).returncode == 0


def asked(names):
    """(preset, variant) for what was asked for: a preset, with every variant it
    offers, or one of them by its id (clawd:skating); all presets for nothing."""
    for name in names or available():
        preset, colon, one = name.partition(":")
        if preset not in available():
            raise SystemExit(f"no preset {preset}")
        offered = variants_of(preset)
        found = [variant for variant in offered if not colon or variant.id == one]
        if not found:
            raise SystemExit(f"{preset} has no variant {one}, only {', '.join(variant.id for variant in offered)}")
        yield from ((preset, variant) for variant in found)


def titled(preset, variant):
    """Its name in words: Clawd in Space, Skating."""
    name = label(SHADERS / "fx" / f"{preset}.glsl")
    return f"{name}, {variant.name}" if len(variants_of(preset)) > 1 else name


def has_accents(name):
    """Whether a preset has marked text to switch off (const bool ACCENTS)."""
    return bool(
        re.search(
            r"^const bool ACCENTS = true;",
            (SHADERS / "fx" / (name + ".glsl")).read_text(),
            re.M,
        )
    )


def available():
    fx = SHADERS / "fx"
    files = sorted(p.stem for p in fx.glob("*.glsl"))
    order = [n for n in (fx / "order").read_text().split() if n in files]
    return order + [n for n in files if n not in order]


# Whether a change shows, offline: FLIP (NVIDIA's measure of what people see
# flipping between two images, for a given viewing distance) between the old
# and the new version, each averaged over a dozen moments, so effects that
# glitch at random (Game CRT's ghosts) compare by what the eye keeps of them,
# while a fixed artifact stays. Scenes: dense code with marked words, a tmux
# bar and a statusline, and bright and marked text on panels and on the glass,
# in the colors Ghostty renders (the markers as the shaders' MARKERS tables
# hold them: drawn in the theme's hex, the effects would not see them).
# Calibrated on what the user saw live, December 2026 (worst pixel, built-in
# display / monitor): Bloom with 12 and 6 of its 24 points a pixel (0.36 /
# 0.36, 0.57 / 0.52) and Rain's neon halo with 3 of its 12 (0.43 / 0.47)
# showed; Thermal, Game CRT, Matrix and Amber CRT sharing their reads by 2x2
# blocks (at most 0.18 / 0.28) and Rain's halo reading its far 8 of 12 only
# where the near 4 find a mark (0.26 / 0.28) did not. Unknown Pleasures with
# less black around text (0.28 / 0.25) was told apart, by its amount. On the monitor, where a 2x2 block is
# twice as large, the gap is narrow: add each new verdict seen live here.
LOOK_SAME = 0.30  # the worst pixel below: the same to the eye
LOOK_SHOWS = 0.33  # above: it shows; between: look at it
LOOK_TIMES = [31.0 + 47.3 * i for i in range(12)]
# name: size, pixel scale, font size and cell in pixels, and FLIP's viewing
# conditions (meters from the display, pixels across, meters across)
LOOK_DISPLAYS = {
    "built-in": ((3456, 2160), 2, 34, (41, 45), [0.5, 3456.0, 0.345]),
    "monitor": ((2560, 1440), 1, 22, (13, 29), [0.7, 2560.0, 0.597]),
}


def look_colors():
    """The markers and the theme colors they imitate (green, text, blue,
    yellow, lavender), 0..255 as Ghostty renders them: those of the normal look
    (the end of themes/catppuccin), as every preset without a theme has them."""
    marks, theme = "a6e3a7 cdd6fa 89b4f4 f9e2b5 b4bef8", "a6e3a1 cdd6f4 89b4fa f9e2af b4befe"
    return tuple([tuple(round(v) for v in display_p3(color)) for color in colors.split()] for colors in (marks, theme))


def look_scenes(size, font_px, cell, own=None):
    """The scenes look compares on: name and image (transparent: the glass),
    in a preset's own colors, if it brings a theme."""
    from PIL import Image, ImageDraw, ImageFont

    width, height = size
    cw, ch = cell
    marks, theme = look_colors()
    dim, white = (108, 112, 134), (255, 255, 255)
    surface0, surface1, mantle = (49, 50, 68), (69, 71, 90), (24, 24, 37)
    if own:
        of = lambda name: tuple(round(value) for value in display_p3(own[name]))
        marks = [of("type" if i == 3 else "marked") for i in range(5)]  # as the markers: the fourth is for types
        theme = [of(name) for name in "green text blue yellow lavender".split()]
        dim, surface0, surface1, mantle = map(of, ("overlay0", "surface0", "surface1", "mantle"))
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", font_px)
    code = (SHADERS.parent / "tools/measure-scene/scene.py").read_text().splitlines()
    dense = Image.new("RGBA", size)
    draw = ImageDraw.Draw(dense)
    rows = height // ch
    for row in range(rows - 2):
        y = row * ch + ch // 10
        draw.text((10, y), f"{row + 1:>3}", font=font, fill=dim)
        draw.text((10 + 5 * cw, y), code[row % len(code)][:80], font=font, fill=theme[row % 5])
        if row % 3 == 0:
            draw.text((10 + 88 * cw, y), "def parse(text) -> Node:", font=font, fill=marks[(row // 3) % 5])
    for row, panel in ((rows - 2, surface0), (rows - 1, mantle)):
        y = row * ch
        draw.rectangle((0, y, width, y + ch), fill=panel)
        for col, words, color in ((1, " fx-measure  1:nvim  2:fish ", marks[0]), (30, "~/src/ghostty-fx", marks[4]),
                                  (50, "$0.42  31% ctx", marks[0]), (70, "> Sure, to both", white)):
            draw.text((col * cw, y + ch // 10), words, font=font, fill=color)
    panels = Image.new("RGBA", size)
    draw = ImageDraw.Draw(panels)
    y = ch
    for panel, color in ((surface0, white), (surface0, marks[0]), (None, white), (None, marks[0]),
                         (mantle, marks[4]), (None, marks[1]), (surface1, marks[3]), (None, marks[2])):
        if panel:
            draw.rectangle((0, y - ch // 5, width, y + ch * 6 // 5), fill=panel)
        draw.text((cw, y), "> Sure, to both   wait, for bloom I found text  ~/src main $0.42", font=font, fill=color)
        y += ch * 3
    return {"dense": dense, "panels": panels}


def look(args):
    """Whether a change to a preset shows: the working tree (with constants
    set, for a variant) against --base, by default what is pushed, or the
    working tree itself for a variant. Exit 0 if it looks the same. Where it
    shows or may, a page beside the FX page flips between before and after
    at the worst spots."""
    import numpy as np
    import moderngl
    from PIL import Image
    import flip_evaluator

    name, _, changes = args.preset.partition(":")
    path = SHADERS / "fx" / f"{name}.glsl"
    now = path.read_text()
    tried = args.file.read_text() if args.file else now
    new = with_constants(tried, changes, name) if changes else tried
    base = args.base or (None if changes else "@{u}")
    root = SHADERS.parent
    if base:
        relative = path.relative_to(root).as_posix()
        old = subprocess.run(["git", "show", f"{base}:{relative}"], cwd=root,
                             capture_output=True, text=True, check=True).stdout
        if changes:  # the same variant of both
            old = with_constants(old, changes, name)
        # in words: "what is pushed (origin/main d87a06f)", not "@{u}"
        git = lambda *a: subprocess.run(["git", *a], cwd=root, capture_output=True, text=True).stdout.strip()
        short = git("rev-parse", "--short", base)
        upstream = git("rev-parse", "--abbrev-ref", base) if base.startswith("@{") else ""
        against = f"what is pushed ({upstream} {short})" if base == "@{u}" else f"{upstream or base} ({short})"
    else:
        old = now
        against = "the effect as it is"
    # each side with its own cursor stages: the base's from its revision, a
    # trial's from the trial's own ghostty-fx-cursor lines
    paths, tried_paths = stages(name), stages_of(args.file) if args.file else stages(name)

    def as_before(cursor):
        found = subprocess.run(["git", "show", f"{base}:{cursor.relative_to(root).as_posix()}"], cwd=root,
                               capture_output=True, text=True) if base else None
        # a cursor stage new since then runs as it is now
        return found.stdout if found and found.returncode == 0 else cursor.read_text()

    title = f"{name}{':' + changes if changes else ''}{' (' + args.file.name + ')' if args.file else ''}"
    slug = re.sub(r"[^\w.-]+", "-", "-".join(filter(None, (name, changes, args.file and args.file.stem))))
    out = LOOK_DIR / f"{slug}-{time.strftime('%Y%m%d-%H%M%S')}"
    spots = []
    print(f"{title} against {against}"
          f" (FLIP over {len(LOOK_TIMES)} moments; same below {LOOK_SAME}, shows above {LOOK_SHOWS})")
    ctx = moderngl.create_standalone_context(require=410)
    worst, levels = 0.0, 0
    for display, (size, scale, font_px, cell, viewing) in LOOK_DISPLAYS.items():
        cursor = argparse.Namespace(cursor="block", time=0.0, age=1000.0, move=(0, 0))
        _, values = synthetic(cursor, scale=scale, preset=name)
        values["iResolution"] = (*size, 1)
        # a variant's constants the cursors declare too, as ghostty-fx sets
        # them: on both sides against a revision, on the new one alone
        # against the effect as it is
        chains = [Chain(ctx, paths, size, values, old, changes if base else "", as_before),
                  Chain(ctx, tried_paths, size, values, new, changes)]
        for scene, image in look_scenes(size, font_px, cell, preset_theme(new)).items():
            source = ctx.texture(size, 4, image.convert("RGBa").tobytes())
            source.repeat_x = source.repeat_y = False
            sides = [np.zeros((size[1], size[0], 3), np.float32) for _ in chains]
            for t in LOOK_TIMES:
                frames = []
                for chain, total in zip(chains, sides):
                    frame = np.frombuffer(chain.render(source, t, cursor_age=1000.0).read(), np.uint8)
                    frames.append(frame.reshape(size[1], size[0], 4)[..., :3])  # premultiplied: as over black
                    total += frames[-1]
                levels = max(levels, int(np.abs(frames[0].astype(np.int16) - frames[1]).max()))
            sides = [total / (255.0 * len(LOOK_TIMES)) for total in sides]
            error, _, _ = flip_evaluator.evaluate(sides[0], sides[1], "LDR", applyMagma=False,
                                                  parameters={"vc": viewing})
            error = np.asarray(error).reshape(size[1], size[0])
            peak, p999 = float(error.max()), float(np.percentile(error, 99.9))
            worst = max(worst, peak)
            print(f"  {display:9} {scene:7} worst {peak:.2f}  99.9% {p999:.2f}"
                  f"  over {LOOK_SAME}: {(error > LOOK_SAME).mean() * 1e4:.1f} in 10000 pixels")
            if peak > 0.0:
                # before, after, and where they differ (the after, dimmed, with
                # the difference in red, full at LOOK_SHOWS), around the worst pixel
                y, x = np.unravel_index(int(np.argmax(error)), error.shape)
                y0, x0 = min(max(y - 80, 0), size[1] - 160), min(max(x - 240, 0), size[0] - 480)
                box = (slice(y0, y0 + 160), slice(x0, x0 + 480))
                heat = np.clip(error[box] / LOOK_SHOWS, 0, 1)[..., None]
                where = sides[1][box].mean(-1, keepdims=True) * 0.35 * (1 - heat) + heat * np.array([1.0, 0.25, 0.15])
                out.mkdir(parents=True, exist_ok=True)
                files = []
                for part, picture in (("before", sides[0][box]), ("after", sides[1][box]), ("diff", where)):
                    file = out / f"{display}-{scene}-{part}.png"
                    Image.fromarray((np.clip(picture, 0, 1) * 255).astype(np.uint8)).save(file)
                    files.append(file.name)
                verdict = "shows" if peak > LOOK_SHOWS else "unsure" if peak >= LOOK_SAME else "same"
                spots.append((f"{display} display, {scene}", peak, verdict, files))
            source.release()
    verdict = "the same to the eye" if worst < LOOK_SAME else "shows" if worst > LOOK_SHOWS else "unsure: look at it"
    if levels <= 1:
        # rounding: a change meant to change nothing (skipped work) shows as
        # this, if it holds while the cursor moves and in every cursor shape too
        levels = max(levels, look_cursor_levels(ctx, name, (paths, old, as_before), (tried_paths, new, None)))
        if levels <= 1:
            verdict = "identical, also with the cursor moving and in each shape"
    print(f"{title}: {verdict} (worst {worst:.2f}; frames at most {levels} of 255 levels apart)")
    if spots and not verdict.startswith("identical"):
        # a page for every change that isn't identical, "same" ones too: the
        # user may check what the verdict rests on
        page = out / "index.html"
        page.write_text(look_page(title, against, verdict, spots))
        (out / "look.json").write_text(json.dumps(
            {"title": title, "against": against, "verdict": verdict, "worst": round(worst, 2),
             # what was tried, so the overview can tell whether it is still to check
             "preset": name, "changes": changes, "tried": code_digest(new)}))
        overview = look_overview()
        print(f"before and after: {page.as_uri()}")
        print(f"still to check: {overview.as_uri()}")
        if args.open:
            subprocess.run(["open", str(page)])
    return 0 if worst < LOOK_SAME else 1


LOOK_DIR = Path.home() / "Documents/claude-artifacts/ghostty-fx/look"


LOOK_KEEP_DAYS = 28  # an archived page goes after this long


def code_digest(text):
    """A shader's fingerprint for the overview: its code without comments or
    spacing, so new // Power headers or a reworded comment leave it alone."""
    code = re.sub(r"/\*.*?\*/|//[^\n]*", "", text, flags=re.S)
    return hashlib.sha1(" ".join(code.split()).encode()).hexdigest()


def look_state(info, pushed):
    """Where a page's trial stands: "open" while the checkout runs it (a
    switch still in the shader counts), "released" once pushed, "gone" when
    dropped or changed since (and pages from before look.json said)."""
    if "tried" not in info:
        return "gone"
    name, tried = info["preset"], info["tried"]
    digest = code_digest
    if pushed(name) is not None and digest(pushed(name)) == tried:
        return "released"
    path = SHADERS / "fx" / f"{name}.glsl"
    if path.is_file():
        now = path.read_text()
        if digest(now) == tried:
            return "open"
        if info.get("changes"):
            try:
                if digest(with_constants(now, info["changes"], name)) == tried:
                    return "open"
            except ValueError:  # the switch is gone
                pass
    return "gone"


def look_overview():
    """look/index.html: the comparisons still to check, newest first, and an
    archive of the rest (released, dropped or changed since), whose pages go
    after LOOK_KEEP_DAYS. Built after each look and whenever refs move."""
    import html
    import shutil

    @functools.cache
    def pushed(name):
        found = subprocess.run(["git", "show", f"@{{u}}:shaders/fx/{name}.glsl"], cwd=SHADERS.parent,
                               capture_output=True, text=True)
        return found.stdout if found.returncode == 0 else None

    groups = {"open": [], "released": [], "gone": []}
    # the open ones per preset, newest first, for the FX page (look/open.js)
    still = {}
    for page in sorted(LOOK_DIR.glob("*/index.html"), key=lambda p: p.stat().st_mtime, reverse=True):
        meta = page.parent / "look.json"
        if meta.is_file():
            info = json.loads(meta.read_text())
        else:  # pages from before look.json: their heading says what and how
            heading = html.unescape((re.search(r"<h1>(.*)</h1>", page.read_text()) or ["", ""])[1])
            verdict = next((v for v in ("unsure: look at it", "the same to the eye", "shows") if heading.endswith(": " + v)), "")
            info = {"title": heading[:len(heading) - len(verdict) - 2] if verdict else page.parent.name, "verdict": verdict}
        state = look_state(info, pushed)
        age = time.time() - page.stat().st_mtime
        if state != "open" and age > LOOK_KEEP_DAYS * 86400:
            shutil.rmtree(page.parent)
            continue
        verdict = info["verdict"]
        kind = "shows" if verdict.startswith("shows") else "unsure" if verdict.startswith("unsure") else "same"
        when = time.strftime("%Y-%m-%d %H:%M", time.localtime(page.stat().st_mtime))
        if state == "open" and info.get("preset"):
            still.setdefault(info["preset"], []).append(
                {"title": info["title"], "verdict": verdict, "kind": kind, "url": page.as_uri(), "when": when})
        groups[state].append(
            f'<li><a href="{html.escape(page.parent.name)}/index.html">{html.escape(info["title"])}</a>'
            f' <span class="{kind}">{html.escape(verdict)}</span> <time>{when}</time></li>')

    def part(title, rows, note=""):
        if not rows:
            return ""
        return (f"<h2>{title}</h2>" if title else "") + f"{note}<ul>\n" + "\n".join(rows) + "\n</ul>\n"
    archive = (part("Released", groups["released"])
               + part("Dropped, or changed since", groups["gone"],
                      "<p>The code these tried is no longer in the checkout.</p>"))
    overview = LOOK_DIR / "index.html"
    LOOK_DIR.mkdir(parents=True, exist_ok=True)
    # the FX page reloads it as it does fx-state.js: what is open shows there
    # without the page being built anew
    (LOOK_DIR / "open.js").write_text(
        "ghosttyFxLook(" + json.dumps({"overview": overview.as_uri(), "open": still}) + ");\n")
    overview.write_text(f"""<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Look: to check</title>
<style>
:root {{ color-scheme: dark; }} body {{ margin: 0; padding: 24px 16px; background: #11111b; color: #cdd6f4; font: 15px/1.6 -apple-system, system-ui, sans-serif; }}
h1 {{ font-size: 20px; margin: 0 0 8px; }} h2 {{ font-size: 16px; margin: 24px 0 4px; }} p {{ color: #7f849c; margin: 0; }}
ul {{ padding: 0; list-style: none; }} a {{ color: #89b4fa; }} summary {{ cursor: pointer; font-size: 18px; margin-top: 32px; }}
li span {{ margin-left: 8px; }} time {{ color: #7f849c; margin-left: 8px; font-size: 13px; }}
.shows {{ color: #f38ba8; }} .unsure {{ color: #f9e2af; }} .same {{ color: #a6e3a1; }}
</style>
<h1>To check</h1>
<p>Comparisons by shader.py look of what the checkout runs now and isn't released, newest first.</p>
{part("", groups["open"]) or "<p>Nothing open.</p>"}
<details><summary>Archive</summary>
<p>Released, dropped or changed since; pages go {LOOK_KEEP_DAYS} days after they were made.</p>
{archive or "<p>Empty.</p>"}
</details>
""")
    return overview


LOOK_CURSORS = [  # cursor, seconds since it moved, cells moved
    ("block", 0.3, (1, 0)), ("block", 0.2, (20, 8)), ("block", 0.05, (-12, -3)),
    ("block", 1000.0, (0, 0)), ("hollow", 1000.0, (0, 0)), ("bar", 0.3, (3, 0)), ("hidden", 1000.0, (0, 0))]


def look_cursor_levels(ctx, name, *sides):
    """How many levels apart the two versions (each its stages, effect text and
    reader of cursor stages) come at most on the synthetic terminal, with the
    cursor moving and in each shape, at every moment."""
    import numpy as np
    most = 0
    for shape, age, move in LOOK_CURSORS:
        state = argparse.Namespace(cursor=shape, time=0.0, age=age, move=move)
        image, values = synthetic(state, scale=2, preset=name)
        source = ctx.texture(image.size, 4, image.convert("RGBa").tobytes())
        source.repeat_x = source.repeat_y = False
        chains = [Chain(ctx, paths, image.size, values, text, read=read) for paths, text, read in sides]
        for t in LOOK_TIMES:
            frames = [np.frombuffer(chain.render(source, t, cursor_age=age).read(), np.uint8).astype(np.int16)
                      for chain in chains]
            most = max(most, int(np.abs(frames[0] - frames[1]).max()))
        source.release()
    return most


def look_page(title, base, verdict, spots):
    """A page of the worst spots: each flips between before and after on a
    click (or space for all), and shows both and where they differ."""
    import html
    figures = []
    # worst first; where nothing differs there is nothing to flip
    same = [where for where, peak, *_ in spots if peak < 0.005]
    for where, peak, kind, (before, after, diff) in sorted(spots, key=lambda spot: -spot[1]):
        if where in same:
            continue
        figures.append(f"""<section>
<h2>{html.escape(where)} <span class="{kind}">{kind}, worst {peak:.2f}</span></h2>
<button class="flip" aria-label="flip between before and after">
<img src="{before}" alt="before"><img class="after" src="{after}" alt="after" hidden>
<span class="tag">before</span></button>
<div class="row"><figure><img src="{before}" alt=""><figcaption>before</figcaption></figure>
<figure><img src="{after}" alt=""><figcaption>after</figcaption></figure>
<figure><img src="{diff}" alt=""><figcaption>where they differ (red)</figcaption></figure></div>
</section>""")
    equal = f"<p>No difference: {html.escape('; '.join(same))}.</p>" if same else ""
    return f"""<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Look: {html.escape(title)}</title>
<style>
:root {{ color-scheme: dark; --bg: #11111b; --fg: #cdd6f4; --dim: #7f849c; }}
body {{ margin: 0; padding: 24px 16px; background: var(--bg); color: var(--fg); font: 15px/1.5 -apple-system, system-ui, sans-serif; }}
h1 {{ font-size: 20px; margin: 0 0 4px; }} p {{ color: var(--dim); margin: 0 0 24px; }}
h2 {{ font-size: 15px; margin: 32px 0 8px; font-weight: 600; }}
.shows {{ color: #f38ba8; }} .unsure {{ color: #f9e2af; }} .same {{ color: #a6e3a1; }} h2 span {{ font-weight: 400; margin-left: 8px; }}
img {{ image-rendering: pixelated; display: block; }}
[hidden] {{ display: none !important; }}
.flip {{ position: relative; padding: 0; border: 1px solid #313244; background: none; cursor: pointer; max-width: 100%; overflow: auto; }}
.flip img {{ width: 1440px; max-width: none; }}
.tag {{ position: absolute; top: 8px; left: 8px; background: #000a; color: #fff; padding: 2px 8px; border-radius: 4px; font-size: 13px; }}
.row {{ display: flex; flex-wrap: wrap; gap: 12px; margin-top: 12px; }}
figure {{ margin: 0; }} .row img {{ width: 480px; max-width: 100%; }}
figcaption {{ color: var(--dim); font-size: 13px; }}
</style>
<h1>{html.escape(title)}: {html.escape(verdict)}</h1>
<p>Against {html.escape(base)}, each version averaged over {len(LOOK_TIMES)} moments, three times as large.
Click a picture, or press space for all, to flip between before and after.</p>
{"".join(figures)}
{equal}
<script>
function flip(b) {{
  const after = b.querySelector(".after"), now = after.hidden;
  after.hidden = !now; b.querySelector("img").hidden = now;
  b.querySelector(".tag").textContent = now ? "after" : "before";
}}
document.querySelectorAll(".flip").forEach(b => b.addEventListener("click", () => flip(b)));
document.addEventListener("keydown", e => {{ if (e.key === " ") {{ e.preventDefault(); document.querySelectorAll(".flip").forEach(flip); }} }});
</script>
"""


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check").add_argument("files", nargs="*", type=Path)
    presets = ["off"] + sorted(p.stem for p in (SHADERS / "fx").glob("*.glsl"))
    render = commands.add_parser("preview")
    render.add_argument("preset", help="a preset (" + ", ".join(presets) + "), "
                        "or one with constants set: demo:PART=1 (a cursor declaring one gets it too)")
    render.add_argument("output", type=Path)
    timing = commands.add_parser("bench", help="GPU time per frame, offline")
    timing.add_argument(
        "presets",
        nargs="*",
        metavar="preset",
        help="a preset, off, blank (an effect that changes nothing), one with constants "
             "set (aoc:GLOW=false), or a shader file "
             "outside the tree (trial.glsl, trial.glsl:GLOW=false): keep trial copies out of "
             "shaders/fx, which Ghostty and other sessions read",
    )
    timing.add_argument("--shared", action="store_true",
                        help="time even while Ghostty runs an effect (noisy)")
    timing.add_argument(
        "--image", type=Path, help="a screenshot of a real window as content"
    )
    timing.add_argument(
        "--scale", type=int, default=3, help="enlarge the synthetic terminal"
    )
    timing.add_argument("--frames", type=int, default=40)
    timing.add_argument("--rounds", type=int, default=1,
                        help="time the presets in turn this often, and give the median: "
                             "a single run varies by 10-15%% even on a quiet GPU")
    commands.add_parser("look-overview", help="rebuild look/index.html: what is still to check")
    sight = commands.add_parser("look", help="whether a change shows, offline (FLIP)")
    sight.add_argument("preset", help="a preset, or a variant with constants set: rain:HALO_SHARE=1")
    sight.add_argument("--base", help="the revision to compare with; default: what is pushed (@{u}), "
                                      "for a variant the effect as it is")
    sight.add_argument("--file", type=Path, help="the shader to try, in place of the working tree's")
    sight.add_argument("--open", action="store_true", help="open the page where it shows or may")
    live = commands.add_parser(
        "measure", help="GPU utilization or power in the running Ghostty"
    )
    live.add_argument(
        "presets",
        nargs="+",
        metavar="preset",
        help="a preset, blank, off, all (off, blank and every preset), or a preset with constants set: aoc:GLOW=false",
    )
    live.add_argument("--seconds", type=float, default=20.0)
    live.add_argument("--settle", type=float, default=5.0)
    live.add_argument(
        "--power",
        action="store_true",
        help="GPU power and clock from powermetrics (run with sudo), not utilization",
    )
    live.add_argument(
        "--rounds", type=int, default=1, help="alternate the presets this many times"
    )
    live.add_argument(
        "--json", type=Path, help="also write the samples and medians to this file"
    )
    live.add_argument(
        "--display",
        choices=("builtin", "external"),
        help="the display Ghostty's windows are on, where both kinds are active (default: detected)",
    )
    live.add_argument(
        "--partial",
        type=Path,
        help="append each sample to this file as a JSON line, as it is taken",
    )
    live.add_argument(
        "--pause-file",
        type=Path,
        help="while this file exists, stop: drop the step under way and exit with 75 "
        "(compare-power.py run pauses so and measures the rest in a new stretch)",
    )
    live.add_argument(
        "--in-run",
        help="part of a run of several stretches: keep the run's progress lines "
        "(same id) and leave it running at the end",
    )
    live.add_argument(
        "--progress",
        help="done,total: the run's steps before this stretch and in all, for the progress bar",
    )
    live.add_argument(
        "--no-quiet-check",
        dest="quiet_check",
        action="store_false",
        help="with --power: start even if the GPU is busy with effects off",
    )
    report = commands.add_parser(
        "page",
        help="the FX page: live previews and measured power, from measure --power --json",
    )
    report.add_argument(
        "json",
        type=Path,
        nargs="*",
        help="runs, one per display; default: every tools/power*.json",
    )
    report.add_argument("-o", "--output", type=Path, required=True)
    # What the Mac draws under a light load, where the gauge starts. Not from a
    # run: on battery the controller's readings lag by minutes (it averages), so
    # they mix up the presets, and the heavy ones lift the median far above a
    # light load; on AC power they include charging the battery. 7.2 W was the
    # median of an AC run with the battery full and only light presets.
    report.add_argument(
        "--light-w", type=float, default=7.2, help="a light load, in W (default: 7.2)"
    )
    report.add_argument(
        "--battery-wh",
        type=float,
        help="battery capacity; default: what the battery holds now",
    )
    stamp = commands.add_parser(
        "headers",
        help="write each preset's power into its header, from measure --power --json",
    )
    stamp.add_argument(
        "json", type=Path, nargs="*", help="runs; default: every tools/power*.json"
    )
    stamp.add_argument(
        "--machine",
        help="only this machine's readings; default: every machine's, a pair of lines each",
    )
    for command in (render, timing):
        command.add_argument(
            "--time", type=float, default=1_000_003.0, help="shader clock in seconds"
        )
        command.add_argument(
            "--age", type=float, default=0.125, help="seconds since cursor moved"
        )
        command.add_argument(
            "--move",
            type=int,
            nargs=2,
            default=(14, 3),
            metavar=("RIGHT", "DOWN"),
            help="movement in cells",
        )
        command.add_argument(
            "--cursor",
            choices=["block", "hollow", "bar", "hidden"],
            default="block",
            help="hollow: a block in a window without focus",
        )
    # Bench defaults to an idle cursor, the steady state; --age 0.1 times a move.
    timing.set_defaults(age=1000.0)
    args = parser.parse_args()
    run = dict(
        check=lambda: check(args.files),
        preview=lambda: preview(args),
        bench=lambda: bench(args),
        look=lambda: look(args),
        **{"look-overview": lambda: print(look_overview().as_uri())},
        measure=lambda: measure(args),
        page=lambda: page(args),
        headers=lambda: headers(args),
    )
    raise SystemExit(run[args.command]())
