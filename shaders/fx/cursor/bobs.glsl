// ghostty-fx cursor: bobs and vector sprites (Demo)
// The cursor keeps up with the part of the demo on screen, its colors
// fading from one part's to the next's during the wipe between them:
// - the cursor itself (block, bar or underline) is painted in the part's
//   style, read from the screen, not the theme's color: stepped bands of the
//   tunnel's palette, flowing plasma, two-tone glass facets with a glint,
//   jade enamel in a gold rim, liquid metal; the themed parts' paint and
//   sprites follow their themes. The letter under a block keeps its color
//   and reads; a hollow block (no focus) is its outline in the same paint,
// - typing: a couple of the part's sprites pop out of the top of the letter
//   just typed: tiles flying toward the viewer (tunnel), soft blobs floating
//   up (plasma), glass shards, spinning diamond tiles (rotozoom), shaded
//   bobs (metaballs). On forward steps the letters before keep theirs
//   (Ghostty gives only the last keystroke, so they are inferred, CADENCE
//   apart, as in AoC's star wake and Matrix's streams); Enter, j/k and wrapping (one
//   row; along it at most FAR_CELLS, but for Enter and wraps) count as typing,
// - longer moves (word jumps and bigger): a snake of the part's sprites
//   flies from where the cursor was to where it lands, along a sine path
//   around the straight way, each a
//   little behind the one before, larger and brighter on the near side of
//   the sine, then goes; where it lands, a ring of them bursts outward
//   and fades.
// Sprites keep off the cursor's cell and fade behind other terminal letters.
// The last step stores a horizontally blurred ink mask in alpha. Demo
// finishes the blur vertically, then takes the opaque screen color from RGB.

const float CELL_HEIGHT = 1.05; // adjust-cell-height in the preset's header
// The show, as demo.glsl runs it.
const int PART = 0; // as demo.glsl: 1 to 5 holds that part (ghostty-fx variant sets both)
const float SHOW = 384.0; // as demo.glsl
const int PART_COUNT = 5; // as demo.glsl
const float PART_ENDS[PART_COUNT] = float[](94.0, 184.0, 244.0, 304.0, 384.0); // as demo.glsl
const int PLASMA_THEME_COUNT = 6; // as demo/plasma.glsl
const float PLASMA_THEME_BLEND = 3.0; // as demo/plasma.glsl
const int GLENZ_THEME_COUNT = 4; // as demo/glenz.glsl
const float GLENZ_THEME_BLEND = 3.0; // as demo/glenz.glsl
const int META_THEME_COUNT = 8; // as demo/metaballs.glsl
const float META_THEME_BLEND = 3.0; // as demo/metaballs.glsl
const float WIPE_TIME = 1.65; // as demo.glsl

const float TYPE_LIFE = 0.6; // seconds a typing sprite lives
const int TYPE_BOBS = 2; // sprites per letter typed
const int TYPE_LETTERS = 3; // letters back that still have sprites in flight
const float CADENCE = 0.15; // seconds assumed between keystrokes, for the letters before
const float BOB_SIZE = 0.15; // typing sprite radius, in font heights
const float POP_SPEED = 3.4; // font heights per second
const float GRAVITY = 12.0; // font heights per second squared (y grows downward), times the part's share
const float FAR_CELLS = 16.0; // a move one row up or down and further along it than this is a jump
const int BALLS = 14; // sprites in a jump's snake
const float FLIGHT = 0.4; // seconds for each from old to new position
const float BALL_LAG = 0.011; // seconds from one to the next
const float BALL_SIZE = 0.32; // radius, in font heights
const float BALL_FADE = 0.22; // seconds one takes to go once landed
const float WAVE = 1.6; // the sine's amplitude on long jumps, in font heights, times the part's share
const int BURST = 10; // sprites in the landing ring
const float BURST_LIFE = 0.5; // seconds
const float BURST_SPEED = 7.0; // font heights per second, slowing down
const float BURST_SIZE = 0.16; // radius, in font heights
const float SHADES = 4.0; // light steps on a bob
const float PAINT_SPEED = 0.25; // the cursor's paint cycles per second (times 600 a whole number)
const float LOOP = 600.0; // the wrapped clock
const float TAU = 6.2831853;
// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float CURSOR_HEIGHT_1X = 17.5 * FONT_EM.y;

// The part on screen, the next one, and how far the wipe between them is
// (0 outside it).
int showPart(out int next, out float wipe) {
    if (PART > 0) {
        next = PART - 1;
        wipe = 0.0;
        return PART - 1;
    }
    float since = mod(iTime, SHOW);
    int shown = 0;
    for (int i = 0; i < PART_COUNT - 1; i++) {
        if (since >= PART_ENDS[i]) shown = i + 1;
    }
    float start = shown > 0 ? PART_ENDS[shown - 1] : 0.0;
    float lasts = PART_ENDS[shown] - start;
    since -= start;
    next = (shown + 1) % PART_COUNT;
    wipe = smoothstep(lasts - WIPE_TIME, lasts, since);
    return shown;
}

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// ---------- Each part's colors ----------
// Four cyclic keys per part, in 16 steps as a demo's palette has them (the
// plasma's flow smoothly), bright enough for sprites over a dark scene.
const vec3 KEYS[20] = vec3[](
    // tunnel: violet, magenta, amber, blue
    vec3(0.62, 0.42, 1.0), vec3(1.0, 0.42, 0.78), vec3(1.0, 0.74, 0.32), vec3(0.40, 0.70, 1.0),
    // plasma: its theme's keys come from PLASMA_KEYS (silk's, as here)
    vec3(0.95, 0.36, 0.46), vec3(1.0, 0.66, 0.36), vec3(0.34, 0.86, 0.88), vec3(0.42, 0.50, 1.0),
    // glenz: its theme's keys come from GLENZ_KEYS (rose's, as here)
    vec3(0.70, 0.50, 1.0), vec3(1.0, 0.62, 0.86), vec3(0.84, 0.80, 1.0), vec3(0.62, 0.86, 1.0),
    // rotozoom: jade, sea blue, gold, leaf
    vec3(0.46, 0.92, 0.64), vec3(0.40, 0.70, 1.0), vec3(1.0, 0.86, 0.46), vec3(0.66, 1.0, 0.52),
    // metaballs: its theme's keys come from META_KEYS (chrome's, as here)
    vec3(0.29, 0.87, 1.0), vec3(1.0, 0.51, 0.24), vec3(1.0, 0.88, 0.45), vec3(0.86, 0.94, 1.0)
);
// The plasma's keys in each of its themes (silk's are its KEYS above), as
// demo/plasma.glsl passes through them.
const vec3 PLASMA_KEYS[24] = vec3[](
    // silk: garnet, orange, teal, deep blue
    vec3(0.95, 0.36, 0.46), vec3(1.0, 0.66, 0.36), vec3(0.34, 0.86, 0.88), vec3(0.42, 0.50, 1.0),
    // aurora: emerald, violet, mint, cyan
    vec3(0.36, 0.92, 0.62), vec3(0.70, 0.48, 1.0), vec3(0.62, 1.0, 0.82), vec3(0.40, 0.86, 0.94),
    // magma: orange, magenta, gold, pink
    vec3(1.0, 0.56, 0.24), vec3(0.94, 0.34, 0.70), vec3(1.0, 0.80, 0.36), vec3(1.0, 0.48, 0.56),
    // arctic: blue, cyan, silver, periwinkle
    vec3(0.40, 0.62, 1.0), vec3(0.50, 0.90, 1.0), vec3(0.84, 0.88, 1.0), vec3(0.62, 0.66, 1.0),
    // acid: lime, teal, chartreuse, green
    vec3(0.70, 1.0, 0.30), vec3(0.30, 0.90, 0.80), vec3(0.90, 1.0, 0.45), vec3(0.46, 1.0, 0.56),
    // royal: gold, blue, champagne, bronze
    vec3(1.0, 0.82, 0.44), vec3(0.44, 0.56, 1.0), vec3(1.0, 0.92, 0.70), vec3(0.92, 0.62, 0.32)
);

// The glenz's keys in each of its themes (rose's are its KEYS above), as
// demo/glenz.glsl passes through them.
const vec3 GLENZ_KEYS[16] = vec3[](
    // rose: violet, rose, lilac, ice
    vec3(0.70, 0.50, 1.0), vec3(1.0, 0.62, 0.86), vec3(0.84, 0.80, 1.0), vec3(0.62, 0.86, 1.0),
    // sapphire: blue, aqua, ice, sky
    vec3(0.44, 0.64, 1.0), vec3(0.46, 0.96, 0.94), vec3(0.84, 0.92, 1.0), vec3(0.60, 0.80, 1.0),
    // emerald: green, lime, pale gold, teal
    vec3(0.40, 0.96, 0.62), vec3(0.78, 1.0, 0.46), vec3(0.96, 0.94, 0.66), vec3(0.46, 0.90, 0.86),
    // fire: orange, coral, gold, peach
    vec3(1.0, 0.60, 0.30), vec3(1.0, 0.48, 0.58), vec3(1.0, 0.86, 0.50), vec3(1.0, 0.74, 0.60)
);

// The bobs' keys in each of their themes (chrome's are their KEYS above):
// the metals' foils, as demo/metaballs.glsl passes through them, filled up
// with pale sheens where a theme has fewer than four.
const vec3 META_KEYS[32] = vec3[](
    // chrome: cyan, orange, gold, silver
    vec3(0.29, 0.87, 1.0), vec3(1.0, 0.51, 0.24), vec3(1.0, 0.88, 0.45), vec3(0.86, 0.94, 1.0),
    // acid: lime, violet, pale lime, pale violet
    vec3(0.62, 1.0, 0.40), vec3(0.82, 0.56, 1.0), vec3(0.90, 1.0, 0.80), vec3(0.94, 0.86, 1.0),
    // magma: pink, amber, periwinkle, pale rose
    vec3(1.0, 0.44, 0.84), vec3(1.0, 0.78, 0.30), vec3(0.58, 0.52, 1.0), vec3(1.0, 0.84, 0.92),
    // prism: ruby, emerald, sapphire, amber
    vec3(1.0, 0.48, 0.56), vec3(0.46, 1.0, 0.62), vec3(0.48, 0.62, 1.0), vec3(1.0, 0.84, 0.36),
    // ice: blue, white, pale blue, silver
    vec3(0.46, 0.62, 1.0), vec3(0.95, 0.97, 1.0), vec3(0.70, 0.80, 1.0), vec3(0.82, 0.86, 0.94),
    // lagoon: turquoise, coral, periwinkle, pale aqua
    vec3(0.36, 1.0, 0.88), vec3(1.0, 0.62, 0.46), vec3(0.56, 0.52, 1.0), vec3(0.80, 1.0, 0.96),
    // obsidian: steel, gold, pale steel, pale gold
    vec3(0.70, 0.76, 0.90), vec3(1.0, 0.86, 0.40), vec3(0.88, 0.92, 1.0), vec3(1.0, 0.94, 0.72),
    // candy: pink, mint, lemon, cream
    vec3(1.0, 0.60, 0.82), vec3(0.52, 1.0, 0.80), vec3(1.0, 0.96, 0.50), vec3(1.0, 0.96, 0.88)
);

// A themed part's theme on screen, the next and the blend, as in
// demo/plasma.glsl (part 1), demo/glenz.glsl (part 2) and
// demo/metaballs.glsl (part 4).
void partTheme(int part, out int a, out int b, out float f) {
    int count = part == 1 ? PLASMA_THEME_COUNT : part == 2 ? GLENZ_THEME_COUNT : META_THEME_COUNT;
    float blend = part == 1 ? PLASMA_THEME_BLEND : part == 2 ? GLENZ_THEME_BLEND : META_THEME_BLEND;
    float span = PART_ENDS[part] - PART_ENDS[part - 1];
    float seq = PART == 0 ? mod(iTime, SHOW) - PART_ENDS[part - 1] : mod(iTime, span);
    float share = span / float(count);
    float at = clamp(seq, 0.0, span - 0.001) / share;
    a = int(at);
    b = (a + 1) % count;
    f = smoothstep(1.0 - blend / share, 1.0, fract(at));
    if (PART == 0 && b == 0) f = 0.0;
}

vec3 themeKey(int part, int theme, int i) {
    return part == 1 ? PLASMA_KEYS[theme * 4 + i] : part == 2 ? GLENZ_KEYS[theme * 4 + i] : META_KEYS[theme * 4 + i];
}

vec3 partHue(int part, float h) {
    float f = fract(h) * 4.0;
    if (part != 1) f = floor(f * 4.0) / 4.0;
    int i = int(floor(f));
    int j = (i + 1) % 4;
    if (part == 1 || part == 2 || part == 4) {
        int a, b;
        float t;
        partTheme(part, a, b, t);
        vec3 from = mix(themeKey(part, a, i), themeKey(part, a, j), fract(f));
        return mix(from, mix(themeKey(part, b, i), themeKey(part, b, j), fract(f)), t);
    }
    return mix(KEYS[part * 4 + i], KEYS[part * 4 + j], fract(f));
}

// The cursor's paint at q (0..1 across its rectangle, y down), s running
// down it (along an underline). Every part's darkest stays bright enough for
// the dark letter under a block to read.
vec3 partFill(int part, vec2 q, float s, float time) {
    float run = s * 0.9 - time * PAINT_SPEED;
    switch (part) {
    case 0: {
        // the tunnel's palette in stepped bands running down, lifted toward
        // white, with a dark seam a step in from the edge as on its tiles
        vec3 c = mix(partHue(0, run * 0.5), vec3(1.0), 0.28);
        vec2 e = min(q, 1.0 - q);
        return c * (min(e.x, e.y) < 0.09 ? 0.78 : 1.0);
    }
    case 1: {
        // plasma: two waves through it, flowing
        float w = 0.5 + 0.25 * sin(TAU * (q.y * 0.8 - time * 0.21)) + 0.25 * sin(TAU * (q.x * 0.6 + q.y * 0.4 + time * 0.13));
        return mix(partHue(1, w * 0.75 + time * 0.03), vec3(1.0), 0.22);
    }
    case 2: {
        // glass: two facets split on the diagonal in the theme's first two
        // keys, pale, a glint crossing now and then
        int a, b;
        float t;
        partTheme(2, a, b, t);
        float d = q.x - q.y;
        vec3 c = d > 0.0 ? mix(mix(GLENZ_KEYS[a * 4], GLENZ_KEYS[b * 4], t), vec3(1.0), 0.55)
                         : mix(mix(GLENZ_KEYS[a * 4 + 1], GLENZ_KEYS[b * 4 + 1], t), vec3(1.0), 0.2);
        float glint = 1.0 - smoothstep(0.03, 0.10, abs(d - (fract(time / 3.0) * 4.0 - 1.5)));
        return mix(c, vec3(1.0), 0.8 * glint);
    }
    case 3: {
        // enamel: jade in a gold rim, a sheen sliding through
        vec2 e = min(q, 1.0 - q);
        float rim = 1.0 - smoothstep(0.12, 0.16, min(e.x, e.y));
        vec3 jade = mix(vec3(0.62, 0.96, 0.74), vec3(0.80, 1.0, 0.86), step(0.5, fract(run)));
        return mix(jade, vec3(1.0, 0.86, 0.48), rim);
    }
    default: {
        // liquid metal in the theme's three foils: a white horizon line,
        // the first above, the second below it turning to the third, in a
        // few shading steps
        int a, b;
        float t;
        partTheme(4, a, b, t);
        vec3 k0 = mix(themeKey(4, a, 0), themeKey(4, b, 0), t);
        vec3 k1 = mix(themeKey(4, a, 1), themeKey(4, b, 1), t);
        vec3 k2 = mix(themeKey(4, a, 2), themeKey(4, b, 2), t);
        float h = floor(s * 8.0) / 7.0;
        vec3 c = h < 0.45 ? mix(vec3(1.0, 0.96, 0.92), k0, h / 0.45)
                          : mix(mix(k1, vec3(1.0), 0.3), k2, (h - 0.45) / 0.55);
        return mix(c, vec3(1.0), 0.6 * (1.0 - smoothstep(0.0, 0.08, abs(s - 0.47 - 0.04 * sin(TAU * time * 0.25)))));
    }
    }
}

// The cursor in its part's paint: its pixels take the paint (an underline's
// along it). Its color is read from the screen at the rectangle's corner
// (the uniform does not reliably match what is drawn, and a hollow block's
// outline is only there); edges blended toward the letter under a block
// keep their share.
void paintCursor(inout vec4 color, vec2 fragCoord, float time, int part, int next, float wipe) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return;
    vec3 bg = iBackgroundColor;
    // the very corner pixel, unfiltered: a hollow block's outline is a
    // pixel or two wide, and a blend with the inside would miss it
    vec4 corner = texelFetch(iChannel0, ivec2(floor(vec2(c.x, c.y - c.w) + 0.5)), 0);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return;
    bool under = c.z > c.w;
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    bool block = !under && c.z > 0.3 * fh;
    // what the rest of the pixel is: the letter under a block, the
    // background around a bar or an underline and inside a hollow block
    vec3 from = block && iFocus != 0 ? iCursorText : bg;
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (distance(shown, from + line * k) > 0.08 || k < 0.05) return;
    vec2 q = (fragCoord - vec2(c.x, c.y - c.w)) / c.zw;
    float s = under ? q.x : q.y;
    vec3 paint = partFill(part, q, s, time);
    if (wipe > 0.0) paint = mix(paint, partFill(next, q, s, time), wipe);
    color = vec4(mix(from, paint, k), 1.0);
}

// ---------- Each part's sprite ----------
// rgb its color, a its coverage, at q for a sprite at center of radius r;
// bright for the near side of a snake, spin for the shards and diamonds.
const vec3 LIGHT = vec3(-0.492, -0.640, 0.590);

// A shaded ball, lit from the top left (y grows downward), the light in
// SHADES steps and a hard highlight, as a bob drawn in a few palette entries.
vec4 ball(vec2 q, vec2 center, float r, vec3 base, float bright) {
    vec2 d = (q - center) / r;
    float l2 = dot(d, d);
    float cov = clamp((1.0 - sqrt(l2)) * r + 0.5, 0.0, 1.0) * min(1.0, r * r);
    if (cov <= 0.0) return vec4(0.0);
    vec3 n = vec3(d, sqrt(max(0.0, 1.0 - l2)));
    float lit = max(dot(n, LIGHT), 0.0);
    float diffuse = mix(lit, floor(lit * SHADES + 0.5) / SHADES, 0.62);
    float spot = smoothstep(0.88, 0.98, lit);
    return vec4(min(base * (0.15 + 0.85 * diffuse) * bright + vec3(0.85 * spot), 1.0), cov);
}

vec4 sprite(int part, vec2 q, vec2 center, float r, vec3 base, float bright, float spin) {
    if (r <= 0.01) return vec4(0.0);
    vec2 d = q - center;
    switch (part) {
    case 0: {
        // a tile: flat paint, a light bevel at the top left, a dark seam
        float box = sdBox(d, vec2(0.0), vec2(0.82 * r));
        float cov = clamp(0.5 - box, 0.0, 1.0) * min(1.0, r * r);
        float edge = -box / (0.82 * r);
        vec3 c = base * bright * (edge < 0.16 ? 0.55 : 1.0);
        c = mix(c, vec3(1.0), (d.x + d.y < -0.9 * r && edge < 0.30 && edge >= 0.16) ? 0.45 : 0.0);
        return vec4(c, cov);
    }
    case 1: {
        // a soft blob of light, no edge
        float l2 = dot(d, d) / (r * r);
        float a = exp(-1.8 * l2) * min(1.0, r * r * 0.5);
        return vec4(mix(base, vec3(1.0), 0.45 * exp(-6.0 * l2)) * bright, a * 0.95);
    }
    case 2: {
        // a glass shard: a triangle, spinning, its two halves lit apart
        float cs = cos(spin), sn = sin(spin);
        vec2 p = mat2(cs, sn, -sn, cs) * d / r;
        const float k = 1.7320508;
        float tri = max(abs(p.x) * k * 0.5 + p.y * 0.5, -p.y) - 0.5;
        float cov = clamp(-tri * r + 0.5, 0.0, 1.0) * min(1.0, r * r);
        vec3 c = p.x > 0.0 ? base : mix(base, vec3(1.0), 0.5);
        return vec4(c * bright, cov * 0.92);
    }
    case 3: {
        // a diamond tile: a square turned with the zoomer, jade in gold
        float cs = cos(spin), sn = sin(spin);
        vec2 p = abs(mat2(cs, sn, -sn, cs) * d);
        float box = max(p.x, p.y) - 0.72 * r;
        float cov = clamp(0.5 - box, 0.0, 1.0) * min(1.0, r * r);
        vec3 c = box > -0.2 * r ? vec3(1.0, 0.86, 0.46) : base;
        return vec4(c * bright, cov);
    }
    default:
        return ball(q, center, r, base, bright);
    }
}

// How each part moves its sprites: the share of gravity (negative floats
// up), of the jump's sine, how flat the landing ring is, and whether they
// grow as they go (toward the viewer) rather than shrink.
const vec4 MOTION[5] = vec4[](
    vec4(0.0, 0.5, 0.6, 1.0), // tunnel: no fall, a slight curve, tiles grow and fade
    vec4(-0.25, 1.0, 0.6, 0.0), // plasma: floats up, wide wave
    vec4(1.0, 0.8, 0.6, 0.0), // glenz
    vec4(0.6, 0.7, 0.6, 0.0), // rotozoom
    vec4(1.0, 1.0, 0.6, 0.0) // metaballs
);

// The size and fade of a sprite at age k (0..1 of its life): shrinking away,
// or growing while it fades (the tunnel's, coming toward the viewer).
vec2 lifeSize(bool grows, float k) {
    float late = smoothstep(0.55, 1.0, k);
    return grows ? vec2(1.0 + 0.8 * k, 1.0 - late) : vec2(1.0 - late, 1.0);
}

void over(inout vec4 color, vec4 s, float freeSpace) {
    color = mix(color, vec4(s.rgb, 1.0), s.a * freeSpace);
}

void drawBobs(out vec4 fragColor, vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    float time = mod(iTime, LOOP);
    int next;
    float wipe;
    int part = showPart(next, wipe);
    paintCursor(fragColor, fragCoord, time, part, next, wipe);
    // the sprites change with the part halfway through the wipe
    if (wipe > 0.5) part = next;

    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    float life = max(TYPE_LIFE + float(TYPE_LETTERS - 1) * CADENCE,
                     max(FLIGHT + float(BALLS - 1) * BALL_LAG + BALL_FADE, FLIGHT + BURST_LIFE));
    if (t < 0.0 || t > life) return;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(p.z, p.w) <= 0.0) return;

    // the font's height by the rectangle's shape (wider than tall is an
    // underline, a cell wide), and a cell's width (a bar's is a guess)
    float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float cw = c.z < 0.3 * fh ? fh * FONT_EM.x / FONT_EM.y : c.z;
    float pfh = p.z > p.w ? p.z * FONT_EM.y / FONT_EM.x : p.w;
    float pcw = p.z < 0.3 * pfh ? pfh * FONT_EM.x / FONT_EM.y : p.z;
    vec2 cc = vec2(c.x + 0.5 * cw, c.y - 0.5 * fh);
    vec2 pc = vec2(p.x + 0.5 * pcw, p.y - 0.5 * pfh);
    vec2 move = cc - pc;
    float dist = length(move);
    if (dist < 0.5) return;
    // the cursor's cell stays as the terminal drew it
    if (sdBox(fragCoord, cc, vec2(0.5 * cw, 0.5 * fh)) < 0.0) return;

    // The sprite still shows through the glyph's antialiased fringe, but
    // never paints across solid strokes (including dim comments).
    vec3 bg = iBackgroundColor;
    vec3 diff = fragColor.rgb - bg * fragColor.a;
    if (dot(bg, vec3(0.229, 0.692, 0.079)) >= 0.5) diff = -diff;
    float ink = max(diff.r, max(diff.g, diff.b));
    float freeSpace = 1.0 - smoothstep(0.035, 0.22, ink);
    if (freeSpace <= 0.0) return;

    vec4 motion = MOTION[part];
    bool grows = motion.w > 0.5;
    float row = floor(fh * CELL_HEIGHT + 0.5);
    bool sameRow = abs(move.y) < 0.5 * fh;
    // a row up or down: j/k, or Enter and wrapping (down, back toward the
    // line's start); further along it than FAR_CELLS otherwise is a jump, as
    // between nvim's split windows
    bool oneRow = abs(abs(move.y) - row) < 0.5 * fh
        && (abs(move.x) <= FAR_CELLS * cw || (move.y > 0.0 && move.x < 0.0));
    bool typing = (sameRow && abs(move.x) < 1.5 * cw) || oneRow;
    float seed = mod(iTimeCursorChange, LOOP);

    if (typing) {
        // sprites pop from the top of the letter just typed (where the
        // cursor was), and on forward steps from the letters before it
        bool forward = sameRow && abs(move.x - cw) < 0.5 * cw;
        float gravity = GRAVITY * motion.x * fh;
        for (int k = 0; k < TYPE_LETTERS; k++) {
            if (k > 0 && !forward) break;
            float age = t + float(k) * CADENCE;
            if (age >= TYPE_LIFE) continue;
            vec2 launch = vec2(pc.x - float(k) * cw, pc.y - 0.5 * pfh);
            // seeded by the letter's cell on the screen, so the sprites still
            // in flight keep their way from one keystroke to the next
            vec2 cell = floor(launch / vec2(cw, row) + 0.5);
            float speed = POP_SPEED * fh * (motion.x < 0.0 ? 0.45 : 1.0);
            float reach = 1.2 * speed * age + 0.5 * abs(gravity) * age * age + 2.0 * BOB_SIZE * fh + 2.0;
            if (distance(fragCoord, launch) > reach) continue;
            for (int b = 0; b < TYPE_BOBS; b++) {
                vec2 h = cell + vec2(float(b) * 17.3, 3.1);
                float a = mix(-0.8, 0.8, (float(b) + hash(h)) / float(TYPE_BOBS));
                vec2 v = vec2(sin(a), -cos(a)) * speed * mix(0.7, 1.1, hash(h + 1.7));
                vec2 pos = launch + v * age + vec2(0.0, 0.5 * gravity * age * age);
                vec2 sz = lifeSize(grows, age / TYPE_LIFE);
                float r = BOB_SIZE * fh * mix(0.8, 1.15, hash(h + 4.2)) * sz.x;
                vec4 s = sprite(part, fragCoord, pos, r, partHue(part, hash(h + 9.9) + time * 0.2), 1.0,
                                hash(h + 2.3) * TAU + age * 9.0);
                over(fragColor, vec4(s.rgb, s.a * sz.y), freeSpace);
            }
        }
        return;
    }

    // the snake: along a sine around the straight way, each sprite on the
    // same curve, a little later than the one before
    vec2 dir = move / dist;
    vec2 side = vec2(-dir.y, dir.x);
    float amp = WAVE * motion.y * fh * clamp(dist / (8.0 * fh), 0.25, 1.0);
    float waves = clamp(floor(dist / (12.0 * fh)) + 1.0, 1.0, 3.0);
    float phase = hash(vec2(seed, 5.5)) < 0.5 ? 0.0 : 3.14159;
    vec2 toPath = fragCoord - pc;
    float fromPath = length(toPath - move * clamp(dot(toPath, move) / dot(move, move), 0.0, 1.0));
    if (fromPath < amp + 2.0 * BALL_SIZE * fh + 2.0) {
        vec4 best = vec4(0.0);
        float bestZ = -2.0;
        bool glows = part == 1; // the plasma's blobs
        for (int i = 0; i < BALLS; i++) {
            float ti = t - float(i) * BALL_LAG;
            if (ti <= 0.0) continue;
            float k = clamp(ti / FLIGHT, 0.0, 1.0);
            float u = 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k); // eases into the landing
            float w = u * waves * TAU + phase;
            // the sine dies out at both ends, so the snake starts and lands on the cursor
            vec2 pos = pc + move * u + side * amp * sin(w) * sin(u * 3.14159);
            float z = motion.y > 0.0 ? cos(w) : 0.5; // its depth: near ones are larger and brighter
            float gone = smoothstep(FLIGHT, FLIGHT + BALL_FADE, ti);
            float r = BALL_SIZE * fh * (0.8 + 0.25 * z) * (grows ? 1.0 + 0.6 * gone : 1.0 - gone);
            vec4 s = sprite(part, fragCoord, pos, r, partHue(part, float(i) / float(BALLS) + time * 0.3),
                            0.8 + 0.2 * z, w + float(i) * 0.4);
            if (grows) s.a *= 1.0 - gone;
            if (glows) {
                // light has no front or back: the glows add up (best holds
                // them premultiplied until the end)
                best += vec4(s.rgb * s.a, s.a) * (1.0 - best.a);
                continue;
            }
            // the nearest in front, as a vector-ball routine sorts them
            if (s.a > 0.0 && z > bestZ) {
                best = s;
                bestZ = z;
            }
        }
        if (glows) best.rgb /= max(best.a, 1e-4);
        over(fragColor, best, freeSpace);
    }

    // the landing: a ring bursting outward, slowing, going
    float tb = t - FLIGHT * 0.8;
    float ringR = BURST_SPEED * fh * tb * (1.0 - 0.45 * tb / BURST_LIFE);
    if (tb > 0.0 && tb < BURST_LIFE && distance(fragCoord, cc) < 1.12 * ringR + 2.0 * BURST_SIZE * fh + 1.0) {
        vec2 sz = lifeSize(grows, tb / BURST_LIFE);
        for (int j = 0; j < BURST; j++) {
            float a = TAU * (float(j) + 0.5 * hash(vec2(float(j), seed))) / float(BURST) + seed;
            // a wave runs around the ring, as through a sine scroller
            float rr = ringR * (1.0 + 0.12 * sin(float(j) * 2.4 + tb * 18.0));
            // flatter than round, as rows are wider than tall
            vec2 pos = cc + vec2(cos(a), motion.z * sin(a)) * rr;
            float r = BURST_SIZE * fh * sz.x;
            vec4 s = sprite(part, fragCoord, pos, r, partHue(part, float(j) / float(BURST) + time * 0.3), 1.0, a + tb * 8.0);
            over(fragColor, vec4(s.rgb, s.a * sz.y), freeSpace);
        }
    }
}

// A horizontal kernel bridges letters, in steps finer than a thin stroke (a
// git sign), which would show as stripes beside it. Sample the
// terminal itself: moving sprites shouldn't drag dark plates across the scene.
float lineInk(vec2 p, float scale) {
    vec3 bg = iBackgroundColor;
    float polarity = dot(bg, vec3(0.229, 0.692, 0.079)) < 0.5 ? 1.0 : -1.0;
    vec2 uv = p / iResolution.xy;
    vec2 dx = vec2(1.4 * scale / iResolution.x, 0.0);
    float ink = 0.0;
    for (int i = -6; i <= 6; i++) {
        vec4 sampleColor = texture(iChannel0, uv + float(i) * dx);
        vec3 d = polarity * (sampleColor.rgb - bg * sampleColor.a);
        float k = clamp((max(d.r, max(d.g, d.b)) - 0.025) * 2.15, 0.0, 0.74);
        ink += k * (1.0 - abs(float(i)) / 7.0);
    }
    return ink / 7.0;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 color;
    drawBobs(color, fragCoord);
    vec4 c = iCurrentCursor;
    float h = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float scale = h < 8.0 || h > 300.0 ? 2.0 : max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
    fragColor = vec4(color.rgb + iBackgroundColor * (1.0 - color.a), lineInk(fragCoord, scale));
}
