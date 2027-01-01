#!/usr/bin/env python3
"""Whether dim text stays readable over a preset, offline: no window.

uv run --with moderngl --with numpy --with pillow tools/readable.py [PRESET...]
  PRESET        a preset with every variant it offers, one of them (clawd:skating),
                or with constants set (clawd:SCENE=1); all presets unless given
  --base REV    beside each figure the one that revision's shaders give
  --sheet FILE  the worst spot of each as one picture
  --hold        exit code 1 where one loses more than the limit: SHARE, or for those
                over it already their figure in readable-limits.json (tests.py runs this)
  --keep        write that file from the figures now, once they are meant to stay

A screen full of code in the comments' color of the preset's own theme, at a few
moments. Lost is a letter whose stems have less than twice the light of what is
right around them, or the reverse (WCAG's contrast). Letters that a preset bends or
shifts are looked for where they went. A report, with exit code 0 whatever it finds,
but for --hold.
"""

import argparse
from concurrent.futures import ProcessPoolExecutor
import json
import multiprocessing
import os
from pathlib import Path
import subprocess
import sys
import tempfile

import numpy as np

import shader

SIZE, CELL = (3024, 1964), (20, 45)  # the built-in display's, in pixels
BLOCK, REACH = (8, 3), 32  # cells that move as one, and how far they are looked for, in 2 pixels
# seconds, and the time of day, which some scenes go by
MOMENTS = [(31.0, 9.0), (78.3, 13.0), (120.0, 0.03), (199.7, 21.0)]
# Contrast below which a letter counts as lost. Comments have 4 to 7 on their plain
# background, and WCAG asks 3 of large text; at 2 a letter's shape drowns in what is
# behind it.
LOST = 2.0
# Share of lost letters from which a preset is worth a look, set by the one known
# case (December 2026): Clawd's dots, which the user found hard to read,
# lost 0.9% in Space and 2.3% in Skating; since they dim behind text, 0.2% and 0.4%.
# A reason to look, no verdict: a passing glitch (VHS) or a dark corner may be meant.
SHARE = 0.008
LIMITS = Path(__file__).with_name("readable-limits.json")
ROOM = 0.001  # above a limit, for another GPU's rounding
FOUND = 0.4  # correlation of a letter with its place on the screen; below, it is not there
# A preset is judged where this share of its letters is found, and where its usual
# letter is not lost: else color sets letters off, which contrast of light cannot see.
JUDGED = 0.9
AREA = (12, 3)  # cells: about two words on three lines


def light(rgb):
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4) @ np.array([0.2126, 0.7152, 0.0722], np.float32)


def code(color):
    """The screen, premultiplied and see-through, as Ghostty hands it over."""
    from PIL import Image, ImageDraw, ImageFont
    image = Image.new("RGBA", SIZE)
    draw, font = ImageDraw.Draw(image), ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 34)
    lines = (Path(__file__).parent / "measure-scene/scene.py").read_text().splitlines()
    for row in range(SIZE[1] // CELL[1]):
        text = lines[row % len(lines)] + "   " + lines[row * 7 % len(lines)] * 3
        draw.text((CELL[0], row * CELL[1] + 3), text[:SIZE[0] // CELL[0] - 2], font=font, fill=tuple(round(v) for v in color))
    return np.asarray(image)


def halved(a):
    return a[:a.shape[0] // 2 * 2, :a.shape[1] // 2 * 2].reshape(a.shape[0] // 2, 2, a.shape[1] // 2, 2).mean((1, 3))


def moved(change, ink):
    """How far each block of letters moved, in pixels, by where the text changed
    the screen: (rows, columns, 2). A block that says nothing takes the median."""
    change, ink = halved(change), halved(ink)
    w, h = BLOCK[0] * CELL[0] // 2, BLOCK[1] * CELL[1] // 2
    across, down = ink.shape[1] // w, ink.shape[0] // h
    size = (h + 2 * REACH, w + 2 * REACH)
    padded = np.pad(change, REACH)
    spots = [(y, x) for y in range(down) for x in range(across)]
    letters = np.stack([ink[y * h:(y + 1) * h, x * w:(x + 1) * w] for y, x in spots])
    places = np.stack([padded[y * h:y * h + size[0], x * w:x * w + size[1]] for y, x in spots])
    zero = letters - letters.mean((1, 2), keepdims=True)
    of = lambda a: np.fft.rfft2(a, size)
    back = lambda a: np.fft.irfft2(a, size)[:, :2 * REACH + 1, :2 * REACH + 1]
    there, box = of(places), np.conj(of(np.ones((h, w))))
    spread = back(of(places ** 2) * box) - back(there * box) ** 2 / (h * w)
    score = back(there * np.conj(of(zero))) / np.sqrt(np.maximum(spread, 1e-6) * np.maximum((zero ** 2).sum((1, 2)), 1e-6)[:, None, None])
    best = score.reshape(len(spots), -1).argmax(1)
    by = (np.stack(np.unravel_index(best, score.shape[1:]), 1) - REACH) * 2.0
    clear = score.reshape(len(spots), -1).max(1) > FOUND
    by[~clear] = np.median(by[clear], 0) if clear.any() else 0
    return by.reshape(down, across, 2)


def between(field, rows, columns):
    """The blocks' way, at each cell."""
    def at(count, cells, blocks):
        place = np.clip((np.arange(count) + 0.5) / cells - 0.5, 0, blocks - 1)
        low = np.minimum(place.astype(int), max(blocks - 2, 0))
        return low, np.minimum(low + 1, blocks - 1), (place - low)
    y0, y1, fy = at(rows, BLOCK[1], field.shape[0])
    x0, x1, fx = at(columns, BLOCK[0], field.shape[1])
    fx, fy = fx[None, :, None], fy[:, None, None]
    return ((field[y0][:, x0] * (1 - fx) + field[y0][:, x1] * fx) * (1 - fy)
            + (field[y1][:, x0] * (1 - fx) + field[y1][:, x1] * fx) * fy)


def contrasts(shown, change, ink):
    """Each cell's contrast, NaN without a letter, 0 where the letter was not
    found; rows and columns as the screen's."""
    width, height = CELL
    rows, columns = SIZE[1] // height, SIZE[0] // width
    letters = ink[:rows * height, :columns * width].reshape(rows, height, columns, width).swapaxes(1, 2)
    stems = letters > 0.9
    grid = np.full((rows, columns), np.nan)
    way = between(moved(change, ink), rows, columns)
    ys, xs = np.nonzero(stems.sum((2, 3)) >= 25)
    inside = (ys > 0) & (ys < rows - 1) & (xs > 0) & (xs < columns - 1)
    ys, xs = ys[inside], xs[inside]
    top, left = (ys * height + np.rint(way[ys, xs, 0])).astype(int), (xs * width + np.rint(way[ys, xs, 1])).astype(int)
    inside = (top >= 3) & (left >= 3) & (top + height + 3 < SIZE[1]) & (left + width + 3 < SIZE[0])
    ys, xs, top, left = ys[inside], xs[inside], top[inside], left[inside]
    letter, stem = letters[ys, xs], stems[ys, xs]
    zero = letter - letter.mean((1, 2), keepdims=True)
    norm = np.sqrt((zero ** 2).sum((1, 2)))
    windows = lambda a: np.lib.stride_tricks.sliding_window_view(a, (height, width))
    best, dy, dx = np.full(len(ys), -1.0), np.zeros(len(ys), int), np.zeros(len(ys), int)
    for y in (0, -2, 2):  # the blocks' way is right to about this
        for x in (0, -2, 2):
            place = windows(change)[top + y, left + x]
            score = (place * zero).sum((1, 2)) / (np.sqrt(((place - place.mean((1, 2), keepdims=True)) ** 2).sum((1, 2))) * norm + 1e-3)
            better = score > best
            best[better], dy[better], dx[better] = score[better], y, x
    place = windows(shown)[top + dy, left + dx]
    ours = np.nanmedian(np.where(stem, place, np.nan), (1, 2))
    around = np.nanpercentile(np.where(letter == 0, place, np.nan), 90, (1, 2))
    grid[ys, xs] = np.where(best > FOUND, (np.maximum(ours, around) + 0.05) / (np.minimum(ours, around) + 0.05), 0)
    return grid


def worst_area(grid):
    """The share of letters lost where most are, and that area's first cell."""
    def summed(a):
        c = np.pad(a.astype(float).cumsum(0).cumsum(1), ((1, 0), (1, 0)))
        w, h = AREA
        return c[h:, w:] - c[:-h, w:] - c[h:, :-w] + c[:-h, :-w]
    there = summed(grid > 0)
    share = np.where(there >= 12, summed((grid > 0) & (grid < LOST)) / np.maximum(there, 1), 0)
    y, x = np.unravel_index(share.argmax(), share.shape)
    return share[y, x], y, x


def judge(job):
    """A preset with constants set, from a folder of shaders: a dict of figures."""
    import moderngl
    name, changes, folder = job
    shader.SHADERS = Path(folder)
    paths = shader.stages(name)
    text = paths[-1].read_text()
    if changes:
        text = shader.with_constants(text, changes, name)
    theme = shader.preset_theme(text) or {}
    ground, dim, bright = (np.array(shader.display_p3(theme.get(key, normal)), np.float32) / 255
                           for key, normal in (("base", "1e1e2e"), ("overlay1", "7f849c"), ("text", "cdd6f4")))
    away = (-4000.0, -4000.0, *CELL)
    values = dict(iChannel0=0, iResolution=(*SIZE, 1), iTimeCursorChange=-1000.0, iCursorVisible=0, iFocus=1,
                  iForegroundColor=tuple(map(float, bright)), iBackgroundColor=tuple(map(float, ground)),
                  iCurrentCursor=away, iPreviousCursor=away)
    context = moderngl.create_standalone_context(require=410)
    chain = shader.Chain(context, paths, SIZE, values, text, changes)
    # the other one darker: brighter letters fill Bloom's glow to white, and were found beside their place
    screens = [code(dim * 255), code(dim * 127)]
    ink = screens[0][..., 3].astype(np.float32) / 255
    sources = [context.texture(SIZE, 4, screen.tobytes()) for screen in screens]
    for source in sources:
        source.repeat_x = source.repeat_y = False

    def shot(source, second, hour):
        for program, *_ in chain.passes:
            if "iDate" in program:
                program["iDate"].value = (2026, 12, 1, hour * 3600)
        out = np.frombuffer(chain.render(source, second, cursor_age=1000.0).read(), np.uint8)
        out = out.reshape(SIZE[1], SIZE[0], 4).astype(np.float32) / 255
        return np.clip(out[..., :3] + (1 - out[..., 3:]) * ground, 0, 1)  # what is clear shows the background

    grids, worst = [], (-1.0, None)
    for moment in MOMENTS:
        shown = shot(sources[0], *moment)
        # where the text is on the screen: what another color of it changes there (not
        # what the text itself does, as some presets darken all around it)
        change = np.abs(np.cbrt(light(shot(sources[1], *moment))) - np.cbrt(light(shown)))
        grid = contrasts(light(shown), change.astype(np.float32), ink)
        grids.append(grid)
        share, y, x = worst_area(grid)
        if share > worst[0]:
            top, left = max(0, min((y - 1) * CELL[1], SIZE[1] - 225)), max(0, min((x - 9) * CELL[0], SIZE[0] - 600))
            worst = share, (shown[top:top + 225, left:left + 600] * 255).astype(np.uint8), moment
    context.release()
    grids = np.array(grids)
    letters, found = ~np.isnan(grids), grids > 0
    known = grids[found]
    return dict(name=name, changes=changes, found=found.sum() / max(letters.sum(), 1),
                lost=(known < LOST).mean() if known.size else 1.0, worst=worst[0],
                usual=float(np.median(known)) if known.size else 0.0, spot=worst[1], moment=worst[2])


def cases(names):
    """(preset, constants, what to call it) for what was asked for."""
    for name in names or shader.available():
        preset, _, changes = name.partition(":")
        if "=" in changes:
            yield preset, changes, name
            continue
        for preset, variant in shader.asked([name]):
            yield preset, variant.changes, shader.titled(preset, variant)


def harder(lost, unknown, limits):
    """What --hold turns down, in words: from the share each preset loses, and
    the titles of those that cannot be judged (known ones may be so)."""
    for title, share in lost.items():
        limit = limits["lost"].get(title, SHARE)
        if share > limit + ROOM:
            yield f"{title} loses {share:.2%} of its dim letters, limit {limit:.2%}"
    for title in unknown:
        if title not in limits["not judged"]:
            yield f"{title} cannot be judged any more"


def sheet(rows, file):
    from PIL import Image, ImageDraw, ImageFont
    font, across = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 20), 3
    out = Image.new("RGB", (610 * across, 262 * -(-len(rows) // across)), (40, 40, 40))
    for i, (title, found) in enumerate(rows):
        x, y = i % across * 610, i // across * 262
        ImageDraw.Draw(out).text((x + 6, y + 6), f"{title}  {found['lost']:.1%} lost, here {found['worst']:.0%}", font=font, fill="white")
        out.paste(Image.fromarray(found["spot"]), (x, y + 34))
    out.save(file)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("presets", nargs="*", metavar="PRESET")
    parser.add_argument("--base", metavar="REV")
    parser.add_argument("--sheet", type=Path, metavar="FILE")
    parser.add_argument("--hold", action="store_true")
    parser.add_argument("--keep", action="store_true")
    args = parser.parse_args()
    if args.keep and args.presets:
        parser.error("--keep takes all presets")
    if shader.measuring():
        raise SystemExit("a measuring run is going: the GPU has to stay idle")
    todo = list(cases(args.presets))
    with tempfile.TemporaryDirectory() as old, ProcessPoolExecutor(
            min(6, (os.cpu_count() or 2) // 2), mp_context=multiprocessing.get_context("spawn")) as pool:
        jobs = [(preset, changes, str(shader.SHADERS)) for preset, changes, _ in todo]
        then = []
        if args.base:
            root = shader.SHADERS.parent
            packed = subprocess.run(["git", "archive", args.base, "shaders"], cwd=root, capture_output=True, check=True).stdout
            subprocess.run(["tar", "-x", "-C", old], input=packed, check=True)
            then = [pool.submit(judge, (preset, changes, f"{old}/shaders")) for preset, changes, _ in todo]
        now = [pool.submit(judge, job) for job in jobs]
        print(f"{'':30}{'lost':>7}{'worst area':>12}{'usual contrast':>16}" + (f"{'lost at ' + args.base[:12]:>22}" if then else ""))
        rows, unknown, unjudged, over = [], [], [], []
        for i, (_, _, title) in enumerate(todo):
            found = now[i].result()
            if found["found"] < JUDGED or found["usual"] < LOST:
                unjudged.append(title)
                unknown.append(title + (" (letters set off by color, not light)" if found["found"] >= JUDGED else
                                        f" ({found['found']:.0%} of its letters found)"))
                continue
            before = ""
            if then:
                try:
                    before = f"{then[i].result()['lost']:>22.2%}"
                except (OSError, ValueError):
                    before = f"{'not there':>22}"
            high = found["lost"] > SHARE
            over += [title] if high else []
            rows.append((title, found))
            print(f"{title:30}{found['lost']:7.2%}{found['worst']:12.0%}{found['usual']:16.1f}{before}{'   look' if high else ''}", flush=True)
    print(f"\n{len(over)} of {len(rows)} lose more than {SHARE:.1%} of their letters" + (": look at them" if over else ""))
    if unknown:
        print("Not judged: " + "; ".join(unknown))
    if args.sheet:
        sheet(rows, args.sheet)
        print(args.sheet)
    lost = {title: found["lost"] for title, found in rows}
    if args.keep:
        kept = {"lost": {title: round(share, 4) for title, share in lost.items() if share > SHARE}, "not judged": unjudged}
        LIMITS.write_text(json.dumps(kept, indent=1, ensure_ascii=False) + "\n")
    faults = list(harder(lost, unjudged, json.loads(LIMITS.read_text()))) if args.hold else []
    if faults:
        print("Harder to read than the limit (dim the scene behind text, or --keep once meant):\n  " + "\n  ".join(faults))
    return int(bool(faults))


if __name__ == "__main__":
    sys.exit(main())
