"""Presets take only marked text for marked: ordinary blue on a panel, dimmed or
in a letter's soft edge, lands on the marked blue's line from the background and
once came out ragged or too bright in nine presets (Claude's statusline). It
renders with OpenGL: uv run --with moderngl python3 -m unittest discover -s tests"""

from concurrent.futures import ProcessPoolExecutor
import itertools
import json
import multiprocessing
import sys
import unittest
from pathlib import Path

try:
    import moderngl
except ImportError:
    moderngl = None

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import shader

GLASS, PANEL = "1e1e2e", "313244"  # base, surface 0

THEME = "a6e3a1 cdd6f4 89b4fa f9e2af b4befe f38ba8 fab387 94e2d5 cba6f7".split()
MARKED = "a6e3a7 cdd6fa 89b4f4 f9e2b5 b4bef8".split()
COVERAGES = (0.45, 0.55, 0.65, 0.75, 0.85, 1.0)  # dimmed text, and soft edges
FLASHING = {"green", "type"}  # AoC's snow flashes these too, on purpose
# and in its nvim the greens and golds: strings, types, calls, headings
FLASHING_CODE = {"aoc": "String Type @string.escape @function.call @markup.heading @markup.heading.2.markdown".split()}


def own_colors(name):
    """What a preset with a theme draws ordinary and marked text in, its panels
    and the glass; the normal look's for one without. With the colors of its
    nvim scheme, where functions are marked too."""
    theme = shader.preset_theme(shader.stages(name)[-1].read_text())
    if theme is None:
        return THEME, MARKED, (PANEL, "45475a", "181825"), GLASS
    ordinary = "text blue yellow lavender red peach teal mauve pink sky".split()
    assert not FLASHING & set(ordinary)
    words, marks = [theme[key] for key in ordinary], [theme["marked"]]
    scheme = shader.SHADERS / f"fx/themes/{name}.json"
    if scheme.is_file():
        groups = json.loads(scheme.read_text())
        marks.append(groups["Function"]["fg"][1:].lower())
        words = sorted({*words, *(hl["fg"][1:].lower() for hl in groups.values() if "fg" in hl)}
                       - {*marks} - {groups[group]["fg"][1:] for group in FLASHING_CODE.get(name, ())})
    return (words, marks,
            tuple(theme[key] for key in ("surface0", "surface1", "mantle")), theme["base"])


def with_marks():
    """Every preset with marked text, new ones too."""
    return [name for name in shader.available()
            if any("MARKERS[" in path.read_text() or "const bool ACCENTS" in path.read_text()
                   for path in shader.stages(name))]


WIDTH = 640


def scene(colors, panels, back=GLASS):
    """Strokes 2 pixels wide, a row for each color on each panel (None: the
    glass): the picture and the strokes' pixels."""
    glass, clear = shader.display_p3(back), bytes(4 * WIDTH)
    lines, strokes = [clear] * 40, []
    for panel, color in itertools.product(panels, colors):
        under, over = shader.display_p3(panel or back), shader.display_p3(color)
        gap = bytes((*(round(u) for u in under), 255)) if panel else bytes(4)
        line = [gap] * WIDTH
        for i, x in enumerate(range(20, WIDTH - 20, 14)):
            c = COVERAGES[i % len(COVERAGES)]
            pixel = [u + (o - u) * c for u, o in zip(under, over)] + [255] if panel \
                else [o * c for o in over] + [255 * c]
            line[x] = line[x + 1] = bytes(round(v) for v in pixel)
            strokes += [(x + dx, len(lines) + 4 + dy) for dx in (0, 1) for dy in range(12)]
        lines += [gap * WIDTH] * 4 + [b"".join(line)] * 12 + [gap * WIDTH] * 4
    lines += [clear] * 40
    values = dict(iChannel0=0, iResolution=(WIDTH, len(lines), 1), iTime=100.0, iDate=(2026, 12, 1, 100.0),
                  iTimeCursorChange=40.0, iCursorVisible=0, iFocus=1,
                  iForegroundColor=tuple(c / 255 for c in shader.display_p3("cdd6f4")),
                  iBackgroundColor=tuple(c / 255 for c in glass))
    return b"".join(lines), strokes, values


def changed(name, scene, cell, rows=1):
    """The share of the strokes' pixels that ACCENTS changes visibly, in each of so
    many rows (a color each)."""
    pixels, strokes, values = scene
    size = values["iResolution"][:2]
    cursor = dict.fromkeys(("iCurrentCursor", "iPreviousCursor"), (-99, -99, *cell))
    paths = shader.stages(name)
    ctx = moderngl.create_standalone_context(require=410)
    source = ctx.texture(size, 4, pixels)
    source.repeat_x = source.repeat_y = False
    off = "ACCENTS=false"
    on, plain = (shader.Chain(ctx, paths, size, values | cursor, *args).render(source).read()
                 for args in ((), (shader.with_shared(paths[-1].read_text(), off), off)))
    ctx.release()
    at = [4 * (y * size[0] + x) for x, y in strokes]
    shown = [max(abs(on[i + c] - plain[i + c]) for c in range(3)) > 8 for i in at]
    each = len(at) // rows
    return [sum(shown[row * each:(row + 1) * each]) / each for row in range(rows)]


def shares(name, cell):
    """How much of its marked and of its ordinary text ACCENTS changes, and of
    the one of lsd's colors that it changes most, each in two
    places: what moves behind (Matrix's letters) changes some of any color in one."""
    words, marks, panels, back = own_colors(name)
    ordinary, marked = scene(words, (None, *panels), back), scene(marks, (None, panels[0]), back)
    listed = shader.listed_colors(name)
    if name == "aoc":  # its snow flashes greens, as FLASHING says
        listed = [color for color in listed if color[2:4] <= max(color[:2], color[4:])]
    here, there = (changed(name, scene(colors, (None,), back), cell, len(listed)) if listed else [0]
                   for colors in (listed, listed[::-1]))
    return (*changed(name, marked, cell), *changed(name, ordinary, cell), max(map(min, here, there[::-1])))


@unittest.skipIf(moderngl is None, "needs moderngl: uv run --with moderngl python3 -m unittest ...")
class MarkedTextTest(unittest.TestCase):
    """ACCENTS changes marked text and nothing else, so a screen without any
    looks the same with it on and off, in every preset."""

    def test_only_marked_text_changes(self):
        # side by side, as each compiles its shaders and then renders on its own
        with ProcessPoolExecutor(4, mp_context=multiprocessing.get_context("spawn")) as pool:
            jobs = [(name, cell, pool.submit(shares, name, cell))
                    for name in with_marks() for cell in ((13, 29), (20, 45))]  # a monitor's, Retina's
            for name, cell, job in jobs:
                with self.subTest(preset=name, cell=cell):
                    marked, ordinary, listed = job.result()
                    self.assertGreater(marked, 0.1, "marked text does not show")
                    self.assertLess(ordinary, 0.01, "takes ordinary text for marked: see isMimic in cursor/raindrops.glsl")
                    self.assertLess(listed, 0.05, "takes a dimmed color in lsd's lists for marked: see like_marked() in lib/ghostty_fx_look.py")


if __name__ == "__main__":
    unittest.main()
