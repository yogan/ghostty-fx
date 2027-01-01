#!/usr/bin/env python3
"""Whether every cursor can be seen and read in every preset, offline: no window.

uv run --with moderngl --with numpy --with pillow tools/cursors.py [PRESET...]
  PRESET        as for tools/readable.py: a preset with every variant it offers,
                one of them (clawd:skating), or with constants set; all unless given
  --scale 1     a monitor's size and pixels (default 2: the built-in display's)
  --sheet FILE  every cursor as one picture, a row for each

Each shape (block, the outline a window without focus has, bar, underline), in
the shell, where it has the preset's cursor color, and in nvim, which sets its own
(the theme's Cursor) and lights the cursor's line: at rest, on a letter, in three
places at a few moments. A report, with exit code 0 whatever it finds.
"""

import argparse
from concurrent.futures import ProcessPoolExecutor
import json
import multiprocessing
import os
from pathlib import Path
import re
import sys

import numpy as np

from readable import cases, light
import shader

SIZES = {1: (2560, 1440), 2: (3024, 1964)}
SHAPES = ("block", "hollow", "bar", "underline")
MOMENTS = [(31.0, 9.0), (78.3, 13.0), (120.0, 0.03), (199.7, 21.0)]  # as in readable.py
PLACES = [(0.5, 0.5), (0.3, 0.35), (0.66, 0.68)]  # of the screen; away from its edges, which some presets bend
MOVED = 80  # pixels a preset may bend or shift the cell by, there (Singularity's lens)
AROUND = 24  # pixels around the cell on the sheet
TEXT, LETTER = "def parse(text) -> Node:", 5  # the letter under the cursor
LOW = 0.1  # judged by the lowest tenth of places and moments, so one glitch is none
# In OKLab's distance (black to white is 1):
SEEN = 0.12  # a fill, an outline, a bar or an underline at least so far from what is there without it
EMPTY = 0.5  # the outline's inside changes at most this share of what the fill does
READ = 2.5  # the letter's contrast to the fill (WCAG's; 2 is where readable.py calls a letter lost)
# nvim's own colors without a theme (~/dotfiles/nvim's Catppuccin): its cursor is the shell's
NORMAL = {"CursorLine": "2a2b3c"}


def lab(rgb):
    """OKLab, near enough for P3 values too."""
    linear = np.where(rgb <= 0.04045, rgb / 12.92, ((np.maximum(rgb, 0) + 0.055) / 1.055) ** 2.4)
    cones = np.cbrt(linear @ np.array([[0.4122, 0.2119, 0.0883], [0.5363, 0.6807, 0.2817], [0.0515, 0.1074, 0.6300]], np.float32))
    return cones @ np.array([[0.2105, 1.9780, 0.0259], [0.7936, -2.4286, 0.7828], [-0.0041, 0.4506, -0.8087]], np.float32)


def apart(a, b):
    return np.sqrt(((lab(a) - lab(b)) ** 2).sum(-1))


def grown(mask, by):
    out = mask.copy()
    for y in range(-by, by + 1):
        for x in range(-by, by + 1):
            out |= np.roll(mask, (y, x), (0, 1))
    return out


def where(with_letter, without, letter):
    """Where the preset has moved the cell: where its letter alone adds light in
    the letter's shape. (A seam takes light; the cursor changes more than its cell.)"""
    change = np.maximum(np.cbrt(light(with_letter)) - np.cbrt(light(without)), 0)
    shape = letter - letter.mean()
    score = np.fft.irfft2(np.fft.rfft2(change) * np.conj(np.fft.rfft2(shape, change.shape)), change.shape)
    score = score[:change.shape[0] - letter.shape[0] + 1, :change.shape[1] - letter.shape[1] + 1]
    return np.unravel_index(score.argmax(), score.shape)


def resolved(groups, name):
    """A highlight group of an nvim theme, its links followed."""
    group = groups.get(name, {})
    while "link" in group:
        group = groups.get(group["link"], {})
    return group


def colors(preset, text):
    """What the terminal shows: letters, ground, the letter under a block, and
    for shell and nvim the cursor's color and its line's."""
    theme = shader.preset_theme(text)
    config = {key: value.lstrip("#") for key, value in shader.cursor_config(text).items()}
    base, letters = (theme["base"], theme["text"]) if theme else ("1e1e2e", "cdd6f4")
    file = shader.SHADERS / f"fx/themes/{preset}.json"
    groups = json.loads(file.read_text()) if theme and file.is_file() else {}
    own = resolved(groups, "Cursor")
    # one that only reverses resets the terminal's to its own (nvim's tui.c)
    cursor = config["color"] if own.get("reverse") else own.get("bg", config["color"])
    line = resolved(groups, "CursorLine").get("bg") or (theme or {}).get("surface0") or NORMAL["CursorLine"]
    return dict(letters=letters, ground=base, text=config["text"],
                shell=(config["color"], None), nvim=(cursor.lstrip("#"), line.lstrip("#")))


def cell_of(text, scale):
    """A font's cursor in pixels, as wide and high as its letters' cell."""
    em = re.search(r"^const vec2 FONT_EM = vec2\(([\d.]+), ([\d.]+)\);", text, re.M)
    size = re.search(rf"^// ghostty-fx-font:.*; {scale}x ([\d.]+) pt", text, re.M)
    width, height = map(float, em.groups()) if em and size else (0.6, 1.32)
    points = float(size[1]) if size else {1: 22, 2: 17}[scale]
    return round(width * points * scale), round(height * points * scale)


def judge(job):
    """A preset with constants set: per place it is used in, figures by shape."""
    import moderngl
    from PIL import Image, ImageDraw, ImageFont
    name, changes, scale = job
    size, paths = SIZES[scale], shader.stages(name)
    text = paths[-1].read_text()
    if changes:
        text = shader.with_constants(text, changes, name)
    (w, h), look = cell_of(text, scale), colors(name, text)
    row, thick = round(h * 1.08), scale  # the user's adjust-cell-height, which leaves the cursor as it is
    p3 = lambda color: tuple(round(v) for v in shader.display_p3(color))
    unit = lambda color: tuple(int(color[i:i + 2], 16) / 255 for i in (0, 2, 4))
    ground = np.array(shader.display_p3(look["ground"]), np.float32) / 255
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", w / 0.602)
    up = max((h - sum(font.getmetrics())) // 2, 0)

    def written(draw, x, y, letters, color):
        for i, letter in enumerate(letters):  # on the terminal's grid
            draw.text((x + i * w, y + up), letter, font=font, fill=color)

    def screen(use, shape, bare):
        """The lines around a place, and the cursor's cell in them (bare: without its letter)."""
        cursor, line = look[use]
        image = Image.new("RGBA", (w * len(TEXT), row * 3))
        draw = ImageDraw.Draw(image)
        x, y = LETTER * w, row + (row - h) // 2
        if line:
            draw.rectangle((0, row, image.width, 2 * row - 1), fill=p3(line))
        for i in range(3):
            shown = TEXT[:LETTER] + " " + TEXT[LETTER + 1:] if bare and i == 1 else TEXT
            written(draw, 0, i * row + (row - h) // 2, shown, p3(look["letters"]))
        box, rect = (x, y, x + w - 1, y + h - 1), (x, y, w, h)
        if shape == "block":
            draw.rectangle(box, fill=p3(cursor))
            written(draw, x, y, TEXT[LETTER], p3(look["text"]))
        elif shape == "hollow":
            draw.rectangle(box, outline=p3(cursor), width=thick)
        elif shape == "bar":
            rect = (x, y, thick, h)
        elif shape == "underline":
            rect = (x, y + round(0.9 * h), w, thick)
        if shape in ("bar", "underline"):
            draw.rectangle((rect[0], rect[1], rect[0] + rect[2] - 1, rect[1] + rect[3] - 1), fill=p3(cursor))
        return image, rect, (x, y)

    letter = Image.new("L", (w, h))
    written(ImageDraw.Draw(letter), 0, 0, TEXT[LETTER], 255)
    letter = np.asarray(letter) / 255
    inside = np.zeros((h, w), bool)
    inside[2 * scale:-2 * scale, 2 * scale:-2 * scale] = True
    beside, stem = inside & ~grown(letter > 0.1, scale), letter > 0.9
    ring = np.ones((h, w), bool)
    ring[thick:-thick, thick:-thick] = False

    away = (-4000.0, -4000.0, float(w), float(h))
    values = dict(iChannel0=0, iResolution=(*size, 1), iTimeCursorChange=-1000.0, iCursorVisible=1, iFocus=1,
                  iForegroundColor=unit(look["letters"]), iBackgroundColor=unit(look["ground"]),
                  iCursorColor=unit(look["shell"][0]), iCursorText=unit(look["text"]),
                  iCurrentCursor=away, iPreviousCursor=away)
    context = moderngl.create_standalone_context(require=410)
    chain = shader.Chain(context, paths, size, values, text, changes)
    source = context.texture(size, 4, bytes(size[0] * size[1] * 4))
    source.repeat_x = source.repeat_y = False

    def shot(place, use, shape, moment, bare=False):
        """The cell with that cursor (None: none) and MOVED pixels around it."""
        image, rect, (x, y) = screen(use, shape, bare)
        left, top = round(place[0] * size[0]) - x, round(place[1] * size[1]) - y
        source.write(image.convert("RGBa").tobytes(), (left, top, *image.size))
        at = (left + rect[0], top + rect[1] + rect[3], rect[2], rect[3]) if shape else away
        style = {"bar": 2, "underline": 3}.get(shape, 0)
        for program, *_ in chain.passes:
            for key, value in dict(iCurrentCursor=at, iPreviousCursor=at, iCursorVisible=int(bool(shape)),
                                   iFocus=int(shape != "hollow"), iCurrentCursorStyle=style, iPreviousCursorStyle=style,
                                   iCurrentCursorColor=(*unit(look[use][0]), 1), iPreviousCursorColor=(*unit(look[use][0]), 1),
                                   iDate=(2026, 12, 1, moment[1] * 3600)).items():
                if key in program:
                    program[key].value = value
        chain.render(source, moment[0], cursor_age=1000.0)
        view = (left + x - MOVED, top + y - MOVED, w + 2 * MOVED, h + 2 * MOVED)
        out = np.frombuffer(chain.passes[-1][3].read(view, 4), np.uint8).reshape(view[3], view[2], 4).astype(np.float32) / 255
        source.write(bytes(image.width * image.height * 4), (left, top, *image.size))
        return np.clip(out[..., :3] + (1 - out[..., 3:]) * ground, 0, 1), rect[0] - x, rect[1] - y

    found, tiles = {}, []
    for use in ("shell", "nvim"):
        figures = {key: [] for key in ("fill", "letter", "outline", "inside", "bar", "underline", "colour")}
        for place in PLACES:
            for moment in MOMENTS:
                none, *_ = shot(place, use, None, moment)
                shots = {shape: shot(place, use, shape, moment) for shape in SHAPES}
                dy, dx = where(none, shot(place, use, None, moment, bare=True)[0], letter)
                cell = lambda image: image[dy:dy + h, dx:dx + w]
                if place is PLACES[0] and moment is MOMENTS[0]:
                    top, left = max(dy - AROUND, 0), max(dx - AROUND, 0)
                    tiles += [(shots[shape][0][top:dy + h + AROUND, left:dx + w + AROUND] * 255).astype(np.uint8) for shape in SHAPES]
                block, hollow, bare = cell(shots["block"][0]), cell(shots["hollow"][0]), cell(none)
                figures["fill"].append(np.median(apart(block, bare)[beside]))
                a, b = np.median(light(block)[stem]), np.median(light(block)[beside])
                figures["letter"].append((max(a, b) + 0.05) / (min(a, b) + 0.05))
                figures["outline"].append(np.median(apart(hollow, bare)[ring]))
                figures["inside"].append(np.median(apart(hollow, bare)[beside]))
                figures["colour"].append(np.median(block[beside], 0))
                for shape in ("bar", "underline"):
                    image, x, y = shots[shape]
                    rw, rh = (thick, h) if shape == "bar" else (w, thick)
                    far = apart(image, none)[max(dy + y - 2, 0):dy + y + rh + 2, max(dx + x - 2, 0):dx + x + rw + 2]
                    # across the stroke its strongest pixel, along it the usual one
                    figures[shape].append(np.median(far.max(1 if shape == "bar" else 0)))
        colour = np.median(figures.pop("colour"), 0)
        found[use] = {key: float(np.quantile(value, 1 - LOW if key == "inside" else LOW)) for key, value in figures.items()} | {"colour": colour}
    context.release()
    return found, tiles, look


def faults(found):
    """What breaks the rules, in words."""
    out = [f"{name} hardly seen ({found[key]:.2f})" for key, name in
           (("fill", "block's fill"), ("outline", "outline"), ("bar", "bar"), ("underline", "underline")) if found[key] < SEEN]
    if found["letter"] < READ:
        out.append(f"letter under the block hard to read ({found['letter']:.1f})")
    if found["inside"] > EMPTY * found["fill"]:
        out.append(f"without focus filled too ({found['inside']:.2f} of {found['fill']:.2f})")
    return out


def sheet(rows, file):
    from PIL import Image, ImageDraw, ImageFont
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 18)
    wide, high, names = 150, 170, 300
    out = Image.new("RGB", (names + 8 * wide + 20, 30 + high * len(rows)), (40, 40, 40))
    draw = ImageDraw.Draw(out)
    for i in range(8):
        draw.text((names + i * wide + 20 * (i > 3), 5), f"{('shell', 'nvim')[i // 4]} {SHAPES[i % 4]}"[:14], font=font, fill="white")
    for i, (title, tiles) in enumerate(rows):
        draw.text((6, 30 + i * high + 60), title, font=font, fill="white")
        for j, tile in enumerate(tiles):
            image = Image.fromarray(tile)
            zoom = min((wide - 6) / image.width, (high - 6) / image.height)
            out.paste(image.resize((round(image.width * zoom), round(image.height * zoom)), Image.LANCZOS),
                      (names + j * wide + 20 * (j > 3), 30 + i * high))
    out.save(file)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("presets", nargs="*", metavar="PRESET")
    parser.add_argument("--scale", type=int, choices=(1, 2), default=2)
    parser.add_argument("--sheet", type=Path, metavar="FILE")
    args = parser.parse_args()
    if shader.measuring():
        raise SystemExit("a measuring run is going: the GPU has to stay idle")
    todo = list(cases(args.presets))
    keys = ("fill", "letter", "outline", "inside", "bar", "underline")
    print(f"{'':36}" + "".join(f"{key:>10}" for key in keys))
    rows, over = [], 0
    with ProcessPoolExecutor(min(6, (os.cpu_count() or 2) // 2), mp_context=multiprocessing.get_context("spawn")) as pool:
        jobs = [pool.submit(judge, (preset, changes, args.scale)) for preset, changes, _ in todo]
        for (_, _, title), job in zip(todo, jobs):
            found, tiles, look = job.result()
            rows.append((title, tiles))
            for use in ("shell", "nvim"):
                print(f"{title[:28]:29}{use:7}" + "".join(f"{found[use][key]:10.2f}" for key in keys), flush=True)
                for fault in faults(found[use]):
                    over += 1
                    print(f"{'':10}look: {fault}")
            color = apart(found["shell"]["colour"], found["nvim"]["colour"])
            if color > SEEN:
                print(f"{'':10}another color in nvim ({color:.2f}): #{look['shell'][0]} in the shell, #{look['nvim'][0]} there")
    print(f"\n{over} to look at" if over else "\nEvery cursor can be seen and read")
    if args.sheet:
        sheet(rows, args.sheet)
        print(args.sheet)
    return 0


if __name__ == "__main__":
    sys.exit(main())
