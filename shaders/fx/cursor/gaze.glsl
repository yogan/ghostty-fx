// ghostty-fx cursor: gaze (Watcher)
// The cursor as the eye's target, in the dot-matrix language of the scene:
// - a block in pale phosphor with its letter dark (read from what Ghostty
//   drew, so the letter stays crisp), a bar or an underline a phosphor
//   stroke, flickering faintly as a weak tube, now and then dropping out
//   for a frame or two;
// - around its cell the four corner brackets of a reticle, drawn in dots,
//   breathing; typing makes them tick out and back in once;
// - a jump: the reticle closes in on the new cell from wide, strobing, and
//   locks on with a flash, while dotted lines along the new cell's row and
//   column (on their edges, never through letters) fade out across the
//   screen; nothing marks the way there (the eye's turn follows it).
// The cell comes from the rectangle alone (a bar's width from the font, as
// in watcher.glsl), so block, bar and underline get the same reticle, also
// in the blink's dark phase. The reticle is light the scene shows over its
// own: it is written with RETICLE_ALPHA, which Watcher tells from text, and
// never over a letter; a light theme gets none. Watcher draws the rest: the
// scene stirred around the cursor, corruption where a jump lands and around
// a key typed, Enter's corrupted row, the eye following.

const vec3 CURSOR = vec3(0.72, 1.0, 0.84); // pale phosphor
const vec3 CURSOR_INK = vec3(0.02, 0.06, 0.04); // the letter under a block
const vec3 RETICLE = vec3(0.55, 0.95, 0.75); // the brackets at rest
const vec3 LOCK = vec3(0.85, 1.0, 0.95); // and as they lock on
const vec3 HUD_COLOR = vec3(0.35, 0.85, 1.0); // the crosshair: watcher.glsl's HUD_COLOR
const float RETICLE_ALPHA = 252.0 / 255.0; // as in watcher.glsl
const float REST = 0.7; // the brackets' brightness at rest
const float ARM = 0.6; // a bracket's arms, of the cell's side
const float GAP = 0.18; // how far outside the cell, of the cell's width
const float CLOSE = 0.3; // seconds it takes to close in on the new one
const float CROSS = 0.45; // seconds the crosshair takes to fade
// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float LOOP = 600.0;
const float CELL_HEIGHT = 1.08; // adjust-cell-height in config, as in aoc.glsl

// "Hash without sine" (Dave Hoskins): stays random for large inputs, where
// fract(sin(x) * 43758.5) breaks down on the GPU.
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// The cursor's cell (top left, size) and the dots' pitch, as watcher.glsl's
// findGrid(): a block's and an underline's width is the cell's, a bar's from
// the font snapped to whole points.
void cursorCell(out vec2 at, out vec2 size, out vec2 pit) {
    vec4 c = iCurrentCursor;
    bool under = c.z > c.w;
    float h = under ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float scale = max(1.0, floor(h / (FONT_EM.y * 17.0) + 0.5));
    float em = scale * max(1.0, floor(h / (FONT_EM.y * scale) + 0.5));
    float fh = under ? floor(FONT_EM.y * em + 0.5) : c.w;
    float row = floor(fh * CELL_HEIGHT + 0.5);
    float cw = c.z > 0.3 * fh ? c.z : floor(FONT_EM.x * em + 0.5);
    size = vec2(cw, row);
    at = vec2(c.x, under ? c.y - row : c.y - fh - floor(0.5 * (row - fh)));
    pit = vec2(0.156 * cw, 0.079 * fh);
}

// A dot of the dot-matrix at p: lit where p is within a dot of the lattice
// of pitch `pit` anchored at `o`.
float dotAt(vec2 p, vec2 o, vec2 pit) {
    vec2 q = (p - o) / pit;
    vec2 f = (fract(q) - 0.5) * pit;
    vec2 a = clamp(0.4 * pit - abs(f) + 0.5, 0.0, 1.0);
    return a.x * a.y;
}

// The reticle's brackets around a box (middle m, half size hs), in dots:
// each corner an L of dots along the box's edges.
float brackets(vec2 p, vec2 m, vec2 hs, vec2 pit) {
    vec2 d = abs(p - m) - hs; // outside the box's corner region it's > 0 along one axis
    vec2 arm = max(vec2(ARM) * (hs * 2.0) * 0.5, 1.6 * pit);
    // on the frame: within one dot of the edge, and within an arm of the corner
    bool onX = abs(d.y) < 0.5 * pit.y && d.x > -arm.x && d.x < 0.5 * pit.x;
    bool onY = abs(d.x) < 0.5 * pit.x && d.y > -arm.y && d.y < 0.5 * pit.y;
    if (!onX && !onY) return 0.0;
    vec2 corner = m + sign(p - m) * hs; // dots anchored at the corner
    return dotAt(p, corner - 0.5 * pit, pit);
}

// Pale phosphor for the cursor Ghostty drew: a block's fill, its letter kept
// dark by its coverage (read from its blend between the cursor's color and
// the cursor text's, as neon.glsl does), a bar's or underline's stroke.
void recolor(inout vec4 color, vec2 fragCoord, vec4 c, float lit) {
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return;
    vec3 bg = iBackgroundColor;
    vec4 corner = texture(iChannel0, (vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0)) / iResolution.xy);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return; // the blink's dark phase
    bool block = c.z <= c.w && c.z > 0.3 * c.w;
    vec3 from = block ? iCursorText : bg;
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (block) {
        color = vec4(mix(CURSOR_INK, CURSOR * lit, k), 1.0);
        return;
    }
    if (distance(shown, from + line * k) > 0.08 || k < 0.05) return;
    vec4 rest = max(color - k * vec4(to, 1.0), 0.0);
    color = rest + k * vec4(CURSOR * lit, 1.0);
}

void mainImage(out vec4 color, in vec2 fragCoord) {
    color = texture(iChannel0, fragCoord / iResolution.xy);
    vec4 c = iCurrentCursor, p = iPreviousCursor;
    float time = mod(iTime, LOOP);
    if (iCursorVisible != 0 && min(c.z, c.w) > 0.0) {
        float h = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
        if (h >= 8.0 && h <= 300.0) {
            // flickering a little, as a weak tube does, and now and then
            // dropping out for a frame or two
            float tick = floor(time * 30.0);
            float flick = 0.93 + 0.07 * hash(vec2(tick, 3.0));
            if (hash(vec2(floor(time * 12.0), 5.0)) < 0.025) flick *= 0.55;
            recolor(color, fragCoord, c, flick);

            vec2 at, size, pit;
            cursorCell(at, size, pit);
            vec2 m = at + 0.5 * size;
            vec2 hs = 0.5 * size + GAP * size.x;
            vec2 pm = p.xy + vec2(p.z, -p.w) * 0.5;
            vec2 cm = c.xy + vec2(c.z, -c.w) * 0.5;
            vec2 move = cm - pm;
            float age = max(iTime - iTimeCursorChange, 0.0);
            bool moved = min(p.z, p.w) > 0.0 && length(move) >= 0.5 && age < 2.0;
            bool typing = moved && abs(move.y) < 0.5 && abs(move.x) < 1.5 * size.x;
            bool newline = moved && move.x < 0.0 && abs(move.y) < 1.5 * size.y && (abs(move.y) >= 0.5 || -move.x > 16.0 * size.x);
            bool jump = moved && !typing && !newline;
            vec3 light = vec3(0.0);
            float reach = 3.0 * size.y; // nothing of it beyond, but on a jump
            bool near = all(lessThan(abs(fragCoord - m), vec2(reach)));
            float b = REST * flick * (0.85 + 0.15 * sin(time * 6.2831853 * 0.5));
            if (!jump || age > CLOSE) {
                // at rest; typing ticks it out and back in once
                float tickOut = typing || newline ? 0.35 * exp(-age * 12.0) * (1.0 - exp(-age * 60.0)) : 0.0;
                if (near) light += RETICLE * b * brackets(fragCoord, m, hs + tickOut * size.x, pit);
                if (jump) {
                    // locked: a flash fading
                    float f = exp(-(age - CLOSE) * 5.0);
                    if (near) light += LOCK * f * brackets(fragCoord, m, hs, pit);
                }
            } else {
                // a jump: closing in on the new cell from wide, strobing
                float ck = clamp(age / CLOSE, 0.0, 1.0);
                float wide = mix(2.4, 0.0, ck * ck * (3.0 - 2.0 * ck));
                float strobe = step(0.35, fract(age * 26.0));
                if (near) light += LOCK * strobe * brackets(fragCoord, m, hs + wide * size.x, pit);
            }
            if (jump && age < CROSS) {
                // the crosshair: dotted lines along the new cell's row and
                // column, on their edges (never through letters), fading
                float f = 1.0 - smoothstep(0.0, CROSS, age);
                vec2 d = abs(fragCoord - m) - 0.5 * size; // from the cell's edges
                vec2 along = (fract((fragCoord - m) / (2.0 * pit) + 0.5) - 0.5) * 2.0 * pit;
                vec2 a = clamp(0.4 * pit - abs(along) + 0.5, 0.0, 1.0); // dots along each line
                vec2 e = clamp(0.4 * pit - abs(d) + 0.5, 0.0, 1.0); // on the edge
                float lx = d.x > GAP * size.x + pit.x ? e.y * a.x * exp(-d.x / (10.0 * size.x)) : 0.0;
                float ly = d.y > GAP * size.x + pit.y ? e.x * a.y * exp(-d.y / (2.5 * size.y)) : 0.0;
                light += HUD_COLOR * 0.45 * f * max(lx, ly);
            }
            float lum = max(light.r, max(light.g, light.b));
            // a light theme gets no reticle: Watcher draws no scene there
            if (lum > 0.003 && dot(iBackgroundColor, vec3(0.299, 0.587, 0.114)) < 0.5) {
                // light, never over a letter: Watcher adds it to its scene
                vec3 bg = iBackgroundColor;
                vec3 shown = color.rgb + bg * (1.0 - color.a);
                bool text = distance(shown, bg) > 0.06;
                if (!text) color = vec4(min(light, 1.0) * RETICLE_ALPHA, RETICLE_ALPHA);
            }
        }
    }
}
