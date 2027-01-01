// ghostty-fx cursor: raindrops (Rain)
// The cursor is a small sign behind the wet pane, as marked text is, in a
// soft lamp-lit amber of its own (CURSOR) instead of the theme's color, a
// little see-through, and the water on the glass reacts to it:
// - a soft glow in its color around it, and its light running down the water
//   film below it, faintly rippling; both follow how lit the cursor cell is,
//   so they blink with it, whoever makes it blink,
// - in a window without focus, Ghostty's hollow block: its outline in the
//   amber, with the same glow and light down the glass and a faint glow just
//   inside, the box itself left empty, so focus stays plain to see,
// - a glassy sheen on a block cursor: a highlight up left, darker toward its
//   bottom, like a wet tile,
// - resting, a drop gathers on its lower edge, swells for a few seconds and
//   runs down a few rows, leaving beads that dry up, then the next one,
// - typing: each keystroke a raindrop hitting the pane at the letter just
//   typed, a flash, a quick splash ring and a few beads thrown around it that
//   slip a little and dry up (on forward steps the two letters before are
//   inferred, CADENCE apart, as in AoC's star wake: Ghostty gives only the
//   last move); Enter, a wrap or Home splash where the cursor lands,
// - jumps (anything else): a drop slides from the old position to the new
//   along a way that sags a little and wavers, leaving a thin rivulet, two
//   faint glints along its edges, that soon beads up, the beads slipping down
//   a little and drying, from where it began; it lands with a soft splash
//   ring and a few small beads flung outward,
// - its reflection fades out just above text on the next line, and the
//   resting drop does not blink with the cursor (only the rectangle gates it),
// - it tags marked stems for Rain's neon (see "Marked text" at the end).
// Beads are lenses as the effect's drops are (dark rim, a highlight up left,
// light gathered at the bottom), tinted by the cursor's neon close to it, and
// faint on text. Drawn here, before Rain: the effect takes their light as
// content and keeps its fog off it. Everything is bounded to the area it can
// reach, so pixels elsewhere stop after the one read.

const float GLOW = 0.28; // the neon glow around the cursor at its edge
const float GLOW_RADIUS = 0.3; // its falloff, in font heights
const float REFLECT = 0.12; // its light running down the glass below, faintly
const float REFLECT_LENGTH = 1.3; // in rows
const float SHEEN = 0.5; // a block cursor's highlight
const float RIM = 0.45; // how dark a bead's rim is
const float SHINE = 0.9; // its highlight and the light at its bottom
const float ON_TEXT = 0.35; // how much of a bead shows on text
const float NEON_TINT = 0.6; // how much a bead near the cursor takes its color
const vec3 WATER = vec3(0.86, 0.93, 1.0);
const float CELL_HEIGHT = 1.08; // adjust-cell-height in config, as in aoc.glsl
const float RIPPLE = 6.2831853 * 480.0 / 600.0; // the water film's ripples, about 5 radians a second

// resting: a drop gathering on the cursor's lower edge
const float BEAD_DELAY = 1.2; // seconds after the last move until it starts
const float BEAD_GROW = 4.0; // seconds it swells
const float BEAD_FALL = 0.8; // seconds it runs down
const float BEAD_DRY = 1.6; // seconds the beads it leaves take to dry up
const float BEAD_SIZE = 0.22; // its radius at full size, in font heights
const float BEAD_DROP = 3.0; // rows it runs down

// typing
const float SPLASH_TIME = 0.35; // seconds the splash ring spreads
const float SPLASH_RADIUS = 0.7; // how far, in font heights
const float TYPE_LIFE = 1.4; // seconds its beads take to dry up
const int TYPE_BEADS = 4; // beads per keystroke
const float CADENCE = 0.15; // seconds assumed between keystrokes, for the letters before

// jumps
const float FLY = 0.22; // seconds the drop takes from the old position to the new
const float TRAIL_LIFE = 2.4; // seconds its rivulet takes to bead up and dry
const float RIVULET = 0.05; // the rivulet's half width, in font heights
const float BOW = 0.08; // how far its way sags, as a share of its length (at most a font height)
const float LAND_TIME = 0.5; // seconds the landing ring spreads
const float LAND_RADIUS = 1.0; // how far, in font heights
const int LAND_BEADS = 4; // beads flung out on landing
const float LAND_LIFE = 1.4; // seconds they take to dry up

// The cursor's own color, in place of the theme's: a soft lamp-lit amber,
// for the calm of the night (the glow, the reflection and the beads near it
// take it too).
const vec3 CURSOR = vec3(0.96, 0.78, 0.55);
const float CURSOR_ALPHA = 0.65; // how opaque it is: the glass shows through the rest
const float GLASS_ALPHA = 0.85; // the glass under it: Ghostty's background-opacity

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
// A letter's width and line height, in em; ghostty-fx puts in the preset's font's.
const vec2 FONT_EM = vec2(0.6, 1.32);
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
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

// A bead as a lens, as the effect draws its drops: n the pixel's offset from
// its center over its radius r (in pixels). Adds its rim's darkness and the
// light it catches.
void bead(vec2 n, float r, float strength, inout float rim, inout float shine) {
    if (strength <= 0.0 || r < 0.5 || dot(n, n) > 1.3) return;
    float aa = 1.0 / r;
    float l = length(n);
    float inside = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, l);
    vec2 h = n - vec2(-0.32, -0.42); // y grows downward: up is negative
    float gathered = smoothstep(0.35, 0.95, l) * smoothstep(0.1, 0.8, n.y);
    // darker inside too: the effect's drops clear the fog, these show it the same
    rim = max(rim, mix(0.25, 1.0, smoothstep(0.45, 1.0, l)) * (1.0 - gathered) * inside * strength);
    shine = max(shine, (exp(-dot(h, h) * 28.0) + 0.45 * gathered + 0.08) * inside * strength);
}

// A splash ring: thin, spreading to `radius` over its time, fading.
float ring(vec2 q, vec2 center, float radius, float age, float span, float ps) {
    if (age < 0.0 || age > span) return 0.0;
    float a = age / span;
    float rr = radius * (1.0 - (1.0 - a) * (1.0 - a));
    float dc = distance(q, center);
    float d = abs(dc - rr);
    float flash = exp(-dc / (0.12 * radius)) * max(1.0 - age / 0.08, 0.0); // where it hit, for a moment
    return (1.0 - smoothstep(0.8 * ps, 0.8 * ps + 1.0, d)) * (1.0 - a) * (1.0 - a) * 0.9 + flash;
}

// How lit the cursor cell is now: the brightest of a few points in it (a
// block cursor's letter is dark, so one point could hit it), as pulse.glsl.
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

// Without focus a block is hollow, Ghostty's outline: by shape, as a block,
// in a window without focus. Its light is read at its very corner (the
// points inside the cell are empty) and it is drawn all rim, as a bar is.
bool hollowCursor(vec4 c) {
    return iFocus == 0 && c.z < c.w && c.z > 0.3 * c.w;
}
vec2 cornerProbe(vec4 c) {
    return hollowCursor(c) ? vec2(c.x + 0.5, c.y - c.w + 0.5) : vec2(c.x + 0.5 * min(c.z, 2.0), c.y - c.w + 1.0);
}

// The cursor in CURSOR, a little see-through (CURSOR_ALPHA): its pixels in
// the cursor's color take it, edges blended toward the letter under a block
// (or toward the glass, beside a bar or an underline) keep their share of it.
// The color is read from the screen, at the rectangle's corner, as Ghostty
// hands colors to shaders in Display P3 and iCurrentCursorColor need not
// match it, and compared as shown over the background, as a thin bar's
// pixels are only partly covered. Only while it stands out from the
// background, so a blink's dark phase recolors nothing. Returns how much of
// the pixel is cursor.
float recolorCursor(inout vec4 color, vec2 fragCoord) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return 0.0;
    if (fragCoord.x < c.x || fragCoord.x >= c.x + c.z || fragCoord.y < c.y - c.w || fragCoord.y >= c.y) return 0.0;
    vec3 bg = iBackgroundColor;
    vec4 corner = texture(iChannel0, cornerProbe(c) / iResolution.xy);
    vec3 to = corner.rgb + bg * (1.0 - corner.a);
    if (distance(to, bg) < 0.25) return 0.0;
    bool under = c.z > c.w;
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    bool block = !under && c.z > 0.3 * fh && !hollowCursor(c);
    vec3 from = block ? iCursorText : bg; // what the rest of the pixel is
    vec3 shown = color.rgb + bg * (1.0 - color.a);
    vec3 line = to - from;
    float k = clamp(dot(shown - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
    if (distance(shown, from + line * k) > 0.08 || k < 0.05) return 0.0;
    vec4 rest = max(color - k * vec4(to, 1.0), 0.0);
    color = rest + k * vec4(CURSOR * CURSOR_ALPHA + bg * GLASS_ALPHA * (1.0 - CURSOR_ALPHA),
                            CURSOR_ALPHA + GLASS_ALPHA * (1.0 - CURSOR_ALPHA));
    return k;
}

// Where a jump's way runs at a distance `along` from its start: sideways off
// the straight line, sagging (side points down) and wavering a little, none
// at its two ends.
float wayOffset(float along, float len, float fh, float seed) {
    float u = clamp(along / len, 0.0, 1.0);
    float bow = min(BOW * len, fh);
    return sin(3.14159 * u) * (bow + 0.07 * fh * sin(along / (1.8 * fh) * 6.2831853 + seed));
}

void drawCursor(out vec4 fragColor, in vec2 fragCoord)
{
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);
    float isCursor = recolorCursor(fragColor, fragCoord);
    vec4 c = iCurrentCursor;
    vec4 p = iPreviousCursor;
    // only the rectangle gates: the resting drop must not blink with the
    // cursor; the neon follows how lit the cell is, moves need it shown
    if (min(c.z, c.w) <= 0.0) return;

    float ps = pixelScale();
    bool under = c.z > c.w; // by shape, not style: the style switches first (nvim's r)
    float fh = under ? c.z * FONT_EM.y / FONT_EM.x : c.w; // the font's height for every shape
    float cw = c.z > fh * 0.3 ? c.z : fh * FONT_EM.x / FONT_EM.y; // a bar gives no width: a cell's, from the font
    float row = floor(fh * CELL_HEIGHT + 0.5);
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = p.xy + vec2(p.z, -p.w) * 0.5;
    float t = iTime - iTimeCursorChange;
    float time = mod(iTime, 600.0);
    float seed = mod(iTimeCursorChange, 600.0);
    vec3 neon = CURSOR;
    vec3 bg = iBackgroundColor;
    float ink = smoothstep(0.06, 0.22, distance(fragColor.rgb + bg * (1.0 - fragColor.a), bg));

    vec3 light = vec3(0.0);
    float rim = 0.0; // beads' rims
    float shine = 0.0; // and their light
    float shade = 0.0; // the block's lower part
    float tint = 0.0; // how much of the cursor's neon the water carries

    // ---- the neon: glow, its light down the glass, the block's sheen ----
    float d = sdBox(fragCoord, cc, c.zw * 0.5);
    float glowReach = fh * GLOW_RADIUS * 4.6; // beyond, under half a level of 255
    float halfWidth = 0.5 * c.z + 1.5 * ps;
    float below = fragCoord.y - c.y;
    bool reflected = below > 0.0 && below < REFLECT_LENGTH * row && abs(fragCoord.x - cc.x) < halfWidth * 1.8 + 2.0 * ps;
    if ((d > 0.0 && d < glowReach) || reflected) {
        float lit = cursorLit(cc, c);
        if (hollowCursor(c)) {
            vec4 o = texture(iChannel0, cornerProbe(c) / iResolution.xy);
            lit = smoothstep(0.3, 0.8, distance(o.rgb + bg * (1.0 - o.a), bg) / max(distance(iCursorColor, bg), 0.2));
        }
        if (d > 0.0) light += neon * GLOW * lit * exp(-d / (fh * GLOW_RADIUS)) * (1.0 - ink);
        if (reflected) {
            // broken into short horizontal ripples, each shifted a little,
            // widening downward, as a light in running water
            float band = floor(below / (2.0 * ps));
            float shift = sin(band * 1.7 - time * RIPPLE) * 1.5 * ps;
            float strength = 0.5 + 0.5 * sin(band * 2.3 - time * RIPPLE * 0.7);
            float fade = 1.0 - below / (REFLECT_LENGTH * row);
            float across = abs(fragCoord.x - cc.x + shift) / (halfWidth * (1.0 + 0.8 * (1.0 - fade)));
            float gap = smoothstep(0.0, 0.5 * ps, mod(below, 2.0 * ps) - 0.4 * ps); // a dark line between ripples
            // it stays off the next line: gone where text is just below
            for (int i = 1; i <= 2; i++) {
                vec4 B = texture(iChannel0, (fragCoord + vec2(0.0, 3.0 * float(i) * ps)) / iResolution.xy);
                fade *= 1.0 - smoothstep(0.06, 0.22, distance(B.rgb + bg * (1.0 - B.a), bg));
            }
            light += neon * REFLECT * lit * (1.0 - smoothstep(0.55, 1.0, across)) * fade * fade
                   * strength * gap * (1.0 - ink);
        }
    }
    if (d < 0.0 && hollowCursor(c) && isCursor < 0.5) {
        // inside the outline: a faint glow along it, the middle dark
        vec4 o = texture(iChannel0, cornerProbe(c) / iResolution.xy);
        float lit = smoothstep(0.3, 0.8, distance(o.rgb + bg * (1.0 - o.a), bg) / max(distance(iCursorColor, bg), 0.2));
        light += neon * GLOW * 0.6 * lit * exp(d / (0.08 * fh)) * (1.0 - ink);
    } else if (d < 0.0 && !under && c.z > 0.3 * fh && isCursor > 0.5) {
        vec2 q = (fragCoord - vec2(c.x, c.y - c.w)) / c.zw; // 0..1 across the block, y down
        vec2 h = (q - vec2(0.32, 0.2)) / vec2(0.3, 0.13);
        light += vec3(SHEEN * exp(-dot(h, h)));
        shade = 0.25 * smoothstep(0.55, 1.0, q.y);
    }

    // ---- resting: a drop gathers on the lower edge and runs down ----
    float cycle = BEAD_GROW + BEAD_FALL + BEAD_DRY;
    float tb = t - BEAD_DELAY;
    if (tb > 0.0) {
        float k = floor(tb / cycle);
        float lt = tb - k * cycle;
        vec2 hs = vec2(mod(k, 64.0), seed);
        float rmax = BEAD_SIZE * fh * mix(0.8, 1.1, hash(hs + 1.3));
        float bx = cc.x + (hash(hs + 3.1) - 0.5) * 0.5 * c.z;
        float hang = c.y + rmax * 0.7;
        if (abs(fragCoord.x - bx) < rmax * 2.0 && fragCoord.y > c.y - rmax * 2.0
                && fragCoord.y < hang + (BEAD_DROP + 0.5) * row) {
            if (lt < BEAD_GROW) {
                float g = lt / BEAD_GROW;
                float r = rmax * pow(g, 0.7);
                vec2 at = vec2(bx, c.y + r * 0.7); // hanging from the edge, heavier as it swells
                bead((fragCoord - at) / vec2(r, r * (1.0 + 0.25 * g)), r, 1.0, rim, shine);
            } else {
                float ft = lt - BEAD_GROW;
                float run = min(ft, BEAD_FALL);
                float accel = 2.0 * BEAD_DROP * row / (BEAD_FALL * BEAD_FALL);
                float y = hang + 0.5 * accel * run * run;
                float speed = run / BEAD_FALL;
                float r = rmax * (1.0 - 0.3 * speed);
                vec2 n = (fragCoord - vec2(bx, y)) / vec2(r, r * (1.0 + 0.6 * speed));
                n.x *= 1.0 + 0.45 * (1.0 - smoothstep(-1.0, 0.0, n.y)); // narrower toward the top
                bead(n, r, 1.0 - smoothstep(BEAD_FALL, BEAD_FALL + 0.25, ft), rim, shine);
                // beads it left on its way, drying up
                float stepY = 0.3 * row;
                float j = floor((fragCoord.y - hang) / stepY);
                float by = hang + (j + 0.5) * stepY;
                if (j >= 1.0 && by < y - r && hash(vec2(j, hs.x) + seed) < 0.7) {
                    float br = rmax * 0.3 * mix(0.6, 1.0, hash(vec2(hs.x, j) + 7.7));
                    float dry = 1.0 - smoothstep(0.0, BEAD_DRY, ft - BEAD_FALL * (by - hang) / (BEAD_DROP * row));
                    vec2 at = vec2(bx + (hash(vec2(j, seed) + 2.2) - 0.5) * 0.4 * rmax, by);
                    bead((fragCoord - at) / br, br, dry, rim, shine);
                }
            }
        }
    }

    // ---- moves: typing splashes, jumps fly ----
    vec2 move = cc - pc;
    bool moved = iCursorVisible != 0 && min(p.z, p.w) > 0.0 && t >= 0.0 && length(move) >= 0.5
        && t < max(FLY + max(TRAIL_LIFE, LAND_LIFE), TYPE_LIFE + 2.0 * CADENCE);
    if (moved) {
        bool typing = abs(move.y) < 0.5 && abs(move.x) < fh * 1.5;
        // Enter, a wrap or Home: back to the line's start, a line down or on
        // the same one; a splash where it lands, nothing flying back across
        bool newline = move.x < 0.0 && abs(move.y) < 1.5 * row && (abs(move.y) >= 0.5 || -move.x > 16.0 * cw);
        if (typing || newline) {
            // the letter just typed (or erased): the cell between the two positions
            float sx = newline ? c.x + 0.5 * cw : min(c.x, p.x) + 0.5 * cw;
            bool forward = !newline && c.x > p.x;
            for (int s = 0; s < 3; s++) {
                if (s > 0 && !forward) break;
                float age = t + float(s) * CADENCE;
                vec2 at = vec2(sx - float(s) * cw, c.y - 0.55 * fh);
                if (age > TYPE_LIFE || distance(fragCoord, at) > fh * 1.3) continue;
                // seeded by the screen cell, so its beads keep their places on the next key
                float cell = floor(at.x / cw);
                light += WATER * ring(fragCoord, at, SPLASH_RADIUS * fh, age, SPLASH_TIME, ps) * (1.0 - ink * 0.7);
                for (int i = 0; i < TYPE_BEADS; i++) {
                    vec2 hi = vec2(cell, float(i) + 0.5);
                    float a = 6.2831853 * (float(i) + hash(hi)) / float(TYPE_BEADS);
                    float out_ = fh * mix(0.45, 0.85, hash(hi + 1.7)) * smoothstep(0.0, 0.12, age);
                    vec2 pos = at + vec2(cos(a), sin(a)) * out_ + vec2(0.0, 0.15 * fh * age * age);
                    float br = fh * mix(0.07, 0.13, hash(hi + 4.1)) * sqrt(max(1.0 - age / TYPE_LIFE, 0.0));
                    bead((fragCoord - pos) / br, br, 1.0, rim, shine);
                }
            }
        } else {
            // a drop slides from the old position to the new, along a way that
            // sags a little, and leaves a thin rivulet: two faint glints along
            // its edges, which soon beads up and dries, from where it began
            float len = length(move);
            vec2 dir = move / len;
            vec2 side = vec2(-dir.y, dir.x);
            if (side.y < 0.0 || (side.y == 0.0 && hash(vec2(seed, 9.1)) < 0.5)) side = -side;
            vec2 toPath = fragCoord - pc;
            float along = dot(toPath, dir);
            float perp = dot(toPath, side) - wayOffset(along, len, fh, seed);
            // the drop sliding, slowing as it arrives
            float k = smoothstep(0.0, FLY, t);
            k = 1.0 - (1.0 - k) * (1.0 - k);
            if (t < FLY + 0.05) {
                float ha = len * k;
                vec2 head = pc + dir * ha + side * wayOffset(ha, len, fh, seed);
                float r = 0.17 * fh;
                vec2 q = fragCoord - head;
                q -= dir * dot(q, dir) * (1.0 - 1.0 / (1.0 + 0.8 * (1.0 - k))); // stretched along its way
                bead(q / r, r, 1.0 - smoothstep(FLY, FLY + 0.05, t), rim, shine);
            }
            if (along > -fh && along < len + fh && abs(perp) < 1.2 * fh) {
                tint = 0.4;
                float u = clamp(along / len, 0.0, 1.0);
                float a = (t - FLY * u) / TRAIL_LIFE; // its age here, 0..1
                float edgeIn = smoothstep(0.0, 0.6 * fh, along) * smoothstep(0.0, 0.6 * fh, len - along);
                if (a > 0.0 && a < 1.0) {
                    float wdt = RIVULET * fh * (1.0 - smoothstep(0.08, 0.4, a)) * edgeIn;
                    if (wdt > 0.4 * ps) {
                        float x = abs(perp) / wdt;
                        float aa = ps / wdt;
                        float inside = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, x);
                        float glint = smoothstep(0.3, 0.95, x) * inside * (perp > 0.0 ? 1.0 : 0.6); // more on its lower edge
                        shine = max(shine, 0.45 * glint * (1.0 - a));
                        rim = max(rim, 0.25 * inside * (1.0 - x * x));
                    }
                }
                // the beads it breaks into, sliding down a little, drying
                float lam = 0.45 * fh;
                float j0 = floor(along / lam);
                for (int dj = -1; dj <= 1; dj++) {
                    float j = j0 + float(dj);
                    vec2 hj = vec2(j, seed);
                    if (j < 0.0 || hash(hj) < 0.3) continue;
                    float sj = (j + 0.5 + 0.4 * (hash(hj + 1.1) - 0.5)) * lam;
                    if (sj > len) continue;
                    float aj = (t - FLY * sj / len) / TRAIL_LIFE;
                    if (aj <= 0.0 || aj >= 1.0) continue;
                    float br = fh * mix(0.05, 0.1, hash(hj + 2.7)) * smoothstep(0.08, 0.4, aj)
                             * (1.0 - smoothstep(0.5, 1.0, aj));
                    vec2 pos = pc + dir * sj + side * (wayOffset(sj, len, fh, seed) + (hash(hj + 4.3) - 0.5) * 0.08 * fh)
                             + vec2(0.0, 0.12 * fh * aj * aj);
                    bead((fragCoord - pos) / max(br, 1e-3), br, 1.0, rim, shine);
                }
            }
            // the landing: a ring, and beads flung out, mostly sideways and up
            float age = t - FLY;
            if (age > 0.0 && distance(fragCoord, cc) < fh * (LAND_RADIUS + 1.6)) {
                tint = max(tint, 0.5);
                float size = clamp(len / (8.0 * fh), 0.5, 1.0); // smaller for short moves
                light += WATER * 0.5 * ring(fragCoord, cc, LAND_RADIUS * fh * size, age, LAND_TIME, ps) * (1.0 - ink * 0.7);
                if (age < LAND_LIFE) {
                    for (int i = 0; i < LAND_BEADS; i++) {
                        vec2 hi = vec2(float(i) + 0.5, seed);
                        float a = 3.1416 + 3.1416 * (float(i) + hash(hi)) / float(LAND_BEADS); // the upper half (y down)
                        float out_ = fh * size * mix(0.6, 1.4, hash(hi + 1.1)) * smoothstep(0.0, 0.15, age);
                        vec2 pos = cc + vec2(cos(a) * 1.3, sin(a) * 0.8) * out_ + vec2(0.0, 0.35 * fh * age * age);
                        float br = fh * mix(0.04, 0.09, hash(hi + 3.7)) * pow(1.0 - age / LAND_LIFE, 0.6);
                        bead((fragCoord - pos) / br, br, 1.0, rim, shine);
                    }
                }
            }
        }
    }

    if (rim <= 0.0 && shine <= 0.0 && shade <= 0.0 && max(light.r, max(light.g, light.b)) <= 0.0) return;
    // beads near the cursor catch its neon; on text they are faint
    float k = mix(1.0, ON_TEXT, ink);
    vec3 water = mix(WATER, neon, max(NEON_TINT * exp(-max(d, 0.0) / fh), tint));
    float dark = max(rim * RIM * k, shade);
    fragColor = fragColor * (1.0 - dark) + vec4(0.0, 0.0, 0.0, dark);
    light += water * shine * SHINE * k;
    fragColor.rgb = min(fragColor.rgb + light, 1.0);
    fragColor.a = max(fragColor.a, max(fragColor.r, max(fragColor.g, fragColor.b)));
}

// Marked text: Rain's neon. Text the apps mark (tmux, fish, nvim, Claude's
// statusline) comes in a color of its own (themes/rain), nvim's functions in
// their scheme's, moved a few steps in blue, which looks the same: see "Marked
// text" in fx/README.md. tools/shader.py check keeps MARKERS in step with the
// hex in their comments. As Matrix's cursor does,
// this stage tells marked stems once, after drawing, and tags them in the
// alpha it hands on: 255 for a stem, every other opaque pixel one level less
// (Rain reads that back as opaque). So Rain's glow taps need one compare each.
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(131.97, 155.12, 202.78), // #7e9ccf = blue #7e9cd8: marked in the theme
    vec3(131.97, 155.12, 219.66)  // #7e9ce1 = blue #7e9cd8: functions in nvim
);

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// The colors the markers imitate, in the same order.
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(131.97, 155.12, 211.21), // #7e9cd8 blue
    vec3(131.97, 155.12, 211.21)  // #7e9cd8 blue
);

// The screen at p (in pixels), as shown over the background.
vec3 shownAt(vec2 p) {
    vec4 P = texture(iChannel0, p / iResolution.xy);
    return P.rgb + iBackgroundColor * (1.0 - P.a);
}

// How far q lies off the line to t.
float offLine(vec3 q, vec3 t) {
    return length(q - clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.02) * t);
}

// Whether a pixel shown as p, on marker i's line from the background, is
// really the theme color it imitates over a panel: blue dimmed or thinned by a
// soft edge over surface 0 (Claude's statusline) lands on the line of the
// marked blue over the glass. The panel tells: the darkest of four pixels
// along the row, spread so that one of them misses every stroke. Only
// pixels already on a marker's line get here, so the reads cost next to nothing.
bool isMimic(vec3 p, int i, vec2 fragCoord) {
    vec3 panel = p;
    for (int k = 0; k < 4; k++) {
        float side = k % 2 == 0 ? 1.0 : -1.0;
        vec3 c = shownAt(fragCoord + side * vec2(k < 2 ? 5.0 : 10.0, 1.0));
        if (dot(c, vec3(1.0)) < dot(panel, vec3(1.0))) panel = c;
    }
    vec3 q = p - panel;
    return offLine(q, MIMICS[i] / 255.0 - panel) < offLine(q, MARKERS[i] / 255.0 - panel);
}

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
bool isMarker(vec4 P, vec2 fragCoord) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return !isMimic(bg + d, i, fragCoord);
    }
    return false;
}

void mainImage(out vec4 color, in vec2 fragCoord) {
    drawCursor(color, fragCoord);
    if (!ACCENTS) return; // plain Rain reads the alpha as it is
    if (!isMarker(floor(clamp(color, 0.0, 1.0) * 255.0 + 0.5) / 255.0, fragCoord))
        color.a = min(color.a, 254.0 / 255.0);
}
