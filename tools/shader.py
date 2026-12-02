"""Check Ghostty shaders, or render one preset on a synthetic terminal (see fx/README.md)."""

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


def check(files):
    failures = 0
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


def preview(args):
    import moderngl as gl
    from PIL import Image, ImageDraw, ImageFont

    fx = SHADERS / "fx"
    if args.preset == "off":
        stages = [SHADERS / "manga_frozen.glsl"]
    else:
        effect = fx / (args.preset + ".glsl")
        cursors = re.findall(r"^// ghostty-fx-cursor: (.+)$", effect.read_text(), re.M)
        stages = [fx / cursor for cursor in cursors] + [effect]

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

    color = (0.50, 0.98, 1.0)
    cursor = (x, y + cell_h, cursor_width, cell_h)
    previous = (
        x - args.move[0] * cell_w,
        cursor[1] - args.move[1] * cell_h,
        *cursor[2:],
    )
    style = 2 if args.cursor == "bar" else 0
    values = dict(
        iResolution=(width, height, 1),
        iTime=args.time,
        iDate=(2026, 12, 1, args.time % 86400),  # the clock doubles as time of day
        iTimeCursorChange=args.time - args.age,
        iCurrentCursor=cursor,
        iPreviousCursor=previous,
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
    ctx = gl.create_standalone_context(require=410)
    # Full-screen triangle, no vertex buffer.
    vertex = """#version 410 core
    void main() { vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }"""
    texture = ctx.texture(image.size, 4, image.convert("RGBa").tobytes())
    for path in stages:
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
        texture.repeat_x = texture.repeat_y = False
        texture.use(0)
        texture = ctx.texture(image.size, 4)
        framebuffer = ctx.framebuffer([texture])
        framebuffer.use()
        ctx.vertex_array(program, []).render(vertices=3)
    pixels = Image.frombytes("RGBa", image.size, texture.read()).convert("RGBA")
    backdrop = Image.new("RGBA", image.size, "#283342")
    backdrop.alpha_composite(pixels)
    backdrop.convert("RGB").save(args.output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check").add_argument("files", nargs="*", type=Path)
    render = commands.add_parser("preview")
    render.add_argument(
        "preset",
        choices=["off"] + sorted(p.stem for p in (SHADERS / "fx").glob("*.glsl")),
    )
    render.add_argument("output", type=Path)
    render.add_argument(
        "--time", type=float, default=1_000_003.0, help="shader clock in seconds"
    )
    render.add_argument(
        "--age", type=float, default=0.125, help="seconds since cursor moved"
    )
    render.add_argument(
        "--move",
        type=int,
        nargs=2,
        default=(14, 3),
        metavar=("RIGHT", "DOWN"),
        help="movement in cells",
    )
    render.add_argument("--cursor", choices=["block", "bar", "hidden"], default="block")
    args = parser.parse_args()
    raise SystemExit(check(args.files) if args.command == "check" else preview(args))
