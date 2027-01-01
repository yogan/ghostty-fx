#!/usr/bin/env python3
"""Draw a preset's wallpaper, at each display's size.

uv run --with moderngl --with pillow tools/wallpaper.py crt-amber [folder]
uv run --with moderngl --with pillow tools/wallpaper.py aoc [folder]

Amber CRT's goes through the preset's own shader; AoC's is a tree of code
beside the event's name.

Writes <width>x<height>.heic into shaders/fx/wallpapers/<preset>, or the folder
given. Needs macOS's sips for the format.
"""

import argparse
import math
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import moderngl
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

import shader

SIZES = (((3024, 1964), 2), ((2560, 1440), 1))  # pixels, and pixels per point
# Drawn this much larger, then cut to size: a tube's curve reaches past the
# picture near the edges, where a plain strip would show.
OVERSCAN = 1.06


def scope():
    """Amber CRT: a slowly dying curve on an oscilloscope's grid."""
    width, height, step = 3206, 2082, 109
    amber = lambda level: (int(255 * level), int(176 * level), int(40 * level), 255)
    image = Image.new("RGBA", (width, height), amber(0.075))
    draw = ImageDraw.Draw(image)
    for x in range(width // 2 % step, width, step):
        draw.line((x, 0, x, height), fill=amber(0.15), width=2)
    for y in range(height // 2 % step, height, step):
        draw.line((0, y, width, y), fill=amber(0.15), width=2)
    draw.line((0, height // 2, width, height // 2), fill=amber(0.28), width=3)
    draw.line((width // 2, 0, width // 2, height), fill=amber(0.28), width=3)
    points = []
    for k in range(14000):
        t = k / 14000 * 2 * math.pi * 26
        fade = math.exp(-t / 150)
        points.append((width / 2 + 980 * fade * math.sin(2.003 * t + 0.4) * math.cos(0.013 * t),
                       height / 2 + 760 * fade * math.sin(3 * t)))
    for k, (a, b) in enumerate(zip(points, points[1:])):
        draw.line((*a, *b), fill=amber(0.3 + 0.55 * k / len(points)), width=3)
    return image


MENLO = "/System/Library/Fonts/Menlo.ttc"  # regular, and bold at index 1
TREE = {">": "#009900", "<": "#009900", "*": "#ffff66", "o": "#ff9900", "O": "#3b78ff", "@": "#ff3030"}


def digits(size, cell, rng):
    """Falling columns of 0 and 1, as brightness."""
    image = Image.new("L", size)
    draw, x = ImageDraw.Draw(image), 0.0
    while x < size[0]:
        em = cell * rng.uniform(0.8, 1.25)
        font, y = ImageFont.truetype(MENLO, em, index=1), -rng.uniform(0, em)
        run, level = 0, 0
        while y < size[1]:
            if run == 0:
                run, level = rng.randint(4, 14), rng.uniform(0.45, 1)
            draw.text((x, y), rng.choice("01"), font=font, fill=round(255 * level))
            y, run = y + em * 0.86, run - 1
        x += em * 0.66
    return image


# What stands beside the tree: text, its top and width, and the digits' size, in
# 1600ths of the picture's width, from its middle.
WORDS = (("Advent", -215, 900, 12), ("of Code", 45, 900, 12))


def advent(size):
    """AoC: a tree of code, a row for each of the twelve days, beside the
    event's name, written in falling digits."""
    rng, unit = random.Random(2026), size[0] / 1600
    image = Image.new("RGB", size, "#0f0f23")
    middle = size[1] / 2
    px = lambda value: round(value * unit)

    # the name as masks, digits showing through them
    bright, near = Image.new("L", size), Image.new("L", size)
    for text, top, width, cell in WORDS:
        font = ImageFont.truetype(MENLO, 100, index=1)
        box = font.getbbox(text)
        font = ImageFont.truetype(MENLO, 100 * px(width) / (box[2] - box[0]), index=1)
        box, mask = font.getbbox(text), Image.new("L", size)
        ImageDraw.Draw(mask).text((px(565) - box[0], middle + px(top) - box[1]), text, font=font, fill=255)
        bright = ImageChops.lighter(bright, ImageChops.multiply(mask, digits(size, px(cell), rng)))
        # a little of the letter itself, so that it reads from afar
        near = ImageChops.lighter(near, mask)
    around = near.filter(ImageFilter.GaussianBlur(px(70)))
    rain = ImageChops.multiply(around, digits(size, px(13), rng)).point(lambda v: v * 0.3)
    layer = ImageChops.lighter(ImageChops.lighter(bright, rain), near.point(lambda v: v * 0.10))
    glow = bright.filter(ImageFilter.GaussianBlur(px(5))).point(lambda v: v * 0.5)
    for light, color in ((glow, "#00cc00"), (layer, "#1aff1a")):
        image.paste(Image.new("RGB", size, color), mask=light)

    # the tree, on a layer of its own so that it can glow
    tree = Image.new("RGB", size)
    draw, em = ImageDraw.Draw(tree), px(33)
    font, step, center = ImageFont.truetype(MENLO, em), px(20), px(300)
    rows, top = 12, middle - px(262)

    def put(text, row, color=None):
        for i, letter in enumerate(text):
            if letter != " ":
                draw.text((center + (i - len(text) / 2 + 0.5) * step, top + row * px(35)), letter,
                          font=font, fill=color or TREE[letter], anchor="mm")

    for row, text in enumerate(("|", "\\|/", "--*--")):
        put(text, row - 0.2, "#ffff66")
    for day in range(1, rows + 1):
        row = [">" if rng.random() < 0.6 else "<" for _ in range(2 * day - 1)]
        for i in range(1, len(row) - 1):
            if row[i - 1] in "<>" and rng.random() < 0.42:
                row[i] = rng.choice("*oO@")
        row = ["*"] if day == 1 else [">", *row[1:-1], "<"]
        put("".join(row), day + 1.8)
    put("_ __|_|__ _", rows + 2.7, "#cccccc")
    halo = tree.filter(ImageFilter.GaussianBlur(px(7))).point(lambda v: v * 0.6)
    return ImageChops.add(ImageChops.add(image, halo), tree)


def through_shader(preset, image, size, scale):
    """The drawing filling a screen of this size, as the preset shows it."""
    context = moderngl.create_standalone_context(require=410)
    large = tuple(round(side * OVERSCAN / 2) * 2 for side in size)
    fill = max(large[0] / image.width, large[1] / image.height)
    image = image.resize((round(image.width * fill), round(image.height * fill)), Image.LANCZOS)
    x, y = (image.width - large[0]) // 2, (image.height - large[1]) // 2
    image = image.crop((x, y, x + large[0], y + large[1]))
    cursor = argparse.Namespace(cursor="block", time=0.0, age=1000.0, move=(0, 0))
    _, values = shader.synthetic(cursor, scale=scale, preset=preset)
    values["iResolution"] = (*large, 1)
    source = context.texture(large, 4, image.tobytes())
    source.repeat_x = source.repeat_y = False
    chain = shader.Chain(context, shader.stages(preset), large, values)
    shown = Image.frombytes("RGBa", large, chain.render(source, 3.0, cursor_age=1000.0).read()).convert("RGB")
    x, y = (large[0] - size[0]) // 2, (large[1] - size[1]) // 2
    return shown.crop((x, y, x + size[0], y + size[1]))


# preset -> its picture for a size in pixels, at so many pixels per point
DRAWINGS = {"crt-amber": lambda size, scale: through_shader("crt-amber", scope(), size, scale),
            "aoc": lambda size, scale: advent(size)}


def main():
    if len(sys.argv) not in (2, 3) or sys.argv[1] not in DRAWINGS:
        sys.exit(f"{__doc__.strip()}\n\nPresets: {', '.join(DRAWINGS)}")
    preset = sys.argv[1]
    folder = Path(sys.argv[2]) if sys.argv[2:] else shader.SHADERS / "fx/wallpapers" / preset
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as scratch:
        for size, scale in SIZES:
            name = f"{size[0]}x{size[1]}"
            plain = Path(scratch) / f"{name}.png"
            DRAWINGS[preset](size, scale).save(plain)
            subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "85", plain,
                            "--out", folder / f"{name}.heic"], check=True, stdout=subprocess.DEVNULL)
            print(folder / f"{name}.heic")


if __name__ == "__main__":
    main()
