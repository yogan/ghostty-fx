// ghostty-fx: Clawd in Space
// ghostty-fx-config: cursor-color = #d97757
// ghostty-fx-config: cursor-text = #141414
// ghostty-fx-cursor: cursor/twinkle.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code e285da30; see fx/README.md, Battery cost):
// external 0.19 W, with accents 0.23 W; built-in 1.09 W, with accents 1.45 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured, with accents not measured; built-in not measured, with accents not measured.
// Accents: text the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out, as when running light. Marked text
// shines gold like the little stars around the astronaut, lit from within,
// with a warm terracotta glow breathing just around it.
// Clawd, a little astronaut, floating in space behind the terminal (own shader):
// - the background turns a plain dark gray (opaque, over the window's
//   glass), with space drawn in halftone dots on a grid: planets
//   shaded by the size of their dots, all lit from the left (a ringed
//   planet in the lower right turning its bands, opposite it a crescent
//   moon in the upper left waxing and waning a little), faint stars
//   twinkling, sparse dust drifting and
//   now and then a shooting star; their places shift a little from day to day,
// - Clawd, a pixel-art critter in a glass bubble helmet, floats about, terracotta
//   with dark eyes, kicking its little legs, tilting into its moves,
//   blinking, with gold pixel stars twinkling around it,
// - it roams the whole screen on a slow path of its own, watches the
//   cursor and keeps out of a soft bubble around it, eased so that typing
//   never jerks it along,
// - all of it behind text, never over it, with a dark seam around every
//   letter (four reads), so text stays as readable as without the effect.
// Text never moves and keeps its colors.

const vec3 SKY = vec3(0.078); // the dark gray between the stars, #141414, no tint
const vec3 DOT = vec3(0.42); // a full halftone dot
const vec3 SKIN = vec3(0.851, 0.467, 0.341); // the critter, #d97757
const vec3 SKIN_SHADE = vec3(0.72, 0.37, 0.26); // its brow
const vec3 EYES = vec3(0.06, 0.05, 0.05);
const vec3 HELMET = vec3(0.80, 0.78, 0.73); // the helmet's rim
const vec3 GLINT = vec3(1.0, 0.99, 0.96); // light on the glass
const vec3 GOLD = vec3(0.98, 0.82, 0.47); // the little stars around it
const float GRID = 10.0; // between halftone dots, in pixels of a 1x screen
const float DOT_R = 2.4; // a planet's full dot's radius, the same
const float DUST_R = 3.6; // the largest a dust dot swells to, the same
const float MASCOT_PIXEL = 4.0; // one pixel of the critter, the same
const float KEEP_AWAY = 5.0; // the bubble around the cursor it keeps out of, in font heights
const float EASE_STEP = 0.3; // seconds the bubble takes to follow a typing step
const float EASE_JUMP = 1.2; // and to leave a cell and open at another after a jump
const float COMET = 37.5; // seconds between shooting stars (divides 600)
const float MARK_LIT = 0.4;
const float MARK_GLOW = 0.4;
const float SEAM = 1.6; // the dark seam around letters, in pixels of a 1x screen
const float TAU = 6.2831853;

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

// The font's height from the cursor, by its shape (see pixelScale()).
float fontHeight() {
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
    return h < 8.0 || h > 300.0 ? CURSOR_HEIGHT_1X * 2.0 : h;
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

// ---------- Space ----------
// Every pixel belongs to one cell of the halftone grid and draws at most
// that cell's dot: the field below says how large and bright, so a pixel
// costs one evaluation of it, whatever the sky shows. Planets are shaded
// spheres, their light turned into the size of the dots, as print does.

// Today, for the places of the planets: they shift a little each day.
float dayHash(float k) {
    return hash(vec2(iDate.x * 13.0 + iDate.y, iDate.z + k * 7.31));
}

// The light on a sphere at p (center c, radius r) from direction L (z
// toward the viewer, y down): 0 to 1 on the disc, -1 off it. q its point
// on the disc, from -1 to 1.
float sphereLight(vec2 p, vec2 c, float r, vec3 L, out vec2 q) {
    q = (p - c) / r;
    float d2 = dot(q, q);
    if (d2 > 1.0) return -1.0;
    return max(dot(vec3(q, sqrt(1.0 - d2)), L), 0.0);
}

// The dot of cell c: x its radius (pixels of a 1x screen), y its brightness.
vec2 cellDot(vec2 c, vec2 res1, float time) {
    vec2 p = (c + 0.5) * GRID;
    float h = hash(c);
    float ang = TAU * time / 600.0; // one turn of every slow motion in 600 s, so the wrap never shows
    float S = min(res1.x, res1.y);
    vec2 dotv = vec2(0.0);
    vec2 q;

    // every dot pulses on a beat of its own, 7.5 to 20 s (a whole number in 600 s)
    float k = 30.0 + floor(hash(c + 3.1) * 50.0);
    float pulse = 0.5 + 0.5 * sin(TAU * k * time / 600.0 + TAU * hash(c + 9.2));

    // stars: a few cells, mostly tiny, one in six larger, twinkling
    if (h < 0.03) {
        float big = hash(c + 5.7);
        float r = big > 0.83 ? mix(1.1, 1.9, pulse) : mix(0.5, 1.1, big) * mix(0.7, 1.0, pulse);
        dotv = vec2(r, mix(0.35, 1.0, pulse * pulse));
    }

    // dust: where two noises drifting on slow circles meet high, a few dots
    // gather and thin, so small specks come, change and go; most of their
    // dots small, a few swelling large as they pulse
    vec2 nq = p / 55.0;
    float n = noise(nq + 5.0 * vec2(cos(ang), sin(ang))) * 0.6
            + noise(nq * 1.9 + 4.0 * vec2(sin(2.0 * ang), -cos(2.0 * ang)) + 17.0) * 0.4;
    float cl = smoothstep(0.68, 0.84, n);
    if (cl > h * 0.9 + 0.08) {
        float f = cl * mix(0.3, 1.0, hash(c + 11.3)) * mix(0.45, 1.0, pulse);
        dotv = max(dotv, vec2(0.6 + (DUST_R - 0.6) * pow(f, 1.6), 0.5 + 0.5 * f));
    }

    // the ringed planet, lower right: lit from the upper left, its dark side
    // a faint disc of small dots, bands turning slowly; its ring tilted,
    // in front of the planet below and behind it above
    vec2 sc = res1 * vec2(0.73 + 0.05 * dayHash(1.0), 0.76 + 0.06 * dayHash(2.0))
            + vec2(12.0 * sin(ang), 8.0 * cos(ang));
    float sr = 0.115 * S;
    vec2 rel = p - sc;
    if (dot(rel, rel) < 6.0 * sr * sr) {
        float lit = sphereLight(p, sc, sr, normalize(vec3(-0.6, -0.5, 0.65)), q);
        float tilt = -0.32 + 0.1 * dayHash(3.0);
        vec2 rq = vec2(cos(tilt) * rel.x + sin(tilt) * rel.y, -sin(tilt) * rel.x + cos(tilt) * rel.y);
        float rr = length(vec2(rq.x, rq.y / 0.27)) / sr;
        bool ring = rr > 1.45 && rr < 2.1 && abs(rr - 1.8) > 0.07; // a gap in it
        bool front = rq.y > 0.0;
        if (ring && (front || lit < 0.0)) {
            float v = 0.8 + 0.2 * sin(rr * 19.0); // its rings within
            dotv = max(dotv, vec2(DOT_R * (0.4 + 0.25 * v), 0.55 + 0.25 * v));
        } else if (lit >= 0.0) {
            float bands = 0.82 + 0.18 * sin(q.y * 10.0 + 0.6 * sin(q.x * 3.0 + ang * 3.0));
            dotv = vec2(DOT_R * (0.22 + 0.5 * lit * bands), 0.3 + 0.45 * lit * bands);
        }
    }

    // a crescent moon, upper left, opposite the ringed planet: the disc
    // less an offset one, as the moon looks lit from the left; its dots
    // largest along the middle of the band, smaller toward its edges and
    // tips, the inner disc swinging a little so it waxes and wanes
    float mr = 0.085 * S;
    vec2 mc = res1 * vec2(0.14 + 0.05 * dayHash(4.0), 0.26 + 0.08 * dayHash(5.0))
            + vec2(14.0 * sin(ang), 10.0 * sin(2.0 * ang));
    float off = mr * (0.55 + 0.08 * sin(ang));
    vec2 od = vec2(cos(0.15), -sin(0.15)); // opening to the right, a little up
    float outer = mr - length(p - mc);
    float inner = length(p - mc - od * off) - mr * 0.95;
    float band = min(outer, inner);
    if (band > 0.0) {
        float v = clamp(band / (0.32 * (off + 0.05 * mr)), 0.0, 1.0);
        dotv = max(dotv, vec2(DOT_R * (0.4 + 0.95 * v), 0.6 + 0.55 * v));
    }

    // now and then a shooting star: a line of dots streaking down, fading
    float id = floor(time / COMET), since = mod(time, COMET);
    if (since < 1.6) {
        vec2 a = vec2(mix(0.15, 0.85, hash(vec2(id, 1.7))) * res1.x, mix(0.05, 0.35, hash(vec2(id, 4.3))) * res1.y);
        vec2 dir = normalize(vec2(hash(vec2(id, 8.9)) < 0.5 ? -1.0 : 1.0, 0.55));
        vec2 head = a + dir * since * 0.45 * res1.x;
        vec2 rh = p - head;
        float along = -dot(rh, dir), across = abs(dot(rh, vec2(-dir.y, dir.x)));
        float tail = 0.12 * res1.x;
        if (along > -GRID && along < tail && across < GRID * 0.6) {
            float lv = (1.0 - clamp(along / tail, 0.0, 1.0)) * (1.0 - smoothstep(1.0, 1.6, since));
            dotv = max(dotv, vec2(DOT_R * mix(0.5, 1.1, lv), lv * 1.2));
        }
    }
    return dotv;
}

// The dots' light at this pixel, over SKY.
vec3 halftone(vec2 f1, vec2 res1, float time, float ps) {
    vec2 c = floor(f1 / GRID);
    vec2 d = cellDot(c, res1, time);
    if (d.x <= 0.0) return vec3(0.0);
    float dist = length(f1 - (c + 0.5) * GRID) - d.x;
    return (DOT - SKY) * d.y * clamp(0.5 - dist * ps, 0.0, 1.0);
}

// ---------- The astronaut ----------
// It keeps no memory (a shader has none): where it is follows from the
// clock and the cursor's last two cells alone, and each move restarts
// whatever easing the one before began. Leaning toward the cursor would
// then snap whenever a jump is followed by a keystroke (which ends the
// easing toward the new cell at once), so it does not: it roams on a path
// of its own and only keeps out of a soft bubble around the cursor. After
// a move the bubble fades out at the old cell while it opens at the new,
// so a typing step barely changes it, and a jump moves it only where it
// lands next to the critter, which then drifts aside.

vec2 wander(float time, vec2 res1) {
    float a = TAU * time / 600.0;
    vec2 w = vec2(0.5 * sin(5.0 * a) + 0.3 * sin(11.0 * a + 1.3) + 0.2 * sin(23.0 * a + 4.1),
                  0.5 * sin(4.0 * a + 2.0) + 0.3 * sin(9.0 * a + 0.4) + 0.2 * sin(19.0 * a + 2.9));
    float margin = 14.0 * MASCOT_PIXEL + 20.0;
    return res1 * 0.5 + w * max(res1 * 0.5 - margin, vec2(0.0));
}

// The middle of a cursor rectangle, in pixels of a 1x screen.
vec2 cursorMid(vec4 c, float ps) {
    return (c.xy + vec2(c.z, -c.w) * 0.5) / ps;
}

// The push out of a bubble of radius r around c, for a critter at pos:
// to most of its edge, smoothly, more the deeper in (and nothing right at
// its middle, where there is no way out to prefer).
vec2 bubble(vec2 pos, vec2 c, float r) {
    vec2 d = pos - c;
    float l = length(d);
    float s = clamp(1.0 - l / r, 0.0, 1.0);
    return d / max(l, 1e-3) * r * 0.55 * s * s * smoothstep(0.0, 0.35 * r, l);
}

// Where it floats at `time`, `age` seconds after the cursor last moved.
vec2 mascotAt(float time, float age, vec2 res1, float ps) {
    vec2 pos = wander(time, res1);
    vec4 c = iCurrentCursor, p = iPreviousCursor;
    if (min(c.z, c.w) > 0.0) {
        float cell = fontHeight() / ps;
        vec2 cur = cursorMid(c, ps);
        vec2 prev = min(p.z, p.w) > 0.0 ? cursorMid(p, ps) : cur;
        float step = distance(prev, cur) < 2.5 * cell ? 1.0 : 0.0;
        float x = clamp(age / mix(EASE_JUMP, EASE_STEP, step), 0.0, 1.0);
        float e = mix(1.0 - (1.0 - x) * (1.0 - x), x * x * (3.0 - 2.0 * x), step);
        float r = KEEP_AWAY * cell;
        pos += mix(bubble(pos, prev, r), bubble(pos, cur, r), e);
    }
    pos.y += 6.0 * sin(TAU * 150.0 * time / 600.0); // bobbing, every 4 s
    float m = 13.0 * MASCOT_PIXEL;
    return clamp(pos, vec2(m), res1 - m);
}

// The critter at f1, centered at pos, tilted by `tilt` (radians), its legs
// at `legs` (a phase in turns), its eyes looking `look` (-1, 0, 1 pixels),
// `blink` closing them. Drawn on its own pixel grid, which tilts with it, so
// it turns as pixel art does. rgb its color, a its cover.
vec4 critter(vec2 f1, vec2 pos, float tilt, float legs, float look, bool blink) {
    vec2 q = (f1 - pos) / MASCOT_PIXEL;
    if (dot(q, q) > 13.0 * 13.0) return vec4(0.0);
    float cs = cos(tilt), sn = sin(tilt);
    q = vec2(cs * q.x + sn * q.y, -sn * q.x + cs * q.y);
    vec2 g = floor(q);
    float i = g.x, j = g.y;

    // the helmet: an oval rim a pixel wide, the glass inside
    const vec2 HELM = vec2(8.5, 6.0);
    vec2 e = (g + 0.5 - vec2(0.0, -3.5)) / HELM;
    float el = length(e);
    float rim = (el - 1.0) * el / max(length(e / HELM), 1e-3); // in pixels, about
    bool inGlass = rim < -0.5;
    if ((i == 3.0 || i == 4.0) && j == -8.0 || i == 5.0 && j == -7.0) return vec4(GLINT, 1.0);
    if (abs(rim) <= 0.5) return vec4(HELMET, 1.0);

    // the eyes, two pixels tall, looking toward the cursor
    if ((i == -4.0 + look || i == 3.0 + look) && (j == -2.0 || j == -3.0 && !blink)) return vec4(EYES, 1.0);

    // body and arms, which reach out through the helmet, its rim over them
    bool body = i >= -6.0 && i < 6.0 && j >= -5.0 && j < 2.0;
    bool arms = (i >= -10.0 && i < -6.0 || i >= 6.0 && i < 10.0) && j >= -1.0 && j < 1.0;
    if (body) return vec4(j == -5.0 ? SKIN_SHADE : SKIN, 1.0);
    if (arms) return vec4(SKIN, 1.0);

    // four legs, kicking: their lower pixels swing a pixel either way
    if (j >= 2.0 && j < 5.0) {
        for (int k = 0; k < 4; k++) {
            float x = k == 0 ? -5.0 : k == 1 ? -3.0 : k == 2 ? 2.0 : 4.0;
            float w = sin(TAU * legs + float(k) * 2.1);
            float shift = j == 2.0 ? 0.0 : j == 3.0 ? floor(w * 0.7 + 0.5) : floor(w * 1.4 + 0.5);
            if (i == x + shift) return vec4(SKIN, 1.0);
        }
    }
    if (inGlass) return vec4(GLINT, 0.025);
    return vec4(0.0);
}

// The gold pixel stars twinkling around it: each grows from a dot to a
// plus, an x and a hollow diamond, and goes out, then turns up elsewhere.
float twinkles(vec2 f1, vec2 pos, float time) {
    vec2 q = (f1 - pos) / MASCOT_PIXEL;
    if (dot(q, q) > 22.0 * 22.0) return 0.0;
    vec2 g = floor(q + 0.5);
    float lit = 0.0;
    const float LIFE = 2.4; // seconds (divides 600)
    for (int k = 0; k < 5; k++) {
        float t = time + float(k) * LIFE / 5.0;
        float id = floor(t / LIFE), f = fract(t / LIFE);
        if (f > 0.85) continue;
        float a = TAU * hash(vec2(id, float(k) + 0.5));
        float r = 11.0 + 8.0 * hash(vec2(float(k) + 2.5, id));
        vec2 d = abs(g - floor(vec2(cos(a), sin(a)) * r + 0.5));
        float s = d.x + d.y;
        float on = f < 0.15 ? float(s == 0.0)
                 : f < 0.4 ? float(s <= 1.0)
                 : f < 0.6 ? float(d.x == d.y && d.x <= 1.0)
                 : f < 0.78 ? float(s == 1.0)
                 : float(s == 0.0) * 0.5;
        lit = max(lit, on);
    }
    return lit;
}

vec3 markInside(vec3 own, vec2 uv, vec2 f1, vec2 res1, float time) {
    return mix(own, GOLD, 0.5) * MARK_LIT;
}
vec3 markAround(vec3 own, vec2 uv, vec2 f1, vec2 res1, float time) {
    float breathe = 0.7 + 0.3 * sin(TAU * 75.0 * time / 600.0 + uv.x * 2.0);
    return SKIN * MARK_GLOW * breathe;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    // Macs have 1x and 2x screens only: a font zoomed far enough to round
    // to 3 still draws space as on a 2x screen
    float ps = min(pixelScale(), 2.0);
    vec2 f1 = fragCoord / ps; // sizes are in pixels of a 1x screen
    vec2 res1 = res / ps;
    float time = mod(iTime, 600.0);
    vec3 bg = iBackgroundColor;
    float dark = 1.0 - smoothstep(0.35, 0.6, dot(bg, vec3(0.299, 0.587, 0.114)));

    // this pixel and the four beside it, a seam's width away: whether it is
    // text, whether text is next to it (then the astronaut keeps a dark seam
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

    // space where the background is (opaque: over the terminal's
    // background color), its dots behind text
    vec3 sky = SKY + halftone(f1, res1, time, ps);
    vec3 col = col0 + (sky - bg) * (1.0 - ink) * dark;

    if (vis > 0.0) {
        float age = max(iTime - iTimeCursorChange, 0.0);
        vec2 pos = mascotAt(time, age, res1, ps);
        vec2 vel = (pos - mascotAt(time - 0.25, age - 0.25, res1, ps)) / 0.25;
        float speed = length(vel);
        float tilt = clamp(vel.x / 300.0, -0.26, 0.26) + 0.06 * sin(TAU * 110.0 * time / 600.0);
        // legs: a lazy kick while drifting, paddling while it moves along
        float legs = speed > 60.0 ? time * 3.5 : time * 1.2;
        // eyes on the cursor while it is away to one side
        float dx = cursorMid(iCurrentCursor, ps).x - pos.x;
        float look = abs(dx) > 3.0 * MASCOT_PIXEL ? sign(dx) : 0.0;
        bool blink = fract(time / 5.0 + 0.37) < 0.035; // every 5 s
        vec4 m = critter(f1, pos, tilt, legs, look, blink);
        float tw = twinkles(f1, pos, time);
        col = mix(col, m.rgb, m.a * vis);
        col = mix(col, GOLD, tw * vis);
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
            if (m.a > 0.0) col += markInside(m.rgb / m.a, uv, f1, res1, time) * m.a;
        } else if (seam > 0.0) {
            // beside letters, in the dark seam: the nearest marked one's light
            vec4 m = markFit(n1, src), m2 = markFit(n2, src), m3 = markFit(n3, src), m4 = markFit(n4, src);
            if (m2.a > m.a) m = m2;
            if (m3.a > m.a) m = m3;
            if (m4.a > m.a) m = m4;
            if (m.a > 0.0) col += markAround(m.rgb / m.a, uv, f1, res1, time) * m.a * dark;
        }
    }

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
