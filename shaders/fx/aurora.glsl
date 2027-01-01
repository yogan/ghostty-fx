// ghostty-fx: Aurora
// ghostty-fx-cursor: cursor/shimmer.glsl
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code 2dc85904; see fx/README.md, Battery cost):
// external 0.65 W, with accents 0.85 W; built-in 3.62 W, with accents 4.64 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured, with accents not measured; built-in not measured, with accents not measured.
// Accents: text the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light. Marked text
// glows like the aurora: its letters lit green to violet as the light above
// them changes, that light breathing just around them.
// Northern lights over mountains and a lake at night, behind the terminal (own
// shader):
// - the background turns a night sky (opaque), a deep blue going violet up
//   high, lighter at the horizon, where an airglow green from the aurora
//   lies over it,
// - a real sky of stars: three scattered layers, none on a grid, most faint
//   and a few bright with a soft halo, bluish to orange, gathered in loose
//   clusters, twinkling a little, more so low down; a faint Milky Way across
//   it in a gentle arch, its core rising wide and golden from behind the
//   mountains, thinning up the sky: a dust of countless tiny stars over a
//   soft glow, in clouds strung along it, split by a dark rift, blue to
//   violet at its edges, with small rose knots of glowing gas; now and then a satellite crossing
//   slowly, and about every 40 s a shooting star,
// - two curtains of aurora across the middle of the sky, near level, curving
//   and folding gently and breaking up along their length: a sharp bright
//   green lower edge whose light is gone a little way above it, with a
//   magenta fringe under the brightest folds, and the strongest rays rising
//   from it on their own into a muted magenta and violet (the hue drifting
//   slowly), all of it in a soft veil of its light, and high above a broad
//   wash of magenta and violet, now and then more violet; folds drift along the arcs
//   and brighten where the curtain turns toward us, light drifts up the
//   rays, brightness waves along them, and the whole breathes slowly; over
//   minutes it flares up and dies down, for a while to a faint band. Only
//   light is added: under and between the curtains the sky goes on as it is,
//   stars and Milky Way included,
// - the land in layers: two ranges of alpine mountains, their skylines
//   ridged noise at several scales, so the peaks come to sharp points over
//   concave flanks with lesser tops and ragged detail on the heights, the
//   back range taller and paler in the haze; backlit by the aurora behind
//   them, near silhouettes rimmed with light along their ridges, the faces
//   toward us dim, a little less so on one side of the crest leaning down
//   from each summit; snow above a ragged snowline, lower in
//   the gullies, broken by ribs of rock down the fall lines; a forest line
//   of spruce on dark hills, rimmed by the light behind; a calm lake in
//   front mirroring the land, the snow on the peaks and the glow over the
//   horizon, drawn out a little and wavering on slow swells drifting past
//   each other, with fine wavelets rolling in, their crests catching the
//   glow, and under a bright curtain a patchy path of green glitter; a snowy bank with tall spruces in the left
//   corner, a low one in the right,
// - all of it behind text, never over it, with a dark seam around every
//   letter (four reads), so text stays as readable as without the effect.
// Text never moves and keeps its colors.
// The cursor (cursor/shimmer.glsl) is a see-through pane of aurora green:
// its light comes tagged (see "Cursor light" below), so the sky shows
// through it and its shimmer lies over the scene, not on a dark seam.

const vec3 SKY_TOP = vec3(0.007, 0.006, 0.022);
const vec3 SKY_LOW = vec3(0.013, 0.021, 0.04);
const vec3 GREEN = vec3(0.22, 1.0, 0.42);
const vec3 MAGENTA = vec3(0.8, 0.18, 0.62);
const vec3 VIOLET = vec3(0.48, 0.2, 0.95);
const vec3 FRINGE = vec3(0.95, 0.25, 0.55); // the nitrogen fringe under bright folds
const float AURORA = 0.46; // brightness of the curtains
const float VEIL = 0.16; // and of the soft veil of light around them
const float STARS = 0.75;
const float MILKY_WAY = 0.17;
const float MARK_LIT = 0.3;
const float MARK_GLOW = 0.4;
const float SEAM = 1.6; // the dark seam around letters, in pixels of a 1x screen
const float TAU = 6.2831853;

// The land, in shares of the screen's height from the bottom
const float PLAIN = 0.1; // the lake's far shore
const float HILLS = 0.103; // the forest's hills, at their lowest
const float MOUNTAINS = 0.11; // the ranges' foot
const vec3 HAZE = vec3(0.014, 0.022, 0.038); // the far range, in the night's haze
const vec3 HILL = vec3(0.002, 0.003, 0.006); // the hills and their forest
const vec3 NEAR = vec3(0.0015, 0.002, 0.004); // the bank and its trees
const vec3 WATER = vec3(0.004, 0.006, 0.011);
const vec3 SNOW = vec3(0.6, 0.7, 0.85);

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const float CURSOR_HEIGHT_1X = 26.4;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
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

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Value noise along a line, and how fast it changes (per unit of x).
vec2 noise1(float x, float seed) {
    float i = floor(x), f = fract(x);
    float a = hash(vec2(i, seed)), b = hash(vec2(i + 1.0, seed));
    float u = f * f * (3.0 - 2.0 * f);
    return vec2(mix(a, b, u), (b - a) * 6.0 * f * (1.0 - f));
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Marked text" in
// aoc.glsl, where this comes from. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Here marked letters are told from the five reads the seam around letters
// takes anyway, no more: this pixel and the four beside it (markFit).
const bool ACCENTS = true;
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);

// Cursor light: the cursor stage (cursor/shimmer.glsl) hands its light on
// over empty background as pixels no app draws, color without coverage
// (premultiplied, rgb above alpha), so it can be told from text: the scene
// goes under it, and it does not count as text for the seam.
const float TAG = 1.5 / 255.0;
bool tagged(vec4 P) {
    return max(P.r, max(P.g, P.b)) > P.a + TAG;
}
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied);
// cursor light read as the empty background it lies on.
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    vec4 P = texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
    return tagged(P) ? vec4(0.0) : P;
}

// Off the line from the background to a marker, at most (in 0..1): rounding
// leaves under one step of 255; a theme color's few steps of blue, at half
// coverage, still over two.
const float MARK_OFF_LINE = 1.8 / 255.0;

// Whether a pixel is a marker's color blended with the background: on the line
// between them, at least half covered (so rounding can't hide the few steps of
// blue that tell a marker from its theme color). A letter's stems and its soft
// edges, also on thin strokes, which have no pixel of the marker's own color.
bool isMarker(vec4 P) {
    vec3 bg = iBackgroundColor;
    vec3 d = P.rgb + bg * (1.0 - P.a) - bg; // as shown, from the background
    if (dot(d, d) < 0.0025) return false; // the background: most pixels
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec3 e = MARKERS[i] / 255.0 - bg;
        float a = dot(d, e) / dot(e, e);
        if (a >= 0.5 && a <= 1.02 && length(d - a * e) < MARK_OFF_LINE) return true;
    }
    return false;
}

// Marked coverage of the pixel P over its background B (both premultiplied,
// as they come): P lies on the line from B to a marker's color as far as
// marked text covers it (Ghostty blends a letter's edges along that line,
// see aoc.glsl). rgb the marker's color times that, a the coverage; zero
// where P is no such blend. So a letter's soft edges count, not only its
// stems, and every pixel is told on its own.
// The theme colors the markers imitate, in the same order (as acid.glsl
// keeps them): ordinary text in one of them can land within MARK_FIT of
// the marker's line, but fits its own better.
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 167.04), // #a6e3a1 green
    vec3(206.64, 213.71, 241.39), // #cdd6f4 text
    vec3(145.85, 178.78, 244.37), // #89b4fa blue
    vec3(245.12, 226.81, 180.91), // #f9e2af yellow
    vec3(181.83, 189.68, 249.02)  // #b4befe lavender
);
const float MARK_FIT = 1.2; // how far off the line a pixel may be, in steps of 255 (as aoc.glsl)
const float MARK_MIN = 0.55; // coverage below which a marker is not told: below 0.3 it looks like its
                             // theme color, and below about half like dim text (overlay0 #6c7086 is
                             // text #cdd6f4 at 46% over the tmux bar #181825, on the very same line)
vec4 markFit(vec4 P, vec4 B) {
    vec4 q = P - B;
    vec4 best = vec4(0.0);
    // over glass, alpha alone gives the coverage (markers are opaque): most pixels end here
    if (B.a < 0.999 && q.a < MARK_MIN * (1.0 - B.a)) return best;
    if (dot(q, q) < 1e-5) return best;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = vec4(MARKERS[i] / 255.0, 1.0) - B;
        float c = dot(q, d) / max(dot(d, d), 1e-6);
        if (c < MARK_MIN || c > 1.02 || c <= best.a) continue;
        vec4 off = (q - c * d) * 255.0;
        float miss = dot(off, off);
        if (miss >= MARK_FIT * MARK_FIT) continue;
        vec4 t = vec4(MIMICS[i] / 255.0, 1.0) - B;
        vec4 offT = (q - clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.02) * t) * 255.0;
        if (dot(offT, offT) <= miss) continue;
        best = vec4(MARKERS[i] / 255.0 * min(c, 1.0), min(c, 1.0));
    }
    return best;
}

// ---------- end of marked text ----------

// How much of a color is text rather than background or a panel close to it.
float inkOf(vec3 c) {
    return smoothstep(0.06, 0.22, distance(c, iBackgroundColor));
}
vec3 overBackground(vec4 c) {
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// A phase that turns n whole times in the wrapped clock's 600 s, so nothing
// jumps when it wraps.
float turns(float n, float time) {
    return TAU * n * time / 600.0;
}
// A point on a circle in noise space: motion that comes round in the
// wrapped clock, so nothing jumps when it wraps.
vec2 orbit(float time, float n, float radius) {
    float a = turns(n, time);
    return radius * vec2(cos(a), sin(a));
}

// ---------- the aurora ----------
// How much the aurora leans to violet: now and then, for a minute or two,
// more of it (the cursor stage follows the same clock).
float violetDrift(float time) {
    return smoothstep(0.55, 0.95, 0.5 + 0.35 * sin(turns(1.0, time) + 2.0) + 0.15 * sin(turns(3.0, time) + 0.5));
}

// How active the aurora is: it flares up and dies down over minutes, and
// for a while it is only a faint band.
float activity(float time) {
    float a = 0.5 + 0.32 * sin(turns(2.0, time) + 0.6) + 0.18 * sin(turns(5.0, time) + 2.1);
    return mix(0.4, 1.0, smoothstep(0.1, 0.6, a)); // fainter for about two minutes in ten
}

// Curtain b's coordinate along its arc at x (in screen heights): folds
// travel along it slowly, two waves the opposite ways, and where it bunches
// up the curtain turns toward us and we look through more of it: `fold` is
// that brightening (1 where it lies flat).
float arc(float x, float fb, float time, out float fold) {
    float k1 = 2.3 + 0.9 * fb, k2 = 5.3 + 1.1 * fb;
    float a1 = x * k1 - turns(3.0 + fb, time) + fb * 1.7;
    float a2 = x * k2 + turns(5.0 - fb, time) + fb * 4.1;
    float slope = 1.0 + 0.62 * cos(a1) + 0.24 * cos(a2); // never below 0.14: it bunches, never turns back
    fold = mix(1.0, 1.3 / (0.3 + slope), 0.7);
    return x + 0.62 / k1 * sin(a1) + 0.24 / k2 * sin(a2);
}

// What curtain fb is at x is the same down the column, so a 2x2 block works
// it out once, each of its pixels a quarter (see mainImage): a row per
// curtain, and in it one pixel `half` 0, the noise and the two waves that
// bend its lower edge and the noise that breaks it up, the other half 1,
// the noises of its rays (coarse and fine) and the two waves of its
// brightness. s: the place along its arc (see arc()).
vec4 curtainHalf(float s, float fb, float half_, float time) {
    vec2 o = orbit(time, 1.0 + fb, 1.0); // the noise drifting
    bool edge = half_ < 0.5;
    vec2 k = edge ? vec2(1.6 + 0.5 * fb, 3.7) : vec2(2.6, 1.1);
    vec2 ph = edge ? vec2(turns(2.0 + fb, time) + fb * 3.0, fb * 1.3 - turns(3.0, time))
                   : vec2(fb * 2.0 - turns(4.0 + fb, time), fb * 4.0 - turns(3.0 - fb, time));
    vec2 n1 = edge ? vec2(s * 2.2, fb * 7.0) + 1.2 * o : vec2(s * 30.0, fb * 11.0) + 2.0 * o;
    vec2 n2 = edge ? vec2(s * 1.3 + fb * 5.0, 9.0) + 0.7 * o : vec2(s * 95.0, 3.0 + fb * 5.0) + o;
    return vec4(noise(n1), noise(n2), sin(s * k.x + ph.x), sin(s * k.y + ph.y));
}

// Curtain fb from its two halves (see curtainHalf): x its lower edge (from
// the top, 0..1), in the upper half of the sky, near level, curving and
// folding gently; y its brightness there: waves drifting along it, a
// brighter surge now and then, its breathing, its folds and the aurora's
// activity; z how much of it is there: not one unbroken band, it thins out
// and breaks, more so while quiet; w its rays. In `more` its fine rays and
// its hue up high (with the surge).
vec4 curtainFrom(vec4 h0, vec4 h1, float fb, float fold, float act, float time, out vec2 more) {
    float edge = 0.45 - 0.14 * fb + 0.035 * h0.z + 0.022 * h0.w + 0.06 * (h0.x - 0.5);
    float quiet = 1.0 - act;
    float cover = smoothstep(0.05 + 0.15 * quiet, 0.6 + 0.1 * quiet, h0.y);
    float wave = 0.65 + 0.35 * h1.z;
    float surge = pow(0.5 + 0.5 * h1.w, 6.0);
    float breath = 0.8 + 0.2 * sin(turns(3.0 + fb, time) + fb * 2.5);
    more = vec2(h1.y, 0.5 + 0.5 * h1.w);
    return vec4(edge, (wave + 0.8 * surge) * breath * fold * act, cover, h1.x);
}

// Both curtains in a column (see curtainHalf).
struct Curtains {
    vec4 c0, c1;
    vec2 m0, m1;
};

// The aurora's light falling on the land: its lower curtain's glow there
// and some of the upper one's, without their rays.
float auroraGlow(Curtains k) {
    return 0.6 * k.c0.y + 0.3 * k.c1.y;
}

// Curtain fb's light at the pixel, v from the top (0..1); aurora() both.
vec3 curtainLight(float v, Curtains k, float fb, float time) {
    vec3 light = vec3(0.0);
    float vt = violetDrift(time);
    {
        vec4 c = fb < 0.5 ? k.c0 : k.c1;
        vec2 m = fb < 0.5 ? k.m0 : k.m1;
        float d = c.x - v; // above the edge: positive
        float pulse = c.y * c.z;
        float near_ = 1.0 - 0.4 * fb;
        vec3 top = mix(MAGENTA, VIOLET, m.y) * (0.75 + 0.35 * vt);
        // a wide soft veil of its light, across its breaks too: below the
        // edge gone within a tenth of the screen, above within a third, green
        // turning violet high up; the sky shows through it
        float veil = (d < 0.0 ? exp(d / 0.08) : exp(-d / 0.3)) * c.y * (0.45 + 0.55 * c.z);
        light += mix(GREEN, top, smoothstep(0.05, 0.45, d) * (0.6 + 0.4 * vt)) * veil * VEIL * near_;
        // high above it a broad wash of magenta and violet, more of it now and then
        light += top * smoothstep(0.08, 0.4, d) * exp(-max(d - 0.4, 0.0) / 0.3) * c.y * (0.05 + 0.07 * vt) * near_;
        // under the edge a glow of it, fading within a little way
        if (d < -0.012) {
            // and under the brightest folds, a thin magenta fringe
            float fringe = smoothstep(-0.03, -0.008, d) * max(pulse - 1.2, 0.0);
            light += (GREEN * 0.06 * exp((d + 0.012) / 0.05) * pulse + FRINGE * fringe * 0.4) * near_;
            return light * AURORA;
        }
        // above it: a bright band at the edge, gone within a quarter of the
        // screen; the strongest rays reach higher, each on its own
        float r = c.w;
        float ray = smoothstep(0.45, 0.85, r);
        float dd = max(d, 0.0);
        float lower = smoothstep(-0.012, 0.005, d);
        float body = lower * (0.9 * exp(-dd / 0.022) + 0.65 * ray * exp(-dd / (0.07 + 0.2 * ray)))
                   + 0.04 * (1.0 - lower);
        if (body < 0.01) return light * AURORA;
        float rays = 0.3 + 1.1 * r * r + 0.35 * mix(m.x, 0.5, fb); // the far one too far for fine rays
        // light drifting slowly up the rays, each ray on its own phase
        rays *= 0.86 + 0.14 * sin(d * 30.0 - turns(36.0 + 6.0 * fb, time) + r * 9.0);
        // green at the edge, a muted magenta to violet higher up, the hue
        // drifting, and now and then more violet
        vec3 col = mix(GREEN, top, smoothstep(0.04 - 0.02 * vt, 0.26, d));
        // under the brightest folds, a thin magenta fringe
        float fringe = smoothstep(-0.03, -0.008, d) * smoothstep(0.004, -0.008, d) * max(pulse - 1.2, 0.0);
        light += (col * body * rays * pulse + FRINGE * fringe * 0.4) * near_;
    }
    return light * AURORA;
}
vec3 aurora(float v, Curtains k, float time) {
    return curtainLight(v, k, 0.0, time) + curtainLight(v, k, 1.0, time);
}

// ---------- the sky ----------
// A layer of stars: one cell per pixel asked, the cells turned by `angle` so
// layers never line up, a star in some of them (`density`, more in clusters),
// placed freely in its cell's middle half, of a magnitude that leaves most
// faint and a few bright. q in pixels of a 1x screen; low 0 high up, 1 at
// the horizon (more twinkle).
vec3 starLayer(vec2 q, float cell, float angle, float density, float bright, float seed,
               float low, float time) {
    vec2 r = mat2(cos(angle), sin(angle), -sin(angle), cos(angle)) * q;
    vec2 c = floor(r / cell) + seed;
    float hc = hash(c); // its presence, and spread out, its magnitude, color and beat
    if (hc > density) return vec3(0.0);
    vec2 at = (floor(r / cell) + 0.25 + 0.5 * vec2(hash(c + 3.1), hash(c + 5.7))) * cell;
    float m = fract(hc * 7919.37);
    m = m * m * m * m; // many faint, few bright
    float d = distance(r, at);
    float size = 0.5 + 0.6 * m;
    // most of the cell is too far from it to see any of its light: past
    // where its core and its halo fade below 0.004
    if (d > max(2.6 * size, (1.2 + 2.5 * m) * log(max(35.0 * bright * m, 1.0)))) return vec3(0.0);
    float glow = exp(-d * d / (size * size)) + bright * m * 0.14 * exp(-d / (1.2 + 2.5 * m));
    if (glow < 0.004) return vec3(0.0);
    // color by temperature: blue-white to orange, most near white
    float temp = fract(hc * 3967.71);
    vec3 col = temp < 0.3 ? mix(vec3(0.7, 0.8, 1.0), vec3(0.9, 0.93, 1.0), temp / 0.3)
             : temp < 0.8 ? mix(vec3(0.95, 0.95, 1.0), vec3(1.0, 0.93, 0.82), (temp - 0.3) / 0.5)
             : mix(vec3(1.0, 0.85, 0.66), vec3(1.0, 0.7, 0.5), (temp - 0.8) / 0.2);
    // twinkling: two beats of their own, more of it near the horizon
    float h = fract(hc * 1013.13);
    float tw = sin(turns(floor(250.0 + 500.0 * h), time) + h * 40.0)
             * sin(turns(floor(30.0 + 60.0 * fract(h * 7.3)), time) + h * 13.0);
    tw = 1.0 + (0.12 + 0.4 * low) * step(0.4, h) * tw;
    return col * (0.1 + bright * m) * glow * tw;
}

// Four random numbers at once ("hash without sine", Dave Hoskins).
vec4 hash4(vec2 p) {
    vec4 p4 = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    p4 += dot(p4, p4.wzxy + 33.33);
    return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

// The Milky Way: a faint band across the sky, a dust of countless tiny
// stars over a soft glow, both clumpy, split by dark dust lanes. f1 in
// pixels of a 1x screen, H the screen's height in them; returns its light,
// and in `band` how near its middle (for the stars it gathers).
vec3 milkyWay(vec2 f1, float H, float aspect, out float band) {
    vec2 p = f1 / H;
    vec2 a = vec2(0.12 * aspect, 1.05), b = vec2(0.92 * aspect, -0.15);
    vec2 dir = normalize(b - a);
    vec2 q = p - a;
    float along = dot(q, dir), across = dot(q, vec2(-dir.y, dir.x));
    // a gentle arch, not a ruler line
    across += 0.05 * (along - 0.9) * (along - 0.9) - 0.04 + 0.015 * sin(along * 3.1 + 1.3);
    // its core, low over the mountains: wide and bright, the band thinning
    // and fading away from it, up the sky
    float bulge = exp(-(along - 0.4) * (along - 0.4) / 0.12);
    float w = 0.1 + 0.09 * bulge;
    float x = across / w;
    band = exp(-x * x) * (0.45 + 0.55 * bulge + 0.3 * smoothstep(1.6, 0.9, along));
    if (band < 0.06) return vec3(0.0); // too faint to see past there
    // star clouds strung along it, not blobs
    float clumps = noise(vec2(along * 5.0, x * 1.3)) * (0.7 + 0.3 * noise(vec2(along * 17.0, x * 3.0) + 4.4));
    // the great rift: a dark lane running along it off its middle,
    // wandering, torn at the edges, splitting the core, broken further out
    float ld = (x - 0.25 + 0.5 * (noise1(along * 7.0, 2.0).x - 0.5) - 0.3 * (clumps - 0.5)) / (0.16 + 0.12 * bulge);
    float lane = exp(-ld * ld) * mix(smoothstep(-0.4, 0.5, sin(along * 6.0 + 2.0 * sin(along * 2.3))), 1.0, bulge);
    float thick = (band - 0.06) / 0.94 * (0.3 + 1.1 * clumps * clumps) * (1.0 - 0.8 * lane);
    // its colors: a warm golden core, bluish to violet at its edges, and
    // small knots of rose glowing gas along the lanes
    float core = band * clumps * (0.4 + 0.8 * bulge);
    vec3 tint = mix(mix(vec3(0.35, 0.45, 0.95), vec3(0.6, 0.4, 0.9), smoothstep(0.3, 0.7, noise1(along * 3.0, 5.0).x)),
                    vec3(1.0, 0.8, 0.55), smoothstep(0.15, 0.7, core));
    float knots = band * (1.0 - lane) * clumps;
    knots = knots > 0.05 ? knots * smoothstep(0.62, 0.85, noise(vec2(along * 70.0, x * 20.0) + 9.1)) : 0.0;
    vec3 glow = tint * thick * (1.2 + 1.3 * bulge) + vec3(1.0, 0.3, 0.5) * knots * 0.8;
    // the dust of stars: one tiny faint star in many cells of 2.5 px, more
    // of them where the band is thick
    vec2 c = floor(f1 / 2.5);
    vec4 h = hash4(c + 71.0);
    vec2 o = (c + 0.2 + 0.6 * h.xy) * 2.5 - f1;
    float dust = h.z > 1.0 - 0.5 * thick ? exp(-dot(o, o) * 1.6) * (0.2 + 0.8 * h.w * h.w * h.w) : 0.0;
    return (glow + vec3(0.8, 0.84, 1.0) * dust * 2.6) * MILKY_WAY;
}

// Now and then: a satellite crossing slowly (one every two minutes, most
// times), a shooting star (about one every 40 s).
vec3 skyTraffic(vec2 f1, vec2 res1, float time, float ps) {
    vec3 light = vec3(0.0);
    float k = floor(time / 120.0), lt = time - k * 120.0;
    if (lt < 80.0) {
        vec4 h = hash4(vec2(k, 3.7)); // whether one comes, where it starts and ends, which way
        if (h.x < 0.8) {
            float u = lt / 80.0;
            vec2 at = vec2(mix(-20.0, res1.x + 20.0, h.w < 0.5 ? u : 1.0 - u),
                           res1.y * mix(0.05, 0.45, mix(h.y, h.z, u)));
            float d = distance(f1, at);
            if (d < 4.0) light += vec3(0.85, 0.9, 1.0) * 0.32 * exp(-d * d / 0.5) * (0.85 + 0.15 * sin(lt * 1.3));
        }
    }
    // a shooting star: about one every 40 s (none in some), quick, under a
    // second: it lights up, streaks down the sky at an even speed, flares
    // and burns out; every bit of its path glows as the head passes and
    // fades within a moment, so the trail behind it trails off, and
    // lingers a breath after the head is gone
    k = floor(time / 40.0);
    vec4 h = hash4(vec2(k, 4.9)); // how long, when, whether, how far
    float dur = mix(0.45, 0.9, h.x);
    lt = time - k * 40.0 - (39.0 - dur) * h.y;
    if (lt > 0.0 && lt < dur + 0.5 && h.z < 0.85) {
        vec4 g = hash4(vec2(k, 9.9)); // where it starts, its angle, which way
        vec2 start = vec2(res1.x * mix(0.1, 0.9, g.x), res1.y * mix(0.03, 0.35, g.y));
        float ang = mix(0.6, 1.25, g.z) * (g.w < 0.5 ? 1.0 : -1.0);
        vec2 dir = vec2(sin(ang), cos(ang)); // downward, slanting, some near level
        float speed = res1.y * mix(0.22, 0.4, h.w) / dur;
        float head = speed * min(lt, dur);
        vec2 q = f1 - start;
        float a = dot(q, dir), perp = dot(q, vec2(-dir.y, dir.x));
        if (a > 0.0 && a < head + 2.0 && abs(perp) < 4.0) {
            float v = min(a, head) / speed / dur; // when the head passed here, 0..1
            float age = lt - min(a, head) / speed; // and how long ago
            float b = smoothstep(0.0, 0.25, v) * smoothstep(1.0, 0.85, v) * (1.0 + 1.3 * exp(-(v - 0.75) * (v - 0.75) / 0.006));
            float tip = exp(-max(a - head, 0.0) * 1.2);
            light += mix(vec3(0.75, 1.0, 0.8), vec3(0.55, 0.8, 0.6), smoothstep(0.0, 0.2, age))
                   * b * tip * exp(-age / 0.09) * exp(-perp * perp / (0.3 + 2.0 * age)) * 0.9;
        }
    }
    return light;
}

// ---------- the land ----------
// Heights above the bottom, in pixels of a 1x screen, at x (also pixels).
// Ridged: sharp where the noise crosses its middle, round where it turns.
vec2 ridge1(float x, float seed) {
    vec2 n = noise1(x, seed);
    float s = n.x > 0.5 ? 1.0 : -1.0;
    return vec2(1.0 - abs(2.0 * n.x - 1.0), -2.0 * s * n.y);
}

// A mountain range's skyline at x: two octaves of ridged noise, squared so
// the peaks come to points over concave flanks, the second adding shoulders
// and lesser tops, a third ragged detail, all of it higher in massifs and
// lower between them. which 0: the back range, tall and wide; 1: the front
// range, lower and closer together. Returns its height, its slope (for the
// lit and shaded faces) and its height above its foot as a share of its
// tallest (for the snow).
vec3 range(float x, float H, float which) {
    bool back = which < 0.5;
    float w = H * (back ? 0.34 : 0.2); // the width of a peak, about
    float tall = H * (back ? 0.3 : 0.1);
    float seed = back ? 11.0 : 23.0;
    float xs = x + (back ? 3000.0 : 0.0);
    float v = xs / (1.5 * w) + seed;
    float massif = mix(0.5, 1.0, smoothstep(-0.8, 0.9, sin(v) + 0.6 * sin(v * 2.3 + 1.7)));
    // ridged multifractal: each finer octave more on the heights, so the
    // peaks get the jagged detail and the valleys stay smooth
    vec2 r1 = ridge1(xs / w, seed);
    vec2 r2 = ridge1(xs / (0.42 * w) + 7.3, seed + 3.0);
    // (the fine ones no finer than a few pixels, on small windows too)
    float w3 = max(0.17 * w, 14.0), w4 = max(0.06 * w, 7.0);
    vec2 r3 = ridge1(xs / w3 + 3.1, seed + 5.0);
    vec2 r4 = ridge1(xs / w4 + 1.7, seed + 9.0);
    float a = r1.x * r1.x;
    float wb = 0.3 + 0.7 * clamp(a * 1.8, 0.0, 1.0);
    float b = r2.x * r2.x * wb;
    float wc = 0.25 + 0.75 * clamp((a + 0.6 * b) * 1.6, 0.0, 1.0);
    float c = r3.x * r3.x * wc;
    float shape = 0.58 * a + 0.27 * b + 0.11 * c + 0.04 * r4.x * wc;
    // the slope of the big shapes (for the faces)
    float slope = 0.58 * 2.0 * r1.x * r1.y / w + 0.27 * wb * 2.0 * r2.x * r2.y / (0.42 * w)
                + 0.11 * wc * 2.0 * r3.x * r3.y / w3;
    float up = massif * shape;
    return vec3(H * MOUNTAINS + tall * up, tall * massif * slope, up);
}

// The hills on the far shore, gentle.
float hillLine(float x, float H) {
    float u = x / H;
    return H * (HILLS + 0.016 * noise(vec2(u * 5.0, 1.3)) + 0.005 * (1.0 + sin(u * 37.0 + 2.0 * sin(u * 13.0))));
}
// The bank in the corners: high on the left, low on the right.
float bankLine(float x, vec2 res1) {
    float u = x / res1.x;
    float left = 0.13 * pow(1.0 - smoothstep(0.0, 0.33, u), 1.6);
    float right = 0.05 * pow(smoothstep(0.82, 1.0, u), 1.4);
    return res1.y * (left + right) + (left + right > 0.002 ? 4.0 * noise(vec2(x * 0.02, 5.1)) - 2.0 : -9.0);
}

// A spruce: q from the foot of its trunk, y up, in pixels of a 1x screen;
// h tall, w wide at the bottom. How far inside its outline the point is
// (negative outside): tiers jagged, each widest at its foot, uneven
// left and right.
float spruce(vec2 q, float h, float w, float seed) {
    if (q.y < 0.0 || q.y > h + 1.0) return -1.0;
    float t = q.y / h;
    float tiers = 5.0 + floor(seed * 5.0);
    float step_ = fract(t * tiers + seed * 3.0);
    float ragged = 0.85 + 0.3 * hash(vec2(floor(t * tiers * 2.0), seed * 50.0 + sign(q.x)));
    float hw = w * 0.5 * pow(max(1.0 - t, 0.0), 1.05) * (1.0 - 0.4 * step_) * ragged;
    hw = max(hw, t < 0.08 ? 0.8 : 0.0); // the trunk
    return hw - abs(q.x);
}

// A row of spruces standing on `base` (pixels above the bottom): trees in
// cells `cell` wide, `lo` to `hi` tall, some cells empty in clearings, none
// outside `span` (pixels across). Returns the most a point is inside any of
// the trees that can reach it: `reach` cells either side (a tree's half
// width plus its shift in its cell must stay within them).
float forest(vec2 p, float base, float cell, float lo, float hi, float seed, vec2 span, int reach) {
    float i0 = floor(p.x / cell);
    float inside = -9.0;
    for (int k = -reach; k <= reach; k++) {
        float i = i0 + float(k);
        vec2 hc = vec2(i, seed);
        float cx = (i + 0.5) * cell;
        float clearing = 0.78 + 0.32 * sin(cx * 0.011 + 3.0 * sin(cx * 0.0047 + seed));
        if (hash(hc) > clearing || cx < span.x || cx > span.y) continue;
        float h = mix(lo, hi, hash(hc + 1.3));
        float x = cx + (hash(hc + 2.7) - 0.5) * cell * 0.5;
        inside = max(inside, spruce(vec2(p.x - x, p.y - base + 1.0), h, h * mix(0.3, 0.4, hash(hc + 4.1)), hash(hc + 5.9)));
    }
    return inside;
}

// A range's own light at Y, under its skyline r (see range()): backlit by
// the aurora behind it, the faces toward us dim, those turned left (the
// skyline rising) a little less so, the line between them wandering down
// from each summit, all of it fading lower down, into the haze; snow above
// a ragged snowline, which is lower in the gullies and broken by ribs of
// rock running down the fall lines; a rim of light along the ridge.
vec3 mountainLight(float x, float Y, vec3 r, float H, float which, float glow) {
    float seed = 5.0 + which * 17.0;
    float tall = H * (which < 0.5 ? 0.3 : 0.1);
    float depth = max(r.x - Y, 0.0); // (0 on the skyline's smoothed edge)
    // the crest from each summit comes down toward us leaning and
    // wandering: the faces are those of the skyline a little to the side,
    // further the lower
    float lean = 0.35 + 0.3 * (noise(vec2(x / 70.0, Y / 60.0) + seed) - 0.5);
    float face = clamp(range(x - (which < 0.5 ? 3000.0 : 0.0) + lean * depth, H, which).y * 2.0, -1.0, 1.0);
    // the fall lines lean away from the summit
    vec2 q = vec2((x + face * depth * 0.7) / 9.0, Y / 46.0 + seed);
    float ribs = noise(q);
    float lit = mix(0.55, 1.0, smoothstep(-0.3, 0.3, face));
    lit = mix(lit, 0.75, smoothstep(0.1, 0.6, depth / tall));
    // (backlit: the light from the sky behind, so the faces toward us dim,
    // brighter high up, where they see more of the sky)
    lit *= 0.5 + 0.5 * exp(-depth / (0.35 * tall));
    // snow: high up, deeper into the gullies, not on the ribs
    float line = H * MOUNTAINS + tall * (0.3 + 0.12 * (r.z - 0.5)) - 40.0 * (ribs - 0.5) - 0.25 * depth * (ribs - 0.3);
    float snow = smoothstep(line - 2.0, line + 2.0, Y) * smoothstep(0.3, 0.42, ribs + 0.15 * r.z);
    vec3 snowCol = mix(SNOW, GREEN, 0.25) * (0.03 + 0.05 * glow) * lit;
    vec3 rock = mix(SNOW, GREEN, 0.2) * (0.002 + 0.004 * glow) * lit;
    // and the ridge rimmed by the light behind it, brightest on snow
    float rim = exp(-depth / 2.0) * (0.6 + 0.4 * snow) + 0.25 * exp(-depth / 10.0);
    return mix(rock, snowCol, snow) + mix(GREEN, SNOW, 0.35) * rim * (0.02 + 0.08 * glow);
}

// The backdrop (opaque, shown also in the seam around text) and the scene's
// light (only where no text is near): sky, aurora, stars, the land. rb, rf:
// the back and front ranges' skylines in this column (see range()).
// The aurora's glow low over the horizon, an airglow green.
vec3 horizonGlow(float Y, float H, float glow) {
    return GREEN * (0.015 + 0.06 * glow) * exp(-max(Y - H * MOUNTAINS, 0.0) / (0.16 * H));
}

void world(vec2 uv, vec2 f1, vec2 res1, float time, float ps, bool lit, Curtains k, vec3 rb, vec3 rf, vec3 a,
           out vec3 base, out vec3 light) {
    float H = res1.y;
    float x = f1.x, Y = H - f1.y; // pixels above the bottom
    float glow = auroraGlow(k);
    // the sky, and the glow of the aurora low over the horizon
    vec3 sky = mix(SKY_TOP, SKY_LOW, uv.y) + horizonGlow(Y, H, glow);
    light = vec3(0.0);
    base = sky;
    float far = max(rb.x, rf.x);
    // the bank and its tall spruces in the corners, nearest and darkest
    if (Y < H * 0.13 + 120.0 && (x < res1.x * 0.36 || x > res1.x * 0.8)) {
        float bank = bankLine(x, res1);
        if (bank > -5.0 && Y < bank + 120.0) {
            float big = Y < bank ? 1.0 : forest(vec2(x, Y), bank, 26.0, 45.0, 115.0, 3.0, x < res1.x * 0.5 ? vec2(-30.0, res1.x * 0.2) : vec2(res1.x * 0.93, res1.x + 30.0), 2);
            if (big > -1.0) {
                float cover = clamp(big * ps + 0.5, 0.0, 1.0);
                base = mix(base, NEAR, cover);
                if (lit) {
                    // snow on the bank, catching a little of the aurora; a rim of light along the trees
                    float snowy = smoothstep(-10.0, -1.0, Y - bank) * 0.5 + 0.5 * noise(vec2(x * 0.05, Y * 0.2));
                    light += Y < bank ? mix(SNOW, GREEN, 0.3) * (0.008 + 0.03 * glow) * snowy
                                      : GREEN * 0.06 * glow * exp(-big * 0.8) * cover;
                }
                if (cover >= 1.0) return;
            }
        }
    }
    float plain = H * PLAIN;
    if (Y < plain) {
        // the lake, calm, slow swells drifting across it: it mirrors the
        // land behind it, the snow on the peaks and the low sky with the
        // aurora's glow, more of it far off, where we look across it
        float z = plain - Y; // below the far shore
        float d = z + 20.0;
        // (in perspective: the swells wide and flat, smaller far off; two
        // trains of them drifting past each other, the cheap old trick for
        // water that moves without going anywhere)
        vec2 g = vec2((x - 0.5 * res1.x) * 2.0 / d, 800.0 / d);
        float wave = noise(g + orbit(time, 9.0, 2.2)) + noise(g * vec2(1.9, 1.6) + vec2(7.3, 2.1) - orbit(time, 7.0, 2.6)) - 1.0;
        // and fine wavelets riding on them, rolling slowly toward us
        float lets = sin(g.y * 9.0 + 6.0 * wave - turns(100.0, time));
        // the mirror image, drawn out a little toward us and wavering
        float Ym = plain + z * 1.7 + (wave + 0.4 * lets) * (0.5 + 0.045 * z); // where the mirror looks
        float fres = mix(0.8, 0.45, z / plain) * smoothstep(0.0, 1.5, z);
        vec3 mirror, shine = vec3(0.0);
        if (Ym < hillLine(x, H)) mirror = HILL;
        else if (Ym < far) {
            bool front = Ym < rf.x;
            mirror = front ? HAZE * 0.8 : mix(HAZE, SKY_LOW, 0.35);
            if (lit) shine = front ? mountainLight(x, Ym, rf, H, 1.0, glow) : mountainLight(x + 3000.0, Ym, rb, H, 0.0, glow) * 0.8;
        } else {
            mirror = mix(SKY_TOP, SKY_LOW, 1.0 - Ym / H) + horizonGlow(Ym, H, glow);
            if (lit) shine = aurora(1.0 - Ym / H, k, time);
        }
        // and a sheen of the glow over the horizon, catching on the swells
        float sheen = 1.0 + 0.45 * wave + 0.2 * lets;
        base = (mix(WATER, mirror, fres) + horizonGlow(far, H, glow) * 0.35 * (0.6 + 0.4 * fres)) * sheen;
        light = shine * fres * 0.8 * sheen;
        if (lit) {
            // the crests of the wavelets catching the glow, a glint here and there
            light += horizonGlow(far, H, glow) * 0.5 * smoothstep(0.6, 1.0, lets) * smoothstep(0.0, 0.3, wave);
            // and under a bright curtain a path of glimmer on the water, its
            // light broken on the wavelets, sparkling, longer as it flares
            float spark = noise(g * vec2(2.3, 3.1) + orbit(time, 37.0, 1.3));
            float glimmer = smoothstep(0.7, 0.98, lets * 0.5 + 0.5) * smoothstep(0.55, 0.85, spark + 0.3 * wave);
            float path = smoothstep(0.35, 0.8, glow) * exp(-z / (0.3 * plain + 0.5 * plain * glow))
                       * smoothstep(0.55, 0.85, noise(vec2(x / 90.0, 3.0) + orbit(time, 2.0, 0.8)));
            light += mix(GREEN, VIOLET, 0.3 * violetDrift(time)) * glimmer * path * 0.3;
        }
        return;
    }
    // the ranges' skyline smoothed over a pixel
    float cover = clamp((far - Y) * ps + 0.5, 0.0, 1.0);
    vec3 mBase = vec3(0.0), mLight = vec3(0.0);
    if (Y < max(far + 1.0, H * 0.135 + 30.0)) {
        // the hills on the far shore, dark, with their forest line, rimmed by
        // the light behind
        float hill = hillLine(x, H);
        float rim = 0.0;
        bool wooded = Y < hill;
        if (!wooded && Y < hill + 30.0) {
            float f = forest(vec2(x, Y), hill - 4.0, 6.0, 11.0, 26.0, 7.0, vec2(-1e9, 1e9), 1);
            wooded = f > 0.0;
            rim = exp(-f * 0.9);
        }
        if (wooded) {
            base = HILL;
            if (lit) light += GREEN * 0.045 * glow * rim;
            return;
        }
        if (cover > 0.0) {
            // the ranges in the haze: the front one where it stands, else the
            // back one, paler; their feet fading into the glow over the shore
            bool front = Y < rf.x;
            mBase = mix(front ? HAZE * 0.8 : mix(HAZE, sky, 0.35), sky, 0.25 * smoothstep(H * 0.2, H * 0.06, Y));
            if (lit) mLight = front ? mountainLight(x, Y, rf, H, 1.0, glow) : mountainLight(x + 3000.0, Y, rb, H, 0.0, glow) * 0.8;
            if (cover >= 1.0) {
                base = mBase;
                light = mLight;
                return;
            }
        }
    }
    base = mix(base, mBase, cover);
    if (!lit) return;
    // the sky's light: aurora, Milky Way, stars, now and then something passing
    float aspect = res1.x / res1.y;
    float low = smoothstep(0.35, 0.95, uv.y);
    float band;
    vec3 sky2 = milkyWay(f1, H, aspect, band);
    // gathered in loose clusters (the field changes slowly against a star's
    // size; waves, cheaper than noise and as good at this scale)
    vec2 cq = f1 / 130.0;
    float cluster = 0.5 + 0.5 * sin(cq.x * 1.7 + 1.9 * sin(cq.y * 1.3 + 0.7)) * sin(cq.y * 2.1 + 1.4 * sin(cq.x * 0.9 + 2.0));
    cluster = 0.35 + 1.3 * cluster * cluster;
    // (never a star in every cell: that would show the cells' grid)
    vec3 stars = starLayer(f1, 9.0, 0.0, min((0.18 + 0.45 * band) * cluster, 0.4), 0.0, 0.0, low, time) * 0.8
               + starLayer(f1, 23.0, 0.61, min((0.42 + 0.2 * band) * cluster, 0.6), 0.6, 17.0, low, time)
               + starLayer(f1, 67.0, -0.37, 0.5 * cluster, 1.6, 41.0, low, time);
    // dimmer low down (more air), and where the aurora outshines them
    float seen = (1.0 - 0.6 * low) * (1.0 - 0.5 * clamp(dot(a, vec3(0.3, 0.6, 0.1)) * 4.0, 0.0, 1.0));
    light = a + (sky2 + stars * STARS) * seen + skyTraffic(f1, res1, time, ps);
    light = mix(light, mLight, cover);
}

vec3 markInside(vec3 own, vec2 uv, vec2 f1, vec2 res1, Curtains k, float time) {
    vec3 a = aurora(min(uv.y, 0.55), k, time);
    vec3 tint = mix(GREEN, VIOLET, 0.5 + 0.5 * sin(f1.x / res1.y * 2.6 - turns(9.0, time)));
    return mix(own, tint, 0.5) * MARK_LIT * (0.7 + 0.6 * clamp(length(a) * 2.0, 0.0, 1.0));
}
vec3 markAround(vec3 own, vec2 uv, vec2 f1, vec2 res1, float time) {
    vec3 tint = mix(GREEN, VIOLET, 0.5 + 0.5 * sin(f1.x / res1.y * 2.6 - turns(9.0, time)));
    return tint * MARK_GLOW * (0.75 + 0.25 * sin(turns(60.0, time) + uv.x * 3.0));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    float ps = pixelScale();
    vec2 f1 = fragCoord / ps; // sizes are in pixels of a 1x screen
    vec2 res1 = res / ps;
    float time = mod(iTime, 600.0);
    vec3 bg = iBackgroundColor;
    float dark = 1.0 - smoothstep(0.35, 0.6, dot(bg, vec3(0.299, 0.587, 0.114)));

    // the two curtains in this column (see curtainHalf): each pixel of a
    // 2x2 block works out a quarter, and the block shares them through the
    // derivatives (as matrix.glsl does), here, where all four pixels run it
    float act = activity(time);
    vec2 par = mod(floor(fragCoord), 2.0); // column and row in the block
    vec2 side = vec2(par.x == (dFdx(par.x) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0,
                     par.y == (dFdy(par.y) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0);
    float fold;
    float s = arc(f1.x / res1.y, par.y, time, fold);
    vec4 half_ = curtainHalf(s, par.y, par.x, time);
    vec4 beside = half_ + side.x * dFdx(half_);
    vec2 more;
    bool first = par.x < 0.5;
    vec4 own = curtainFrom(first ? half_ : beside, first ? beside : half_, par.y, fold, act, time, more);
    vec4 other = own + side.y * dFdy(own);
    vec2 moreOther = more + side.y * dFdy(more);
    Curtains k; // (no ?: between structs: WebGL, the FX page's preview, refuses it)
    if (par.y < 0.5) k = Curtains(own, other, more, moreOther);
    else k = Curtains(other, own, moreOther, more);
    // the two mountain ranges' skylines in this column, the same way: each
    // row works out one; only in blocks where any pixel is low enough for
    // them (the whole block takes the branch, so it may share in it)
    float low = step(res1.y - f1.y, res1.y * (MOUNTAINS + 0.3) + 2.0);
    low = max(low, low + side.x * dFdx(low));
    low = max(low, low + side.y * dFdy(low));
    vec3 rb = vec3(0.0), rf = vec3(0.0);
    if (low > 0.5) {
        vec3 rOwn = range(f1.x, res1.y, par.y);
        vec3 rOther = rOwn + side.y * dFdy(rOwn);
        rb = par.y < 0.5 ? rOwn : rOther;
        rf = par.y < 0.5 ? rOther : rOwn;
    }
    // the curtains' light at this pixel the same way, where the sky shows in
    // the block: each row works out one curtain, the other comes from the
    // row beside it (a pixel off, which nothing shows)
    float open_ = step(max(rb.x, rf.x), res1.y - f1.y + 1.0);
    open_ = max(open_, open_ + side.x * dFdx(open_));
    open_ = max(open_, open_ + side.y * dFdy(open_));
    vec3 a = vec3(0.0);
    if (open_ > 0.5) {
        vec3 aOwn = curtainLight(uv.y, k, par.y, time);
        a = aOwn + max(aOwn + side.y * dFdy(aOwn), 0.0);
    }

    // the cursor stage's light, if this pixel carries it: the pixel is empty
    // background to everything else
    ivec2 size = ivec2(res) - 1;
    vec4 cursorLight = texelFetch(iChannel0, clamp(ivec2(floor(fragCoord)), ivec2(0), size), 0);
    if (!tagged(cursorLight)) cursorLight = vec4(0.0);

    // this pixel and the four beside it, a seam's width away: whether it is
    // text, whether text is next to it (then the scene keeps a dark seam
    // around the letter), and whether any of them is a marked letter
    float sd = max(1.0, floor(SEAM * ps + 0.5));
    vec4 src = markTexel(fragCoord);
    vec4 n1 = markTexel(fragCoord + vec2(sd, 0.0));
    vec4 n2 = markTexel(fragCoord - vec2(sd, 0.0));
    vec4 n3 = markTexel(fragCoord + vec2(0.0, sd));
    vec4 n4 = markTexel(fragCoord - vec2(0.0, sd));
    vec3 col0 = overBackground(src);
    float ink = inkOf(col0);
    float seam = max(max(inkOf(overBackground(n1)), inkOf(overBackground(n2))),
                     max(inkOf(overBackground(n3)), inkOf(overBackground(n4))));
    float vis = (1.0 - ink) * (1.0 - seam);

    // the backdrop where the background is (opaque: over the terminal's
    // background color), and the scene's light in it, behind text
    vec3 base, light;
    world(uv, f1, res1, time, ps, vis > 0.0, k, rb, rf, a, base, light);
    vec3 col = col0 + (base - bg) * (1.0 - ink) * dark;
    if (vis > 0.0) {
        // calmer behind the cursor's pane
        vec4 c = iCurrentCursor;
        if (fragCoord.x >= c.x && fragCoord.x < c.x + c.z && fragCoord.y >= c.y - c.w && fragCoord.y < c.y) light *= 0.35;
        light *= vis;
        col = dark > 0.5 ? col + light : col * (1.0 - 0.5 * clamp(light * 3.0, 0.0, 1.0));
    }

    if (ACCENTS) {
        if (ink > 0.0) {
            // a letter's pixel, over the clearest of the four beside it (its background)
            float i1 = inkOf(overBackground(n1)), i2 = inkOf(overBackground(n2));
            float i3 = inkOf(overBackground(n3)), i4 = inkOf(overBackground(n4));
            vec4 B = i1 < i2 ? n1 : n2;
            float iB = min(i1, i2);
            if (i3 < iB) { B = n3; iB = i3; }
            if (i4 < iB) B = n4;
            vec4 m = markFit(src, B);
            if (m.a > 0.0) col += markInside(m.rgb / m.a, uv, f1, res1, k, time) * m.a;
        } else if (seam > 0.0) {
            // beside letters, in the dark seam: the nearest marked one's light
            vec4 m = markFit(n1, src), m2 = markFit(n2, src), m3 = markFit(n3, src), m4 = markFit(n4, src);
            if (m2.a > m.a) m = m2;
            if (m3.a > m.a) m = m3;
            if (m4.a > m.a) m = m4;
            if (m.a > 0.0) col += markAround(m.rgb / m.a, uv, f1, res1, time) * m.a * dark;
        }
    }

    // the cursor's light over all of it, as glass lit from within
    col = col * (1.0 - cursorLight.a) + cursorLight.rgb;
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
