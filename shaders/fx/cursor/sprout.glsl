// ghostty-fx cursor: sprouts, tendrils and blossoms (Night Garden)
// The cursor is a petal-pink lantern behind the glass: in CURSOR instead of
// the theme's color, a little see-through, with a soft glow of it around.
// - typing: a firefly wakes at the letter just typed, flashes up at its foot
//   and drifts off upward, blinking, fading within a second and a half (on
//   forward steps the letter before keeps its own a moment longer, CADENCE
//   apart, as in Rain: Ghostty gives only the last keystroke; each one rises
//   its own way, seeded by its cell),
// - word jumps along the line (up to WORD_JUMP cells): nothing, they come
//   too often,
// - Enter, Home, a line up or down: a small blossom opens around the new cell,
// - jumps of two rows and more: a tendril grows from where the cursor was to
//   where it lands, along a lazy curve, unfurling leaves as its tip passes,
//   and a blossom opens around the new cell as it arrives; then the tendril
//   withdraws into the landing and the petals drift off and fall.
// All of it behind text (never on a letter's pixels) and never on the cursor
// cell. Runs before Night Garden, which keeps a dark seam around it as
// around text. Away from the cursor, returns after the one read while it
// rests.

// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float WAKE_LIFE = 1.5; // seconds a typing firefly glows
const float WAKE_RISE = 1.4; // how far it rises, in font heights
const float WORD_JUMP = 8.0; // same-row moves up to this many cells are word jumps
const float CADENCE = 0.15; // seconds assumed between keystrokes, for the letters before
const float TENDRIL_GROW = 0.55; // seconds for the tendril's tip to arrive
const float TENDRIL_LIFE = 1.8; // seconds until it is gone
const int TENDRIL_SEGMENTS = 20; // straight pieces it is drawn of
const int TENDRIL_LEAVES = 8;
const float TENDRIL_BEND = 3.0; // most it curves aside, in font heights
const float BLOOM_LIFE = 1.4; // seconds the landing blossom lasts
const float BLOOM_RADIUS = 0.8; // petals' distance from the cell's center, in font heights
const float STRENGTH = 0.9; // how solid it all is

const vec3 STEM = vec3(0.24, 0.42, 0.22);
const vec3 LEAF = vec3(0.42, 0.70, 0.36);
const vec3 LEAF_DARK = vec3(0.24, 0.48, 0.24);
const vec3 PETAL = vec3(0.96, 0.76, 0.90); // the cursor's pink, #f5c2e7
const vec3 PETAL_DEEP = vec3(0.86, 0.50, 0.72);
const vec3 FIREFLY = vec3(0.80, 1.0, 0.45); // as Night Garden's
const vec3 FIREFLY_CORE = vec3(1.0, 1.0, 0.8);

// The cursor's own color, in place of the theme's: blossom pink, a lantern
// among the flowers, a little see-through, and its glow around it.
const vec3 CURSOR = vec3(0.96, 0.76, 0.90); // #f5c2e7
const float CURSOR_ALPHA = 0.72; // how opaque it is: the glass shows through the rest
const float GLASS_ALPHA = 0.85; // the glass under it: Ghostty's background-opacity
const float GLOW = 0.2; // its glow at its edge
const float GLOW_RADIUS = 0.3; // its falloff, in font heights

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

float segment(vec2 p, vec2 a, vec2 b, out float along) {
    vec2 pa = p - a, ba = b - a;
    along = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
    return length(pa - ba * along);
}

// A leaf from its base at 0 along dir, `len` long: coverage at d, edge
// softness aa. Widest a third of the way out, pointed at the tip.
float leaf(vec2 d, vec2 dir, float len, float aa) {
    float t = dot(d, dir) / max(len, 1e-3);
    if (len < 0.5 || t <= 0.0 || t >= 1.0) return 0.0;
    float hw = len * 0.86 * pow(t, 0.6) * (1.0 - t);
    return 1.0 - smoothstep(hw - aa, hw + aa, abs(dot(d, vec2(dir.y, -dir.x))));
}

// A petal: an ellipse from its base at 0 along dir, `len` long. Coverage.
float petal(vec2 d, vec2 dir, float len, float aa) {
    if (len < 0.5) return 0.0;
    vec2 q = vec2(dot(d, dir) - 0.5 * len, dot(d, vec2(dir.y, -dir.x)));
    float r = length(q / vec2(0.5 * len, 0.3 * len));
    return 1.0 - smoothstep(1.0 - aa / len * 2.0, 1.0 + aa / len * 2.0, r);
}

// Premultiplied "over": paint color c with coverage a on top of pm.
vec4 over(vec4 pm, vec3 c, float a) {
    return pm * (1.0 - a) + vec4(c * a, a);
}

// A firefly woken by a keystroke at `at` (the foot of the letter's cell,
// y down), `age` seconds ago: it flashes up there, then rises and drifts to
// one side, wavering, blinking as it goes, and fades. `cell` numbers the
// screen cell: neighbours drift to opposite sides. Light, added.
vec3 wakeFirefly(vec2 p, vec2 at, float age, float height, float cell) {
    float seed = hash(vec2(cell, 3.7));
    if (age < 0.0 || age > WAKE_LIFE) return vec3(0.0);
    vec2 d = p - at;
    if (abs(d.x) > height * 1.4 || d.y > height * 0.5 || d.y < -height * (WAKE_RISE + 0.6)) return vec3(0.0);
    float u = age / WAKE_LIFE;
    float side = cell - 2.0 * floor(cell * 0.5) < 0.5 ? -1.0 : 1.0; // neighbours part ways
    float rise = 1.0 - (1.0 - u) * (1.0 - u) * (1.0 - u); // quick off the ground, then floating
    vec2 pos = vec2(side * height * mix(0.25, 0.6, fract(seed * 7.3)) * rise
                    + sin(age * mix(6.0, 9.0, fract(seed * 13.1)) + seed * 6.28) * 0.1 * height * rise,
                    -height * WAKE_RISE * mix(0.75, 1.0, fract(seed * 3.7)) * rise);
    float dist = length(d - pos);
    // lit at once, blinking as it flies (bright, dim, bright), then fading
    float blink = 0.7 + 0.3 * cos(age * 9.0);
    float b = smoothstep(0.0, 0.05, age) * blink * (1.0 - smoothstep(0.4, 1.0, u));
    vec3 light = mix(FIREFLY, FIREFLY_CORE, exp(-dist / (0.04 * height)))
               * b * (1.1 * exp(-dist / (0.065 * height)) + 0.45 * exp(-dist / (0.25 * height)));
    // where it woke, a little flash at the letter's foot, gone in a moment
    float flash = exp(-age / 0.1) * exp(-length(d) / (0.2 * height));
    return light + FIREFLY * 0.6 * flash;
}

// The landing blossom around the cell centered at c: five petals opening
// around it (never on it), then drifting outward and falling.
vec4 landing(vec2 p, vec2 c, vec2 halfSize, float age, float height, float size, float seed) {
    vec4 col = vec4(0.0);
    if (age < 0.0 || age > BLOOM_LIFE) return col;
    vec2 d = p - c;
    float reach = height * (BLOOM_RADIUS * size + 0.8 + 1.5 * age);
    if (dot(d, d) > reach * reach) return col;
    float open = 1.0 - pow(1.0 - clamp(age / 0.35, 0.0, 1.0), 3.0);
    float drift = max(0.0, age - 0.6);
    float fade = 1.0 - smoothstep(0.5 * BLOOM_LIFE, BLOOM_LIFE, age);
    float aa = 0.8;
    for (int i = 0; i < 5; i++) {
        float a = float(i) * 1.2566 + seed * 6.28;
        vec2 dir = vec2(cos(a), sin(a));
        // around the cell: the petals sit outside its box, a cell being taller than wide
        vec2 at = c + dir * vec2(halfSize.x + 0.25 * height, halfSize.y + 0.1 * height) * size
                + dir * height * drift * 0.8 + vec2(0.0, 1.2 * height * drift * drift);
        float turn = drift * (hash(vec2(float(i), seed)) - 0.5) * 6.0;
        vec2 pd = vec2(cos(a + turn), sin(a + turn));
        float len = height * 0.58 * size * open;
        float cov = petal(p - at, pd, len, aa);
        float along = clamp(dot(p - at, pd) / max(len, 1.0), 0.0, 1.0);
        col = over(col, mix(PETAL_DEEP, PETAL, smoothstep(0.0, 0.7, along)), cov);
    }
    return col * fade;
}

// How lit the cursor cell is now: the brightest of a few points in it (a
// block cursor's letter is dark, so one point could hit it), as raindrops.glsl.
float cursorLit(vec2 cc, vec4 c) {
    vec3 bg = iBackgroundColor;
    float range = max(distance(iCursorColor, bg), 0.2);
    float lit = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i % 2 == 0 ? -0.3 : 0.3, i < 2 ? -0.3 : 0.3) * c.zw;
        vec4 s = texture(iChannel0, (cc + o) / iResolution.xy);
        lit = max(lit, distance(s.rgb + bg * (1.0 - s.a), bg) / range);
    }
    return smoothstep(0.3, 0.8, lit);
}

// The cursor in CURSOR, a little see-through (CURSOR_ALPHA), as
// raindrops.glsl does it: its pixels in the cursor's color take it, edges
// blended toward the letter under a block (or toward the glass, beside a bar
// or an underline) keep their share of it. The color is read from the
// screen, at the rectangle's corner, as Ghostty hands colors to shaders in
// Display P3 and iCurrentCursorColor need not match it. Only while it stands
// out from the background, so a blink's dark phase recolors nothing.
void recolorCursor(inout vec4 color, vec2 fragCoord) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return;
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return;
    vec3 bg = iBackgroundColor;
    vec4 corner = texture(iChannel0, (vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0)) / iResolution.xy);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return;
    bool under = c.z > c.w;
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    bool block = !under && c.z > 0.3 * fh;
    vec3 from = block ? iCursorText : bg; // what the rest of the pixel is
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (distance(shown, from + line * k) > 0.08 || k < 0.05) return;
    vec4 rest = max(color - k * vec4(to, 1.0), 0.0);
    color = rest + k * vec4(CURSOR * CURSOR_ALPHA + bg * GLASS_ALPHA * (1.0 - CURSOR_ALPHA),
                            CURSOR_ALPHA + GLASS_ALPHA * (1.0 - CURSOR_ALPHA));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    if (min(c.z, c.w) <= 0.0) return;
    recolorCursor(fragColor, fragCoord);

    // sizes from the font's height, by the rectangle's shape (wider than tall is an underline: the style switches first)
    float height = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float width = c.z < 0.3 * height || c.z > c.w ? height * FONT_EM.x / FONT_EM.y : c.z; // a bar or an underline
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec3 bg = iBackgroundColor;
    // behind text: a letter's own pixels stay as they are
    vec3 under = fragColor.rgb + bg * (1.0 - fragColor.a);
    float text = smoothstep(0.1, 0.25, distance(under, bg));

    // the lantern's glow around it, as lit as the cell is (so it blinks with it)
    float box = sdBox(fragCoord, cc, c.zw * 0.5);
    if (iCursorVisible != 0 && box > 0.0 && box < height * GLOW_RADIUS * 4.6 && text < 1.0) {
        fragColor.rgb += CURSOR * GLOW * cursorLit(cc, c) * exp(-box / (height * GLOW_RADIUS)) * (1.0 - text);
        fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
    }

    float t = iTime - iTimeCursorChange;
    if (t < 0.0 || t > max(TENDRIL_LIFE, max(BLOOM_LIFE + TENDRIL_GROW, WAKE_LIFE + CADENCE))) return;
    if (iCursorVisible == 0 || min(p.z, p.w) <= 0.0) return;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    vec2 move = cc - pc;
    if (length(move) < 0.5) return;
    // the cursor cell itself stays as the terminal drew it
    if (box < 0.0) return;
    if (text >= 1.0) return;

    float row = floor(height * 1.08 + 0.5);
    float rows = floor(abs(move.y) / row + 0.5);
    float seed = mod(iTimeCursorChange, 600.0);
    bool typing = rows == 0.0 && abs(move.x) <= width * 1.5;
    bool jump = rows >= 2.0;
    // word jumps and short moves along the line (w, b, completions) get nothing:
    // they come often, and a landing each time would be busy
    if (!typing && rows == 0.0 && abs(move.x) <= width * WORD_JUMP) return;

    vec4 col = vec4(0.0);
    if (typing) {
        // a firefly at the letter just typed (or erased): the cell between the
        // two positions; on forward steps also the letter before, a keystroke
        // older, seeded by its cell so it keeps its way when the next key comes
        bool forward = move.x > 0.0;
        float sx = min(c.x, p.x) + 0.5 * width;
        vec3 light = vec3(0.0);
        for (int i = 0; i < 2; i++) {
            if (i > 0 && !forward) break;
            float x = sx - float(i) * width;
            float cell = floor(x / width) + 977.0 * mod(floor(c.y / row), 64.0);
            light += wakeFirefly(fragCoord, vec2(x, c.y - 0.15 * height), t + float(i) * CADENCE, height, cell);
        }
        fragColor.rgb += light * (1.0 - text);
        fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
        return;
    } else {
        float landed = 0.0; // when the blossom starts opening
        if (jump) {
            landed = TENDRIL_GROW * 0.85;
            // the tendril: a lazy curve from the old cell to the new
            float len = length(move);
            vec2 dir = move / len;
            vec2 nrm = vec2(-dir.y, dir.x);
            float bend = min(0.18 * len, TENDRIL_BEND * height) * (hash(vec2(seed, 1.7)) < 0.5 ? 1.0 : -1.0);
            float wiggle = 0.35 * height;
            float phi = hash(vec2(seed, 2.9)) * 6.28;
            float leafLen = 0.7 * height;
            float tip = 1.0 - pow(1.0 - clamp(t / TENDRIL_GROW, 0.0, 1.0), 2.0);
            float tail = smoothstep(0.8, TENDRIL_LIFE, t); // it withdraws into the landing
            float fade = 1.0 - smoothstep(0.75 * TENDRIL_LIFE, TENDRIL_LIFE, t);
            float a0;
            float off = segment(fragCoord, pc, cc, a0);
            if (off < abs(bend) + wiggle + leafLen + 4.0 && fade > 0.0) {
                float best = 1e5, bestU = 0.0;
                vec2 prev = pc;
                for (int i = 1; i <= TENDRIL_SEGMENTS; i++) {
                    float u = float(i) / float(TENDRIL_SEGMENTS);
                    float s3 = sin(3.14159 * u);
                    vec2 pt = pc + move * u + nrm * (bend * s3 + wiggle * sin(9.42 * u + phi) * s3);
                    float along;
                    float dd = segment(fragCoord, prev, pt, along);
                    float uu = u - (1.0 - along) / float(TENDRIL_SEGMENTS);
                    if (dd < best && uu <= tip && uu >= tail) { best = dd; bestU = uu; }
                    prev = pt;
                }
                float w = max(1.0, height * mix(0.12, 0.06, bestU)) * smoothstep(0.0, 0.04, tip - bestU + 0.01);
                float stem = 1.0 - smoothstep(0.5 * w - 0.8, 0.5 * w + 0.8, best);
                col = over(col, STEM, stem * fade);
                // leaves where the tip has passed, unfurling, alternating sides
                for (int k = 0; k < TENDRIL_LEAVES; k++) {
                    float u = (float(k) + 0.5) / float(TENDRIL_LEAVES);
                    if (u > tip - 0.02 || u < tail) continue;
                    float s3 = sin(3.14159 * u);
                    vec2 pt = pc + move * u + nrm * (bend * s3 + wiggle * sin(9.42 * u + phi) * s3);
                    float side = mod(float(k), 2.0) < 1.0 ? 1.0 : -1.0;
                    float a = side * 0.9;
                    vec2 ld = dir * cos(a) + nrm * sin(a);
                    float size = smoothstep(0.0, 0.18, tip - u) * mix(0.7, 1.0, hash(vec2(float(k), seed)));
                    float cov = leaf(fragCoord - pt, ld, leafLen * size, 0.8);
                    col = over(col, mix(LEAF_DARK, LEAF, 0.5 + 0.5 * side), cov * fade);
                }
            }
        }
        // the blossom around the new cell; smaller for Enter, Home and single lines
        vec4 b = landing(fragCoord, cc, vec2(width, height) * 0.5, t - landed, height, jump ? 1.0 : 0.7, hash(vec2(seed, 4.4)));
        col = col * (1.0 - b.a) + b;
    }

    col *= STRENGTH * (1.0 - text);
    fragColor = fragColor * (1.0 - col.a) + col;
    fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
}
