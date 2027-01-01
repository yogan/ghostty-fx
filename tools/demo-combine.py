"""Build demo.glsl from its parts and sync their common text/cursor frame.

    python3 tools/demo-combine.py shaders/fx

The parts live in shaders/fx/demo/, outside the presets: Demo is the one
preset, its PART variant holds a single part. The tunnel owns the frame and
standalone mainImage. Other parts own their headers, scenes and marked-text
styles; each part file still compiles on its own. Keeps demo.glsl's font,
theme, accent and config lines, and its Power lines; shader.py headers owns those.
"""

import re
import sys
import textwrap
from pathlib import Path

# id, scene function, marked-text function, label
PARTS = [
    ("tunnel", "sceneTunnel", "markChrome", "the tiled tunnel"),
    ("plasma", "scenePlasma", "markPlasma", "the silk plasma"),
    ("glenz", "sceneGlenz", "markGlass", "the glenz prism"),
    ("rotozoom", "sceneRotozoom", "markRotozoom", "the enamel rotozoomer"),
    ("metaballs", "sceneMetaballs", "markMetaballs", "the liquid-metal bobs"),
]
SCENE_SECONDS = 25.0  # a part's showing unless its scene sets <ID>_SCENE (the tunnel's sections, the plasma's themes)
ART_LOOP = 600

SCENE = "// ---------- The scene ----------\n"
FRAME = "// ---------- The demo's frame ----------\n"
STYLE = "// ---------- This part's marked text ----------\n"
ENTRY = "// ---------- Standalone entry point ----------\n"
DRAW = "    vec3 fx = sceneTunnel((cell + 0.5) * chunk, res, T, chunk);"

# The wipes, a pool: each boundary deals one from it (see demoWipeAt).
TRANSITIONS = {
    "iris": """// Open a circular iris from the screen's middle.
        vec2 center = (p - 0.5 * res) / length(res);
        edge = length(center) - mix(-0.06, 0.56, progress);
        tint = vec3(0.42, 0.82, 0.96);""",
    "tiles": """// Checkerboard tiles flip in staggered rows. At the turn they
        // show their dark backs around a bright vertical hinge.
        vec2 tile = q * vec2(10.0, 7.0);
        vec2 id = floor(tile);
        float delay = 0.045 * id.x + 0.027 * id.y + 0.14 * mod(id.x + id.y, 2.0);
        float flip = progress * 1.5 - delay - 0.29;
        float tileWidth = min(1.08, 5.5 * abs(flip));
        float across = fract(tile.x) - 0.5;
        float x = abs(across) * 2.0;
        float visible = 1.0 - smoothstep(tileWidth - 0.025, tileWidth + 0.025, x);
        cover = 1.0 - visible;
        glow = (1.0 - smoothstep(0.012, 0.045, abs(x - tileWidth))) * (1.0 - visible) * 0.45;
        if (tileWidth < 1.0) {
            float sourceX = clamp(across / max(tileWidth, 0.015), -0.5, 0.5) + id.x + 0.5;
            picture.x += (sourceX - tile.x) * res.x / 10.0;
        }
        tint = vec3(1.0, 0.71, 0.43);
        return flip >= 0.0 ? next : part;""",
    "blinds": """// Vertical blinds roll open with a short stagger.
        float strip = q.x * 14.0;
        float delay = floor(strip) / 14.0 * 0.27;
        edge = (fract(strip) + delay - mix(-0.12, 1.39, progress)) / 14.0;
        width = 0.006;
        tint = vec3(0.52, 0.93, 0.73);""",
    "pixels": """// A rose pixel burst spreads out along a diamond front.
        vec2 block = floor(q * vec2(29.0, 16.0));
        vec2 tile = (block + 0.5) / vec2(29.0, 16.0);
        float dist = dot(abs(tile - vec2(0.57, 0.5)), vec2(0.57, 0.43));
        float scatter = fract(dot(block, vec2(0.239, 0.618))) * 0.075;
        edge = dist + scatter - mix(-0.09, 0.66, progress);
        width = 0.035;
        tint = vec3(1.0, 0.41, 0.64);""",
    "wave": """// A wave unrolls upward from the bottom.
        float wave = sin(TAU * (1.25 * q.x - progress)) * 0.09;
        edge = 1.0 - q.y + wave - mix(-0.15, 1.15, progress);
        tint = vec3(0.60, 0.63, 1.0);""",
    "raster": """// A copper bar sweeps down in steps, as on the Amiga.
        edge = q.y - mix(-0.075, 1.075, progress);
        width = 0.024;
        steps = 5.0;
        tint = vec3(1.0, 0.59, 0.31);""",
    "clock": """// Two clock hands sweep round from 12 and 6 o'clock.
        vec2 c = (p - 0.5 * res) / res.y;
        float turn = fract(atan(c.x, c.y) / TAU * 2.0);
        edge = (turn - mix(-0.04, 1.04, progress)) * max(length(c), 0.15) * 1.6;
        tint = vec3(1.0, 0.86, 0.52);""",
    "zipper": """// Horizontal strips slide across from alternate sides.
        float strip = floor(q.y * 12.0);
        float x = mod(strip, 2.0) < 1.0 ? q.x : 1.0 - q.x;
        edge = x - mix(-0.06, 1.06, progress);
        tint = vec3(0.78, 0.64, 1.0);""",
}


def between(text, start, end):
    first = text.index(start) + len(start)
    return text[first : text.index(end, first)]


def part_choices(functions):
    cases = "".join(
        f"    case {i}: return {call};\n" for i, call in enumerate(functions[:-1])
    )
    return cases + f"    default: return {functions[-1]};\n"


def combine(fx):
    paths = [fx / "demo" / f"{name}.glsl" for name, *_ in PARTS]
    texts = [path.read_text() for path in paths]
    first = texts[0]
    frame = between(first, FRAME, STYLE)
    entry = first.split(ENTRY, 1)[1]
    assert DRAW in entry, "standalone scene call changed"

    scenes, marks, updated = [], [], []
    seen = {}
    for (name, scene_fn, mark_fn, label), text in zip(PARTS, texts):
        scene = between(text, SCENE, FRAME)
        style = text.split(STYLE, 1)[1].split(ENTRY, 1)[0].rstrip() + "\n\n"
        assert scene_fn + "(" in scene and "vec3 markColor(" in style, (
            f"missing {name} scene or style"
        )
        symbols = re.findall(
            r"^(?:const\s+)?(?:float|int|vec[234]|mat[234]|bool|void)\s+(\w+)",
            scene,
            re.M,
        )
        symbols += re.findall(
            r",\s*(\w+)\s*=",
            "\n".join(line for line in scene.splitlines() if line.startswith("const ")),
        )
        for symbol in set(symbols):
            assert symbol not in seen, (
                f"{symbol} is in demo/{seen[symbol]}.glsl and demo/{name}.glsl"
            )
            seen[symbol] = name
        scenes.append(
            f"// ---------- Part: {label} (demo/{name}.glsl) ----------\n" + scene
        )
        marks.append(style.replace("vec3 markColor(", f"vec3 {mark_fn}("))
        updated.append(
            text.split(FRAME, 1)[0]
            + FRAME
            + frame
            + STYLE
            + style
            + ENTRY
            + entry.replace("sceneTunnel(", scene_fn + "(")
        )

    assert PARTS[0][0] == "tunnel", "the show starts with the tunnel, its long part"
    seconds = []
    for (name, *_), text in zip(PARTS, texts):
        own = re.search(rf"^const float {name.upper()}_SCENE = ([\d.]+);", between(text, SCENE, FRAME), re.M)
        seconds.append(float(own[1]) if own else SCENE_SECONDS)
    ends = [sum(seconds[: i + 1]) for i in range(len(seconds))]
    show = ends[-1]
    lengths = ", ".join(
        f"{p[3].removeprefix('the ')} {s:g}" for p, s in zip(PARTS, seconds) if s != SCENE_SECONDS
    )

    output = fx / "demo.glsl"
    previous = output.read_text() if output.exists() else ""
    power = "".join(re.findall(r"^// Power .*\n// .*\n", previous, re.M))
    look = "".join(re.findall(r"^// ghostty-fx-(?:font|theme|accent|config):.*\n", previous, re.M))
    labels = ", ".join(p[3] for p in PARTS[:-1]) + ", and " + PARTS[-1][3]
    about = textwrap.fill(
        f"A demo for ghostty-fx (own shader), generated by tools/demo-combine.py: {labels}, "
        f"seconds of each: {lengths}, the others {SCENE_SECONDS:g}. Each boundary deals a wipe from a shuffled pool; each pixel draws a single "
        "scene. Marked text takes that scene's style and text keeps its place over the softened background.",
        width=76,
        initial_indent="// ",
        subsequent_indent="// ",
    )
    header = f"""// ghostty-fx: Demo
{look}// ghostty-fx-cursor: cursor/bobs.glsl
{power}{about}

// ghostty-fx-variants: PART
// PART holds one part, its cursor too (cursor/bobs.glsl declares it as well).
const int PART = 0; // the part: all | {" | ".join(name for name, *_ in PARTS)}

const float LOOP = {ART_LOOP}.0; // each part's wrapped animation clock
const float SHOW = {show}; // seconds of a show: the last of PART_ENDS
const float TAU = 6.2831853;
const int PART_COUNT = {len(PARTS)};
// seconds into the show at which each part ends (a part with <ID>_SCENE
// shows that long, the others {SCENE_SECONDS:g} s)
const float PART_ENDS[PART_COUNT] = float[]({", ".join(f"{e:.1f}" for e in ends)});
const float WIPE_TIME = 1.65;

"""
    wipes = list(TRANSITIONS)
    transitions = f"""// Each pixel takes the old part or the new one; a thin tinted edge
// softens the seam without a second scene evaluation.
const int WIPE_COUNT = {len(wipes)}; // {", ".join(wipes)}
int demoWipe(int wipe, int part, int next, vec2 p, vec2 res, float progress, inout vec2 picture,
             out vec3 tint, out float cover, out float glow) {{
    vec2 q = p / res;
    float edge;
    float width = 0.021;
    float steps = 0.0; // a stepped edge, in that many bands
    switch (wipe) {{
"""
    for i, wipe in enumerate(wipes):
        case = f"case {i}" if i < len(wipes) - 1 else "default"
        body = TRANSITIONS[wipe] + ("\n        break;" if wipe != "tiles" else "")
        transitions += f"    {case}: {{\n        {body}\n    }}\n"
    transitions += """    }
    float band = 1.0 - smoothstep(0.0, width, abs(edge));
    if (steps > 0.0) band = floor(band * steps + 0.5) / steps;
    glow = 0.74 * band * band;
    cover = smoothstep(0.0, 0.94, band);
    return edge < 0.0 ? next : part;
}

float wipeHash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Deal d of the wipes: all of them in a shuffled order; slot in 0..WIPE_COUNT-1.
int wipeDealt(int d, int slot) {
    int order[WIPE_COUNT];
    for (int i = 0; i < WIPE_COUNT; i++) order[i] = i;
    for (int i = WIPE_COUNT - 1; i > 0; i--) {
        int j = min(int(wipeHash(vec2(float(d), float(i) + 0.5)) * float(i + 1)), i);
        int swap = order[i];
        order[i] = order[j];
        order[j] = swap;
    }
    return order[slot];
}

// The wipe at the show's boundary g (counted since iTime 0): the boundaries
// go through one shuffled deal after another, so every wipe comes as often
// and none twice in a row (where a deal would start with the last one's
// end, its first two swap).
int demoWipeAt(int g) {
    int d = g / WIPE_COUNT;
    int slot = g - d * WIPE_COUNT;
    if (d > 0 && slot < 2 && wipeDealt(d, 0) == wipeDealt(d - 1, WIPE_COUNT - 1)) slot = 1 - slot;
    return wipeDealt(d, slot);
}

"""
    scene_calls = part_choices([f"{fn}(cp, res, T, chunk)" for _, fn, _, _ in PARTS])
    mark_calls = part_choices([f"{mark}(p, T)" for _, _, mark, _ in PARTS])
    draw = """    vec2 picture = (cell + 0.5) * chunk;
    // the parts in turn, each until its end in PART_ENDS
    float since = mod(iTime, SHOW);
    int shown = 0;
    for (int i = 0; i < PART_COUNT - 1; i++) {
        if (since >= PART_ENDS[i]) shown = i + 1;
    }
    float start = shown > 0 ? PART_ENDS[shown - 1] : 0.0;
    float lasts = PART_ENDS[shown] - start;
    since -= start;
    if (PART > 0) shown = PART - 1;
    vec3 tint = vec3(0.0);
    float cover = 0.0, glow = 0.0;
    if (PART == 0 && since > lasts - WIPE_TIME) {
        int next = (shown + 1) % PART_COUNT;
        float progress = smoothstep(lasts - WIPE_TIME, lasts, since);
        int boundary = int(floor(iTime / SHOW)) * PART_COUNT + shown;
        shown = demoWipe(demoWipeAt(boundary), shown, next, fragCoord, res, progress, picture, tint, cover, glow);
    }
    vec3 fx = demoScene(shown, picture, res, T, chunk);
    fx = fx * (1.0 - cover) + tint * glow;"""
    dispatch = f"""vec3 demoScene(int shown, vec2 cp, vec2 res, float T, float chunk) {{
    switch (shown) {{
{scene_calls}    }}
}}

vec3 demoMark(int shown, vec2 p, float T) {{
    switch (shown) {{
{mark_calls}    }}
}}

"""
    entry = entry.replace(DRAW, draw).replace(
        "markColor(fragCoord, T)", "demoMark(shown, fragCoord, T)"
    )
    combined = (
        header
        + "".join(scenes)
        + FRAME
        + frame
        + "".join(marks)
        + transitions
        + dispatch
        + entry
    )
    for path, old, new in zip(paths, texts, updated):
        if old != new:
            path.write_text(new)
    if combined != previous:
        output.write_text(combined)
    print(f"demo.glsl: {len(combined.splitlines())} lines, {len(PARTS)} parts")


if __name__ == "__main__":
    combine(Path(sys.argv[1]))
