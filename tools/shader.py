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


def label(path):
    """A preset's name, from its first line."""
    first = path.read_text().split("\n", 1)[0]
    return first.removeprefix("// ghostty-fx:").strip() if first.startswith("// ghostty-fx:") else path.stem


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


WEBGL_HEADER = "#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;\n" + re.sub(
    r"uniform vec3 iResolution, iChannelResolution\[4\], iPalette\[256\];",
    "uniform vec3 iResolution, iChannelResolution[4];",  # 256 vec3s exceed WebGL's uniform limit
    HEADER.replace("#line 1\n", ""),
)
# GLSL ES converts no int to float on its own: the few places that rely on it
WEBGL_FIXES = [("2*PI", "2.0*PI"), ("8*fragCoord", "8.0*fragCoord"), ("STRENGTH / 100,", "STRENGTH / 100.0,"),
               ("int(8 *", "int(8.0 *"), ("#define COLOR_BLEED   2\n", "#define COLOR_BLEED   2.0\n")]


def webgl_source(path):
    """A shader as WebGL2 runs it (GLSL ES 3.00)."""
    source = re.sub(r"const vec3\[(\d+)\] (\w+) = \{(.*?)\};", r"const vec3 \2[\1] = vec3[\1](\3);",
                    path.read_text(), flags=re.S)
    for old, new in WEBGL_FIXES:
        source = source.replace(old, new)
    return WEBGL_HEADER + source + FOOTER


def cursor_config(text=""):
    """Cursor color, text color and style: Ghostty's config, then a preset's own lines."""
    lines = (SHADERS.parent / "config").read_text().splitlines() + re.findall(r"^// ghostty-fx-config: (.+)$", text, re.M)
    found = dict(color="#ffffff", text="#1e1e2e", style="block")
    for line in lines:
        key, _, value = (part.strip() for part in line.partition("="))
        if key in ("cursor-color", "cursor-text", "cursor-style") and value:
            found[key.removeprefix("cursor-")] = value
    return found


def current_preset():
    """The preset Ghostty runs now, as ghostty-fx selected it, or None."""
    conf = Path.home() / ".config/ghostty/fx.conf"
    found = re.findall(r"^custom-shader = shaders/fx/([^/\n]+)\.glsl$", conf.read_text() if conf.is_file() else "", re.M)
    return found[-1] if found else None


def battery_wh():
    """The battery's capacity now: its full charge in mAh at 3.86 V per cell, three cells."""
    out = subprocess.run(["ioreg", "-rn", "AppleSmartBattery"], capture_output=True, text=True).stdout
    found = re.search(r'"AppleRawMaxCapacity" = (\d+)', out)
    return int(found.group(1)) * 3 * 3.86 / 1000 if found else None


def chip():
    """The Mac's chip, such as M4 Pro."""
    out = subprocess.run(["sysctl", "-n", "machdep.cpu.brand_string"], capture_output=True, text=True).stdout
    return out.strip().removeprefix("Apple ") or "this Mac"


def power_run(path):
    """A measure --power --json run, with what page and headers need from it."""
    import datetime
    import json
    import statistics

    run = json.loads(path.read_text())
    if "off" not in run["median"]:
        raise SystemExit(f"{path}: no samples of 'off', the baseline")
    # what the Mac drew over the whole run; NaN where the battery gave no reading
    loads = [s["mac"] for samples in run["rounds"].values() for s in samples
             if isinstance(s.get("mac"), (int, float)) and s["mac"] == s["mac"]]
    date = run.get("date") or datetime.date.fromtimestamp(path.stat().st_mtime).isoformat()
    return dict(
        median=run["median"],
        mac_w=round(statistics.median(loads) / 1000, 1) if loads else 7.0,
        machine=run.get("machine") or chip(),
        date=datetime.date.fromisoformat(date[:10]),
        battery_wh=run.get("battery_wh"),
    )


def page(args):
    """The battery page: measured power (from measure --power --json) and a live preview of each preset."""
    import json

    run = power_run(args.json)
    median = run["median"]
    effects = []
    for key, m in median.items():
        path = SHADERS / "fx" / (key + ".glsl")
        if ":" in key or not path.is_file():
            continue
        effects.append(dict(key=key, name=label(path), extra=round(m["gpu"] - median["off"]["gpu"])))
    # --split preset:NAME=value: the part of the preset's cost that the measured variant does without
    for spec in args.split:
        key, _, changes = spec.partition(":")
        entry = next((e for e in effects if e["key"] == key), None)
        if entry is None or spec not in median:
            raise SystemExit(f"{args.json}: no samples of {spec} and {key}")
        entry["part"] = dict(name=changes, extra=round(median[key]["gpu"] - median[spec]["gpu"]))
    rank = {key: i for i, key in enumerate(available())}  # the switcher's order
    effects.sort(key=lambda e: rank.get(e["key"], len(rank)))
    data = dict(
        machine=run["machine"],
        battery_wh=args.battery_wh or run["battery_wh"] or battery_wh() or 70.0,
        light_w=run["mac_w"],
        date=run["date"].strftime("%-d %B %Y"),
        cursor=cursor_config(),
        current=current_preset(),
        effects=effects,
    )
    # effects off still runs the default cursor shader, the baseline every effect adds to
    chains = {"off": dict(stages=[webgl_source(stage) for stage in stages("off")], cursor=cursor_config())}
    for e in effects:
        path = SHADERS / "fx" / (e["key"] + ".glsl")
        chains[e["key"]] = dict(stages=[webgl_source(stage) for stage in stages(e["key"])],
                                cursor=cursor_config(path.read_text()))
    template = (Path(__file__).parent / "power-page.html").read_text()
    html = (template.replace("/*DATA*/null", json.dumps(data))
            .replace("/*CHAINS*/null", json.dumps(chains).replace("</", "<\\/")))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(html)
    print(f"{args.output}: {len(effects)} presets, measured {data['date']}")


def headers(args):
    """Each preset's "// Power:" lines, after its ghostty-fx lines, from measure --power --json."""
    run = power_run(args.json)
    median, mac = run["median"], run["mac_w"] * 1000
    when = run["date"].strftime("%B %Y")
    for preset in available():
        path = SHADERS / "fx" / (preset + ".glsl")
        if preset not in median:
            print(f"{path.name}: not measured, left as it is")
            continue
        extra = median[preset]["gpu"] - median["off"]["gpu"]
        lines = (f"// Power: {extra:.0f} mW of GPU more than effects off: about {extra / (mac + extra) * 100:.0f}% less time on\n"
                 f"// battery for a Mac that otherwise draws {mac / 1000:.1f} W ({run['machine']}, {when}; see\n"
                 "// fx/README.md, Battery cost).\n")
        text = re.sub(r"^// Power: .*?Battery cost\)\.\n", "", path.read_text(), count=1, flags=re.M | re.S)
        head = text.splitlines(keepends=True)
        last = max(i for i, line in enumerate(head) if line.startswith("// ghostty-fx"))
        head.insert(last + 1, lines)
        path.write_text("".join(head))
        print(f"{path.name}: {extra:.0f} mW")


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


def variant(spec):
    """A preset, or one with constants changed: "aoc:FAR_TAPS=12,GLOW_FAR=0.1".

    Returns its id and, for a variant, the text of a temporary effect file.
    """
    name, _, changes = spec.partition(":")
    path = SHADERS / "fx" / (name + ".glsl")
    if name in ("blank", "off") and not changes:
        return name, None
    if not path.is_file():
        raise ValueError(f"unknown preset '{name}'")
    if not changes:
        return name, None
    text = path.read_text()
    for change in changes.split(","):
        key, _, value = change.partition("=")
        pattern = rf"^(const \w+ {re.escape(key)} = )[^;]+;"
        if len(re.findall(pattern, text, re.M)) != 1 or not value:
            raise ValueError(f"{name}: no single constant {key} to set, or no value")
        text = re.sub(pattern, rf"\g<1>{value};", text, flags=re.M)
    first, rest = text.split("\n", 1)
    return spec, f"{first} [{changes}] (while measuring)\n{rest}"


def measure(args):
    """Switch presets in the running Ghostty and sample the GPU: utilization, or with
    --power (as root) GPU, CPU and the whole Mac's power and the GPU's clock,
    alternating presets over --rounds."""
    import json
    import os
    import pwd
    import statistics
    import time

    fx = Path(__file__).resolve().parents[3] / "bin" / "ghostty-fx"
    # powermetrics needs root; Ghostty, its config and System Events are the user's
    user = os.environ.get("SUDO_USER") if os.geteuid() == 0 else None
    if args.power and os.geteuid() != 0:
        raise SystemExit("--power reads powermetrics, which needs root: run it with sudo")
    as_user = ["sudo", "-H", "-u", user] if user else []
    home = Path(pwd.getpwnam(user).pw_dir) if user else Path.home()

    def utilization():
        out = subprocess.run(
            ["ioreg", "-r", "-d", "1", "-c", "IOAccelerator"], capture_output=True, text=True
        ).stdout
        return int(re.search(r'"Device Utilization %"=(\d+)', out).group(1))

    def system_load():
        """What the whole Mac draws, in mW, as its battery controller reports it."""
        out = subprocess.run(["ioreg", "-rn", "AppleSmartBattery"], capture_output=True, text=True).stdout
        found = re.search(r'"SystemLoad"=(\d+)', out)
        return float(found.group(1)) if found else None

    def power(seconds):
        """Medians over the seconds: GPU, CPU and whole-Mac power in mW, the GPU's
        active residency in % and clock in MHz."""
        # into a file, not a pipe: its output fills a pipe within seconds, and
        # powermetrics then waits for it to be read
        with tempfile.TemporaryFile("w+") as report:
            run = subprocess.Popen(
                ["powermetrics", "--samplers", "cpu_power,gpu_power", "-i", "1000", "-n", str(int(seconds))],
                stdout=report, stderr=subprocess.DEVNULL, text=True,
            )
            mac = []
            try:
                while run.poll() is None:
                    load = system_load()
                    if load is not None:
                        mac.append(load)
                    time.sleep(1.0)
            finally:
                if run.poll() is None:
                    run.kill()
            report.seek(0)
            out = report.read()

        def median(pattern):
            values = [float(v) for v in re.findall(pattern, out)]
            return statistics.median(values) if values else float("nan")

        return dict(
            gpu=median(r"GPU Power: (\d+) mW"), cpu=median(r"CPU Power: (\d+) mW"),
            mac=statistics.median(mac) if mac else float("nan"),
            active=median(r"GPU HW active residency:\s+([\d.]+)%"),
            clock=median(r"GPU HW active frequency: (\d+) MHz"),
        )

    def frontmost():
        script = 'tell application "System Events" to name of first process whose frontmost is true'
        return subprocess.run(as_user + ["osascript", "-e", script], capture_output=True, text=True).stdout.strip()

    # "all": the baseline, an effect that changes nothing, then every preset as the switcher orders them
    presets = [p for spec in args.presets for p in (["off", "blank"] + available() if spec == "all" else [spec])]
    specs = [variant(spec) for spec in presets]
    before = re.findall(
        r"^custom-shader = shaders/fx/([^/\n]+)\.glsl$",
        (home / ".config/ghostty/fx.conf").read_text(),
        re.M,
    )
    # Temporary effects, only while measuring: "blank" redraws like any effect
    # but changes nothing (the cost of the animation alone), and variants.
    temporary = {}
    for i, (spec, text) in enumerate(specs):
        if spec == "blank":
            temporary[spec] = (SHADERS / "fx" / "blank.glsl",
                               "// ghostty-fx: Blank (while measuring)\n"
                               "void mainImage(out vec4 o, in vec2 f) { o = texture(iChannel0, f / iResolution.xy); }\n")
        elif text is not None:
            temporary[spec] = (SHADERS / "fx" / f"zz-measure-{i}.glsl", text)
    what = "GPU power and clock" if args.power else "utilization"
    print(f"{args.settle:g} s to settle, then {args.seconds:g} s of {what} per preset, "
          f"{args.rounds} round(s); keep Ghostty in front", flush=True)
    results = {spec: [] for spec, _ in specs}
    # no screen saver or display sleep while measuring: that would replace what is measured
    subprocess.Popen(["caffeinate", "-d", "-i", "-w", str(os.getpid())])
    try:
        for path, text in temporary.values():
            path.write_text(text)
        try:
            for round_ in range(args.rounds):
                for spec, _ in specs:
                    effect = temporary[spec][0].stem if spec in temporary else spec
                    subprocess.run(as_user + [str(fx), effect], check=True, capture_output=True)
                    time.sleep(args.settle)
                    if args.power:
                        sample = power(args.seconds)
                        line = (f"GPU {sample['gpu']:5.0f} mW   CPU {sample['cpu']:5.0f} mW   "
                                f"Mac {sample['mac'] / 1000:5.1f} W   GPU clock {sample['clock']:4.0f} MHz")
                    else:
                        samples = []
                        end = time.monotonic() + args.seconds
                        while time.monotonic() < end:
                            samples.append(utilization())
                            time.sleep(0.5)
                        sample = dict(utilization=statistics.median(samples))
                        line = f"median {sample['utilization']:4.0f}%   mean {statistics.mean(samples):5.1f}%"
                    front = frontmost()
                    ok = front.lower() == "ghostty"
                    if ok:
                        results[spec].append(sample)
                    note = "" if ok else f"   (frontmost was {front}: its drawing may be in it, left out)"
                    print(f"{round_ + 1}  {spec:28} {line}{note}", flush=True)
        except KeyboardInterrupt:
            print("\nstopped: what was measured so far follows", flush=True)
        summary = {spec: {key: statistics.median(s[key] for s in samples) for key in samples[0]}
                   for spec, samples in results.items() if samples}
        if args.rounds > 1:
            print("median over the rounds:")
            for spec in results:
                m = summary.get(spec)
                if not m:
                    print(f"   {spec:28} no samples with Ghostty in front")
                elif args.power:
                    print(f"   {spec:28} GPU {m['gpu']:5.0f} mW   CPU {m['cpu']:5.0f} mW   "
                          f"Mac {m['mac'] / 1000:5.1f} W   GPU clock {m['clock']:4.0f} MHz")
                else:
                    print(f"   {spec:28} {m['utilization']:4.0f}%")
        if args.json:
            import datetime
            record = dict(date=datetime.date.today().isoformat(), machine=chip(), battery_wh=battery_wh(),
                          rounds=results, median=summary)
            args.json.write_text(json.dumps(record, indent=1) + "\n")
            if user:
                os.chown(args.json, pwd.getpwnam(user).pw_uid, pwd.getpwnam(user).pw_gid)
    finally:
        subprocess.run(as_user + [str(fx), before[-1] if before else "off"], capture_output=True)
        for path, _ in temporary.values():
            path.unlink(missing_ok=True)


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
    live = commands.add_parser("measure", help="GPU utilization or power in the running Ghostty")
    live.add_argument("presets", nargs="+", metavar="preset",
                      help="a preset, blank, off, all (off, blank and every preset), or a preset with constants set: aoc:GLOW=false")
    live.add_argument("--seconds", type=float, default=20.0)
    live.add_argument("--settle", type=float, default=5.0)
    live.add_argument("--power", action="store_true",
                      help="GPU power and clock from powermetrics (run with sudo), not utilization")
    live.add_argument("--rounds", type=int, default=1, help="alternate the presets this many times")
    live.add_argument("--json", type=Path, help="also write the samples and medians to this file")
    report = commands.add_parser("page", help="battery page with live previews, from measure --power --json")
    report.add_argument("json", type=Path, nargs="?", default=Path(__file__).parent / "power.json")
    report.add_argument("-o", "--output", type=Path, required=True)
    report.add_argument("--battery-wh", type=float, help="battery capacity; default: what the battery holds now")
    report.add_argument("--split", action="append", default=[], metavar="PRESET:NAME=VALUE",
                        help="show the part of a preset's cost that this measured variant does without")
    stamp = commands.add_parser("headers", help="write each preset's power into its header, from measure --power --json")
    stamp.add_argument("json", type=Path, nargs="?", default=Path(__file__).parent / "power.json")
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
               bench=lambda: bench(args), measure=lambda: measure(args), page=lambda: page(args), headers=lambda: headers(args))
    raise SystemExit(run[args.command]())
