// ghostty-fx: Abyss
// ghostty-fx-font: Spline Sans Mono; 2x 17 pt; 1x 22 pt; cask font-spline-sans-mono
// ghostty-fx-theme: themes/abyss
// ghostty-fx-accent: blue
// ghostty-fx-config: cursor-color = #74f0c8
// ghostty-fx-config: cursor-text = #1e1e2e
// ghostty-fx-variants: Open water: JELLIES=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code c1aee6db; see fx/README.md, Battery cost):
// external 0.51 W, Open water 0.30 W; built-in 3.99 W, Open water 1.70 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured, Open water not measured; built-in not measured, Open water not measured.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out. Marked text is
// bioluminescent: its letters glow cold from within, and a cold light in
// their color breathes slowly, thinly, just around them.
// The deep sea at night, behind the terminal (own shader, cursor included):
// - the background turns deep water (opaque), a faint blue toward the top,
//   where the last light falls from the surface in a fan of many soft
//   shafts of every width that drift and shimmer with the waves far above,
//   fading with depth, and all of it wobbling, as seen through water,
// - plankton glows up here and there in loose blooms, flashes now and then,
//   and lights up where a jellyfish beats past; every 40 seconds a wave of
//   light rolls through it, as in a bioluminescent bay,
// - jellyfish drift up through the dark, each beating its way up stroke by
//   stroke, its bell narrowing and lengthening, then gliding open, its
//   tentacles trailing behind, the beat running down them: domed moon
//   jellies with four glowing horseshoes, short oral arms and a fine fringe of
//   short tentacles, sea nettles with striped, scalloped bells, long
//   spiralling oral arms and long tentacles, crystal jellies with fine
//   canals and green lights around the rim, and small crown jellies, dark
//   red inside, with a scalloped rim, a ring of blue lights that chases
//   round now and then, and one long tentacle; some with little ones beside
//   them (each on a cycle of minutes of a wrapped clock, so they keep
//   coming),
// - now and then a smaller visitor: a siphonophore's long chain of lights,
//   a few lanternfish showing only their rows of lights, or the lone lure of
//   an anglerfish, blinking; most of the time a comb jelly, its rows of
//   combs beating in running rainbows,
// - all of it behind text, never over it, with a dark seam around every
//   letter (four reads), so text stays as readable as without the effect.
// The cursor is a lure: a neon sign slowly changing through the jellyfish's
// colors, a block filled half with it, the water showing through, with a
// bright rim as a jellyfish's (a bar or an underline all rim; a window
// without focus keeps Ghostty's hollow block), the letter glowing, softly lighting the
// water around it; typing stirs plankton that sparkles around the letter;
// Enter and line moves stir the plankton around the new cell, and
// a jump (two rows and more, or far across, as to another pane) darts a
// bubble along a gentle curve, speeding up and slowing down, letting go
// bubbles that rise slowly a long way, more and larger where it went
// fastest, to swell around the cursor as it lands and burst a moment later.
// All of it in the water, under the same dark seam as the rest.
// Text keeps its colors; it wobbles gently with the water (WOBBLE_TEXT
// false keeps it still), and a jump stirs it: where the cursor lands it
// sways harder and faster at once, the more the farther it went, spreading
// out and calm again within two or three seconds; typing leaves a faint sway
// around the cursor.

// Trims (what was tried to make it cheaper; see /fx-trim).
// December 2026, M5 Pro, built-in 3.80 W (not measured since):
// - in: one copy of the marked-text test instead of five (identical), the four
//   noises of the shafts shared by a 2x2 block, one for each pixel (the same to the eye by
//   look, 0.03): together about 5% less GPU.
// - no gain: loops kept rolled.

// The parts, each on its own (for measuring, as in "abyss:JELLIES=false").
const bool RAYS = true;
const bool PLANKTON = true;
const bool JELLIES = true;
const bool VISITORS = true;
const bool COMB = true; // a comb jelly's rainbow
const bool LURE = true; // the cursor's light and animations
const bool WOBBLE_TEXT = true; // the water's wobble, of the whole screen, text too
const bool SURGE = true; // a jump stirring it

const vec3 WATER_TOP = vec3(0.012, 0.045, 0.095); // the water at the top
const vec3 WATER_DEEP = vec3(0.0, 0.006, 0.018); // and at the bottom
const vec3 RAY = vec3(0.30, 0.62, 0.88);
const vec3 GLOW = vec3(0.22, 0.75, 1.0); // the plankton's light
const float WOBBLE_PX = 2.3; // how far the whole screen wobbles, in pixels of a 1x screen
const float DEPTH = 0.7; // brightness of everything behind text
const float SEAM = 1.6; // the dark seam around letters, in pixels of a 1x screen
const float TAU = 6.2831853;
const float PI = 3.14159265;

// Sizes in pixels of a 1x screen.
const float PLANKTON_CELL = 34.0; // one at most per square this wide
const float PLANKTON_SHARE = 0.34;
const float PLANKTON_BLOOM = 260.0; // the blooms' size
const float WAVE_PERIOD = 40.0; // seconds between waves of light (divides 600)

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6, 1.2); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 18.0 * FONT_EM.y;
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

// One from one, cheaper still, for what every pixel asks.
float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

// Smooth noise along a line.
float noise1(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash11(i), hash11(i + 1.0), f * f * (3.0 - 2.0 * f));
}

// Four at once, for the jellyfish's many choices.
vec4 hash4(vec2 p) {
    vec4 p4 = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    p4 += dot(p4, p4.wzxy + 33.33);
    return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// The font's height from the cursor, by its shape (see pixelScale()).
float fontHeight() {
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    return h < 8.0 || h > 300.0 ? CURSOR_HEIGHT_1X * 2.0 : h;
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a
// color of its own (themes/abyss), nvim's functions in their scheme's, moved a few
// steps in blue, which looks the same: see "Marked text" in fx/README.md. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Here marked letters are told from the five reads the seam around letters
// takes anyway, no more: this pixel and the four beside it (markFit).
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(146.79, 182.68, 200.79), // #89b8cb = teal #89b8c2: marked in the theme
    vec3(137.51, 159.17, 203.05)  // #84a0cf = blue #84a0c6: functions in nvim
);
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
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
// see fx/README.md). rgb the marker's color times that, a the coverage; zero
// where P is no such blend. So a letter's soft edges count, not only its
// stems, and every pixel is told on its own.
// The theme colors the markers imitate, in the same order (as acid.glsl
// keeps them): ordinary text in one of them can land within MARK_FIT of
// the marker's line, but fits its own better.
const vec3 MIMICS[MARKER_COUNT] = vec3[](
    vec3(146.79, 182.68, 192.50), // #89b8c2 teal
    vec3(137.51, 159.17, 194.66)  // #84a0c6 blue
);
const float MARK_FIT = 1.2; // how far off the line a pixel may be, in steps of 255
const float MARK_MIN = 0.55; // coverage below which a marker is not told: thin, it looks like
                             // the color it imitates, or like dim text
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

// ---------- Light from above ----------
// A fan of straight shafts from the surface above the screen, converging
// toward it, brightest below the sun and less and less to either side:
// broad ones that drift slowly, finer ones within them, each
// brightening and dimming on its own as the waves above focus the light
// (the flicker runs across the shafts, not along them), fading with depth
// (whole numbers of cycles in the 600 s clock). Near the top, the surface's
// glimmer.
// Its four noises differ by nothing within a 2x2 block: each pixel works out
// one, and the block shares them (n, see mainImage).
float fanAcross(vec2 f1, vec2 res1, float turn) {
    vec2 src = vec2(res1.x * (0.4 + 0.05 * sin(turn)), -0.8 * res1.y - 300.0);
    vec2 v = f1 - src;
    return v.x / v.y * 6.0;
}
float raysNoise(vec2 f1, vec2 res1, float time, vec2 cell) {
    float turn = TAU * time / 600.0;
    float a = fanAcross(f1, res1, turn);
    return noise1(cell.y < 0.5 ? (cell.x < 0.5 ? a * 0.7 + 1.4 * sin(turn * 2.0) + 40.0
                                               : a * 1.9 - 1.1 * sin(turn * 3.0 + 1.0) + 90.0)
                               : (cell.x < 0.5 ? a * 4.6 + 0.9 * sin(turn * 5.0 + 2.0) + 17.0
                                               : a * 3.3 + 2.6 * sin(turn * 13.0) + 1.7 * sin(turn * 29.0 + 1.0) + 7.0));
}
vec3 rays(vec2 f1, vec2 res1, float time, vec4 n) {
    float turn = TAU * time / 600.0;
    float a = fanAcross(f1, res1, turn); // across the fan
    // brightest where the sun is above, less and less to either side
    float a0 = 0.4 * sin(turn * 2.0 + 0.5);
    float pool = exp(-(a - a0) * (a - a0) * 0.1);
    // many soft shafts of every width, three layers sliding to and fro across
    // the fan at their own pace, so they never line up evenly: a broad haze,
    // and finer shafts within it
    float haze = n.x;
    float mid = n.y;
    float shafts = 0.3 * smoothstep(0.15, 0.85, haze)
                 + 0.5 * smoothstep(0.4, 0.9, mid) * (0.4 + 0.6 * haze);
    if (mid > 0.3) { // (the finest only within the others)
        float fine = n.z;
        shafts += 0.35 * smoothstep(0.5, 0.95, fine) * smoothstep(0.3, 0.6, mid);
    }
    // the waves above: each shaft flickering, a few times a minute
    float flicker = n.w;
    shafts *= (0.5 + 0.75 * flicker) * (0.25 + 1.1 * pool);
    float y = f1.y / res1.y;
    float depth = exp(-y * 1.8);
    float lit = shafts * depth;
    // the surface's glimmer, faint, at the very top
    vec3 col = mix(RAY, vec3(0.62, 0.86, 1.0), exp(-y * 4.0)) * (lit * 0.36 + 0.035 * depth);
    if (f1.y < 180.0) {
        float glimmer = noise(vec2(f1.x * 0.018, 5.0) + 1.3 * vec2(cos(turn * 23.0), sin(turn * 23.0)))
                      * noise(vec2(f1.x * 0.041, 9.0) - 1.1 * vec2(cos(turn * 17.0), sin(turn * 17.0)));
        col += vec3(0.45, 0.75, 1.0) * exp(-f1.y / 26.0) * (0.25 + 1.4 * glimmer * glimmer) * 0.16;
    }
    return col;
}

// ---------- Plankton ----------
// Plankton in this pixel's cell, if it has one: anywhere in its cell (the
// rows staggered), most small and faint, a few bright, gathered in blooms
// and streaks that drift (sharply bounded: elsewhere the cells stay nearly
// empty), where some come in pairs and threes. Glowing up now and then by
// itself, brightly as a wave of light rolls through, and where a jellyfish
// beats past (stir). Its glow stays inside the cell.
vec3 plankton(vec2 f1, vec2 res1, float time, float stir) {
    float s = PLANKTON_CELL;
    float row = floor(f1.y / s);
    float shift = hash11(row * 3.7 + 7.3) * s;
    vec2 cell = vec2(floor((f1.x + shift) / s), row);
    vec2 origin = vec2(cell.x * s - shift, row * s);
    vec2 id = cell + 3.7;
    float turn = TAU * time / 600.0;
    vec4 ha = hash4(id);
    float hid = ha.x;
    if (hid > PLANKTON_SHARE * 2.6) return vec3(0.0); // none even in a bloom
    float h = ha.y;
    float size = mix(0.5, 1.45, ha.z * ha.z * ha.z * ha.z); // few large
    float reach = 3.5 * size + 5.0; // its glow's reach
    // anywhere in the cell but for its core's width: its faint halo fades
    // out toward the cell's edge instead
    float core = 2.2 * size + 2.5;
    vec2 pos = origin + core + (s - 2.0 * core) * vec2(ha.w, fract(ha.w * 13.7 + h))
             + 1.5 * vec2(sin(turn * 2.0 + h * TAU), sin(turn * 3.0 + h * 7.0));
    float d = length(f1 - pos);
    bool maybePair = fract(hid * 17.3) < 0.72; // the most a bloom gives (see pair)
    if (d > reach + (maybePair ? 5.0 : 0.0)) return vec3(0.0); // most pixels of a cell (the little ones keep within 5)
    // the blooms and streaks, drifting slowly (loops through the noise: no
    // jump at the wrap), with a sharp edge
    vec2 at0 = origin + 0.5 * s;
    float bloom = 0.6 * noise(at0 / PLANKTON_BLOOM + 1.4 * vec2(cos(turn), sin(turn)))
                + 0.4 * noise1(at0.x / 110.0 + at0.y / 190.0 + 1.1 * sin(turn * 2.0) + 7.0);
    float occ = mix(0.03, 1.0, smoothstep(0.47, 0.64, bloom));
    float room = occ * PLANKTON_SHARE * 2.6 - hid;
    if (room <= 0.0) return vec3(0.0);
    float there = smoothstep(0.0, 0.08, room); // fading in and out as the blooms drift
    // pairs and threes where the bloom is dense: smaller ones close beside
    // it, toward the cell's middle
    float pair = step(fract(hid * 17.3), (occ - 0.55) * 1.6);
    float three = pair * step(fract(hid * 31.7), (occ - 0.75) * 1.6);
    float d1 = 1e3, d2 = 1e3;
    if (pair > 0.0) {
        vec2 inward = normalize(origin + 0.5 * s - pos + vec2(1e-3, 0.0));
        float spread = (fract(h * 5.3) - 0.5) * 1.4;
        vec2 o1 = mat2(cos(spread), sin(spread), -sin(spread), cos(spread)) * inward * mix(2.5, 4.5, fract(h * 7.1));
        vec2 o2 = mat2(cos(spread + 0.6), -sin(spread + 0.6), sin(spread + 0.6), cos(spread + 0.6)) * inward * mix(3.0, 5.0, fract(h * 3.3));
        d1 = length(f1 - pos - o1);
        d2 = length(f1 - pos - o2);
    }
    if (min(d, min(d1, d2)) > reach) return vec3(0.0);
    // its own flashes: every 4 to 12 s (each divides 600), quick up, slow down
    float period = h < 0.25 ? 4.0 : h < 0.5 ? 6.0 : h < 0.75 ? 8.0 : 12.0;
    vec4 hb = hash4(id + 4.4);
    float since = fract(time / period + hb.x) * period;
    float flash = exp(-since / 0.5) * smoothstep(0.0, 0.08, since) * step(0.65, hash(id + mod(floor(time / period + hb.x), 600.0 / period)));
    // the wave of light: a slanted front crossing the screen
    float front = fract(time / WAVE_PERIOD) * 1.8 - 0.4;
    float wat = dot(pos / res1, vec2(0.7, 0.3));
    float off = (wat - front) * 14.0;
    float wave = exp(-off * off);
    float b = hb.y;
    float glow = 0.04 + 0.5 * b * b * b + 1.2 * flash + 1.1 * wave * mix(0.5, 1.0, hb.z)
               + 1.6 * stir * hb.w;
    vec3 c = mix(GLOW, vec3(0.45, 1.0, 0.85), fract(hb.z * 9.7) * 0.55);
    float sm = 0.6 * size;
    float shape = 0.9 * exp(-d / (1.1 * size)) + 0.3 * exp(-d / (3.0 * size))
                + (pair * (0.9 * exp(-d1 / (1.1 * sm)) + 0.3 * exp(-d1 / (3.0 * sm)))
                 + three * (0.9 * exp(-d2 / (1.1 * sm)) + 0.3 * exp(-d2 / (3.0 * sm)))) * 0.7;
    vec2 inCell = min(f1 - origin, origin + s - f1);
    float edge = clamp(min(inCell.x, inCell.y) / 4.0, 0.0, 1.0); // the halo fading toward the cell's edge
    return c * glow * there * shape * mix(edge, 1.0, exp(-d / (1.1 * size)));
}

// ---------- Jellyfish ----------
const int MOON = 0; // Aurelia-like: a dome, four horseshoes, a fine short fringe
const int NETTLE = 1; // Chrysaora-like: a striped dome, long spiralling arms, long tentacles
const int CRYSTAL = 2; // Aequorea-like: clear, fine canals, green lights around the rim
const int CROWN = 3; // Atolla-like: small, dark red inside, a ring of blue lights, one long tentacle

// How far a bell is contracted at phase c of its beat (in beats): quickly
// in, a slow glide open.
float contraction(float c) {
    c = fract(c);
    return c < 0.2 ? smoothstep(0.0, 0.2, c) : 1.0 - smoothstep(0.2, 0.85, c);
}

// How far, as a share of one beat's way, a jellyfish has risen at phase c of
// a beat: most of it on the stroke, gliding on after.
float stroke(float c) {
    return 0.72 * (1.0 - exp(-8.0 * c)) / (1.0 - exp(-8.0)) + 0.28 * c;
}

// How far down (in bell radii) a species reaches, and how far to the side.
vec2 jellyReach(int kind) {
    return kind == MOON ? vec2(1.15, 1.45) : kind == NETTLE ? vec2(4.7, 2.1)
         : kind == CRYSTAL ? vec2(2.0, 1.75) : vec2(5.3, 2.2);
}

// A jellyfish: q in units of its bell's radius, from the center of its
// margin, y down along its axis. h its own random number, c the phase of its
// beat (in beats), vx how fast it moves sideways (radii per second, for its
// tentacles to trail), px its radius in 1x pixels. Light; stir gathers how
// much it disturbs the water here.
vec3 jelly(vec2 q, int kind, float h, float c, float vx, float px, float time, inout float stir) {
    float soft = 1.1 / px;
    float k = contraction(c);
    float turn = TAU * time / 600.0;
    // the species: its bell's height and shoulders, its colors
    float H0 = kind == MOON ? 0.56 : kind == NETTLE ? 0.72 : kind == CRYSTAL ? 0.5 : 0.5;
    float pw = kind == MOON ? 1.9 : kind == NETTLE ? 1.95 : kind == CRYSTAL ? 2.0 : 2.3;
    vec3 rim, inner, tent;
    if (kind == MOON) {
        rim = mix(vec3(0.55, 0.78, 1.0), vec3(0.7, 0.7, 1.0), h);
        inner = mix(vec3(0.85, 0.5, 1.0), vec3(1.0, 0.55, 0.75), h);
        tent = rim;
    } else if (kind == NETTLE) {
        rim = mix(vec3(1.0, 0.6, 0.32), vec3(1.0, 0.42, 0.62), h);
        inner = mix(vec3(1.0, 0.45, 0.5), vec3(0.95, 0.5, 0.9), h);
        tent = mix(rim, vec3(1.0, 0.75, 0.6), 0.3);
    } else if (kind == CRYSTAL) {
        rim = vec3(0.55, 0.82, 1.0);
        inner = vec3(0.35, 1.0, 0.55);
        tent = vec3(0.6, 0.85, 1.0);
    } else {
        rim = vec3(0.85, 0.2, 0.32);
        inner = vec3(0.3, 0.55, 1.0);
        tent = vec3(0.8, 0.3, 0.45);
    }
    // the bell narrows and lengthens on the stroke, its margin drawn in
    float Rw = 1.0 - 0.17 * k;
    float H = H0 * (1.0 + 0.34 * k);
    float pinch = 0.04 + 0.15 * k;
    float Rm = Rw * (1.0 - pinch); // the margin's radius
    float mE = 0.09 * Rw; // the margin seen a little from below: a narrow ellipse
    vec3 col = vec3(0.0);

    // the water it pushes out behind on the stroke
    vec2 sq = q - vec2(0.0, 0.6);
    stir += k * exp(-dot(sq, sq) * 1.5);

    // ---- the bell
    if (q.y < mE + 4.0 * soft && q.y > -H - 4.0 * soft) {
        float yn = q.y / H; // -1 at the top, 0 at the margin
        float wy = Rw * (1.0 - pinch * smoothstep(-0.75, 0.0, yn));
        vec2 n = vec2(q.x / wy, yn);
        float ax = min(abs(n.x), 1.0);
        float e, dOut;
        if (q.y <= 0.0) {
            e = pow(pow(abs(n.x), pw) + pow(abs(n.y), pw), 1.0 / pw);
            dOut = (e - 1.0) * mix(H, wy, ax);
        } else {
            e = length(vec2(q.x / Rm, q.y / mE));
            dOut = (e - 1.0) * mix(mE, Rm, ax);
        }
        float inside = 1.0 - smoothstep(-soft, soft, dOut);
        if (inside > 0.0) {
            // where on the bell's round surface: phi around its axis
            float ay = clamp(-n.y, 0.0, 1.0);
            float rho = pow(max(1.0 - pow(ay, pw), 1e-4), 1.0 / pw);
            float phi = asin(clamp(n.x / rho, -1.0, 1.0));
            float spin = h * TAU;
            float edge = smoothstep(0.5, 1.0, e);
            float body = 0.05 + 0.5 * edge * edge * edge + 0.06 * exp(-dot(n + vec2(0.0, 0.8), n + vec2(0.0, 0.8)) * 6.0);
            // the inner surface showing through, a fainter outline
            if (q.y <= 0.0) {
                vec2 ni = vec2(q.x / (wy * 0.84), q.y / (H * 0.72));
                float ei = pow(pow(abs(ni.x), pw) + pow(abs(ni.y), pw), 1.0 / pw);
                float di = (ei - 1.0) * H * 0.72 * px;
                body += 0.13 * exp(-di * di * 0.5);
            }
            float lit = 1.0;
            vec3 extra = vec3(0.0);
            if (kind == MOON) {
                // eight canals, and the four horseshoe gonads on the bell's
                // floor around its middle, seen a little from above: each a
                // crescent open toward the middle, thickest on its outer side,
                // the far two dimmer through the jelly; turning slowly
                body += 0.14 * pow(0.5 + 0.5 * cos(phi * 8.0 + spin), 14.0) * smoothstep(0.95, 0.3, ay) * smoothstep(25.0, 60.0, px);
                const float FORESHORTEN = 0.38;
                vec2 g = vec2(q.x, (q.y + 0.42 * H) / FORESHORTEN) / Rw;
                float a = atan(g.y, g.x) + spin + turn * 2.0;
                float a4 = mod(a + PI * 0.25, PI * 0.5) - PI * 0.25;
                float r = length(g);
                vec2 lp = vec2(r * cos(a4) - 0.33, r * sin(a4)); // x outward
                float ang = abs(atan(lp.y, -lp.x)); // 0 facing the middle
                float thick = 0.03 + 0.03 * smoothstep(0.8, PI, ang);
                float band = (length(lp) - 0.15) / thick;
                float horse = exp(-band * band) * smoothstep(0.55, 1.15, ang);
                float near = g.y > 0.0 ? 1.0 : 0.6;
                extra += inner * (horse * 0.5 + 0.06 * exp(-dot(lp, lp) * 40.0)) * near;
                // the stomach between them, a faint cross
                extra += inner * 0.05 * exp(-r * r * 30.0);
            } else if (kind == NETTLE) {
                // broad stripes running down the dome
                lit = 0.5 + 0.5 * pow(0.5 + 0.5 * cos(phi * 16.0 + spin), 2.0);
                extra += inner * 0.12 * exp(-dot(n + vec2(0.0, 0.35), n + vec2(0.0, 0.35)) * 5.0);
            } else if (kind == CRYSTAL) {
                // many fine canals, the clear jelly between
                body += 0.16 * pow(0.5 + 0.5 * cos(phi * 44.0 + spin), 20.0) * smoothstep(1.0, 0.45, ay) * smoothstep(30.0, 70.0, px);
                // and its stomach, a short tube down the middle
                vec2 m = vec2(q.x / 0.2, (q.y + 0.25 * H) / (0.35 * H));
                extra += rim * 0.15 * exp(-dot(m, m) * 1.5);
            } else {
                // a groove around the crown, ridges below it, dark red inside
                float groove = (yn + 0.5) * H * px;
                body += 0.18 * exp(-groove * groove * 0.3);
                body += 0.12 * pow(0.5 + 0.5 * cos(phi * 16.0 + spin), 4.0) * smoothstep(-0.5, -0.1, yn);
                vec2 m = vec2(q.x / 0.5, (q.y + 0.3 * H) / (0.45 * H));
                extra += vec3(0.9, 0.08, 0.15) * 0.4 * max(0.0, 1.0 - dot(m, m));
            }
            col += (rim * body * lit + extra) * inside;
        }
        // the margin: a ring, its back half seen dimmer through the bell
        // (the sea nettle's and the crown jelly's scalloped into lappets)
        float lapN = kind == NETTLE ? 16.0 : kind == CROWN ? 11.0 : 0.0;
        float lap = lapN > 0.0 ? 0.5 + 0.5 * cos(atan(q.x / Rm, max(q.y, 0.0) / mE + 1e-3) * lapN * 2.0) : 0.0;
        vec2 me = vec2(q.x / Rm, (q.y - 0.55 * mE * lap * step(0.0, q.y)) / mE);
        float em = length(me);
        float dm = (em - 1.0) * mix(mE, Rm, min(abs(me.x), 1.0)) * px;
        if (abs(dm) < 6.0) {
            float front = q.y > 0.0 ? 1.0 : 0.2;
            col += mix(rim, vec3(1.0), 0.25) * exp(-dm * dm * 0.6) * 0.32 * front;
            // lights along it: a few sense organs, the crystal jelly's green
            // ring, the crown jelly's blue ones (chasing round on alarm)
            float count = kind == MOON ? 8.0 : kind == NETTLE ? 16.0 : kind == CRYSTAL ? 36.0 : 16.0;
            float th = atan(me.x, me.y);
            float i = floor(th / TAU * count + 0.5);
            float thi = i / count * TAU;
            vec2 lp = vec2(sin(thi) * Rm, cos(thi) * mE);
            float dl = length(q - lp) * px;
            float bright = kind == MOON ? 0.35 : kind == NETTLE ? 0.25 : 0.8;
            vec3 lc = kind == MOON || kind == NETTLE ? mix(rim, vec3(1.0), 0.5) : inner;
            if (kind == CROWN) {
                // the alarm: every 30 s, now and then, a wave of light chasing round
                float alarm = fract(time / 30.0 + h);
                float on = step(0.35, hash(vec2(h * 13.0, floor(time / 30.0 + h)))) * smoothstep(0.0, 0.03, alarm) * (1.0 - smoothstep(0.12, 0.3, alarm));
                float chase = mod(thi - TAU * alarm * 18.0, TAU);
                bright = 0.35 + 2.2 * on * (exp(-chase * 1.5) + 0.25);
            }
            float rr = kind == CRYSTAL ? 1.0 : 1.3;
            col += lc * exp(-dl * dl / (rr * rr)) * bright * (cos(thi) > 0.0 ? 1.0 : 0.5);
        }
    }

    // ---- below the bell
    if (q.y > -0.4 * H) {
        float s = max(q.y, 0.0);
        // tentacles from the margin, the beat running down them late, the way
        // it moves sideways trailing behind; domain repetition around the rim
        float NT = kind == MOON ? 64.0 : kind == NETTLE ? 12.0 : kind == CRYSTAL ? 26.0 : 22.0;
        float L = kind == MOON ? 0.3 : kind == NETTLE ? 4.4 : kind == CRYSTAL ? 1.8 : 0.7;
        float spread = kind == MOON ? 0.12 : kind == NETTLE ? 0.06 : kind == CRYSTAL ? 0.07 : 0.3;
        float swayA = kind == NETTLE ? 0.07 : kind == CROWN ? 0.015 : 0.05;
        if (q.y > 0.0 && s < L) {
            float kS = contraction(c - 0.12 * s);
            float RmS = (1.0 - 0.17 * kS) * (1.0 - 0.04 - 0.15 * kS) * (1.0 + spread * (1.0 - 0.7 * kS) * s);
            float sw = swayA * s * sin(2.2 * s - turn * 70.0 + h * TAU) - vx * 1.2 * s;
            if (abs(q.x - sw) < RmS + 0.1 * s + 0.05) {
                float stepT = PI / NT;
                float at = asin(clamp((q.x - sw) / RmS, -0.999, 0.999)) / stepT;
                float i0 = floor(at);
                float tw = kind == NETTLE ? 0.65 : kind == MOON ? 0.38 : 0.5; // half width, 1x pixels
                for (int m = 0; m <= 1; m++) {
                    // this one and the nearer neighbor
                    float i = i0 + (m == 0 ? 0.0 : (fract(at) < 0.5 ? -1.0 : 1.0));
                    if (abs(i + 0.5) > NT * 0.5) continue;
                    vec4 ht = hash4(vec2(i, h * 37.0));
                    float Li = L * mix(0.5, 1.0, ht.x);
                    if (s > Li) continue;
                    float thi = (i + 0.5 + 0.4 * (ht.y - 0.5)) * stepT;
                    float xi = RmS * sin(thi) + sw + mix(0.025, 0.09, ht.z) * s * sin(mix(2.0, 4.5, ht.z) * s - turn * floor(mix(70.0, 110.0, ht.x)) + ht.w * TAU);
                    float d = (q.x - xi) * px;
                    float u = s / Li;
                    col += tent * exp(-d * d / (tw * tw + 0.15)) * sqrt(1.0 - u) * (0.55 + 0.45 * cos(thi)) * mix(0.2, 0.5, ht.z);
                }
            }
        }
        // the crown jelly's one long tentacle, trailing in slow curls
        if (kind == CROWN && q.y > 0.0 && s < 5.1) {
            float sw = 0.32 * s * sin(1.15 * s - turn * 30.0 + h * 6.0) - vx * 1.3 * s;
            float d = (q.x - (Rm * 0.85 + sw)) * px;
            col += tent * exp(-d * d / 0.7) * pow(1.0 - s / 5.1, 0.5) * 0.4;
        }
        // oral arms: from the middle of the bell, swaying slower and trailing more
        if (kind == MOON || kind == NETTLE) {
            float sa = q.y + 0.35 * H;
            float LA = kind == MOON ? 0.8 : 3.3;
            if (sa > 0.0 && sa < LA) {
                float armSw = 0.06 * sa * sin(1.3 * sa - turn * 40.0 + h * 4.0) - vx * 1.5 * sa;
                for (int j = 0; j < 4; j++) {
                    if (abs(q.x - armSw) > 0.5) break;
                    float fj = float(j);
                    float La = LA * mix(0.7, 1.0, hash(vec2(fj, h * 19.0)));
                    if (sa > La) continue;
                    float u = sa / La;
                    float phi = (kind == MOON ? 7.0 : 3.6) * sa - turn * 60.0 + fj * 1.9 + h * 5.0;
                    float amp = kind == MOON ? 0.04 + 0.05 * u : 0.06 + 0.17 * u;
                    float x = (fj - 1.5) * (kind == MOON ? 0.1 : 0.08) + armSw + amp * sin(phi);
                    float w0 = kind == MOON ? 0.075 * (1.0 - 0.5 * u) : 0.1 * (1.0 - 0.65 * u);
                    // a ribbon twisting as it spirals, its frilled edges ruffling
                    float wdt = w0 * (0.3 + 0.7 * abs(cos(phi))) * (1.0 + 0.3 * sin(sa * 26.0 + fj * 2.0 - turn * 80.0)) + soft;
                    float v = abs(q.x - x) / wdt;
                    if (v > 1.3) continue;
                    float rib = (1.0 - smoothstep(0.75, 1.0 + soft / wdt, v)) * (0.25 + 0.75 * v * v);
                    col += inner * rib * pow(1.0 - u, 0.6) * smoothstep(0.0, 0.25, sa) * (kind == MOON ? 0.4 : 0.45);
                }
            }
        }
    }
    return col;
}

// Whether a jellyfish reaches this pixel: its margin's center at pos (1x
// pixels), radius R, tilted. Keeps it as one of the two to draw here, so
// the long code that draws them runs from one place only; where a third
// one reaches too, the two the pixel lies deepest in. look: its species
// plus 0.9 times its own random number, its beat's phase, its sideways
// speed, its brightness.
void reaches(vec2 f1, vec2 pos, float R, int kind, float tilt, vec4 look, inout vec2 score, inout vec4 hitA, inout vec4 lookA, inout vec4 hitB, inout vec4 lookB) {
    vec2 reach = jellyReach(kind);
    vec2 q = (f1 - pos) / R;
    if (abs(q.x) > reach.y + 0.5 || q.y < -1.6 || q.y > reach.x + 0.5) return; // before tilting: tilts stay small
    // how deep in: none in the margin left for the tilt, most near its axis
    float deep = abs(q.x) > reach.y || q.y < -1.15 || q.y > reach.x ? 0.01 : 2.0 - abs(q.x) / reach.y;
    if (score.x <= score.y) {
        if (deep > score.x) { hitA = vec4(pos, R, tilt); lookA = look; score.x = deep; }
    } else if (deep > score.y) { hitB = vec4(pos, R, tilt); lookB = look; score.y = deep; }
}

// One of the jellyfish: on its own cycle (`period` s, dividing 600), rising
// from below the screen to above it, beat by beat, swaying as it goes,
// leaning into the way it moves; a new place, size and the next species
// (from `base`) every cycle, some with one or two small ones beside them.
// Farther ones are smaller and dimmer. Keeps those that reach this pixel
// (see reaches()). Called with constants, so each call folds them in.
void jellySlot(vec2 f1, vec2 res1, float time, float fj, float period, float base,
               inout vec2 score, inout vec4 hitA, inout vec4 lookA, inout vec4 hitB, inout vec4 lookB) {
    float tc = time + fj * 61.0;
    float ph = fract(tc / period);
    float gen = mod(floor(tc / period), 600.0 / period); // the same across the clock's wrap
    int kind = int(mod(base + gen, 4.0));
    if (period < 150.0 && kind == NETTLE) kind = CRYSTAL; // the quick one: no long nettle
    vec2 sizes = kind == MOON ? vec2(58.0, 104.0) : kind == NETTLE ? vec2(46.0, 80.0)
               : kind == CRYSTAL ? vec2(32.0, 64.0) : vec2(28.0, 46.0);
    float reachDown = jellyReach(kind).x;
    // most pixels end here, before any of its random numbers: above or below
    // all it and its little ones can reach (it rises a little ahead of its
    // cycle's phase, by under a beat)
    float y0 = res1.y * (1.0 - ph) + (1.3 - ph * (reachDown + 1.5)) * sizes.y;
    if (f1.y < y0 - 1.65 * sizes.y - 70.0 || f1.y > y0 + max(reachDown + 0.5, 2.3) * sizes.y + 30.0) return;
    vec2 seed = vec2(fj * 5.3, gen * 1.7);
    // and most others here: left or right of it, the largest of its kind
    vec4 hb = hash4(seed + 7.9);
    float sx = 0.07 * res1.x * (0.6 + 0.8 * hb.x);
    float wob = TAU * ph * (1.0 + hb.y) + hb.z * TAU;
    float x = mix(0.1, 0.9, hb.w) * res1.x + sx * sin(wob);
    if (abs(f1.x - x) > 2.65 * sizes.y + 50.0) return;
    vec4 ha = hash4(seed + 1.1);
    float R = mix(sizes.x, sizes.y, ha.x);
    // its beat: a whole number of them in the cycle
    float beat = (kind == MOON ? 3.4 : kind == NETTLE ? 2.6 : kind == CRYSTAL ? 2.9 : 1.9) * mix(0.85, 1.15, ha.y);
    float beats = max(4.0, floor(period / beat + 0.5));
    float h = ha.z;
    float pc = ph * beats + h;
    float c = fract(pc);
    float prog = clamp((floor(pc) - h + stroke(c)) / beats, 0.0, 1.0);
    float y = mix(res1.y + R * 1.3, -R * (reachDown + 0.2), prog);
    if (f1.y < y - 1.65 * R - 40.0 || f1.y > y + max(reachDown + 0.5, 2.3) * R + 30.0) return;
    if (abs(f1.x - x) > 2.65 * R + 50.0) return; // it, or a little one beside it
    float vxPx = sx * cos(wob) * TAU * (1.0 + hb.y) / period;
    float rise = (res1.y + R * (reachDown + 1.5)) / period;
    float tilt = clamp(vxPx / rise, -0.8, 0.8) * 0.3;
    float fade = smoothstep(0.0, 0.04, ph) * (1.0 - smoothstep(0.96, 1.0, ph));
    float far = mix(0.6, 1.0, smoothstep(30.0, 80.0, R));
    reaches(f1, vec2(x, y), R, kind, tilt, vec4(float(kind) + 0.9 * h, c, vxPx / R, fade * far), score, hitA, lookA, hitB, lookB);
    // little ones beside it, on their own beat, keeping near
    if (kind == CROWN || R <= 40.0) return;
    // most pixels end here: out of the box both keep to. Their way up keeps
    // within half a beat of its (stroke(c) - c < 0.45), so within dy of its
    // height; around that, their place beside it and their drift and size.
    float dy = 0.45 * (res1.y + R * (reachDown + 1.5)) / min(beats, floor(period / 2.3 + 0.5));
    if (f1.y < y - R - dy - 30.0 || f1.y > y + 1.7 * R + dy + 39.0 || abs(f1.x - x) < 1.1 * R - 37.5) return;
    for (int m = 1; m <= 2; m++) {
        vec4 hm4 = hash4(seed + float(m) * 3.17);
        if (hm4.x > 0.5) continue;
        float r = mix(8.0, 15.0, hm4.y);
        float hm = hm4.z;
        float side = hm4.w < 0.5 ? -1.0 : 1.0;
        // its own way up: its own beat (about 2 s) and strokes, not the big
        // one's, the same rise on average, but drifting behind and ahead of
        // it and from side to side, each on its own whole cycles (kept within
        // what the checks above let through)
        float beatsM = floor(period / mix(1.7, 2.3, hm) + 0.5);
        float pcm = ph * beatsM + fract(hm * 13.7);
        float progM = (floor(pcm) - fract(hm * 13.7) + stroke(fract(pcm))) / beatsM;
        float yM = mix(res1.y + R * 1.3, -R * (reachDown + 0.2), progM);
        float k1 = 2.0 + floor(hm4.y * 3.0), k2 = 3.0 + floor(hm4.w * 3.0);
        vec2 drift = vec2(0.4 * sin(TAU * ph * k2 + hm * 9.0), 0.7 * sin(TAU * ph * k1 + hm * TAU)) * R;
        vec2 pm = vec2(x + side * mix(1.5, 2.2, hm) * R, yM + mix(-0.3, 1.0, fract(hm4.w * 7.3)) * R) + drift;
        vec2 rel = f1 - pm;
        if (abs(rel.x) > 2.5 * r || rel.y < -2.0 * r || rel.y > 2.6 * r) continue;
        float vxM = vxPx + 0.4 * R * TAU * k2 / period * cos(TAU * ph * k2 + hm * 9.0);
        float tiltM = clamp(vxM / rise, -0.8, 0.8) * 0.3;
        int small = hm < 0.5 ? CRYSTAL : MOON;
        reaches(f1, pm, r, small, tiltM, vec4(float(small) + 0.9 * hm, fract(pcm), vxM / r, fade * 0.8), score, hitA, lookA, hitB, lookB);
    }
}

// The jellyfish, five on cycles of 120 to 600 s, each slot starting from
// its own species; then the two this pixel lies deepest in drawn.
vec3 jellies(vec2 f1, vec2 res1, float time, inout float stir) {
    vec2 score = vec2(0.0); // of the two kept; 0: none
    vec4 hitA = vec4(0.0), lookA = vec4(0.0), hitB = vec4(0.0), lookB = vec4(0.0);
    jellySlot(f1, res1, time, 0.0, 300.0, 1.0, score, hitA, lookA, hitB, lookB);
    jellySlot(f1, res1, time, 1.0, 200.0, 0.0, score, hitA, lookA, hitB, lookB);
    jellySlot(f1, res1, time, 2.0, 150.0, 2.0, score, hitA, lookA, hitB, lookB);
    jellySlot(f1, res1, time, 3.0, 600.0, 1.0, score, hitA, lookA, hitB, lookB);
    jellySlot(f1, res1, time, 4.0, 120.0, 3.0, score, hitA, lookA, hitB, lookB);
    vec3 col = vec3(0.0);
    for (int i = 0; i < 2; i++) {
        if ((i == 0 ? score.x : score.y) <= 0.0) continue;
        vec4 hit = i == 0 ? hitA : hitB;
        vec4 look = i == 0 ? lookA : lookB;
        int kind = int(floor(look.x));
        vec2 reach = jellyReach(kind);
        vec2 q = (f1 - hit.xy) / hit.z;
        float cs = cos(hit.w), sn = sin(hit.w);
        q = vec2(cs * q.x - sn * q.y, sn * q.x + cs * q.y);
        if (abs(q.x) > reach.y || q.y < -1.15 || q.y > reach.x) continue;
        col += jelly(q, kind, fract(look.x) / 0.9, look.y, look.z, hit.z, time, stir) * look.w;
    }
    return col;
}

// ---------- Visitors ----------
// One at most at a time, on a 120 s cycle: a siphonophore, a few
// lanternfish, an anglerfish's lure, or nothing. ph the cycle's phase.

// A siphonophore: a long chain drifting across, its swimming bells at the
// front beating, a thin stem with small lights strung along it, each with a
// tuft of tentacles, and now and then a wave of light running down it. The
// stem follows the way its front took, a fixed curve in the water.
vec3 siphonophore(vec2 f1, vec2 res1, float ph, vec2 seed, float dir, float time) {
    float L = mix(240.0, 380.0, hash(seed + 2.1));
    float x = dir > 0.0 ? f1.x : res1.x - f1.x;
    float head = mix(-40.0, res1.x + L + 40.0, ph);
    float u = head - x; // how far behind its front
    if (u < -12.0 || u > L + 6.0) return vec3(0.0);
    float a = hash(seed + 4.1) * TAU;
    float y0 = mix(0.25, 0.75, hash(seed + 3.7)) * res1.y;
    if (abs(f1.y - y0) > 90.0) return vec3(0.0);
    float path = y0 + 46.0 * sin(x / 190.0 + a) + 15.0 * sin(x / 67.0 + 2.0 * a);
    float slope = 46.0 / 190.0 * cos(x / 190.0 + a) + 15.0 / 67.0 * cos(x / 67.0 + 2.0 * a);
    float turn = TAU * time / 600.0;
    path += 3.0 * (u / L) * sin(u * 0.045 - turn * 40.0); // the stem rippling as it trails
    float dy = f1.y - path;
    if (abs(dy) > 22.0) return vec3(0.0);
    float across = dy / sqrt(1.0 + slope * slope);
    vec3 col = vec3(0.0);
    // the swimming bells, beating one after the other
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float k = contraction(time * 360.0 / 600.0 + fi * 0.33);
        // a bell, rounder at the front, open behind, brighter at its rim
        vec2 b = vec2((u - (4.0 + 7.5 * fi)) / (5.5 * (1.0 - 0.15 * k)), across / (3.0 * (1.0 + 0.12 * k)));
        float e = length(b);
        float d = (e - 1.0) * 3.0;
        float lit = 0.6 + 0.4 * smoothstep(0.6, -0.6, b.x); // its front, toward the way it swims
        col += vec3(0.6, 0.85, 1.0) * (exp(-d * d * 1.5) * 0.22 + 0.16 * (1.0 - smoothstep(0.7, 1.0, e)) * e) * lit;
    }
    // the stem
    if (u > 26.0) {
        col += vec3(0.5, 0.7, 1.0) * exp(-across * across / 0.4) * 0.1 * (1.0 - 0.6 * u / L);
        // its lights, unevenly spaced, a wave of light running down now and then
        float sp = 15.0;
        float kk = floor((u - 30.0) / sp + 0.5);
        float hk = hash(vec2(kk, seed.x + 8.0));
        float uk = 30.0 + kk * sp + (hk - 0.5) * 6.0;
        if (uk >= 30.0 && uk < L) {
            float wave = fract(time / 20.0 + hash(seed + 5.3)); // every 20 s (divides 600)
            float run = (u - wave * (L + 300.0)) / 30.0;
            float bright = 0.55 + 2.0 * exp(-run * run);
            vec3 lc = hk < 0.3 ? vec3(0.85, 0.5, 1.0) : hk < 0.8 ? vec3(0.4, 0.85, 1.0) : vec3(1.0, 0.7, 0.45);
            float d = length(vec2(u - uk, across));
            float r = mix(1.1, 1.9, hash(vec2(kk, seed.x + 3.0)));
            col += lc * exp(-d * d / (r * r)) * 0.55 * bright;
            // the tuft hanging below it
            float tl = mix(6.0, 14.0, hk);
            if (dy > 0.0 && dy < tl) {
                float tx = u - uk - 1.6 * sin(dy * 0.35 - turn * 70.0 + hk * TAU) * dy / tl;
                col += lc * exp(-tx * tx / 0.35) * (1.0 - dy / tl) * 0.18 * bright;
            }
        }
    }
    return col * (1.0 - 0.5 * clamp(u / L, 0.0, 1.0));
}

// A few lanternfish crossing: in the dark only their lights show, rows of
// them along the belly, a few along the side and near the tail, an eye
// catching the light, and the faintest edge of the body.
vec3 lanternfish(vec2 f1, vec2 res1, float ph, vec2 seed, float dir, float time) {
    float x = dir > 0.0 ? f1.x : res1.x - f1.x;
    float lead = mix(-60.0, res1.x + 260.0, ph);
    float y0 = mix(0.3, 0.8, hash(seed + 6.1)) * res1.y;
    if (abs(f1.y - y0) > 70.0 || x > lead + 40.0 || x < lead - 360.0) return vec3(0.0);
    float turn = TAU * time / 600.0;
    vec3 col = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        vec2 sf = seed + fi * 2.7;
        float Lf = mix(42.0, 56.0, hash(sf + 0.3));
        vec2 at = vec2(lead - fi * 70.0 - hash(sf + 0.9) * 30.0,
                       y0 + (hash(sf + 1.5) - 0.5) * 80.0 + 9.0 * sin(turn * 9.0 + fi * 2.1));
        vec2 p = vec2(x - at.x, f1.y - at.y);
        if (abs(p.x) > 0.68 * Lf || abs(p.y) > 0.32 * Lf) continue;
        float xn = p.x / Lf; // -0.5 tail to 0.5 snout
        // the body's wave, toward the tail
        p.y -= 0.05 * Lf * sin(turn * 150.0 - 6.0 * xn + fi) * smoothstep(0.25, -0.5, xn);
        float hh = 0.16 * Lf * sqrt(max(0.0, 1.0 - 4.0 * xn * xn));
        // the faint edge of its body
        float eb = -p.y - hh; // its back, lit faintly from above
        col += vec3(0.35, 0.55, 0.75) * exp(-eb * eb * 0.6) * 0.09 * step(-0.48, xn) * step(p.y, 0.0);
        // the forked tail
        float tx = (-xn - 0.48) * Lf;
        if (tx > 0.0 && tx < 0.16 * Lf) {
            float fork = abs(abs(p.y) - tx * 0.9);
            col += vec3(0.35, 0.55, 0.75) * exp(-fork * fork * 0.8) * 0.07;
        }
        // a row of lights along the belly
        float spx = Lf / 12.0;
        float xi = clamp((floor(p.x / spx) + 0.5) * spx, -0.42 * Lf, 0.36 * Lf);
        float yb = 0.82 * 0.16 * Lf * sqrt(max(0.0, 1.0 - 4.0 * (xi / Lf) * (xi / Lf)));
        vec2 dp = p - vec2(xi, yb);
        col += vec3(0.45, 0.78, 1.0) * exp(-dot(dp, dp) / 0.9) * 0.9;
        // a few higher on the side
        float xs = clamp((floor(p.x / (Lf / 8.0)) + 0.5) * (Lf / 8.0), -0.2 * Lf, 0.2 * Lf);
        vec2 ds = p - vec2(xs, 0.3 * 0.16 * Lf);
        col += vec3(0.45, 0.78, 1.0) * exp(-dot(ds, ds) / 0.7) * 0.5;
        // one near the tail, the eye
        vec2 dt = p - vec2(-0.44 * Lf, -0.05 * Lf);
        col += vec3(0.6, 0.85, 1.0) * exp(-dot(dt, dt) / 1.2) * 0.8;
        vec2 de = p - vec2(0.35 * Lf, -0.03 * Lf);
        float ring = length(de) - 0.055 * Lf;
        col += vec3(0.5, 0.75, 0.95) * exp(-ring * ring * 1.5) * 0.25;
    }
    return col;
}

// An anglerfish's lure: a bright bulb hanging on a thin stalk, swaying,
// lighting the water around it, now and then dimming out and back; below it,
// barely, the glint of teeth.
vec3 anglerLure(vec2 f1, vec2 res1, float ph, vec2 seed, float time) {
    float turn = TAU * time / 600.0;
    vec2 at = vec2(mix(0.15, 0.85, hash(seed + 7.1)) * res1.x + 60.0 * sin(TAU * ph + hash(seed + 7.3) * TAU),
                   mix(0.4, 0.85, hash(seed + 7.5)) * res1.y + 14.0 * sin(turn * 25.0));
    vec2 d = f1 - at;
    if (dot(d, d) > 150.0 * 150.0) return vec3(0.0);
    float there = smoothstep(0.1, 0.2, ph) * (1.0 - smoothstep(0.8, 0.9, ph));
    // blinking: every 10 s, now and then, it goes dark for a moment
    float bt = fract(time / 10.0);
    float blink = 1.0 - step(0.5, hash(vec2(floor(time / 10.0), seed.x + 2.0))) * smoothstep(0.0, 0.08, bt) * (1.0 - smoothstep(0.2, 0.4, bt));
    float l = length(d);
    vec3 bulb = vec3(0.75, 0.95, 1.0) * exp(-l * l / 5.0) + vec3(0.3, 0.75, 1.0) * (exp(-l / 9.0) * 0.4 + exp(-l / 45.0) * 0.07);
    // the stalk, curving back and down from it
    vec2 sd = d - vec2(-22.0, 18.0);
    float stalk = abs(length(sd) - 28.5);
    float onStalk = step(0.0, -sd.y + 6.0) * step(sd.x, 6.0) * smoothstep(40.0, 5.0, l);
    vec3 col = bulb + vec3(0.3, 0.6, 0.8) * exp(-stalk * stalk / 0.4) * onStalk * 0.25;
    // the teeth below, a few slivers along a curve, lit faintly
    vec2 td = d - vec2(-34.0, 40.0);
    float jaw = length(td * vec2(1.0, 1.4)) - 30.0;
    if (abs(jaw) < 6.0 && td.y < 0.0 && td.x > -20.0) {
        float tooth = fract((td.x + 40.0) / 6.0) - 0.5;
        col += vec3(0.7, 0.85, 1.0) * exp(-tooth * tooth * 60.0) * exp(-jaw * jaw * 0.25) * 0.14;
    }
    return col * there * blink;
}

vec3 visitors(vec2 f1, vec2 res1, float time) {
    float tc = time + 37.0;
    float ph = fract(tc / 120.0);
    float gen = mod(floor(tc / 120.0), 5.0);
    vec2 seed = vec2(gen * 2.3, 9.1);
    float pick = hash(seed);
    float dir = hash(seed + 1.3) < 0.5 ? 1.0 : -1.0;
    if (pick < 0.4) return siphonophore(f1, res1, ph, seed, dir, time);
    if (pick < 0.72) return lanternfish(f1, res1, ph, seed, dir, time);
    if (pick < 0.9) return anglerLure(f1, res1, ph, seed, time);
    return vec3(0.0);
}

// ---------- A comb jelly ----------
// A comb jelly (Beroe-like) gliding mouth first: a clear lemon of a body,
// and its eight rows of combs, beating in waves that run along them, each
// beat breaking the light into a running rainbow.
vec3 combJelly(vec2 f1, vec2 res1, float ph, vec2 seed, float time) {
    float Hh = mix(36.0, 58.0, hash(seed + 0.3)); // half its length
    float W = 0.56 * Hh;
    vec2 at = vec2(mix(0.12, 0.88, hash(seed + 1.7)) * res1.x + 0.08 * res1.x * sin(TAU * ph + seed.x),
                   mix(res1.y + 2.0 * Hh, -2.0 * Hh, ph));
    vec2 d = f1 - at;
    if (dot(d, d) > 1.3 * 1.3 * Hh * Hh) return vec3(0.0);
    float a = 0.3 * sin(TAU * ph * 3.0 + seed.y);
    d = mat2(cos(a), -sin(a), sin(a), cos(a)) * d;
    float v = d.y / Hh; // -1 its mouth, up front
    float w = W * sqrt(max(0.0, 1.0 - v * v)) * (1.0 - 0.22 * v);
    float u = d.x;
    vec3 col = vec3(0.0);
    vec3 pink = vec3(0.9, 0.55, 0.75);
    // the body: clear, its outline and its gut faint
    float edge = abs(u) - w;
    col += pink * (exp(-edge * edge / 2.0) * 0.08 + (1.0 - smoothstep(-1.0, 1.0, edge)) * 0.018);
    col += pink * exp(-u * u / (0.02 * W * W)) * 0.03 * smoothstep(1.0, 0.2, abs(v));
    // the rows of combs
    float spin = TAU * time / 600.0 * 7.0 + seed.x;
    for (int i = 0; i < 8; i++) {
        float phi = float(i) * TAU / 8.0 + spin;
        float xi = w * sin(phi) * 0.92;
        float dd = u - xi;
        if (abs(dd) > 3.0 || v < -0.8 || v > 0.88) continue;
        float plates = pow(0.5 + 0.5 * cos(v * Hh * TAU / 3.2), 2.0);
        float wave = 0.5 + 0.5 * sin(v * 9.0 + time * TAU * 1.5 + float(i) * 0.8);
        float hue = fract(v * 1.2 - time * 0.7 + float(i) * 0.125);
        vec3 rainbow = 0.5 + 0.5 * cos(TAU * (hue + vec3(0.0, 0.33, 0.67)));
        float front = cos(phi) > 0.0 ? 1.0 : 0.35;
        col += rainbow * exp(-dd * dd / 1.2) * plates * (0.25 + 0.75 * wave * wave * wave) * front * smoothstep(0.88, 0.6, abs(v - 0.04)) * 0.75;
    }
    return col * smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.95, 1.0, ph));
}

// A comb jelly, most of the time, on a 150 s cycle.
vec3 combs(vec2 f1, vec2 res1, float time) {
    float tc = time + 23.0;
    float gen = mod(floor(tc / 150.0), 4.0);
    vec2 seed = vec2(gen * 2.9 + 3.0, 7.7);
    if (hash(seed) > 0.8) return vec3(0.0);
    return combJelly(f1, res1, fract(tc / 150.0), seed, time);
}

// ---------- The cursor: a lure ----------
// The cursor's neon colors, the jellyfish's, one after another: ocean blue
// to violet and pink and back, then to cyan and the crystal jelly's green
// and back (so no two far apart blend into gray), NEON_HOLD seconds each,
// the last of them blending into the next.
const int NEONS = 8;
const vec3 NEON[NEONS] = vec3[](
    vec3(0.25, 0.6, 1.0), vec3(0.6, 0.45, 1.0), vec3(1.0, 0.42, 0.66), vec3(0.6, 0.45, 1.0),
    vec3(0.25, 0.6, 1.0), vec3(0.3, 0.85, 1.0), vec3(0.35, 0.95, 0.65), vec3(0.3, 0.85, 1.0));
const float NEON_HOLD = 12.5; // (NEONS times it divides 600)
vec3 CURSOR = vec3(0.25, 0.6, 1.0); // the cursor's color now (set in mainImage)
// how opaque a block is inside its tube: filled, so it reads as a window with
// focus (Ghostty draws a hollow block in one without), the water showing
// through and the letter glowing over it
const float CURSOR_ALPHA = 0.45;
const vec3 TUBE_LIGHT = vec3(0.7, 0.9, 1.0); // its rim's light, as a jellyfish's, nearly white
const float TUBE_PX = 0.8; // the rim's width, in pixels of a 1x screen
const float CURSOR_LETTER = 0.75; // the letter under a block, glowing: how near white, from the cursor's color
const float HALO = 0.22; // its glow in the water around it
const float HALO_REACH = 0.7; // in font heights
const vec3 PALE = vec3(0.7, 0.97, 1.0);
const float SPARK_LIFE = 0.8; // seconds a stirred speck glows
const int SPARKS = 9; // specks stirred by a letter
const float SPARK_REACH = 0.9; // how far around the letter, in font heights
const float WORD_JUMP = 8.0; // same-row moves up to this many cells are word jumps
const float JUMP_ACROSS = 20.0; // moves this many cells across are jumps, on any row (to another pane)
const float CADENCE = 0.15; // seconds assumed between keystrokes, for the letters before
const int SPARK_WAKE = 3; // letters whose specks still show while typing on
const float DART = 0.3; // seconds the lure takes to arrive
const float DART_BEND = 2.0; // most its path curves aside, in font heights
const float TRAIL_LIFE = 2.6; // seconds a bubble of its trail rises
const float TRAIL_CELL = 0.7; // one bubble at most per square this wide, in font heights
const float TRAIL_SHARE = 0.3;
const float BURST_LIFE = 0.95; // seconds a bubble grows and bursts, at most
const float STRENGTH = 0.9;

float sdBox(vec2 p, vec2 c, vec2 h) {
    vec2 d = abs(p - c) - h;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A speck of light d pixels away, its core r wide: a sharp core and a soft
// glow, gone within 6 r.
float speck(float d, float r) {
    float a = d / r, b = d / (3.0 * r);
    return exp(-a * a) * 0.9 + exp(-b * b) * 0.25;
}

// The specks a letter stirs around its cell's center c, `age` seconds after.
vec3 stirred(vec2 p, vec2 c, float age, float height, float seed) {
    vec3 col = vec3(0.0);
    if (age < 0.0 || age > SPARK_LIFE + 0.2) return col;
    vec2 d = p - c;
    float reach = height * (SPARK_REACH + 0.6);
    if (dot(d, d) > reach * reach) return col;
    float r = max(0.9, 0.045 * height);
    for (int i = 0; i < SPARKS; i++) {
        vec2 h = vec2(seed * 31.0, float(i));
        float a = age - hash(h + 0.3) * 0.2;
        if (a < 0.0 || a > SPARK_LIFE) continue;
        vec2 at = c + (vec2(hash(h + 1.1), hash(h + 2.2)) - 0.5) * 2.0 * SPARK_REACH * height * vec2(1.0, 0.7)
                + vec2(0.0, -0.3 * height * a);
        float flash = smoothstep(0.0, 0.05, a) * exp(-a / (0.25 * SPARK_LIFE));
        col += mix(GLOW, PALE, hash(h + 3.3) * 0.6) * speck(length(p - at), r) * flash;
    }
    return col;
}

// A ring of light spreading from the cell centered at c, half size hs.
// A bubble: a thin bright rim, a glint up on its side, a soft glow around.
// d from its middle, r its radius, wide how much wider than tall it is.
float bubbleShape(vec2 d, float r, float wide) {
    d *= vec2(1.0 / wide, wide);
    float l = length(d);
    if (l > r * 2.5) return 0.0;
    float rim = (l - r) / max(0.7, 0.12 * r);
    vec2 gl = d - vec2(-0.35, -0.4) * r;
    float glint = dot(gl, gl) / max(0.5, 0.06 * r * r);
    return exp(-rim * rim) * 0.55 + exp(-glint) * 0.8 + exp(-l / r) * 0.12;
}

// A bubble around the cell centered at c, `age` seconds after the cursor
// came: it swells quickly, then slowly, wobbling, and after a while (its
// own) the film tears open at a random point, the hole racing round both
// ways with the rim rolling up at its edges, flinging droplets out along
// their way that slow in the water and fade. Each one its own size, timing,
// tear and spray.
vec3 burst(vec2 p, vec2 c, float age, float height, float seed) {
    if (age < 0.0 || age > BURST_LIFE) return vec3(0.0);
    vec4 hs = hash4(vec2(seed * 13.0, 4.1));
    vec4 ht = hash4(vec2(seed * 13.0, 9.7));
    float Rmax = height * mix(0.68, 0.95, hs.x);
    vec2 d = p - c - (ht.xy - 0.5) * 0.15 * height; // not quite centered
    float l = length(d);
    if (l > Rmax * 1.1 + 1.3 * height) return vec3(0.0);
    vec3 film = mix(PALE, CURSOR, 0.3);
    vec3 col = vec3(0.0);
    float grow = 1.0 - exp(-age * mix(8.0, 12.0, hs.z));
    float R = Rmax * mix(0.3, 1.0, grow);
    float th = atan(d.y, d.x);
    float wob = 0.05 * sin(age * 13.0 + hs.w * TAU) * (1.0 - 0.6 * grow);
    float Rt = R * (1.0 + wob * cos(2.0 * th + hs.w * 3.0) + 0.015 * sin(3.0 * th + age * 9.0 + seed * 5.0));
    float w = max(0.8, 0.04 * height);
    float pop = mix(0.25, 0.45, hs.y); // when it bursts
    float dur = mix(0.1, 0.22, ht.w); // how long the hole takes round
    float a = age - pop;
    float th0 = ht.z * TAU; // where it tears
    float dth = abs(mod(th - th0 + PI, TAU) - PI);
    float open = a > 0.0 ? a / dur * (PI + 0.3) : -1.0;
    if (dth > open) {
        // the film: a bright rim, the rolled-up edge of the hole brighter
        // still, a glint up on its side and a fainter one low on the other
        float rim = (l - Rt) / w;
        float bead = open > 0.0 ? exp(-pow((dth - open) * Rt / (3.0 * w), 2.0)) : 0.0;
        col += film * exp(-rim * rim) * (0.5 + 1.6 * bead);
        vec2 g1 = d - vec2(-0.42, -0.45) * Rt;
        vec2 g2 = d - vec2(0.45, 0.5) * Rt;
        col += PALE * (exp(-dot(g1, g1) / max(1.0, 0.014 * Rt * Rt)) * 0.55 + exp(-dot(g2, g2) / max(1.0, 0.006 * Rt * Rt)) * 0.2);
        col += film * 0.05 * (1.0 - smoothstep(0.0, Rt, l));
    }
    // the spray, from where the rim was when the hole passed
    if (a > 0.0) {
        int n = 6 + int(hs.w * 9.0);
        float rd = max(0.7, 0.03 * height);
        for (int i = 0; i < 15; i++) {
            if (i >= n) break;
            vec4 hd = hash4(vec2(seed * 13.0 + float(i), 21.3));
            float side = hd.x < 0.5 ? -1.0 : 1.0;
            float off = mix(0.2, PI, hd.y);
            float ad = a - off / (PI + 0.3) * dur;
            if (ad < 0.0) continue;
            float ang = th0 + side * off;
            vec2 radial = vec2(cos(ang), sin(ang));
            vec2 way = normalize(radial * mix(0.5, 1.3, hd.z) + side * vec2(-radial.y, radial.x) * 0.7);
            vec2 at = c + (ht.xy - 0.5) * 0.15 * height + radial * Rt + way * height * mix(0.3, 0.9, hd.w) * (1.0 - exp(-ad * 7.0));
            col += film * speck(length(p - at), rd * mix(0.7, 1.5, hd.z)) * exp(-ad / mix(0.2, 0.45, hd.w)) * 0.9;
        }
    }
    return col * smoothstep(0.0, 0.06, age);
}

// ---------- Bubbles ----------
// A small bubble rising in the dark: no outline drawn, only its edge
// catching the light, faintly, most at its top and bottom (where light
// bends through it), its body a breath brighter than the water. d from its
// center, r its radius, wide how much flatter than round.
float fizzBubble(vec2 d, float r, float wide) {
    d *= vec2(1.0 / wide, wide);
    float l = length(d);
    if (l > r * 1.6) return 0.0;
    float rim = (l - 0.9 * r) / max(0.9, 0.25 * r);
    float v = d.y / max(l, 0.001);
    return exp(-rim * rim) * (0.12 + 0.3 * v * v) + exp(-l * l / (r * r)) * 0.04;
}

// The cursor's animations, in screen pixels: light for the water.
vec3 lureLight(vec2 p) {
    float t = iTime - iTimeCursorChange;
    vec4 c = iCurrentCursor;
    vec4 pr = iPreviousCursor;
    if (t < 0.0 || t > DART + max(TRAIL_LIFE, BURST_LIFE)) return vec3(0.0);
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(pr.z, pr.w) <= 0.0) return vec3(0.0);
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = pr.xy + vec2(pr.z, -pr.w) * 0.5;
    vec2 move = cc - pc;
    if (length(move) < 0.5) return vec3(0.0);
    float height = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float width = c.z < 0.3 * height || c.z > c.w ? height * FONT_EM.x / FONT_EM.y : c.z; // a bar or an underline
    float row = floor(height * 1.08 + 0.5);
    float rows = floor(abs(move.y) / row + 0.5);
    float seed = mod(iTimeCursorChange, 600.0);
    bool typing = rows == 0.0 && abs(move.x) <= width * 1.5;
    bool jump = rows >= 2.0 || abs(move.x) >= width * JUMP_ACROSS;
    // word jumps and short moves along the line (w, b, completions) get nothing:
    // they come often, and a landing each time would be busy
    if (!typing && rows == 0.0 && abs(move.x) <= width * WORD_JUMP) return vec3(0.0);
    vec3 light = vec3(0.0);
    if (typing) {
        // specks around the letter just typed, and on forward steps those before
        if (t < SPARK_LIFE + 0.2 + float(SPARK_WAKE) * CADENCE) {
            for (int i = 0; i < SPARK_WAKE; i++) {
                if (i > 0 && move.x <= 0.0) break;
                float x = c.x + (move.x > 0.0 ? -0.5 : 0.5) * width - float(i) * width;
                vec2 center = vec2(x, cc.y);
                light += stirred(p, center, t + float(i) * CADENCE, height, hash(floor(center / vec2(width, row))));
            }
        }
    } else if (!jump) {
        // Enter, a line up or down, a long way along it: only a stir (a
        // bubble each time would be busy, as in nvim's j and k)
        light += stirred(p, cc, t - 0.05, height, hash(vec2(seed, 3.1))) * 0.7;
    } else {
        float len = length(move);
        vec2 dir = move / len;
        vec2 nrm = vec2(-dir.y, dir.x);
        float bend = min(0.15 * len, DART_BEND * height) * (hash(vec2(seed, 1.7)) < 0.5 ? 1.0 : -1.0);
        // speeding up and slowing down again
        float td = clamp(t / DART, 0.0, 1.0);
        float u = td * td * (3.0 - 2.0 * td);
        // a trail of small bubbles: let go where the lure passes (staggered
        // cells near its path, each anywhere in its cell), rising and swaying
        float along = clamp(dot(p - pc, move) / (len * len), 0.0, 1.0);
        vec2 onPath = pc + move * along + nrm * bend * sin(PI * along);
        if (length(p - onPath) < 4.0 * height) {
            float cell = max(6.0, TRAIL_CELL * height);
            float gy0 = floor(p.y / cell);
            for (int k = 0; k < 4; k++) {
                float gy = gy0 + float(k);
                float shift = hash(vec2(gy, seed + 0.5)) * cell;
                float gx = (p.x + shift) / cell;
                for (int m = 0; m < 2; m++) {
                    vec2 g = vec2(floor(gx) + (m == 0 ? 0.0 : (fract(gx) < 0.5 ? -1.0 : 1.0)), gy);
                    float hg = hash(g + seed);
                    if (hg > TRAIL_SHARE * 1.3) continue;
                    vec4 hb = hash4(g + seed + 2.3);
                    vec2 gc = vec2(g.x * cell - shift, gy * cell) + cell * (0.15 + 0.7 * hb.xy);
                    float alongC = clamp(dot(gc - pc, move) / (len * len), 0.0, 1.0);
                    float off = length(gc - pc - move * alongC - nrm * bend * sin(PI * alongC));
                    if (off > 1.2 * height) continue;
                    // when the lure passed it (its easing inverted), and how fast
                    // it went there: the faster, the more bubbles and the larger
                    float tp = 0.5 - sin(asin(1.0 - 2.0 * alongC) / 3.0);
                    float speed = 4.0 * tp * (1.0 - tp); // 0 to 1
                    if (hg > TRAIL_SHARE * mix(0.3, 1.3, speed)) continue;
                    float passed = DART * tp;
                    float age = t - passed - hg * 0.15;
                    if (age < 0.0 || age > TRAIL_LIFE) continue;
                    // most small, a few large, these rising faster and swaying more
                    float size = hb.z * hb.z * hb.z;
                    float r = height * mix(0.04, 0.2, size) * (1.0 - 0.4 * off / (1.2 * height)) * mix(0.6, 1.2, speed);
                    vec2 at = gc + vec2(height * mix(0.06, 0.16, size) * sin(age * mix(3.0, 4.5, hb.w) + hb.w * TAU) * min(age * 2.0, 1.0),
                                        -height * mix(0.35, 0.8, sqrt(size)) * age);
                    // fading out slowly over its long way up
                    float fade = smoothstep(0.0, 0.1, age) * pow(1.0 - age / TRAIL_LIFE, 1.5);
                    float wide = 1.0 + 0.1 * size * (1.0 + 0.5 * sin(age * 9.0 + hb.y * TAU));
                    light += mix(PALE, CURSOR, 0.35) * fizzBubble(p - at, r, wide) * fade * 1.4;
                }
            }
        }
        // the lure itself: a bubble darting along in a blue glow, gone as
        // it lands, bursting around the cursor
        vec2 at = pc + move * u + nrm * bend * sin(PI * u);
        float lure = 1.0 - smoothstep(DART * 0.8, DART + 0.1, t);
        light += (mix(PALE, CURSOR, 0.3) * fizzBubble(p - at, 0.28 * height, 1.1) * 1.6
                  + CURSOR * exp(-length(p - at) / (0.4 * height)) * 0.35) * lure;
        light += burst(p, cc, t - DART * 0.85, height, hash(vec2(seed, 5.3)));
    }
    return light * STRENGTH;
}

// ---------- The water stirred ----------
const float SURGE_PX = 5.5; // how far a long jump stirs the screen at most, in pixels of a 1x screen
const float SURGE_LIFE = 2.4; // seconds until the water is calm again after a jump
const float SURGE_TAIL = 0.33; // after any other move, of SURGE_PX: a faint sway, fading within a second
const float SURGE_FAST = 6.0; // how much faster it sways while stirred (a whole number)

// How much a jump stirs the water at p (screen pixels): the wobble growing
// stronger and swaying faster around where the cursor lands, at once,
// spreading out from there as it calms; the more, the farther it went. (On
// its way, the bubbles are enough.) Any other move, a key typed, leaves a
// faint sway around the cursor, fading within a second: a shader knows only
// the last move, so a key typed right after a jump ends its surge, which
// then sinks into this instead of stopping dead.
float surge(vec2 p, float ps) {
    float t = iTime - iTimeCursorChange;
    if (t < 0.0 || t > SURGE_LIFE) return 0.0;
    vec4 c = iCurrentCursor;
    vec4 pr = iPreviousCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0 || min(pr.z, pr.w) <= 0.0) return 0.0;
    vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
    vec2 pc = pr.xy + vec2(pr.z, -pr.w) * 0.5;
    vec2 move = cc - pc;
    float len = length(move);
    if (len < 0.5) return 0.0;
    float height = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
    float width = c.z < 0.3 * height || c.z > c.w ? height * FONT_EM.x / FONT_EM.y : c.z;
    float row = floor(height * 1.08 + 0.5);
    bool jump = floor(abs(move.y) / row + 0.5) >= 2.0 || abs(move.x) >= width * JUMP_ACROSS;
    float d = length(p - cc);
    if (!jump) {
        float dt = d / (5.0 * height);
        if (dt > 2.5 || t > 1.0) return 0.0;
        return SURGE_TAIL * exp(-dt * dt) * (1.0 - smoothstep(0.0, 1.0, t));
    }
    // from where it lands, at once
    float R = height * (4.0 + 18.0 * t);
    float strength = mix(0.35, 1.0, smoothstep(0.0, 60.0 * width, len));
    return strength * exp(-d * d / (R * R)) * smoothstep(0.0, 0.08, t) * exp(-t * 1.6);
}

// The water's wobble at f (1x pixels), about -1 to 1 each way: slow waves
// crossing each other (whole cycles in 600 s), k their sharpness.
vec2 wobble(vec2 f, float turn, float k) {
    f *= k;
    return vec2(sin(f.y * 0.021 + f.x * 0.005 + turn * 55.0) + 0.5 * sin(f.y * 0.047 - turn * 75.0),
                sin(f.x * 0.017 - f.y * 0.007 - turn * 45.0) + 0.5 * sin(f.x * 0.041 + turn * 65.0)) / 1.5;
}

// The screen at p, between pixels blended (where the wobble reads it).
vec4 screenAt(vec2 p) {
    if (!WOBBLE_TEXT) return markTexel(p);
    vec2 res = iResolution.xy;
    return texture(iChannel0, clamp(p, vec2(0.5), res - 0.5) / res);
}

const float MARK_LIT = 0.2; // how much brighter marked letters glow
const float MARK_GLOW = 0.5; // the cold light around them

void mainImage(out vec4 fragColor, in vec2 fragCoord0)
{
    vec2 res = iResolution.xy;
    float ps = pixelScale();
    float slot = mod(iTime, 600.0) / NEON_HOLD;
    int ni = int(slot) % NEONS;
    CURSOR = mix(NEON[ni], NEON[(ni + 1) % NEONS], smoothstep(0.6, 1.0, fract(slot)));
    vec4 fan = vec4(0.0); // the shafts' noises (outside any branch: shared by the block)
    if (RAYS) {
        vec2 cell = mod(floor(fragCoord0), 2.0);
        vec2 side = vec2(cell.x == (dFdx(cell.x) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0,
                         cell.y == (dFdy(cell.y) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0);
        float own = raysNoise((fragCoord0 + 0.5 * side) / ps, res / ps, mod(iTime, 600.0), cell);
        float beside = own + side.x * dFdx(own);
        vec2 row = cell.x < 0.5 ? vec2(own, beside) : vec2(beside, own);
        vec2 other = row + side.y * dFdy(row);
        fan = cell.y < 0.5 ? vec4(row, other) : vec4(other, row);
    }
    // the whole screen wobbling gently, as seen through moving water
    vec2 fragCoord = fragCoord0;
    if (WOBBLE_TEXT) {
        float turn = TAU * mod(iTime, 600.0) / 600.0;
        vec2 shift = WOBBLE_PX * ps * wobble(fragCoord0 / ps, turn, 0.6);
        // around the cursor it moves as one, by whole pixels: read between
        // pixels, its edges and the letter under it would flicker
        vec4 c = iCurrentCursor;
        if (iCursorVisible != 0 && min(c.z, c.w) > 0.0) {
            vec2 cc = c.xy + vec2(c.z, -c.w) * 0.5;
            float fh = c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w;
            float near = 1.0 - smoothstep(0.5 * fh, 1.5 * fh, sdBox(fragCoord0, cc, c.zw * 0.5));
            // stirred by the cursor: the same water, swaying harder and faster
            float st = SURGE ? surge(fragCoord0, ps) : 0.0;
            if (st > 0.0) shift += SURGE_PX * ps * st * wobble(fragCoord0 / ps * 1.3 + 311.0, turn * SURGE_FAST, 1.0);
            if (near > 0.0) shift = mix(shift, floor(WOBBLE_PX * ps * wobble(cc / ps, turn, 0.6) + 0.5), near);
        }
        fragCoord += shift;
    }
    vec2 uv = fragCoord / res;
    vec2 f1 = fragCoord / ps; // sizes are in pixels of a 1x screen
    vec2 res1 = res / ps;
    float time = mod(iTime, 600.0);
    vec3 bg = iBackgroundColor;
    float dark = 1.0 - smoothstep(0.35, 0.6, dot(bg, vec3(0.299, 0.587, 0.114)));

    // this pixel and the four beside it, a seam's width away: whether it is
    // text, whether text is next to it (then the sea keeps a dark seam
    // around the letter), and whether any of them is a marked letter's stem
    float sd = max(1.0, floor(SEAM * ps + 0.5));
    vec4 src = screenAt(fragCoord);
    vec4 n1 = screenAt(fragCoord + vec2(sd, 0.0));
    vec4 n2 = screenAt(fragCoord - vec2(sd, 0.0));
    vec4 n3 = screenAt(fragCoord + vec2(0.0, sd));
    vec4 n4 = screenAt(fragCoord - vec2(0.0, sd));
    vec3 col0 = overBackground(src);
    float ink = inkOf(col0);
    float i1 = inkOf(overBackground(n1)), i2 = inkOf(overBackground(n2));
    float i3 = inkOf(overBackground(n3)), i4 = inkOf(overBackground(n4));
    float seam = max(max(i1, i2), max(i3, i4));
    float vis = (1.0 - ink) * (1.0 - seam);

    // Marked text is bioluminescent: letters glowing cold from within, and
    // a cold light breathing slowly just around them, in the dark seam.
    // Told here, before the scene: what the four reads tell is done with
    // then, and the scene has more room (a GPU runs fewer pixels at once
    // the more a shader keeps at a time).
    vec3 accent = vec3(0.0);
    if (ACCENTS) {
        // a letter's pixel over the clearest of the four beside it (its
        // background), or beside letters, in the dark seam, each of the four
        // over this pixel: one copy of the test for both, as five took
        // registers from the whole shader
        vec4 B = src, m = vec4(0.0);
        if (ink > 0.0) {
            B = i1 < i2 ? n1 : n2;
            float iB = min(i1, i2);
            if (i3 < iB) { B = n3; iB = i3; }
            if (i4 < iB) B = n4;
        }
        int tries = (ink > 0.0 ? 1 : seam > 0.0 ? 4 : 0) + int(min(iTime, 0.0));
        for (int i = 0; i < tries; i++) {
            vec4 mi = markFit(ink > 0.0 ? src : i < 2 ? (i < 1 ? n1 : n2) : (i < 3 ? n3 : n4), B);
            if (mi.a > m.a) m = mi;
        }
        if (m.a > 0.0) {
            vec3 own = m.rgb / m.a;
            float breathe = 0.75 + 0.25 * sin(TAU * 60.0 * time / 600.0 + uv.x * 3.0); // every 10 s
            accent = ink > 0.0 ? mix(own, GLOW, 0.4) * m.a * MARK_LIT
                               : mix(own, GLOW, 0.55) * m.a * MARK_GLOW * breathe * dark;
        }
    }

    // deep water where the background is (opaque: over the terminal's
    // background color, so empty cells don't turn black either)
    vec3 water = mix(WATER_TOP, WATER_DEEP, pow(uv.y, 0.7));
    vec3 col = col0 + (water - bg) * (1.0 - ink) * dark + accent;
    if (vis > 0.0) {
        vec3 light = vec3(0.0);
        float stir = 0.0; // the jellies stir the plankton they pass
        vec3 jl = JELLIES ? jellies(f1, res1, time, stir) * 1.15 : vec3(0.0);
        if (PLANKTON) light += plankton(f1, res1, time, min(stir, 1.0));
        if (RAYS) light += rays(f1, res1, time, fan);
        light += jl;
        if (VISITORS) light += visitors(f1, res1, time);
        if (COMB) light += combs(f1, res1, time);
        light *= DEPTH;
        if (LURE) light += lureLight(fragCoord);
        light *= vis;
        col = dark > 0.5 ? col + light : col * (1.0 - 0.5 * clamp(light * 3.0, 0.0, 1.0));
    }

    // the cursor (after the scene, which then has more room): its
    // rectangle, whether it is drawn lit now (read from the screen at its corner, as Ghostty hands colors to shaders in Display P3
    // and the cursor's uniform need not match), and the pixels around it
    vec4 cur = iCurrentCursor;
    vec2 cc = cur.xy + vec2(cur.z, -cur.w) * 0.5;
    float fh = fontHeight();
    float toCursor = sdBox(fragCoord, cc, cur.zw * 0.5);
    bool cursorOn = false;
    vec3 cursorShown = vec3(0.0);
    // without focus a block is hollow (Ghostty's outline): read at its very
    // corner, drawn all rim as a bar is, the box left empty
    bool hollow = iFocus == 0 && cur.z < cur.w && cur.z > 0.3 * fh;
    if (LURE && iCursorVisible != 0 && min(cur.z, cur.w) > 0.0 && toCursor < HALO_REACH * fh * 3.0) {
        vec4 corner = markTexel(hollow ? vec2(cur.x + 0.5, cur.y - cur.w + 0.5)
                                       : vec2(cur.x + 0.5 * min(cur.z, 2.0), cur.y - cur.w + 1.0));
        cursorShown = overBackground(corner);
        cursorOn = distance(cursorShown, bg) > 0.25;
    }

    if (cursorOn) {
        // the four beside it again, and this pixel as it came
        vec3 col0 = overBackground(screenAt(fragCoord));
        float i1 = inkOf(overBackground(screenAt(fragCoord + vec2(sd, 0.0))));
        float i2 = inkOf(overBackground(screenAt(fragCoord - vec2(sd, 0.0))));
        float i3 = inkOf(overBackground(screenAt(fragCoord + vec2(0.0, sd))));
        float i4 = inkOf(overBackground(screenAt(fragCoord - vec2(0.0, sd))));
        // its glow in the water, breathing slowly (every 6 s), right up to it:
        // the cursor's own seam does not hide it, only that of letters beside it
        float inRect1 = step(sdBox(fragCoord + vec2(sd, 0.0), cc, cur.zw * 0.5), 0.0);
        float inRect2 = step(sdBox(fragCoord - vec2(sd, 0.0), cc, cur.zw * 0.5), 0.0);
        float inRect3 = step(sdBox(fragCoord + vec2(0.0, sd), cc, cur.zw * 0.5), 0.0);
        float inRect4 = step(sdBox(fragCoord - vec2(0.0, sd), cc, cur.zw * 0.5), 0.0);
        float seamText = max(max(i1 * (1.0 - inRect1), i2 * (1.0 - inRect2)), max(i3 * (1.0 - inRect3), i4 * (1.0 - inRect4)));
        float breathe = 0.8 + 0.2 * sin(TAU * 100.0 * time / 600.0);
        float dh = max(toCursor, 0.0) / (HALO_REACH * fh);
        float halo = HALO * breathe * (exp(-dh * 2.2) * 0.7 + exp(-dh * dh * 12.0) * 0.5);
        if (toCursor > 0.0 && dark > 0.5) col += CURSOR * halo * (1.0 - ink) * (1.0 - seamText);
        // the cursor itself, a blue neon sign, the water showing through: its pixels
        // in the cursor's color take it, edges blended toward the letter
        // under a block (or the water, beside a bar or an underline) keep
        // their share of it
        if (toCursor < 0.0) {
            bool under = cur.z > cur.w;
            bool block = !under && cur.z > 0.3 * fh && !hollow;
            vec3 from = block ? iCursorText : bg;
            vec3 line = cursorShown - from;
            float kc = clamp(dot(col0 - from, line) / max(dot(line, line), 1e-4), 0.0, 1.0);
            // in a block every pixel is the cursor or its letter (whatever
            // color the app gives the letter): how far it is from the cursor's
            if (block) kc = 1.0 - clamp(distance(col0, cursorShown) / max(distance(from, cursorShown), 0.1), 0.0, 1.0);
            if (block || (distance(col0, from + line * kc) < 0.08 && kc >= 0.05)) {
                // a block: filled half with the neon, the water showing
                // through, a rim along its edge, the letter under it glowing;
                // a bar or an underline: all rim
                float inside = -toCursor / ps;
                float rim = exp(-pow(inside / TUBE_PX, 2.0)) + 0.1 * exp(-inside / 3.0);
                vec3 tube = mix(CURSOR, TUBE_LIGHT, 0.5) * (0.85 + 0.15 * breathe);
                vec3 paint = block ? mix(water, CURSOR, CURSOR_ALPHA) + tube * min(rim, 1.0) : tube;
                col = mix(block ? mix(CURSOR, vec3(1.0), CURSOR_LETTER) : water, paint, kc);
            } else if (hollow && dark > 0.5) {
                // inside the outline: a faint glow along it, the middle dark
                col += CURSOR * HALO * breathe * exp(toCursor / (0.08 * fh)) * (1.0 - ink);
            }
        }
    }

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
