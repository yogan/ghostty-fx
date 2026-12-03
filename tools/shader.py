"""Check Ghostty shaders, render one preset on a synthetic terminal, or measure their GPU cost (see fx/README.md)."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile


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


def cell_height_mismatch():
    """aoc.glsl mirrors adjust-cell-height as CELL_HEIGHT: a message if they differ."""
    config = (SHADERS.parent / "config").read_text()
    shader = (SHADERS / "fx" / "aoc.glsl").read_text()
    setting = re.findall(r"^\s*adjust-cell-height\s*=\s*(\S*)", config, re.M)
    value = setting[-1] if setting else ""  # the last one wins, as in Ghostty
    const = re.search(r"^const float CELL_HEIGHT = ([0-9.]+);", shader, re.M)
    if not const:
        return "aoc.glsl: CELL_HEIGHT not found"
    if value and not value.endswith("%"):
        return f"config: adjust-cell-height = {value} is in pixels; aoc.glsl's CELL_HEIGHT needs a percentage"
    expected = 1 + (float(value[:-1]) / 100 if value else 0)
    if abs(float(const[1]) - expected) > 1e-6:
        return (f"aoc.glsl: CELL_HEIGHT = {const[1]}, but config's adjust-cell-height = "
                f"{value or 'unset'} needs {expected:g}")
    return None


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
    rgb = [linear(int(hex_color[i:i + 2], 16) / 255) for i in (0, 2, 4)]
    return [encode(sum(m * c for m, c in zip(row, rgb))) for row in srgb_to_p3]


def marker_mismatches():
    """aoc.glsl lists its glow markers as P3 values: messages for any that are off.

    Each must be what its hex arrives as, and stay a few steps from the theme
    color it imitates, so a half covered pixel of either is still told apart.
    """
    shader = (SHADERS / "fx" / "aoc.glsl").read_text()
    rows = re.findall(
        r"vec3\(([\d.]+), ([\d.]+), ([\d.]+)\),? // #([0-9a-f]{6}) = \w+ #([0-9a-f]{6})", shader
    )
    if not rows:
        return ["aoc.glsl: no glow markers found"]
    problems = []
    for *table, marker, theme in rows:
        p3 = display_p3(marker)
        if any(abs(float(t) - c) > 0.01 for t, c in zip(table, p3)):
            shown = ", ".join(f"{c:.2f}" for c in p3)
            problems.append(f"aoc.glsl: #{marker} arrives as ({shown}), the table says ({', '.join(table)})")
        apart = max(abs(c - t) for c, t in zip(p3, display_p3(theme)))
        if apart < 4:
            problems.append(f"aoc.glsl: #{marker} is only {apart:.1f} steps from #{theme}; it needs 4")
    return problems


def check(files):
    failures = 0
    if not files:
        mismatch = cell_height_mismatch()
        if mismatch:
            print(mismatch, flush=True)
            failures += 1
        for problem in marker_mismatches():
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


def stages(preset):
    """The shader files Ghostty runs for a preset, in order: cursors, then the effect."""
    fx = SHADERS / "fx"
    if preset == "off":
        return [SHADERS / "manga_frozen.glsl"]
    effect = fx / (preset + ".glsl")
    cursors = re.findall(r"^// ghostty-fx-cursor: (.+)$", effect.read_text(), re.M)
    return [fx / cursor for cursor in cursors] + [effect]


def synthetic(args, scale=1):
    """A synthetic macOS terminal and the uniforms that go with it, at a pixel scale."""
    from PIL import Image, ImageDraw, ImageFont

    # Row zero is the TOP of the synthetic image, both on upload and readback.
    # Ghostty on macOS reports the cursor's lower-left corner and positive size.
    width, height = 800, 360
    cell_w, cell_h = 10, 23
    x, y = 320, 138
    image = Image.new("RGBA", (width, height))
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 16)
    draw.rectangle((490, 0, width, height), fill="#212231")
    for pos, text, color in [
        ((20, 24), "# dim comment / mm 505", "#6c7086"),
        ((20, 55), "❯ git log --oneline", "#a6e3a1"),
        ((20, 86), "4c504b5c  cursor on text", "#f9e2af"),
        ((510, 24), "opaque application panel", "#cdd6f4"),
    ]:
        draw.text(pos, text, font=font, fill=color)
    cursor_width = 2 if args.cursor == "bar" else cell_w
    if args.cursor != "hidden":
        draw.rectangle((x, y, x + cursor_width - 1, y + cell_h - 1), fill="#80faff")
    draw.text((x, y), "s: glyph under cursor", font=font, fill="#cdd6f4")
    if args.cursor == "block":
        draw.text((x, y), "s", font=font, fill="#1e1e2e")
    if scale != 1:
        image = image.resize((width * scale, height * scale), Image.NEAREST)

    color = (0.50, 0.98, 1.0)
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
        iForegroundColor=(0.80, 0.84, 0.96),
        iBackgroundColor=(0.118, 0.118, 0.180),
        iCursorText=(0.118, 0.118, 0.180),
        iFocus=1,
        iChannel0=0,
    )
    return image, values


class Chain:
    """A preset's stages compiled for one image size; each stage renders into its own texture."""

    def __init__(self, ctx, paths, size, values):
        # Full-screen triangle, no vertex buffer.
        vertex = """#version 410 core
        void main() { vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                      gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }"""
        self.passes = []
        for path in paths:
            # macOS OpenGL stops at GLSL 4.1. Translate only array initializer syntax for the preview.
            source = re.sub(
                r"const vec3\[(\d+)\] (\w+) = \{(.*?)\};",
                r"const vec3 \2[\1] = vec3[\1](\3);",
                path.read_text(),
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
                (program, ctx.vertex_array(program, []), texture, ctx.framebuffer([texture]))
            )

    def render(self, source, time=None):
        texture = source
        for program, array, output, framebuffer in self.passes:
            if time is not None and "iTime" in program:
                program["iTime"].value = time
            texture.use(0)
            framebuffer.use()
            array.render(vertices=3)
            texture = output
        return texture


def preview(args):
    import moderngl as gl
    from PIL import Image

    image, values = synthetic(args)
    ctx = gl.create_standalone_context(require=410)
    source = ctx.texture(image.size, 4, image.convert("RGBa").tobytes())
    source.repeat_x = source.repeat_y = False
    output = Chain(ctx, stages(args.preset), image.size, values).render(source)
    pixels = Image.frombytes("RGBa", image.size, output.read()).convert("RGBA")
    backdrop = Image.new("RGBA", image.size, "#283342")
    backdrop.alpha_composite(pixels)
    backdrop.convert("RGB").save(args.output)


def bench(args):
    """GPU time per frame of each preset's whole chain, from timer queries."""
    import statistics

    import moderngl as gl
    from PIL import Image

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
    print(f"{width}x{height} px; median GPU time of {args.frames} frames")
    for preset in presets:
        chain = Chain(ctx, stages(preset), image.size, values)
        times = []
        for frame in range(args.frames + 5):
            query = ctx.query(time=True)
            with query:
                chain.render(source, args.time + frame / 60)
            # Read a pixel of every frame: a frame nobody reads may be skipped
            # by the driver, and then measures as nearly free.
            chain.passes[-1][3].read(viewport=(frame % width, 0, 1, 1))
            if frame >= 5:
                times.append(query.elapsed / 1e6)
        ms = statistics.median(times)
        print(f"{preset:12} {ms:6.2f} ms   {ms * 120 / 10:5.1f}% of a second at 120 fps")


def measure(args):
    """Switch presets in the running Ghostty and sample the GPU utilization macOS reports."""
    import statistics
    import time

    fx = Path(__file__).resolve().parents[3] / "bin" / "ghostty-fx"

    def utilization():
        out = subprocess.run(
            ["ioreg", "-r", "-d", "1", "-c", "IOAccelerator"], capture_output=True, text=True
        ).stdout
        return int(re.search(r'"Device Utilization %"=(\d+)', out).group(1))

    def frontmost():
        script = 'tell application "System Events" to name of first process whose frontmost is true'
        return subprocess.run(["osascript", "-e", script], capture_output=True, text=True).stdout.strip()

    before = re.findall(
        r"^custom-shader = shaders/fx/([^/\n]+)\.glsl$",
        (Path.home() / ".config/ghostty/fx.conf").read_text(),
        re.M,
    )
    # "blank" redraws like any effect but changes nothing: the cost of the
    # animation alone. It exists only while measuring.
    blank = SHADERS / "fx" / "blank.glsl"
    if "blank" in args.presets:
        blank.write_text(
            "// ghostty-fx: Blank (while measuring)\n"
            "void mainImage(out vec4 o, in vec2 f) { o = texture(iChannel0, f / iResolution.xy); }\n"
        )
    print(f"{args.settle:g} s to settle, then {args.seconds:g} s of samples per preset; keep Ghostty in front")
    try:
        for preset in args.presets:
            subprocess.run([fx, preset], check=True, capture_output=True)
            time.sleep(args.settle)
            samples = []
            end = time.monotonic() + args.seconds
            while time.monotonic() < end:
                samples.append(utilization())
                time.sleep(0.5)
            front = frontmost()
            note = "" if front.lower() == "ghostty" else f"   (frontmost was {front}: effects may have been off)"
            print(f"{preset:12} median {statistics.median(samples):4.0f}%   mean {statistics.mean(samples):5.1f}%{note}")
    finally:
        subprocess.run([fx, before[-1] if before else "off"], capture_output=True)
        blank.unlink(missing_ok=True)


def available():
    fx = SHADERS / "fx"
    files = sorted(p.stem for p in fx.glob("*.glsl"))
    order = [n for n in (fx / "order").read_text().split() if n in files]
    return order + [n for n in files if n not in order]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check").add_argument("files", nargs="*", type=Path)
    presets = ["off"] + sorted(p.stem for p in (SHADERS / "fx").glob("*.glsl"))
    render = commands.add_parser("preview")
    render.add_argument("preset", choices=presets)
    render.add_argument("output", type=Path)
    timing = commands.add_parser("bench", help="GPU time per frame, offline")
    timing.add_argument("presets", nargs="*", choices=presets, metavar="preset")
    timing.add_argument("--image", type=Path, help="a screenshot of a real window as content")
    timing.add_argument("--scale", type=int, default=3, help="enlarge the synthetic terminal")
    timing.add_argument("--frames", type=int, default=40)
    live = commands.add_parser("measure", help="GPU utilization in the running Ghostty")
    live.add_argument("presets", nargs="+", choices=presets + ["blank"], metavar="preset")
    live.add_argument("--seconds", type=float, default=20.0)
    live.add_argument("--settle", type=float, default=5.0)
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
        command.add_argument("--cursor", choices=["block", "bar", "hidden"], default="block")
    # Bench defaults to an idle cursor, the steady state; --age 0.1 times a move.
    timing.set_defaults(age=1000.0)
    args = parser.parse_args()
    run = dict(check=lambda: check(args.files), preview=lambda: preview(args),
               bench=lambda: bench(args), measure=lambda: measure(args))
    raise SystemExit(run[args.command]())
