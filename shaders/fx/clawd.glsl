// ghostty-fx: Clawd in Space
// ghostty-fx-font: Kode Mono; 2x 17.5 pt; 1x 22.5 pt; cask font-kode-mono
// ghostty-fx-theme: themes/clawd
// ghostty-fx-accent: orange
// ghostty-fx-config: cursor-color = #d97757
// ghostty-fx-config: cursor-text = #141414
// ghostty-fx-config: adjust-cell-height = 7%
// ghostty-fx-cursor: cursor/twinkle.glsl
// ghostty-fx-variants: SCENE
// Power (GPU over effects off; M5 Pro, January 2027; code 76774424; see fx/README.md, Battery cost):
// external 0.22 W, Skating 0.48 W; built-in 0.96 W, Skating 1.95 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured, Skating not measured; built-in not measured, Skating not measured.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out. Marked text
// shines brighter in its own color, the blue of functions in nvim, lit from
// within, with a warm terracotta glow breathing just around it.
// Clawd, a little astronaut, floating in space behind the terminal (own shader,
// inspired by claude.dev's front page of December 2026):
// - the background turns a plain dark gray (opaque, over the window's
//   glass), with space drawn in halftone dots on a grid: planets
//   shaded by the size of their dots, all lit from the left (a ringed
//   planet in the lower right turning its bands, opposite it a crescent
//   moon in the upper left waxing and waning a little), faint stars
//   twinkling, short wisps of dust slowly turning into others and
//   now and then a shooting star; their places shift a little from day to day,
// - Clawd in a glass bubble helmet, frame by frame as on claude.dev, flies
//   about, its legs trailing, leaning into its moves, turning round with a hop,
//   blinking, with gold pixel stars twinkling around it,
// - it roams the whole screen on a slow path of its own, watches the
//   cursor and keeps out of a soft bubble around it, eased so that typing
//   never jerks it along,
// - all of it behind text, never over it, with a dark seam around every
//   letter (four reads), so text stays as readable as without the effect.
//   A halftone dot with text around it dims as a whole (wordsAt()).
// - or, as the variant Skating, on a frozen lake (see "The lake"), after the
//   skating Clawd of claude.dev's blog.
// Text never moves and keeps its colors.

const int SCENE = 0; // the scene: space | skating
const vec3 SKY = vec3(0.078); // the dark gray between the stars, #141414, no tint
const vec3 DOT = vec3(0.42); // a full halftone dot
const vec3 SKIN = vec3(0.800, 0.486, 0.369); // the critter, #d97757 in Display P3, as Ghostty takes shader output
const vec3 SKIN_SHADE = vec3(0.674, 0.388, 0.286); // its brow
const vec3 EYES = vec3(0.078, 0.078, 0.075);
const vec3 HELMET = vec3(0.818, 0.812, 0.773); // the helmet's rim
const vec3 GLINT = vec3(0.980, 0.977, 0.959); // light on the glass
const vec3 GOLD = vec3(0.944, 0.862, 0.635); // the little stars around it
const float GRID = 10.0; // between halftone dots, in pixels of a 1x screen
const float DOT_R = 2.4; // a planet's full dot's radius, the same
const float STAR_R = 1.5, DUST_R = 2.67; // a lone star's dot and the largest in a wisp of dust, the same
const float DOT_MAX = 3.9; // no dot is larger
const float MASCOT_PIXEL = 3.0; // one pixel of Clawd, the same
const float KEEP_AWAY = 5.0; // the bubble around the cursor it keeps out of, in font heights
const float EASE_STEP = 0.3; // seconds the bubble takes to follow a typing step
const float EASE_JUMP = 1.2; // and to leave a cell and open at another after a jump
const float COMET = 37.5; // seconds between shooting stars (divides 600)
const float MARK_LIT = 0.4;
const float MARK_GLOW = 0.4;
const float TEXT_DIM = 0.25; // how bright a halftone dot stays with text around it
const vec2 TEXT_REACH = vec2(13.0, 9.0); // how far from its middle it looks for text, in pixels of a 1x screen
const float SEAM = 1.6; // the dark seam around letters, in pixels of a 1x screen
const float TAU = 6.2831853;

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6, 1.28); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 18.6 * FONT_EM.y;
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
// color of its own (themes/clawd), nvim's functions in their scheme's, moved a few
// steps in blue, which looks the same: see "Marked text" in fx/README.md. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. ACCENTS false leaves all of it out.
// Here marked letters are told from the five reads the seam around letters
// takes anyway, no more: this pixel and the four beside it (markFit).
const bool ACCENTS = true;
const int MARKER_COUNT = 2;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(130.26, 160.87, 223.67), // #7aa2e5 = blue #7aa2f7: marked in the theme
    vec3(130.26, 160.87, 232.13)  // #7aa2ee = blue #7aa2f7: functions in nvim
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
    vec3(130.26, 160.87, 240.61), // #7aa2f7 blue
    vec3(130.26, 160.87, 240.61)  // #7aa2f7 blue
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

// Noise that changes as z grows, and repeats after `turn` of it.
float morph(vec2 p, float z, float turn) {
    float i = floor(z), f = z - i;
    return mix(noise(p + 251.0 * mod(i, turn)), noise(p + 251.0 * mod(i + 1.0, turn)), f * f * (3.0 - 2.0 * f));
}

// The radius of a star or of a dot of dust in cell c, as on claude.dev: dust
// gathers in short wisps, one or two dots wide, which lie along the rows, the
// columns or a diagonal by where they are, and slowly turn into others; a few
// lone stars between them. Fewer of both toward the top.
float dust(vec2 c, vec2 res1, float time) {
    float h = hash(c + 1.7);
    if (h > 1.15 * (0.2 + 0.8 * (c.y + 0.5) * GRID / res1.y)) return 0.0;
    float z = 0.22 * time; // 132 in 600 s
    float here = 0.12 + 1.15 * pow(morph(c / 5.3 + 90.0, 0.5 * z, 66.0), 1.5);
    float v = 0.0;
    if (0.94 * here > 0.515) { // else nothing could gather here
        float way = noise(c / 8.4 + 40.0);
        vec2 p = way < 0.38 ? vec2(c.x / 9.0, c.y / 1.3) : way < 0.52 ? vec2(c.x / 1.3, c.y / 9.0)
               : way < 0.62 ? vec2((c.x + c.y) / 7.0, (c.x - c.y) / 1.4 + 300.0) : c / 2.6;
        v = (0.74 * morph(p, z, 132.0) + 0.2 * hash(c + 21.3)) * here;
    }
    float star = hash(c + 5.7);
    if (v < 0.515) return star > 0.988 ? STAR_R * (0.7 + 25.0 * (star - 0.988)) : 0.0;
    return mix(0.6, DUST_R, smoothstep(0.515, 0.73, v)) + (star > 0.9985 ? 1.2 : 0.0);
}

// The dot of cell c: x its radius (pixels of a 1x screen), y its brightness.
// Dust and stars keep off Clawd, at pos.
vec2 cellDot(vec2 c, vec2 res1, float time, vec2 pos) {
    vec2 p = (c + 0.5) * GRID;
    float ang = TAU * time / 600.0; // one turn of every slow motion in 600 s, so the wrap never shows
    float S = min(res1.x, res1.y);
    vec2 dotv = vec2(0.0);
    vec2 q;
    bool open = true; // no planet here or right beside it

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
        open = rr > 2.5 && dot(rel, rel) > 1.9 * sr * sr;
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
    if (outer > -0.4 * mr) open = false;
    float inner = length(p - mc - od * off) - mr * 0.95;
    float band = min(outer, inner);
    if (band > 0.0) {
        float v = clamp(band / (0.32 * (off + 0.05 * mr)), 0.0, 1.0);
        dotv = max(dotv, vec2(DOT_R * (0.4 + 0.95 * v), 0.6 + 0.55 * v));
    }

    if (open && dotv.x <= 0.0) {
        float r = dust(c, res1, time);
        if (r > 0.0) {
            vec2 off = max(abs(p - pos) - 12.0 * MASCOT_PIXEL, 0.0) / GRID;
            r *= smoothstep(0.0, 0.25, (length(off) - 1.0) / 6.0 - hash(c + 31.9));
            // each on a beat of its own, 7.5 to 20 s (a whole number in 600 s)
            float beat = 30.0 + floor(hash(c + 3.1) * 50.0);
            dotv = vec2(r, 0.85 + 0.15 * sin(beat * ang + TAU * hash(c + 9.2)));
        }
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
vec3 halftone(vec2 f1, vec2 c, vec2 d, float ps) {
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
    float margin = 18.0 * MASCOT_PIXEL + 20.0;
    return res1 * 0.5 + w * max(res1 * 0.5 - margin, vec2(0.0));
}

// Which way it flies on that path, -1 to the left, 1 to the right, in
// between while it turns, for a good second however slowly it does. The
// cursor's push does not count, or typing would turn it back and forth.
float heading(float time) {
    float a = TAU * time / 600.0;
    vec3 k = vec3(5.0, 11.0, 23.0), at = k * a + vec3(0.0, 1.3, 4.1), by = k * vec3(0.5, 0.3, 0.2);
    float speed = dot(by, cos(at)), change = TAU / 600.0 * dot(by * k, sin(at)); // of wander()
    return clamp(speed / max(0.6 * abs(change), 0.02), -1.0, 1.0);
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

// The way out of the cursor's bubble for a critter at pos, `age` seconds
// after the cursor last moved.
vec2 dodge(vec2 pos, float age, float ps) {
    vec4 c = iCurrentCursor, p = iPreviousCursor;
    if (min(c.z, c.w) > 0.0) {
        float cell = fontHeight() / ps;
        vec2 cur = cursorMid(c, ps);
        vec2 prev = min(p.z, p.w) > 0.0 ? cursorMid(p, ps) : cur;
        float step = distance(prev, cur) < 2.5 * cell ? 1.0 : 0.0;
        float x = clamp(age / mix(EASE_JUMP, EASE_STEP, step), 0.0, 1.0);
        float e = mix(1.0 - (1.0 - x) * (1.0 - x), x * x * (3.0 - 2.0 * x), step);
        float r = KEEP_AWAY * cell;
        return mix(bubble(pos, prev, r), bubble(pos, cur, r), e);
    }
    return vec2(0.0);
}

// Where it floats at `time`, `age` seconds after the cursor last moved.
vec2 mascotAt(float time, float age, vec2 res1, float ps) {
    vec2 pos = wander(time, res1);
    pos += dodge(pos, age, ps);
    pos.y += 6.0 * sin(TAU * 150.0 * time / 600.0); // bobbing, every 4 s
    float m = 16.0 * MASCOT_PIXEL;
    return clamp(pos, vec2(m), res1 - m);
}

// Its frames, pixel by pixel as on claude.dev (the artwork is Anthropic's):
// 24 by 32 pixels, 12 frames a second, flying to the right; the first three
// are for turning round, seen from the front and on to the side.
// ASTRO_STEPS: the frame of each of the loop's 68 steps, 4 bits each, eight to
// a word. ASTRO_FRAMES: the row of ASTRO_ROWS for each line of each frame, 7
// bits each, four to a word. ASTRO_ROWS: the distinct rows, 4 bits for each
// pixel (0 eye, 1 brow, 2 skin, 3 helmet, 4 glint, 15 none), eight to a word.
const uint ASTRO_STEPS[9] = uint[](
    0x55544443u, 0x66666665u, 0x77777776u, 0x99999887u, 0xaaaaaaa9u, 0xbbbbbbbau, 0xdccccccbu, 0xeeeeeeedu, 0x344eu
);
const uint ASTRO_FRAMES[120] = uint[](
    0x0u, 0x0u, 0x608080u, 0xe18284u, 0x1424408u, 0x1c3460bu, 0x1e3c78fu, 0x2040810u, 0x0u, 0x2200000u, 0x2a50992u, 0x3060b96u,
    0x386cd19u, 0x1e3cf1du, 0x4080f8fu, 0x1121u, 0x0u, 0x4a91180u, 0x50593a6u, 0x56a8c29u, 0x5eb96acu, 0x62c0f1eu, 0x6ad19b2u, 0x0u,
    0x4600000u, 0x4e992a4u, 0x30d9416u, 0x5ab15aau, 0x3c797aeu, 0x6ec98b0u, 0x1cb8u, 0x0u, 0x488c000u, 0x2c9d325u, 0x5461b28u, 0x5cb562bu,
    0x7478f2fu, 0x7cf5e3bu, 0x3eu, 0x0u, 0x4a91180u, 0x50593a6u, 0x56a8c36u, 0x5eb96acu, 0x7ee8f1eu, 0x830603cu, 0x0u, 0x0u,
    0x4c95223u, 0x6ca0b27u, 0x58ad518u, 0x3cbd72du, 0x78edd1eu, 0xf9f3du, 0x0u, 0x0u, 0x4a91180u, 0x50593a6u, 0x5708c36u, 0x5eb96acu,
    0x770cf1eu, 0x8305ebcu, 0x0u, 0x0u, 0x4600000u, 0x4e992a4u, 0x3062216u, 0x911e345u, 0x74797c9u, 0x7cf5e3bu, 0x3eu, 0x0u,
    0x4600000u, 0x4e992a4u, 0x30625cau, 0x913a6ccu, 0x74797c9u, 0x7cf5e3bu, 0x3eu, 0x0u, 0x488c000u, 0x949d325u, 0xa13cc4bu, 0x934a8abu,
    0x78ee1afu, 0x1060bdu, 0x0u, 0x0u, 0x4600000u, 0x4e992a4u, 0x9e625cau, 0xa5455d0u, 0x76e97c9u, 0x7cf9ebcu, 0x0u, 0x0u,
    0x488c000u, 0x949d325u, 0xa73cc4bu, 0x934aad4u, 0x78ee1afu, 0x1060bdu, 0x0u, 0x0u, 0x488c000u, 0x949d325u, 0xad3cc4bu, 0x9348dd7u,
    0x78ee1afu, 0x1060bdu, 0x0u, 0x0u, 0x4a91180u, 0x50593a6u, 0x56a8c36u, 0x5eb96acu, 0x76e8f1eu, 0x7cf9ebcu, 0x0u, 0x0u
);
const uint ASTRO_ROWS[264] = uint[](
    0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x33333333u, 0xffffffffu, 0x33ffffffu, 0xffffffffu, 0xffffff33u, 0xff33ffffu, 0xffffffffu, 0xffff33ffu,
    0xffff3fffu, 0x4fffffffu, 0xfff3fff4u, 0xfffff3ffu, 0xffffffffu, 0xff3fff4fu, 0xfffff3ffu, 0xffffffffu, 0xff3fffffu, 0xffffff3fu, 0xffffffffu, 0xf3ffffffu,
    0x2222ff3fu, 0x22222222u, 0xf3ff2222u, 0x22ff3fu, 0x22222222u, 0xf3ff2200u, 0x22f3ffu, 0x22222222u, 0xff322200u, 0x22222322u, 0x22222222u, 0x22322222u,
    0x22223222u, 0x22222222u, 0x22232222u, 0x33332222u, 0x33333333u, 0x22223333u, 0x22222222u, 0x22222222u, 0x22222222u, 0x2222ffffu, 0x22222222u, 0xffff2222u,
    0xff22ffffu, 0x22ffff22u, 0xffff22ffu, 0x3fffffffu, 0xf3333333u, 0xffffffffu, 0xf33fffffu, 0x3fffffffu, 0xfffffff3u, 0xfff33fffu, 0xffffffffu, 0xfffff33fu,
    0xfffff3ffu, 0x44ffffffu, 0xffff3fffu, 0xffffff3fu, 0xffffffffu, 0xfff3fff4u, 0xffffff3fu, 0xffffffffu, 0xfff3ffffu, 0xfffffff3u, 0xffffffffu, 0xff3fffffu,
    0x22222ff3u, 0x22222222u, 0xff3ff222u, 0x20022ff3u, 0x2222222u, 0xff3ff220u, 0x20022f3fu, 0x2222222u, 0x22232220u, 0x22222232u, 0x22222222u, 0x22232222u,
    0x22222322u, 0x22222222u, 0x22223222u, 0x33333222u, 0x33333333u, 0x22222333u, 0x22222222u, 0x22222222u, 0xffff2222u, 0x2222ffffu, 0x22222222u, 0xfff22222u,
    0xff22ffffu, 0x2fffff22u, 0xfff22ff2u, 0xf22fffffu, 0x22fff22fu, 0xfff22fffu, 0xf22fffffu, 0x22fff22fu, 0xffffffffu, 0xffffffffu, 0xf3333fffu, 0xffffffffu,
    0x3fffffffu, 0x3ffff333u, 0xfffffff3u, 0xf33fffffu, 0xffffffffu, 0xfffff33fu, 0xfff33fffu, 0x44ffffffu, 0xffff3fffu, 0xfffff3ffu, 0xffffffffu, 0xfff3fff4u,
    0xffffff3fu, 0xffffffffu, 0xff3fffffu, 0xfffffff3u, 0x22222fffu, 0xff3ff222u, 0x22222ff3u, 0x2222222u, 0xff3ff220u, 0x20022ff3u, 0x2222222u, 0x22232220u,
    0x20022f3fu, 0x22222222u, 0x22232222u, 0x22222f3fu, 0x22222222u, 0x22223222u, 0x22222322u, 0x33333222u, 0x22222333u, 0x33333222u, 0x22222333u, 0xffff2222u,
    0x222fffffu, 0x22222222u, 0xfff22222u, 0x222fffffu, 0x22222222u, 0xff222222u, 0xf22fffffu, 0xfffff22fu, 0xff22ff22u, 0x222fffffu, 0xffff222fu, 0xff22ff22u,
    0x22ffffffu, 0x2fff22ffu, 0xff22fff2u, 0x22ffffffu, 0x2fff22ffu, 0xfffffff2u, 0xfffffff3u, 0x2222ffffu, 0xff3ff222u, 0x222fffffu, 0xffff222fu, 0xf22fff22u,
    0x22ffffffu, 0xffff22ffu, 0xf22fff22u, 0x22ffffffu, 0xffff22ffu, 0xffffff22u, 0x22ffffffu, 0x22222222u, 0xff222222u, 0x22ffffffu, 0x22222222u, 0xf2222222u,
    0x22ffffffu, 0xffff22ffu, 0x222ff22fu, 0x22ffffffu, 0xfff222f2u, 0x22ff222fu, 0x2fffffffu, 0xfff22ff2u, 0xffff22ffu, 0x22ffffffu, 0x22222222u, 0x22222222u,
    0x22ffffffu, 0xfff222f2u, 0xffff222fu, 0xffffffffu, 0xff22ff22u, 0xfff22fffu, 0x22222ff3u, 0x2222222u, 0xff32f220u, 0x22ffffffu, 0x22222222u, 0xfff22222u,
    0xffffff3fu, 0x2222ffffu, 0xff3ff222u, 0x22222ff3u, 0x222222u, 0x22322200u, 0x2ff3u, 0x22222222u, 0x22232222u, 0x22222f3fu, 0x22222222u, 0x22232222u,
    0x22222232u, 0x22222222u, 0x22223222u, 0x22222322u, 0x33333222u, 0xffff2333u, 0xffffff3fu, 0x1111ffffu, 0xfff3f111u, 0x11111f3fu, 0x22221111u, 0xff3ff222u,
    0x22222ff3u, 0x22222222u, 0x22322200u, 0x222ff3u, 0x22222222u, 0x22232200u, 0x222f3fu, 0x22222222u, 0x22232222u, 0x22222ff3u, 0x22222222u, 0x22322222u,
    0x22222ff3u, 0x2222222u, 0x22322220u, 0x20022232u, 0x22222222u, 0x22232222u, 0x22222232u, 0x22222222u, 0xffff3222u, 0x22222ff3u, 0x222222u, 0x22322222u,
    0x22002ff3u, 0x222222u, 0x22232222u, 0x22002232u, 0x22222222u, 0x22232222u, 0x22222ff3u, 0x222222u, 0x22322220u, 0x20002ff3u, 0x22222222u, 0x22232222u
);

uint astroPixel(int frame, int x, int y) {
    if (x < 0 || x > 23 || y < 0 || y > 31) return 15u;
    int line = frame * 32 + y;
    int row = int(ASTRO_FRAMES[line / 4] >> uint(7 * (line % 4)) & 127u);
    return ASTRO_ROWS[row * 3 + x / 8] >> uint(4 * (x % 8)) & 15u;
}

// Pixel g of a frame, rgb times its cover, a the cover: turned to the left,
// but the glint stays where the light is, and the eyes moved by `look` pixels.
vec4 astro(int frame, ivec2 g, bool left, int look) {
    int x = left ? 23 - g.x : g.x;
    uint c = astroPixel(frame, x, g.y);
    if (left) {
        if (c == 4u) c = 15u;
        if (astroPixel(frame, g.x, g.y - (frame < 2 ? frame : 2)) == 4u) c = 4u;
    }
    if (look != 0 && (c == 0u || c == 2u)) c = astroPixel(frame, x - (left ? -look : look), g.y) == 0u ? 0u : 2u;
    if (c > 4u) return vec4(0.0);
    return vec4(c == 0u ? EYES : c == 1u ? SKIN_SHADE : c == 2u ? SKIN : c == 3u ? HELMET : GLINT, 1.0);
}

// Clawd at f1, its middle at pos, tilted by `tilt` (radians), its eyes moved
// by `look` pixels toward the cursor. `way` is which way it flies, -1..1: near
// 0 it turns round, face to the front, with a little hop. Its pixels keep
// straight, soft edges however it is tilted. rgb times its cover, a the cover.
vec4 astronaut(vec2 f1, vec2 pos, float tilt, float way, int look, float time, float ps) {
    vec2 q = (f1 - pos) / MASCOT_PIXEL;
    if (dot(q, q) > 24.0 * 24.0) return vec4(0.0);
    float turned = abs(way) * 7.0; // as many steps, the middle one from the front
    int frame = turned < 1.0 ? 0 : turned < 3.0 ? 1 : turned < 5.0 ? 2 : 3;
    q.y += turned < 1.0 ? 5.0 : turned < 3.0 ? 3.0 : turned < 5.0 ? 2.0 : turned < 7.0 ? 1.0 : 0.0;
    if (turned >= 7.0) { // 106 loops in 600 s
        int s = int(time * 12.0 * 7208.0 / 7200.0) % 68;
        frame = int(ASTRO_STEPS[s / 8] >> uint(4 * (s % 8)) & 15u);
    }
    float cs = cos(tilt), sn = sin(tilt);
    q = vec2(cs * q.x + sn * q.y, -sn * q.x + cs * q.y) + vec2(12.0, 15.0);
    vec2 corner = floor(q + 0.5); // the nearest corner of its pixels, and how far past it this one is
    vec2 w = clamp((q - corner) * MASCOT_PIXEL * ps + 0.5, 0.0, 1.0);
    vec4 m = vec4(0.0);
    for (int i = 0; i < 4; i++) {
        ivec2 d = ivec2(i & 1, i >> 1);
        float part = (d.x == 1 ? w.x : 1.0 - w.x) * (d.y == 1 ? w.y : 1.0 - w.y);
        if (part > 0.0) m += part * astro(frame, ivec2(corner) + d - 1, way < 0.0, look);
    }
    return m;
}

// The gold pixel stars twinkling around it, as there: each a dot, a hollow
// diamond, an x, the diamond and the dot again, then gone, and another
// elsewhere; one to three at a time.
float twinkles(vec2 f1, vec2 pos, float time) {
    vec2 q = (f1 - pos) / MASCOT_PIXEL;
    if (dot(q, q) > 26.0 * 26.0) return 0.0;
    vec2 g = floor(q + 0.5);
    const float LIFE = 2.5; // seconds (divides 600), lit for the first half
    for (int k = 0; k < 4; k++) {
        float t = time + float(k) * LIFE / 4.0;
        float id = floor(t / LIFE), f = t - id * LIFE;
        if (f > 1.25) continue;
        float a = TAU * hash(vec2(id, float(k) + 0.5));
        vec2 at = vec2(cos(a), sin(a)) * (16.0 + 5.0 * hash(vec2(float(k) + 2.5, id)));
        vec2 d = abs(g - floor(at + 0.5));
        float stage = abs(floor(f * 4.0) - 2.0); // 2, 1, 0, 1, 2
        bool on = stage > 1.5 ? d.x + d.y == 0.0 : stage > 0.5 ? d.x + d.y == 1.0 : d.x == d.y && d.x <= 1.0;
        if (on) return 1.0;
    }
    return 0.0;
}

// ---------- The lake ----------
// The variant Skating: a winter night in two sizes of dots, gliding by in
// layers, as on claude.dev: firs and shore, a far tree line at half their
// speed, mountains at an eighth, and on the ice streaks that pass faster the
// nearer they are. Each layer has a grid of its own that slides by fractions of a dot's
// distance, so nothing jumps; the stars stand still, and snow falls in four depths.
// Heights and widths are in units: a cell on the built-in display, one and a
// half on a 1440p monitor. Every layer repeats after the 2160 units (or its
// share of them) it glides in 600 s, so the wrap never shows.
const float GLIDE = 3.6; // units a second (2160 in 600 s)
const float SHORE = 0.72; // how far down the screen the ice begins
const float TRAIL = 43.0; // how long the skates' trail is, in units

float landScale(vec2 res1) { // in halves, so 600 s are whole cells in every layer
    float rows = res1.y / GRID;
    return rows < 45.0 ? 0.5 : clamp(floor(rows / 50.0 + 0.5) / 2.0, 1.0, 3.0);
}
float shoreRow(vec2 res1) { return floor(res1.y / GRID * SHORE); }

// ---------- The skater's frames ----------
// Clawd on skates, frame by frame as on claude.dev (the artwork is
// Anthropic's): 37 by 33 pixels, 12 frames a second. A minute's loop of what
// the site draws at random: two to four strokes, right and left in turn, and
// a long glide, once ending in a spin (there on a click).
// SKATER_STEPS: the frame of each of the loop's 720 steps, 6 bits each, five
// to a word. SKATER_FRAMES: the row of SKATER_ROWS for each line of each
// frame, 10 bits each, three to a word. SKATER_ROWS: the distinct rows, a
// color of SKATER_COLORS for each pixel, 4 bits each (15 none), eight to a
// word and five words to a row. SKATED: how far it has come, at 2.4 units a second, every
// quarter of a second: each stroke pushes it on, then it slows.
const float SKATER_PIXEL = 3.0; // one pixel of a frame, in pixels of a 1x screen
const vec3 SKATER_COLORS[11] = vec3[]( // the site's, in Display P3
    vec3(0.173, 0.306, 0.506), vec3(0.385, 0.559, 0.781), vec3(0.704, 0.429, 0.326),
    vec3(0.800, 0.486, 0.369), vec3(0.078, 0.078, 0.075), vec3(0.881, 0.856, 0.802),
    vec3(0.689, 0.682, 0.650), vec3(0.611, 0.604, 0.576), vec3(0.935, 0.960, 0.985),
    vec3(0.146, 0.263, 0.426), vec3(0.343, 0.508, 0.719)
);
const uint SKATER_STEPS[144] = uint[](
    0x40c2040u, 0xc207185u, 0x1449140eu, 0x29a17595u, 0x2eb6caeau, 0x6144c2fu, 0xa289207u, 0xb28a2cbu, 0xc30a28bu, 0xd30c34du, 0xe38c30du, 0xf38e3cfu,
    0xf3ce38fu, 0x1245038eu, 0x285d6554u, 0x2db2baa9u, 0x5130beeu, 0xa2481c6u, 0xa28b2cau, 0xb28a2cbu, 0xd30c28bu, 0xd34c30du, 0xc34d30cu, 0xe3cf38eu,
    0xe38f3ceu, 0xf38e3cfu, 0x1245038fu, 0x285d6554u, 0x2db2baa9u, 0x5130beeu, 0xe3081c6u, 0x15512450u, 0x2aa685d6u, 0x2fbadb2bu, 0x7185130u, 0xb28a248u,
    0xb2ca28bu, 0xc34d30cu, 0xe38d34cu, 0xf38e3cfu, 0xf3ce38fu, 0x15512450u, 0x2aa685d6u, 0x2fbadb2bu, 0x7185130u, 0xb28a248u, 0xb2ca28bu, 0xd30c28au,
    0xd34c30du, 0x1140e30cu, 0x144d34d2u, 0x19617595u, 0x2182695au, 0x1b9238a7u, 0x67de75cu, 0xa289207u, 0xb28a2cbu, 0xc30a28bu, 0xd30c34du, 0xe38c30du,
    0xf38e3cfu, 0xf3ce38fu, 0x45038eu, 0x5103081u, 0xe3081c6u, 0x15512450u, 0x2aa685d6u, 0x2fbadb2bu, 0x7185130u, 0xb28a248u, 0xb2ca28bu, 0xa2cb28au,
    0xc34d30cu, 0xc30d34cu, 0xe38c34du, 0xf38e3cfu, 0xf3ce38fu, 0xe3cf38eu, 0x15512450u, 0x2aa685d6u, 0x2fbadb2bu, 0x7185130u, 0x1140e308u, 0x17595512u,
    0x2caeaa68u, 0x4c2fbadu, 0x9207185u, 0xa2cb28au, 0xa28b2cau, 0xc34d30cu, 0xc30d34cu, 0xe3cf38eu, 0xe38f3ceu, 0x1038e3cfu, 0x16554491u, 0x2baa9a17u,
    0x30beeb6cu, 0x81c6144u, 0xb2ca289u, 0xc30b28au, 0xd30c34du, 0xe3cf38eu, 0xe38f3ceu, 0x101140fu, 0x61440c2u, 0x1038c207u, 0x16554491u, 0x2baa9a17u,
    0x30beeb6cu, 0x81c6144u, 0xb2ca289u, 0xa2cb28au, 0xc30b2cau, 0xd30c34du, 0xd34c30du, 0xe3cf38eu, 0xe38f3ceu, 0xf38e3cfu, 0x1449140fu, 0x29a17595u,
    0x2eb6caeau, 0x6144c2fu, 0xa289207u, 0xb28a2cbu, 0xd30c28bu, 0xd34c30du, 0xf3ce38cu, 0xe3cf38eu, 0x1038f3ceu, 0x16554491u, 0x2baa9a17u, 0x30beeb6cu,
    0x81c6144u, 0x1245038cu, 0x285d6554u, 0x2db2baa9u, 0x5130beeu, 0xa2481c6u, 0xa28b2cau, 0xd30c2cbu, 0xd34c30du, 0xe3cf38eu, 0xe38f3ceu, 0x1140f3cfu
);
const float SKATED[241] = float[](
    0.00, 0.50, 0.98, 1.53, 2.16, 2.79, 3.40, 4.08, 4.82, 5.54, 6.26, 7.06, 7.87, 8.67, 9.42, 10.13,
    10.79, 11.43, 12.02, 12.59, 13.13, 13.64, 14.13, 14.61, 15.06, 15.51, 16.07, 16.68, 17.27, 17.90, 18.62, 19.34,
    20.04, 20.70, 21.33, 21.92, 22.49, 23.03, 23.54, 24.03, 24.50, 24.95, 25.39, 25.81, 26.21, 26.60, 26.99, 27.41,
    27.94, 28.50, 29.05, 29.68, 30.37, 31.05, 31.71, 32.43, 33.21, 33.98, 34.72, 35.55, 36.40, 37.22, 37.99, 38.72,
    39.40, 40.05, 40.66, 41.25, 41.80, 42.32, 42.82, 43.32, 43.92, 44.56, 45.19, 45.85, 46.59, 47.34, 48.06, 48.74,
    49.39, 50.00, 50.58, 51.13, 51.66, 52.16, 52.64, 53.10, 53.54, 53.97, 54.38, 54.78, 55.22, 55.77, 56.34, 56.90,
    57.43, 57.95, 58.44, 58.92, 59.37, 59.81, 60.23, 60.64, 61.03, 61.42, 61.79, 62.17, 62.67, 63.22, 63.76, 64.30,
    64.95, 65.63, 66.30, 66.99, 67.76, 68.53, 69.28, 69.98, 70.65, 71.28, 71.87, 72.44, 72.98, 73.49, 73.98, 74.45,
    74.90, 75.34, 75.76, 76.16, 76.56, 76.99, 77.53, 78.10, 78.65, 79.29, 79.98, 80.67, 81.34, 82.07, 82.85, 83.62,
    84.37, 85.20, 86.05, 86.87, 87.64, 88.38, 89.06, 89.71, 90.33, 90.91, 91.46, 91.99, 92.49, 92.97, 93.43, 93.89,
    94.46, 95.07, 95.68, 96.31, 97.03, 97.76, 98.46, 99.13, 99.76, 100.36, 100.92, 101.46, 101.98, 102.47, 102.94, 103.41,
    103.99, 104.61, 105.22, 105.82, 106.52, 107.25, 107.96, 108.69, 109.50, 110.31, 111.08, 111.81, 112.50, 113.15, 113.77, 114.35,
    114.91, 115.43, 115.94, 116.42, 116.88, 117.33, 117.75, 118.17, 118.62, 119.18, 119.76, 120.33, 120.98, 121.68, 122.38, 123.05,
    123.69, 124.30, 124.87, 125.42, 125.94, 126.44, 126.91, 127.37, 127.81, 128.23, 128.74, 129.33, 129.92, 130.51, 131.19, 131.91,
    132.61, 133.29, 134.07, 134.86, 135.63, 136.41, 137.27, 138.12, 138.93, 139.70, 140.42, 141.10, 141.75, 142.35, 142.93, 143.48,
    144.00
);
const uint SKATER_FRAMES[539] = uint[](
    0x0u, 0x200400u, 0x501003u, 0x801c06u, 0xb02809u, 0xe0340cu, 0x110400fu, 0x1104411u, 0x1204812u, 0x1304c12u, 0x1605414u, 0x0u,
    0x200400u, 0x501003u, 0x801c06u, 0xb02809u, 0xe0340cu, 0x110400fu, 0x1104411u, 0x1204812u, 0x1304c12u, 0x1605414u, 0x0u, 0x1700000u,
    0x1a06418u, 0x1d0701bu, 0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u, 0x280a027u, 0x2a0a428u, 0x2d0b02bu, 0x0u, 0x1700000u, 0x1a06418u,
    0x1d0701bu, 0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u, 0x280a027u, 0x2a0a428u, 0x2d0b02bu, 0x0u, 0x2e00000u, 0x310c02fu, 0x340cc32u,
    0x370d835u, 0x3a0e438u, 0x3d0f03bu, 0x3e0f83eu, 0x3f0fc3eu, 0x4210440u, 0x4511043u, 0x0u, 0x2e00000u, 0x310c02fu, 0x340cc32u, 0x370d835u,
    0x3a0e438u, 0x3d0f03bu, 0x3e0f83eu, 0x3f0fc3eu, 0x4210440u, 0x4511043u, 0x0u, 0x4600000u, 0x4912047u, 0x4c12c4au, 0x4f1384du, 0x5214450u,
    0x5414c53u, 0x5515454u, 0x5815c56u, 0x5b16859u, 0x5e1745cu, 0x0u, 0x611805fu, 0x6418c62u, 0x6719865u, 0x6a1a468u, 0x6d1b06bu, 0x6e1b86du,
    0x711c06fu, 0x741cc72u, 0x771d875u, 0x7a1e478u, 0x7b00000u, 0x7e1f47cu, 0x812007fu, 0x8420c82u, 0x8721885u, 0x8a22488u, 0x8c2308bu, 0x8e2348cu,
    0x912408fu, 0x9424c92u, 0x9725895u, 0x7b00000u, 0x7e1f47cu, 0x812007fu, 0x8420c82u, 0x8721885u, 0x8a22488u, 0x8c2308bu, 0x8e2608cu, 0x9124099u,
    0x9425092u, 0x9725895u, 0x0u, 0x7e26c9au, 0x812009cu, 0x8420c9du, 0x8721885u, 0x8a22488u, 0x8c2308bu, 0x8e2608cu, 0x912409eu, 0x9425092u,
    0x9725895u, 0x0u, 0x7e26c9au, 0x812009cu, 0x8420c9du, 0x8721885u, 0x8a22488u, 0x8c2308bu, 0x8e2608cu, 0x912409eu, 0x9425092u, 0x9725895u,
    0x0u, 0x611809fu, 0xa018c62u, 0x67198a1u, 0xa21a468u, 0x6d290a3u, 0x6f1bca5u, 0x712986fu, 0x741cca7u, 0x771dc75u, 0x7a1e478u, 0x0u,
    0x611809fu, 0xa018c62u, 0x67198a1u, 0xa21a468u, 0x6d290a3u, 0x6f1bca5u, 0x712986fu, 0x741cca7u, 0x771dc75u, 0x7a1e478u, 0x0u, 0xaa2a4a8u,
    0xad2b0abu, 0x4d2bcaeu, 0xb013c4eu, 0x532c8b1u, 0x55154b3u, 0x572d055u, 0xb6164b5u, 0xb72dc5bu, 0x5e1745cu, 0x0u, 0xaa2a4a8u, 0xad2b0abu,
    0x4d2bcaeu, 0xb013c4eu, 0x532c8b1u, 0x55154b3u, 0x572d055u, 0xb6164b5u, 0xb72dc5bu, 0x5e1745cu, 0x0u, 0xb92e000u, 0xbc2ecbau, 0xbf2f8bdu,
    0xc2304c0u, 0xc5310c3u, 0xc7318c6u, 0xc8320c7u, 0xca324c8u, 0xcd330cbu, 0xd033cceu, 0x0u, 0xb92e000u, 0xbc2ecbau, 0xbf2f8bdu, 0xc2304c0u,
    0xc5310c3u, 0xc7318c6u, 0xc8320c7u, 0xca324c8u, 0xcd330cbu, 0xd033cceu, 0x0u, 0xd234400u, 0xd5350d3u, 0x835cd6u, 0xb02809u, 0xe0340cu,
    0x110400fu, 0x1104411u, 0x1204812u, 0x1304c12u, 0x1605414u, 0x0u, 0xd234400u, 0xd5350d3u, 0x835cd6u, 0xb02809u, 0xe0340cu, 0x110400fu,
    0x1104411u, 0x1204812u, 0x1304c12u, 0x1605414u, 0x0u, 0x1700000u, 0x1a06418u, 0x1d0701bu, 0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u,
    0x280a027u, 0xd936028u, 0xdc36cdau, 0x0u, 0x1700000u, 0x1a06418u, 0x1d0701bu, 0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u, 0x280a027u,
    0xd936028u, 0xdc36cdau, 0x0u, 0xdd00000u, 0xdf0c0deu, 0x340cc32u, 0x370d835u, 0x3a0e438u, 0x3d0f03bu, 0xe0380e0u, 0x3f0fce0u, 0xe2384c8u,
    0xe5390e3u, 0x0u, 0xdd00000u, 0xdf0c0deu, 0x340cc32u, 0x370d835u, 0x3a0e438u, 0x3d0f03bu, 0xe0380e0u, 0x3f0fce0u, 0xe2384c8u, 0xe5390e3u,
    0x0u, 0xa92a000u, 0xac2acaau, 0xaf2b8adu, 0x4f1384du, 0x5214450u, 0x5414c53u, 0x5515454u, 0xe739855u, 0xea3a4e8u, 0xed3b0ebu, 0x0u,
    0x611805fu, 0x6418c62u, 0x6719865u, 0x6a1a468u, 0xee1b06bu, 0xf03c0efu, 0x553c8f1u, 0xe639855u, 0xf53d0f3u, 0xf83dcf6u, 0x0u, 0xbb3e8f9u,
    0xfb2f4bcu, 0xc1300fcu, 0xfe3f4c2u, 0x101400ffu, 0xc8320c8u, 0x10440d02u, 0x10540d04u, 0x10841d06u, 0x42909u, 0x10c42c46u, 0x10f4390du, 0x1114410fu,
    0x11444d12u, 0x11745915u, 0x11946518u, 0xd84691au, 0x11b360d8u, 0x11e4751cu, 0x1214811fu, 0x12448d22u, 0x0u, 0x12749925u, 0x12a4a528u, 0x12d4b12bu,
    0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u, 0x280a027u, 0x1304bd2eu, 0x2d4c931u, 0x0u, 0x12749925u, 0x12a4a528u, 0x12d4b12bu, 0x2007c1eu,
    0x2308821u, 0x2609424u, 0x2709c27u, 0x1330a027u, 0x1354d028u, 0x2d0b136u, 0x0u, 0x2e00000u, 0x310c02fu, 0x340cc32u, 0x370d835u, 0x3a0e438u,
    0x3d0f03bu, 0x3e0f83eu, 0x3f4dc3eu, 0x13910538u, 0x4511043u, 0x0u, 0x2e00000u, 0x310c02fu, 0x340cc32u, 0x370d835u, 0x3a0e438u, 0x3d0f03bu,
    0x3e0f83eu, 0x13a0fc3eu, 0x13b10440u, 0x4511043u, 0x13c17c00u, 0x13f4f93du, 0x14250540u, 0x14551143u, 0x14851d46u, 0x14952549u, 0x14b52949u, 0x14e5354cu,
    0x14f53d4eu, 0x1515414fu, 0x54d52u, 0x15555000u, 0x15855d56u, 0x15950540u, 0x15c56d5au, 0x15f5795du, 0x16058160u, 0x16258560u, 0x16559163u, 0x16759965u,
    0x15154168u, 0x54d52u, 0x15555000u, 0x15855d56u, 0x16a5a540u, 0x16c5ad5au, 0x16f5b96du, 0x1725c570u, 0x1735c972u, 0x1765d574u, 0x1795e177u, 0x1515ed7au,
    0x54d52u, 0x15555000u, 0x17d55d7cu, 0x1115f97eu, 0x11444d12u, 0x11745915u, 0x1806017fu, 0x18260581u, 0x18260982u, 0x18561183u, 0x18761985u, 0x54d88u,
    0x18a624a8u, 0x1406318bu, 0x11144140u, 0x11444d12u, 0x11745915u, 0x18e6398du, 0x19063d8fu, 0x19064190u, 0x19364991u, 0x19665594u, 0x19966197u, 0x19a2e000u,
    0x19d6719bu, 0x1a067d9eu, 0x1a3689a1u, 0x1a6695a4u, 0x1a869da7u, 0x1aa6a5a8u, 0x1ad6b1abu, 0x1af6b9adu, 0x1b26c5b0u, 0x6d1b3u, 0x10b11800u, 0x1b6435b5u,
    0x1b86dd9eu, 0x1ba6e5a1u, 0x1a6695bbu, 0x1bd6f1bcu, 0x1be6f5bdu, 0x1c1701bfu, 0x1af6b9c1u, 0x1b26c5b0u, 0x6d1b3u, 0x1c370800u, 0x1c6715c4u, 0x1c9721c7u,
    0x1cc72dcau, 0x1cf739cdu, 0x1d2745d0u, 0x1d474dd2u, 0x1d7759d5u, 0x1d9761d7u, 0x1515417au, 0x54d52u, 0x0u, 0xa92a000u, 0xac768aau, 0xaf771dbu,
    0x4f1384du, 0x5214450u, 0x5414c53u, 0x5515454u, 0xe739855u, 0xea3a4e8u, 0xed3b0ebu, 0x0u, 0x611805fu, 0x6418dddu, 0x6719865u, 0x6a1a468u,
    0xee1b06bu, 0xf03c0efu, 0x553c8f1u, 0xe639855u, 0xf53d0f3u, 0xf83dcf6u, 0x0u, 0x1df77954u, 0x1e2785e0u, 0x8420de3u, 0x1e421885u, 0x1e7799e5u,
    0x1e97a5e8u, 0x6f7adeau, 0x1ec7b06fu, 0x1ef7b9edu, 0xed7c5f0u, 0x0u, 0x617c85fu, 0x1f318c62u, 0x67199f4u, 0x6a1a468u, 0xee1b06bu, 0xf03c0efu,
    0x553c8f1u, 0xe639855u, 0xf53d0f3u, 0xf83dcf6u, 0x0u, 0xaa2a4a8u, 0xad2b0abu, 0x4d2bcaeu, 0x5013c4eu, 0x1f514851u, 0x1f77ddf6u, 0x1fa7e5f8u,
    0x1fb7edfau, 0x1fe7f5fcu, 0x10a801ffu, 0x0u, 0x4600000u, 0x20112047u, 0x20480e02u, 0x20781a05u, 0x20a82608u, 0x20d8320bu, 0x20e83a0eu, 0x1f97e60eu,
    0x20f7e9f9u, 0x21284610u, 0x0u, 0x4600000u, 0x20112047u, 0x20480e02u, 0x20781a05u, 0x20a82608u, 0x20d8320bu, 0x20e83a0eu, 0x1f97e60eu, 0x21585213u,
    0x21285a10u, 0x0u, 0x1700000u, 0x1a06418u, 0x1d0701bu, 0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u, 0x1330a027u, 0x1354d028u, 0x2d0b136u,
    0x0u, 0x1700000u, 0x1a06418u, 0x1d0701bu, 0x2007c1eu, 0x2308821u, 0x2609424u, 0x2709c27u, 0x2885c27u, 0x2180a52eu, 0x2d0b02bu
);
const uint SKATER_ROWS[2685] = uint[](
    0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffff0fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfff01000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0xff011010u, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xff010100u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0x0u, 0xfffff000u, 0xffffffffu, 0xffffffffu,
    0xfffffffu, 0x10000000u, 0xfff00110u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x101000f0u, 0xff011101u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x11000ffu, 0xf0000000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x100000ffu, 0x1101111u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0x111000fu, 0x11101111u, 0xffffff00u, 0xffffffffu, 0xffffffffu, 0x1110100u, 0x11101111u, 0xfffff010u, 0xffffffffu,
    0xffffffffu, 0x1110100u, 0x1u, 0xfffff010u, 0xffffffffu, 0xffffffffu, 0x0u, 0x22222220u, 0xfffff002u, 0xffffffffu,
    0xffffffffu, 0x22220000u, 0x33333332u, 0xfffff023u, 0xffffffffu, 0xffffffffu, 0x4433220fu, 0x33333333u, 0xffffff44u, 0xffffffffu,
    0xffffffffu, 0x443322ffu, 0x33333333u, 0xffffff44u, 0xffffffffu, 0x22ffffffu, 0x33333333u, 0x33333333u, 0xff333333u, 0xffffffffu,
    0xffffffffu, 0x333322ffu, 0x33333333u, 0xffffff33u, 0xffffffffu, 0xffffffffu, 0x33ff22ffu, 0xff33ffffu, 0xffffff33u, 0xffffffffu,
    0xffffffffu, 0x55ff55ffu, 0xff55ffffu, 0xffffff55u, 0xffffffffu, 0xffffffffu, 0x556f55ffu, 0x6f55ff6fu, 0xffff6f55u, 0xffffffffu,
    0xffffffffu, 0x6776666fu, 0x76666ff6u, 0xfffff667u, 0xffffffffu, 0xffffffffu, 0xfff0ffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xff01000fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf0110100u, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf010100fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x0u, 0xffff0000u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x0u, 0xff001101u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1000f0fu, 0xf0111011u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x11000fffu, 0x0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffu, 0x11011111u, 0xffffff00u, 0xffffffffu,
    0xffffffffu, 0x111000ffu, 0x11011110u, 0xfffff001u, 0xffffffffu, 0xffffffffu, 0x1110100fu, 0x11011110u, 0xffff0101u, 0xffffffffu,
    0xffffffffu, 0x1110100fu, 0x10u, 0xffff0100u, 0xffffffffu, 0xffffffffu, 0xfu, 0x22222200u, 0xffff0022u, 0xffffffffu,
    0xffffffffu, 0x2220000fu, 0x33333322u, 0xffff0233u, 0xffffffffu, 0xffffffffu, 0x433220ffu, 0x33333334u, 0xfffff443u, 0xffffffffu,
    0xffffffffu, 0x43322fffu, 0x33333334u, 0xfffff443u, 0xffffffffu, 0x2fffffffu, 0x33333332u, 0x33333333u, 0xf3333333u, 0xffffffffu,
    0xffffffffu, 0x33322fffu, 0x33333333u, 0xfffff333u, 0xffffffffu, 0xffffffffu, 0x333222ffu, 0x33333333u, 0xffff3333u, 0xffffffffu,
    0xffffffffu, 0x33ff22ffu, 0xf33fffffu, 0xffff33ffu, 0xffffffffu, 0xffffffffu, 0xf55ff55fu, 0xf55fffffu, 0xffff555fu, 0xffffffffu,
    0xffffffffu, 0x6f556f55u, 0x6f55ffffu, 0xfff6f55fu, 0xffffffffu, 0x6fffffffu, 0xf6677666u, 0xf6666fffu, 0xffff6677u, 0xffffffffu,
    0xffffffffu, 0xf0ffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1000fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x110100ffu, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x10100fffu, 0xfffffff0u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffu, 0xff000000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffu, 0x110100u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf0fffu, 0x11101101u, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xfffffu, 0x11u, 0xffffff00u, 0xffffffffu,
    0xffffffffu, 0xfffffu, 0x1111100u, 0xffff0011u, 0xffffffffu, 0xffffffffu, 0x1000ffffu, 0x1111011u, 0xfff00111u, 0xffffffffu,
    0xffffffffu, 0x10100fffu, 0x1111011u, 0xff010111u, 0xffffffffu, 0xffffffffu, 0x10100fffu, 0x1011u, 0xff010000u, 0xffffffffu,
    0xffffffffu, 0xfffu, 0x22220000u, 0xff002222u, 0xffffffffu, 0xffffffffu, 0x20000fffu, 0x33332222u, 0xff023333u, 0xffffffffu,
    0xffffffffu, 0x3220ffffu, 0x33333443u, 0xfff44333u, 0xffffffffu, 0xffffffffu, 0x322fffffu, 0x33333443u, 0xfff44333u, 0xffffffffu,
    0xffffffffu, 0x3333322fu, 0x33333333u, 0x33333333u, 0xfffffff3u, 0xffffffffu, 0x322fffffu, 0x33333333u, 0xfff33333u, 0xffffffffu,
    0xffffffffu, 0x3222ffffu, 0x33333333u, 0xfff33333u, 0xffffffffu, 0xffffffffu, 0x33222fffu, 0x33333333u, 0xfff33333u, 0xffffffffu,
    0xffffffffu, 0x3ff222ffu, 0x33fffff3u, 0xfff33fffu, 0xffffffffu, 0xffffffffu, 0x5fff555fu, 0x55fffff5u, 0xfff555ffu, 0xffffffffu,
    0xffffffffu, 0x55f7f555u, 0xf55fff6fu, 0xff6f55f6u, 0xffffffffu, 0x7fffffffu, 0x677f7777u, 0x6666fff6u, 0xfff6677fu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffu, 0xffffff01u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x100ffffu, 0xfffff011u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x100fffffu, 0xf010u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0xffffu, 0x10000000u, 0xfffff001u, 0xffffffffu, 0xffffffffu, 0xffffu, 0x1100000u, 0xffff0111u, 0xffffffffu,
    0xffffffffu, 0xf0fffffu, 0x11100u, 0xfff00000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x11100000u, 0xf0011011u, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0x11011100u, 0x111011u, 0xffffffffu, 0xffffffffu, 0xffffffu, 0x11011101u, 0x10111011u, 0xfffffff0u,
    0xffffffffu, 0xffffffu, 0x1011101u, 0x10000000u, 0xfffffff0u, 0xffffffffu, 0xffffffu, 0x20000000u, 0x2222222u, 0xfffffff0u,
    0xffffffffu, 0xffffffu, 0x32222200u, 0x23333333u, 0xfffffff0u, 0xffffffffu, 0x3322ffffu, 0x33443333u, 0x44333333u, 0xfffff332u,
    0xffffffffu, 0x3322ffffu, 0x33333333u, 0x33333333u, 0xfffff332u, 0xffffffffu, 0x2fffffffu, 0x33333332u, 0x33333333u, 0xffffffffu,
    0xf8ffffffu, 0x2ffff7ffu, 0x33333332u, 0x33333333u, 0xffffffffu, 0xffffffffu, 0x2222557fu, 0x33333332u, 0xf3333333u, 0xffffffffu,
    0xfff8ffffu, 0x33225557u, 0x33333233u, 0xf3333333u, 0xffffffffu, 0x7fffffffu, 0x225557ffu, 0x33333322u, 0xff333333u, 0xffffffffu,
    0x7ff8ffffu, 0x2fffff7fu, 0x3fff3322u, 0xff33fff3u, 0xffffffffu, 0xffffffffu, 0xffffff7fu, 0x33ffffffu, 0xfff33fffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x55ffffffu, 0xfff55fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x55ffffffu, 0xf6f55f6fu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x666fffffu, 0xff6677f6u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffff0ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0xffff0100u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffu, 0xfff01101u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0xfff01010u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffu, 0x0u, 0xffffff00u, 0xffffffffu,
    0xffffffffu, 0xffffffu, 0x1000000u, 0xffff0011u, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0x1101000fu, 0xfff01110u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x11000fu, 0xff000000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1100000fu, 0x110111u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x10111000u, 0x1110111u, 0xfffffff0u, 0xffffffffu, 0xfffffffu, 0x10111010u, 0x1110111u, 0xffffff01u,
    0xffffffffu, 0xfffffffu, 0x10111010u, 0x0u, 0xffffff01u, 0xffffffffu, 0xfffffffu, 0x0u, 0x22222222u, 0xffffff00u,
    0xffffffffu, 0xfffffffu, 0x22222000u, 0x33333333u, 0xffffff02u, 0xffffffffu, 0x322fffffu, 0x34433333u, 0x43333333u, 0xffff3324u,
    0xffffffffu, 0x322fffffu, 0x33333333u, 0x33333333u, 0xffff3323u, 0xffffffffu, 0xffffffffu, 0x33333322u, 0x33333333u, 0xfffffff3u,
    0xff8fffffu, 0xffff7fffu, 0x33333322u, 0x33333333u, 0xfffffff3u, 0xffffffffu, 0x222557ffu, 0x33333322u, 0x33333333u, 0xffffffffu,
    0xffff8fffu, 0x2225557fu, 0x33333322u, 0x33333333u, 0xffffffffu, 0xffffffffu, 0x25557ff7u, 0x33333222u, 0xf3333333u, 0xffffffffu,
    0xffffffffu, 0xfffff7f7u, 0x33322fffu, 0xf3333333u, 0xffffffffu, 0xffffffffu, 0xfffff7ffu, 0x3fffffffu, 0xff33fff3u, 0xffffffffu,
    0xfffff8ffu, 0xffffffffu, 0x3fffffffu, 0xff33fff3u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x3fffffffu, 0xff33fff3u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x5fffffffu, 0xff55fff5u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x5fffffffu, 0x6f55f6f5u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x66ffffffu, 0xf6677f66u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf0f0ffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xf001000fu, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x110100u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x10100fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x0u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x0u, 0xfffff000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1000000fu, 0xfff00110u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x101000ffu, 0xff011101u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x11000ffu, 0xf0000000u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x100000ffu, 0x1101111u, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0x111000fu, 0x11101111u, 0xffffff00u,
    0xffffffffu, 0xffffffffu, 0x1110100u, 0x11101111u, 0xfffff010u, 0xffffffffu, 0x22ffffffu, 0x1110333u, 0x1u, 0xfff33010u,
    0xffffffffu, 0x22ffffffu, 0x333u, 0x22222220u, 0xfff33002u, 0xffffffffu, 0x22ffffffu, 0x22222333u, 0x33333332u, 0xfff33023u,
    0xffffffffu, 0x22ffffffu, 0x44333333u, 0x33333333u, 0xfff33244u, 0xffffffffu, 0xffffffffu, 0x4433322fu, 0x33333333u, 0xffffff44u,
    0xffffffffu, 0xffffffffu, 0x3333322fu, 0x33333333u, 0xffffff33u, 0xff8fffffu, 0xfff7ffffu, 0x3333322fu, 0x33333333u, 0xffffff33u,
    0xffffffffu, 0x22557fffu, 0x33333222u, 0x33333333u, 0xfffffff3u, 0xffff8fffu, 0x225557ffu, 0x33333222u, 0x33333333u, 0xfffffff3u,
    0xffffffffu, 0x5557ff7fu, 0x33332222u, 0x33333333u, 0xffffffffu, 0xffffffffu, 0xffff7f7fu, 0x3322ffffu, 0x33333333u, 0xffffffffu,
    0xffffffffu, 0xffff7fffu, 0xffffffffu, 0xf33fff33u, 0xffffffffu, 0xfffff8ffu, 0xffffffffu, 0xffffffffu, 0xf33fff33u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf33fff33u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf55fff55u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf55f6f55u, 0xfffffff6u, 0xffffffffu, 0xffffffffu, 0x6fffffffu, 0x6677f666u, 0xffffffffu,
    0xffffffffu, 0xfff7ffffu, 0x3333322fu, 0x33333333u, 0xffffff33u, 0xfffff8ffu, 0x225557ffu, 0x33333222u, 0x33333333u, 0xfffffff3u,
    0xffffffffu, 0xffffffffu, 0xff0100ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf011010fu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x1101000fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1010000fu, 0xff011101u, 0xffffffffu,
    0xffffffffu, 0x225557ffu, 0x33333222u, 0x33333333u, 0xfffffff3u, 0xffffffffu, 0xfffffffu, 0xfffff00fu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0x1000000u, 0xffff0011u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1101000fu, 0xfff01110u, 0xffffffffu,
    0xffffffffu, 0x322fffffu, 0x10111033u, 0x0u, 0xffff3301u, 0xffffffffu, 0x322fffffu, 0x33u, 0x22222222u, 0xffff3300u,
    0xffffffffu, 0x322fffffu, 0x22222233u, 0x33333333u, 0xffff3302u, 0xffffffffu, 0xffffffffu, 0x34433322u, 0x43333333u, 0xfffffff4u,
    0xffffffffu, 0xffff7fffu, 0x33333322u, 0x33333333u, 0xfffffff3u, 0xffffffffu, 0x2225557fu, 0x33333322u, 0x33333333u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xffffff0fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffu, 0xfffff010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x100fffffu, 0xffff0110u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffu, 0xffff0101u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffffu, 0x0u, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xfffffu, 0x10100000u, 0xfffff001u, 0xffffffffu,
    0xffffffffu, 0xf0ffffffu, 0x1101000u, 0xffff0111u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x11000u, 0xfff00000u, 0xffffffffu,
    0xffffffffu, 0x3322ffffu, 0x1011103u, 0x10000000u, 0xfffff330u, 0xffffffffu, 0x3322ffffu, 0x20000003u, 0x2222222u, 0xfffff330u,
    0xffffffffu, 0x3322ffffu, 0x32222223u, 0x23333333u, 0xfffff330u, 0xffffffffu, 0x2fffffffu, 0x33443332u, 0x44333333u, 0xffffffffu,
    0xffffffffu, 0x2ffff7ffu, 0x33333332u, 0x33333333u, 0xffffffffu, 0xffffffffu, 0x22225557u, 0x33333332u, 0xf3333333u, 0xffffffffu,
    0x7fffffffu, 0xffffff7fu, 0x333322ffu, 0xff333333u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x33ffffffu, 0xfff33fffu, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1000ffffu, 0xfffffff0u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x10100fffu, 0xffffff01u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x100ffffu, 0xffffff01u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffu, 0xf0000000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffu, 0x1101000u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0xf0ffffu, 0x11011010u, 0xffffff01u, 0xffffffffu, 0xffffffffu, 0xffffffu, 0x110u, 0xfffff000u, 0xffffffffu,
    0xffffffffu, 0xffffffu, 0x11111000u, 0xfff00110u, 0xffffffffu, 0xffffffffu, 0xfffffu, 0x11110111u, 0xff001110u, 0xffffffffu,
    0xffffffffu, 0x100ffffu, 0x11110111u, 0xf0101110u, 0xffffffffu, 0xffffffffu, 0x100ffffu, 0x10111u, 0xf0100000u, 0xffffffffu,
    0xffffffffu, 0xffffu, 0x22200000u, 0xf0022222u, 0xffffffffu, 0xffffffffu, 0xffffu, 0x33322222u, 0xf0233333u, 0xffffffffu,
    0xffffffffu, 0x333322ffu, 0x33334433u, 0x32443333u, 0xfffffff3u, 0xffffffffu, 0x333322ffu, 0x33333333u, 0x32333333u, 0xfffffff3u,
    0xffffffffu, 0x322fffffu, 0x33333333u, 0xff333333u, 0xffffffffu, 0xffffffffu, 0x322f7fffu, 0x33333333u, 0xfff33333u, 0xffffffffu,
    0xffffffffu, 0x333557ffu, 0x33333333u, 0xfff33333u, 0xffffffffu, 0xffffffffu, 0x3335557fu, 0x33333333u, 0xffff3333u, 0xffffffffu,
    0xffffffffu, 0x557ffff7u, 0xf33f3322u, 0xffff33ffu, 0xffffffffu, 0xffffffffu, 0x5557fff7u, 0xff33f333u, 0xfffff33fu, 0xffffffffu,
    0xffffffffu, 0xffff7fffu, 0xff55ffffu, 0xfffff55fu, 0xffffffffu, 0xffffffffu, 0xffff7fffu, 0x6f55ffffu, 0xfff6f55fu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xf6666fffu, 0xffff6677u, 0xffffffffu, 0xffffffffu, 0xff0f0fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf0001000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0xf0011010u, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf0010100u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x0u, 0xfffff000u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x1000000fu, 0xfff00110u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x101000ffu, 0xff011101u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x33322fffu, 0x33333333u, 0xffff3333u, 0xffffffffu, 0xffffffffu, 0x3ff22fffu, 0x33fffff3u, 0xffff33ffu, 0xffffffffu,
    0xffffffffu, 0x5ff55fffu, 0x5ffffff5u, 0xfff55ff5u, 0xffffffffu, 0xffffffffu, 0x6ff55fffu, 0x5ff7ff55u, 0xf6f55f65u, 0xffffffffu,
    0xffffffffu, 0x766666ffu, 0x66ff7666u, 0xff666677u, 0xffffffffu, 0xffffffffu, 0xf0ff0fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x1000f0fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x10100f0fu, 0xfffffff0u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x3333322fu, 0x33333333u, 0x33233333u, 0xfffffff3u, 0xffffffffu, 0x3222ffffu, 0x33333333u, 0xff333333u, 0xffffffffu,
    0xffffffffu, 0xff22ffffu, 0x33fff33fu, 0xfff333ffu, 0xffffffffu, 0xffffffffu, 0xf555ffffu, 0x55fff55fu, 0xff555fffu, 0xffffffffu,
    0xffffffffu, 0xf55fffffu, 0x5f6f55f6u, 0xf555f7f5u, 0xfffffff6u, 0xffffffffu, 0x7766ffffu, 0x66f6666fu, 0x77777f77u, 0xffffffffu,
    0xffffffffu, 0x2fffffffu, 0x33333332u, 0x33333333u, 0xfffffff3u, 0xffffffffu, 0x2fffffffu, 0x33333332u, 0x23333333u, 0xfffffff3u,
    0xffffffffu, 0xffffffffu, 0x33333322u, 0x23333333u, 0xfffffff3u, 0xffffffffu, 0xffffffffu, 0xf33fff22u, 0x2333556fu, 0xfffffff3u,
    0xffffffffu, 0xffffffffu, 0x33fff22fu, 0xf333556fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x55fff55fu, 0xff6fff6fu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x55f6f55fu, 0xfffff66fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x677f6666u, 0xfffffff6u, 0xffffffffu,
    0xffffffffu, 0x322fffffu, 0x34433333u, 0x43333333u, 0xfffffff4u, 0xffffffffu, 0x322fffffu, 0x34433333u, 0x43333333u, 0xffff3334u,
    0xffffffffu, 0x322fffffu, 0x33333333u, 0x33333333u, 0xffff3333u, 0xffffffffu, 0xffffffffu, 0x33333322u, 0x33333333u, 0xffff3333u,
    0xffffffffu, 0xffffffffu, 0x33333322u, 0x33333333u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x22fff22fu, 0x2f3556ffu, 0xfffffff3u,
    0xffffffffu, 0xffffffffu, 0x22fff22fu, 0x253556ffu, 0xfffffff3u, 0xffffffffu, 0xffffffffu, 0xf22fff22u, 0x3556f6ffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xf55fff55u, 0xfff66fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf55f6f55u, 0xff6ffff6u, 0xffffffffu,
    0xffffffffu, 0x6fffffffu, 0x6677f666u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf0ffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x100fffu, 0xffffff00u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffu, 0x11011010u, 0xffffff01u, 0xffffffffu,
    0xffffffffu, 0xfffu, 0x110u, 0xfffff000u, 0xffffffffu, 0xffffffffu, 0x33322fffu, 0x10111u, 0xf0100000u, 0xffffffffu,
    0xffffffffu, 0x33322fffu, 0x22200000u, 0x30022222u, 0xfffffff3u, 0xffffffffu, 0x33322fffu, 0x33322222u, 0x30233333u, 0xfffffff3u,
    0xffffffffu, 0x33322fffu, 0x33334433u, 0x32443333u, 0xfffffff3u, 0xffffffffu, 0x322fffffu, 0x33334433u, 0x32443333u, 0xfffffff3u,
    0xffffffffu, 0x22ffffffu, 0x33333333u, 0xff333333u, 0xfffff6ffu, 0xffffffffu, 0x22ffffffu, 0x33333333u, 0xff333333u, 0xffff6fffu,
    0xffffffffu, 0x22ffffffu, 0x33333333u, 0x32333333u, 0xffff6553u, 0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0xfff33f6fu, 0xffffffffu,
    0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0xfff3356fu, 0xffffffffu, 0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0xffff556fu, 0xffffffffu,
    0xffffffffu, 0x5fffffffu, 0xff55fff5u, 0xffffff6fu, 0xffffffffu, 0xffffffffu, 0x5fffffffu, 0x6f55f6f5u, 0xfffff6ffu, 0xffffffffu,
    0xffffffffu, 0x66ffffffu, 0xf6677f66u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0xffff0001u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x10ffffffu, 0xfff00101u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x10ffffffu, 0xffff0010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x9ffffffu, 0xfff00000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfff00000u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffu, 0xf00110a0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x100fffffu, 0x1110110u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x1009ffffu, 0x1u, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xffffu, 0x10111110u, 0xfffff001u, 0xffffffffu,
    0xffffffffu, 0x11000fffu, 0x10111101u, 0xffff0011u, 0xffffffffu, 0xffffffffu, 0x110100ffu, 0x10111101u, 0xfff01011u, 0xffffffffu,
    0xffffffffu, 0x110100ffu, 0x101u, 0xfff01000u, 0xffffffffu, 0xffffffffu, 0xffu, 0x22222000u, 0xfff00222u, 0xffffffffu,
    0xffffffffu, 0x220000ffu, 0x33333222u, 0xfff02333u, 0xffffffffu, 0xffffffffu, 0x33333322u, 0x33333344u, 0xf3324433u, 0xffffffffu,
    0xffffffffu, 0x33333322u, 0x33333333u, 0xf3323333u, 0xffffffffu, 0xffffffffu, 0x33322fffu, 0x33333555u, 0xffff3333u, 0xffffffffu,
    0xffffffffu, 0x33222fffu, 0x33335333u, 0xffff3333u, 0xffffffffu, 0xffffffffu, 0x5552ffffu, 0x33333333u, 0xffff3333u, 0xffffffffu,
    0xffffffffu, 0xf222ffffu, 0x36ff3335u, 0xffff3333u, 0xffffffffu, 0xffffffffu, 0xf22fffffu, 0x6fff63ffu, 0xfff333f6u, 0xffffffffu,
    0xffffffffu, 0xf22fffffu, 0x5f6633ffu, 0xfff55665u, 0xffffffffu, 0xffffffffu, 0xf55fffffu, 0x66ff55ffu, 0xfff66ff5u, 0xffffffffu,
    0xffffffffu, 0xf55f6fffu, 0xffff55f6u, 0xff66ff66u, 0xffffffffu, 0xffffffffu, 0xf666ffffu, 0xffff676fu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x66ffffffu, 0xfff66fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf00fffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf0000ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf00000ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x1000fu, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf011010fu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x10100fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffu, 0xffff0000u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffu, 0xff001101u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1000fffu, 0xf0111011u, 0xffffffffu, 0xffffffffu,
    0xfff8ffffu, 0x33322fffu, 0x33333333u, 0xfffff333u, 0xffffffffu, 0x8fffffffu, 0x333222f8u, 0x33333333u, 0xffff3333u, 0xffffffffu,
    0xf8ffffffu, 0x33ff22ffu, 0xf33fffffu, 0xffff33ffu, 0xffffffffu, 0xffffffffu, 0xf55ff55fu, 0xf55ff8ffu, 0xffff555fu, 0xffffffffu,
    0xfff8ffffu, 0x6f556f55u, 0x6f55ffffu, 0xfff6f55fu, 0xffffffffu, 0x8fff8fffu, 0x33322fffu, 0x33333333u, 0xfffff333u, 0xffffffffu,
    0xff8fffffu, 0x333222ffu, 0x33333333u, 0xffff3333u, 0xffffffffu, 0xffffffffu, 0x33ff22ffu, 0xf33fff8fu, 0xffff33ffu, 0xffffffffu,
    0xfffff8ffu, 0xf55ff55fu, 0xf55fffffu, 0xffff555fu, 0xffffffffu, 0xf8fff8ffu, 0x322fffffu, 0x33333333u, 0xfff33333u, 0xffffffffu,
    0xfff8ffffu, 0x3222ffffu, 0x33333333u, 0xfff33333u, 0xffffffffu, 0xffffff8fu, 0x3ff222ffu, 0x33fffff3u, 0xfff33fffu, 0xffffffffu,
    0xffff8fffu, 0x322fffffu, 0x33333333u, 0xfff33333u, 0xffffffffu, 0xfffffff8u, 0x3ff222ffu, 0x33fffff3u, 0xfff33fffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xff00010fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xff010110u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xff001010u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xff000000u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xff00000fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0x0u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x100fffffu, 0x1101101u, 0xffffff00u, 0xffffffffu, 0xffffffffu, 0xffffu, 0x0u, 0xfffff000u, 0xffffffffu,
    0xffffffffu, 0x1100fffu, 0x11101111u, 0xffff0001u, 0xffffffffu, 0xffffffffu, 0x1100fffu, 0x11101111u, 0xfff00101u, 0xffffffffu,
    0xffffffffu, 0x11100ffu, 0x11101111u, 0xff001101u, 0xffffffffu, 0xffffffffu, 0xffu, 0x0u, 0xff000000u, 0xffffffffu,
    0xffffffffu, 0x222200ffu, 0x22222222u, 0xff002222u, 0xffffffffu, 0xffffffffu, 0x22222fffu, 0x22222222u, 0xffff2222u, 0xffffffffu,
    0xffffffffu, 0x22222fffu, 0x22222222u, 0xff662222u, 0xffffffffu, 0xffffffffu, 0x22222fffu, 0x22222222u, 0x66fff222u, 0xffffffffu,
    0xffffffffu, 0x22222fffu, 0x22222222u, 0xfff55222u, 0xffffffffu, 0xffffffffu, 0x22222fffu, 0x22222222u, 0xff5ff222u, 0xffffffffu,
    0xffffffffu, 0x22222fffu, 0x22222222u, 0xfffff222u, 0xffffffffu, 0xffffffffu, 0x22ffffffu, 0xfff22fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x55ffffffu, 0xff655ff6u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x65ffffffu, 0xfff65fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x66ffffffu, 0xfff67fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf6ffffffu, 0xffff6fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xffff0fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf00010ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xf010110fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf001010fu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xf000000fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1100ffffu, 0x110110u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0xfffu, 0x0u, 0xffffff00u, 0xffffffffu, 0xffffffffu, 0x111000ffu, 0x10111101u, 0xfffff001u, 0xffffffffu,
    0xffffffffu, 0x111000ffu, 0x10111101u, 0x1ff00011u, 0xffffff11u, 0xffffffffu, 0x1110100fu, 0x10111101u, 0xf3300111u, 0xffffffffu,
    0xffffffffu, 0xfu, 0x0u, 0x3ff00000u, 0xfffffff3u, 0xffffffffu, 0x2222200fu, 0x22222222u, 0xfff00222u, 0xffffff3fu,
    0xffffffffu, 0x222233ffu, 0x22222222u, 0xfffff222u, 0xffffffffu, 0xffffffffu, 0x222233ffu, 0x22222222u, 0xf666ff22u, 0xffffffffu,
    0xffffffffu, 0x222233ffu, 0x22222222u, 0x6fffff22u, 0xfffffff6u, 0xffffffffu, 0x222233f6u, 0x22222222u, 0xff55ff22u, 0xffffff6fu,
    0x6fffffffu, 0x22223355u, 0x22222222u, 0xf5ffff22u, 0xffffffffu, 0x6fffffffu, 0x22223555u, 0x22222222u, 0xffffff22u, 0xffffffffu,
    0xffffffffu, 0x22ffff56u, 0xfff22fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x22ffff6fu, 0xfff22fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x22fff6ffu, 0xfff22fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffu, 0xf0000001u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x1000ffffu, 0x1101101u, 0xfffffff0u, 0xffffffffu, 0xffffffffu, 0x111100ffu, 0x11011110u, 0xfffff001u, 0xffffffffu,
    0xffffffffu, 0x1111000fu, 0x11011110u, 0x111ff001u, 0xffffffffu, 0xffffffffu, 0x11110100u, 0x11011110u, 0xffff0011u, 0xfffffff1u,
    0xffffffffu, 0x0u, 0x0u, 0xf33f0000u, 0xffffff1fu, 0xffffffffu, 0x22222200u, 0x22222222u, 0x3fff0022u, 0xffffff1fu,
    0xffffffffu, 0x433333ffu, 0x22222334u, 0xffffff22u, 0xfffffff1u, 0xffffffffu, 0x433333ffu, 0x22222334u, 0xffffff22u, 0xffffffffu,
    0xffffffffu, 0x333333ffu, 0x22222333u, 0xffffff22u, 0xffffffffu, 0xffffffffu, 0x333333ffu, 0x22222333u, 0xf66fff22u, 0xffffffffu,
    0xffffffffu, 0x333333ffu, 0x22222333u, 0x6fffff22u, 0xffffffffu, 0x6fffffffu, 0x3333333fu, 0x22222333u, 0xffffff22u, 0xffffffffu,
    0x56ffffffu, 0x33333335u, 0x22222333u, 0xffffff22u, 0xffffffffu, 0x56ffffffu, 0x33333355u, 0x22222333u, 0xffffff22u, 0xffffffffu,
    0x56ffffffu, 0x22fff355u, 0xfff22fffu, 0xffffffffu, 0xffffffffu, 0x6fffffffu, 0x22fffff5u, 0xfff22fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x22fffff6u, 0xfff22fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x55ffff6fu, 0xff655ff6u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x10110fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x9fu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xfffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x220000ffu, 0x22333222u, 0xfffff022u, 0xffffffffu,
    0xffffffffu, 0x334433ffu, 0x44333333u, 0xfffff222u, 0xffffffffu, 0xffffffffu, 0x333333ffu, 0x23333333u, 0xfffff222u, 0xffffffffu,
    0xffffffffu, 0x33333fffu, 0x23333333u, 0xfffff222u, 0xffffffffu, 0xffffffffu, 0x33336fffu, 0x23333333u, 0xfffff222u, 0xffffffffu,
    0xffffffffu, 0x223556ffu, 0xfff22fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x225556ffu, 0xfff22fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x55f56fffu, 0xff655ff6u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x65f6ffffu, 0xfff65fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x666fffffu, 0xfff67fffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfff00010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0xff001011u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0xfff00101u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x9fffffffu, 0xff000000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x220000ffu, 0x33333222u, 0xfff02223u, 0xffffffffu,
    0xffffffffu, 0x4433333fu, 0x33333333u, 0xff222244u, 0xffffffffu, 0xffffffffu, 0x3333333fu, 0x33333333u, 0xff222233u, 0xffffffffu,
    0xffffffffu, 0x33333fffu, 0x33333333u, 0xffff2233u, 0xffffffffu, 0xffffffffu, 0x33333fffu, 0x33355333u, 0xffff2233u, 0xffffffffu,
    0xffffffffu, 0x3333ffffu, 0x33335553u, 0xffff2233u, 0xffffffffu, 0xffffffffu, 0xf22fffffu, 0xff6f22ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf22fffffu, 0xf6ff22ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf22fffffu, 0xffff22ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x655fffffu, 0xfff655ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf65fffffu, 0xffff65ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf66fffffu, 0xffff67ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xff6fffffu, 0xfffff6ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x10ffffffu, 0xfffff000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x110fffffu, 0xfffff010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x10fffffu, 0xfffff001u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffu, 0xffff0000u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf0ff0fffu, 0xfff00000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf0fff0ffu, 0x0u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0xf0fffu, 0x11011011u, 0xfffff000u, 0xffffffffu, 0xffffffffu, 0xfffffu, 0x0u, 0xffff0000u, 0xffffffffu,
    0xffffffffu, 0x100fffffu, 0x10111101u, 0xff000111u, 0xffffffffu, 0xffffffffu, 0x100fffffu, 0x10111101u, 0xf0010111u, 0xffffffffu,
    0xffffffffu, 0x1100ffffu, 0x10111101u, 0x110111u, 0xffffffffu, 0xffffffffu, 0xffffu, 0x0u, 0x0u, 0xffffffffu,
    0xffffffffu, 0x2200ffffu, 0x22222222u, 0x222222u, 0xffffffffu, 0xffffffffu, 0x222fffffu, 0x44333222u, 0x33333333u, 0xffffffffu,
    0xffffffffu, 0x222fffffu, 0x33333222u, 0x33333333u, 0xffffffffu, 0xffffffffu, 0x222fffffu, 0x33333222u, 0xff333333u, 0xffffffffu,
    0xffffffffu, 0x22ffffffu, 0x33333222u, 0xff333333u, 0xffffffffu, 0xffffffffu, 0x22ffffffu, 0x33333222u, 0x33333333u, 0xffffff6fu,
    0xffffffffu, 0x22ffffffu, 0x33333222u, 0x33333333u, 0xfffff655u, 0xffffffffu, 0x22ffffffu, 0x33333222u, 0x53333333u, 0xfffff655u,
    0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0xffffffffu, 0xffffff65u, 0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0xffffffffu, 0xfffffff6u,
    0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0x6fffffffu, 0xffffffffu, 0xffffffffu, 0x56ffffffu, 0xff556ff5u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0x6fffffffu, 0xff56fff5u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x6fffffffu, 0xff66fff6u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xff6ffff6u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x10ffffffu, 0xffff0101u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xfffffu, 0xfff00000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf0fff0ffu, 0x1000000u, 0xfffffff0u, 0xffffffffu,
    0xffffffffu, 0xf0fffu, 0x10110110u, 0xfffff001u, 0xffffffffu, 0xffffffffu, 0x100fffffu, 0x11011110u, 0xff001011u, 0xffffffffu,
    0xffffffffu, 0x100fffffu, 0x11011110u, 0xf0011011u, 0xffffffffu, 0xffffffffu, 0x1100ffffu, 0x11011110u, 0x111011u, 0xffffffffu,
    0xffffffffu, 0x222fffffu, 0x22222222u, 0xff344332u, 0xffffffffu, 0xffffffffu, 0x222fffffu, 0x22222222u, 0xff333332u, 0xffffffffu,
    0xffffffffu, 0x22ffffffu, 0x22222222u, 0xff333332u, 0xffffffffu, 0xffffffffu, 0x22ffffffu, 0x22222222u, 0x33333332u, 0xffffff6fu,
    0xffffffffu, 0x22ffffffu, 0x22222222u, 0x33333332u, 0xfffff655u, 0xffffffffu, 0x22ffffffu, 0x22222222u, 0x53333332u, 0xfffff655u,
    0xffffffffu, 0xffffffffu, 0xfff0ffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x10fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x10110ffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x1010ffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf00000ffu, 0xffff0fffu, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0x0u, 0xfff0ffffu, 0xffffffffu, 0xffffffffu, 0x100ffffu, 0x1011011u, 0xfff0fff0u, 0xffffffffu,
    0xffffffffu, 0xfffu, 0x0u, 0xff0fff00u, 0xffffffffu, 0xffffffffu, 0x101100ffu, 0x11110111u, 0xf1f0000u, 0xffffffffu,
    0xffffffffu, 0x1011100fu, 0x11110111u, 0x11ff0000u, 0xfffffff1u, 0xffffffffu, 0x10111100u, 0x11110111u, 0xff330010u, 0xffffff1fu,
    0xffffffffu, 0x0u, 0x0u, 0x33ff0000u, 0xfffff1ffu, 0xffffffffu, 0x22222200u, 0x22222222u, 0xffff0022u, 0xfffff1f3u,
    0xffffffffu, 0x233443ffu, 0x22222222u, 0xffffff22u, 0xffffff1fu, 0xffffffffu, 0x233443ffu, 0x22222222u, 0xffffff22u, 0xffffffffu,
    0xffffffffu, 0x233333ffu, 0x22222222u, 0xffffff22u, 0xffffffffu, 0xffffffffu, 0x233333ffu, 0x22222222u, 0xff666f22u, 0xffffffffu,
    0xffffffffu, 0x233333ffu, 0x22222222u, 0x66ffff22u, 0xffffffffu, 0xf6ffffffu, 0x23333333u, 0x22222222u, 0xfff55f22u, 0xfffffff6u,
    0x556fffffu, 0x23333333u, 0x22222222u, 0xff5fff22u, 0xffffffffu, 0x556fffffu, 0x23333335u, 0x22222222u, 0xffffff22u, 0xffffffffu,
    0x56ffffffu, 0x22ffffffu, 0xfff22fffu, 0xffffffffu, 0xffffffffu, 0x6fffffffu, 0x22ffffffu, 0xfff22fffu, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xf0ffffu, 0xffff0101u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffffu, 0x10100000u, 0xfffff001u, 0xffffffffu,
    0xffffffffu, 0xf0fffffu, 0x1101000u, 0xffff0111u, 0xffffffffu, 0xffffffffu, 0xf0fffffu, 0xfff01010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xfff01000u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0xff011010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xff010100u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0x0u, 0xfffff000u, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0x10000000u, 0xfff00110u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x101000f0u, 0xff011101u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0x1110100u, 0x1u, 0xfffff010u, 0xffffffffu, 0xffffffffu, 0x0u, 0x22222220u, 0xfffff002u,
    0xffffffffu, 0xffffffffu, 0x22220000u, 0x33333332u, 0xfffff023u, 0xffffffffu, 0x22ffffffu, 0x44333333u, 0x33333333u, 0xffffff44u,
    0xffffffffu, 0x22ffffffu, 0x44333333u, 0x33333333u, 0xfff33344u, 0xffffffffu, 0x22ffffffu, 0x33333333u, 0x33333333u, 0xfff33333u,
    0xffffffffu, 0xffffffffu, 0x3333322fu, 0x33333333u, 0xfff33333u, 0xffffffffu, 0xffffffffu, 0x3333322fu, 0x33333333u, 0xfffffff3u,
    0xffffffffu, 0xffffffffu, 0x33333322u, 0x33333333u, 0xffffff33u, 0xffffffffu, 0xffffffffu, 0x2fff22ffu, 0xf3556ff2u, 0xffffff32u,
    0xffffffffu, 0xffffffffu, 0x2fff22ffu, 0x53556ff2u, 0xffffff32u, 0xffffffffu, 0xffffffffu, 0x22fff22fu, 0x556f6fffu, 0xfffffff3u,
    0xffffffffu, 0xffffffffu, 0x55fff55fu, 0xff66ffffu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0x55f6f55fu, 0xf6ffff6fu, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xffff0100u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xfffffu, 0x1000000u, 0xffff0011u, 0xffffffffu,
    0xffffffffu, 0xffffffu, 0x11010000u, 0xfff01110u, 0xffffffffu, 0xffffffffu, 0x3322ffffu, 0x33443333u, 0x44333333u, 0xffffffffu,
    0xffffffffu, 0x3322ffffu, 0x33443333u, 0x44333333u, 0xfffff333u, 0xffffffffu, 0x3322ffffu, 0x33333333u, 0x33333333u, 0xfffff333u,
    0xffffffffu, 0x2fffffffu, 0x33333332u, 0x33333333u, 0xfffff333u, 0xffffffffu, 0x2fffffffu, 0x33333332u, 0xf3333333u, 0xffffffffu,
    0xffffffffu, 0x22ffffffu, 0x33333333u, 0xf3333333u, 0xffffffffu, 0xffffffffu, 0x22ffffffu, 0x33333333u, 0x33333333u, 0xffffffffu,
    0xffffffffu, 0xffffffffu, 0xf22fff22u, 0x32f3556fu, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xf22fff22u, 0x3253556fu, 0xffffffffu,
    0xffffffffu, 0x2fffffffu, 0xff22fff2u, 0xf3556f6fu, 0xffffffffu, 0xffffffffu, 0x5fffffffu, 0xff55fff5u, 0xffff66ffu, 0xffffffffu,
    0xffffffffu, 0x5fffffffu, 0x6f55f6f5u, 0xfff6ffffu, 0xffffffffu, 0xffffffffu, 0x100fffffu, 0xfffff010u, 0xffffffffu, 0xffffffffu,
    0xffffffffu, 0xffffu, 0x0u, 0xffffffffu, 0xffffffffu, 0xffffffffu, 0xffffu, 0x11010000u, 0xffffff00u, 0xffffffffu,
    0xffffffffu, 0xf0fffffu, 0x10110100u, 0xfffff011u, 0xffffffffu, 0xffffffffu, 0xfffffffu, 0x1100u, 0xffff0000u, 0xffffffffu,
    0xffffffffu, 0xfffffffu, 0x11110000u, 0xff001101u, 0xffffffffu, 0xffffffffu, 0xffffffu, 0x11101110u, 0xf0011101u, 0xffffffffu,
    0xffffffffu, 0x100fffffu, 0x11101110u, 0x1011101u, 0xffffffffu, 0xffffffffu, 0x100fffffu, 0x101110u, 0x1000000u, 0xffffffffu,
    0xffffffffu, 0xfffffu, 0x22000000u, 0x222222u, 0xffffffffu, 0xffffffffu, 0xfffffu, 0x33222220u, 0x2333333u, 0xffffffffu,
    0xffffffffu, 0x20ffffffu, 0x33344332u, 0xf4433333u, 0xffffffffu, 0xffffffffu, 0x2fffffffu, 0x33344332u, 0xf4433333u, 0xffffffffu,
    0xffffffffu, 0x33322fffu, 0x33333333u, 0x33333333u, 0xfffff333u, 0xffffffffu, 0x222fffffu, 0xfffff33fu, 0xf33fff33u, 0xffffffffu,
    0xffffffffu, 0xf555ffffu, 0xfffff55fu, 0xf555ff55u, 0xffffffffu, 0xffffffffu, 0x7f555fffu, 0x5fff6f55u, 0x6f55f6f5u, 0xffffffffu,
    0xffffffffu, 0x777777ffu, 0x66fff667u, 0xf6677f66u, 0xffffffffu, 0xfff8ffffu, 0x2fffffffu, 0x33333332u, 0xf3333333u, 0xffffffffu,
    0x8fffffffu, 0x22fffff8u, 0x33333333u, 0xf3333333u, 0xffffffffu, 0xf8ffffffu, 0x222fffffu, 0xfffff33fu, 0xf33fff33u, 0xffffffffu,
    0xfff8ffffu, 0x7f555fffu, 0x5fff6f55u, 0x6f55f6f5u, 0xffffffffu, 0xf8fff8ffu, 0x33322fffu, 0x33333333u, 0xfffff333u, 0xffffffffu,
    0xfffffff8u, 0x33ff22ffu, 0xf33fffffu, 0xffff33ffu, 0xffffffffu
);

// How far it has skated, in units.
float skated(float time) {
    float t = mod(time, 60.0) * 4.0;
    int i = min(int(t), 239);
    return GLIDE / 2.4 * (144.0 * floor(time / 60.0) + mix(SKATED[i], SKATED[i + 1], t - float(i)));
}

// Noise along a line, 0..1, that repeats after `turn` steps.
float along(float u, float turn, float seed) {
    float i = floor(u), f = u - i;
    return mix(hash(vec2(mod(i, turn), seed)), hash(vec2(mod(i + 1.0, turn), seed)), f * f * (3.0 - 2.0 * f));
}

// One fir, x from its trunk, up from its foot, h tall: its ink, or, beside it,
// how far away it is, negative. Boughs leave the trunk left and right in turn,
// hang, turn up at their tips and are as long as they like; each is bright along
// its upper edge, more so on the left, and dark below.
float fir(float x, float up, float h, float id) {
    float r = abs(x), side = step(0.0, x);
    float lit = 1.0 - smoothstep(-2.5, 2.5, x);
    float gap = 2.3 + 0.06 * h;
    float ink = r < 0.6 && up < h + 0.5 ? (up < 3.0 ? 0.62 : up > h - 3.0 ? 0.75 : 0.34) * min(1.1 - r, 1.0) : 0.0;
    float first = max(0.0, floor((up - 3.4 - 0.14 * h) / gap) - 1.0);
    for (float i = first; i < first + 5.0; i++) {
        float from = 3.4 + 0.14 * h + (i + 0.45 * side) * gap; // where it leaves the trunk
        if (from > h) break;
        float reach = 0.38 * h * pow(max(1.0 - (from - 3.0) / (h - 2.0), 0.0), 0.8);
        reach = reach * (0.74 + 0.36 * hash(vec2(id + 200.0 * side, i + 0.5))) + 0.9;
        float out_ = r / reach;
        if (out_ > 1.08) continue;
        float below = from - 0.62 * r + 0.26 * out_ * out_ * reach - up;
        float thick = gap * (1.15 - 0.72 * out_);
        if (below < -0.6 || below > thick + 0.4) continue;
        float edge = max(below - 0.35, 0.0) / (0.6 + 0.16 * gap);
        float light = 0.22 + 0.06 * lit + exp(-edge * edge) * (0.44 + 0.3 * lit) * (0.75 + 0.25 * smoothstep(0.0, 0.5, out_));
        ink = max(ink, light * clamp(1.4 * below + 1.0, 0.0, 1.0) * clamp(thick + 0.7 - below, 0.0, 1.0)
                       * clamp((1.08 - out_) * reach + 0.5, 0.0, 1.0));
    }
    if (ink > 0.07) return ink;
    float width = 0.38 * h * pow(max(1.0 - (up + 0.4 * r - 3.0) / (h - 2.0), 0.0), 0.8);
    return -max(0.01, up > h ? length(vec2(x, up - h)) : r - 0.8 * width);
}

// The firs' ink at u along the shore, e above it: x the ink, y what they leave
// of the land behind them (dark around them, so they stand out). In groups,
// with open shore between them; k cells to a unit, as their trunks stand on a dot.
vec2 firs(float u, float e, float k) {
    vec2 ink = vec2(0.0, 1.0);
    if (e < -0.5 || e > 24.0) return ink;
    float at = floor(u / 15.0);
    for (float i = at - 1.0; i <= at + 1.0; i++) {
        float id = mod(i, 144.0);
        float h = 12.0 + 6.0 * hash(vec2(id, 7.4));
        float x = u - (floor((15.0 * i + 5.0 * hash(vec2(id, 3.9))) * k) + 0.5) / k;
        if (abs(x) > 0.4 * h + 4.0 || e > h + 5.0 || along(0.625 * i, 90.0, 24.2) > 0.54) continue;
        float f = fir(x, e, h, id);
        if (f > 0.0) return vec2(f, 0.0);
        ink.y *= 0.14 + 0.86 * smoothstep(0.6, 4.6, -f);
    }
    return ink;
}

// The far tree line, as firs() gives it: small firs on low hills.
float hills(float u) { return 3.0 + 5.0 * along(u / 27.0, 40.0, 81.3); }
vec2 farFirs(float u, float e) {
    float above = e - hills(u);
    if (above <= 0.0) {
        float fade = 0.42 * exp(above / 2.6);
        return vec2(1.15 * fade * fade, 0.0);
    }
    vec2 ink = vec2(0.0, smoothstep(0.0, 2.5, above));
    if (above > 14.0) return ink;
    float at = floor(u / 7.5);
    for (float i = at - 1.0; i <= at + 2.0; i++) {
        float id = mod(i, 144.0);
        if (along(i / 2.25, 64.0, 82.6) > 0.55) continue;
        float x = 7.5 * i + 4.0 * hash(vec2(id, 2.8)), h = 5.0 + 4.0 * hash(vec2(id, 6.6));
        float up = e - hills(x), off = abs(u - x) - (h - up) * 0.36;
        if (up <= h && off < 0.3) ink.x = 0.36;
        else if (up <= h + 1.5) ink.y *= smoothstep(0.3, 2.2, off);
    }
    return ink;
}

// The mountains' height at u.
float ridge(float u) {
    float best = 0.0, at = floor(u / 33.75);
    for (float i = at - 1.0; i <= at + 1.0; i++) {
        float id = mod(i, 8.0);
        float d = u - 33.75 * (i + 0.2 + 0.6 * hash(vec2(id, 5.1)));
        best = max(best, 29.0 + 8.0 * hash(vec2(id, 9.7)) - abs(d) * (0.42 + 0.22 * hash(vec2(id, d < 0.0 ? 3.3 : 4.3))));
    }
    return 0.72 * best + 3.4 * (along(u / 6.75, 40.0, 50.2) - 0.5) + 0.9 * (along(u / 2.5, 108.0, 51.2) - 0.5);
}

// Their ink, d below the ridge: lit from the left by how steep the ridge above
// is, looked up a little askew the deeper it is, so the light runs down in ribs.
float slope(float u, float e, float d) {
    if (d > 15.0) return 0.0;
    float askew = u + (along(u / 6.75, 40.0, 66.0 + floor(e / 4.0)) - 0.5) * 1.5 * d;
    float rise = 0.5 * (ridge(askew + 1.0) - ridge(askew - 1.0));
    return (0.74 * (0.17 + 0.72 * smoothstep(-0.3, 0.3, rise) + 0.2 * exp(-1.3 * d)) + (d < 2.5 ? 0.09 : 0.0))
         * exp(-pow(d / 5.0, 1.8));
}

// The four-pointed star's ink, d cells from its middle.
float northStar(vec2 d, float time) {
    vec2 a = abs(d);
    if (a.x > 6.0 || a.y > 10.0) return 0.0;
    float breathe = 0.88 + 0.12 * sin(TAU * 150.0 * time / 600.0);
    float ink = a.x < 0.5 ? 1.0 - a.y / ((d.y > 0.0 ? 9.5 : 6.5) * breathe)
              : a.y < 0.5 ? 1.0 - a.x / (5.5 * breathe)
              : a.x == a.y ? 0.62 - 0.22 * a.x : 0.0;
    return ink > 0.08 ? 0.18 + 0.8 * ink : 0.0;
}

// The feet of the skater, in pixels of a 1x screen: along the ice on a slow
// path of its own, out of the cursor's bubble as the astronaut is.
vec2 skaterAt(float time, float age, vec2 res1, float ps) {
    float a = TAU * time / 600.0;
    float top = (shoreRow(res1) + 7.0) * GRID, ice = max(res1.y - top, 0.0);
    vec2 pos = vec2(res1.x * (0.52 + 0.17 * sin(4.0 * a) + 0.09 * sin(13.0 * a + 1.0)),
                    top + ice * (0.34 + 0.17 * sin(7.0 * a + 0.6) + 0.09 * sin(17.0 * a + 2.0)));
    const vec2 MIDDLE = vec2(0.0, -15.0 * SKATER_PIXEL);
    pos += dodge(pos + MIDDLE, age, ps);
    float m = 19.0 * SKATER_PIXEL;
    return vec2(clamp(pos.x, m, max(res1.x - m, m)), clamp(pos.y, top, max(res1.y - 1.5 * GRID, top)));
}

// How much of f1 a dot at `at` covers, radius and brightness in d, times its brightness.
float dotLight(vec2 f1, vec2 at, vec2 d, float ps) {
    return d.x <= 0.0 ? 0.0 : d.y * clamp(0.5 - (length(f1 - at) - d.x) * ps, 0.0, 1.0);
}

// A dot's size and brightness for an ink, a little sooner or later by its own
// grain, so that what fades breaks up into single dots.
const vec2 SMALL = vec2(1.4, 0.8), BIG = vec2(2.5, 0.84);
vec2 inkDot(float ink, float grain) {
    return ink > 0.47 + 0.1 * grain ? BIG : ink > 0.05 + 0.15 * grain ? SMALL : vec2(0.0);
}

// Snow at f1, as lake() gives it: four depths, the near flakes faster, larger
// and fewer. Each column of a depth falls at a speed of its own; the grid
// repeats after 256 cells, which each covers a whole number of times in 600 s.
vec3 snow(vec2 f1, float time, float ps) {
    const float TURN = 256.0 / 600.0;
    for (float i = 3.0; i >= 0.0; i--) {
        float drift = TURN * (1.0 + floor(0.5 * i)) * time; // to the left, as the land goes
        float col = floor(f1.x / GRID + drift), x = (col + 0.5 - drift) * GRID;
        vec2 d = i > 1.5 ? vec2(BIG.x, 0.42 + 0.06 * i) : vec2(SMALL.x, 0.5 + 0.1 * i);
        if (abs(f1.x - x) > d.x + 1.0) continue;
        float own = hash(vec2(mod(col, 256.0), 81.0 + i));
        float fall = TURN * (5.0 + 2.0 * i + floor(own * (3.0 + i))) * time + 97.0 * own;
        float row = floor(f1.y / GRID - fall), y = (row + 0.5 + fall) * GRID;
        if (abs(f1.y - y) > d.x + 1.0) continue;
        if (hash(vec2(mod(col, 256.0) + 300.0 * i, mod(row, 256.0))) > 0.0072 / (1.0 + i * (0.5 + 0.7 * i))) continue;
        return vec3(x, y, dotLight(f1, vec2(x, y), d, ps));
    }
    return vec3(0.0);
}

// A streak's dot on the ice, i rows below the shore, next to x cells along it,
// s cells glided: how far along its middle is, or -1e6 without one. Streaks pass
// three times as fast as the firs by the shore and twice that near the viewer, in
// 40ths; no faster, as on a 60 Hz monitor the dots would seem to run backwards.
float streak(float x, float i, float s, float k) {
    if (i < 5.5) return -1e6;
    float fast = floor(40.0 * (2.9 + 0.165 * (i - 2.5) / (k * k)) + 0.5);
    float sj = s * fast / 40.0, n = floor(x + sj);
    float u = (n + 0.5) / k + 54.0 * hash(vec2(i, 1.3));
    float id = mod(floor(u / 54.0), fast);
    float at = mod(u, 54.0) - 4.0 - 34.0 * hash(vec2(id, i));
    if (at < 0.0 || at > 3.0 + 8.0 * hash(vec2(id + 0.7, i)) || hash(vec2(i, id + 0.5)) > 0.5) return -1e6;
    return n + 0.5 - sj;
}

// The dot of cell n of the firs' layer and of the far tree line's, s cells glided.
vec2 firDot(float n, float row, float e, float k) {
    return inkDot(firs((n + 0.5) / k, e, k).x, hash(vec2(mod(n, 2160.0 * k), row) + 1.7));
}
vec2 farDot(float n, float row, float e, float s, float k) {
    float ink = farFirs((n + 0.5) / k, e).x;
    if (ink > 0.05) ink *= firs((n + 0.5 + 0.5 * s) / k, e, k).y;
    return inkDot(ink, hash(vec2(mod(n, 1080.0 * k), row) + 2.9));
}
// Whether a dot of theirs is so close to one at x, in cells, that the two would
// run together: the one behind then gives way.
bool firBy(float x, float row, float e, float s, float k) {
    float n = floor(x + s), off = x + s - n - 0.5;
    return firDot(n, row, e, k).x > 0.0 || (abs(off) > 0.28 && firDot(n + sign(off), row, e, k).x > 0.0);
}
bool farBy(float x, float row, float e, float s, float k) {
    float n = floor(x + 0.5 * s), off = x + 0.5 * s - n - 0.5;
    return farDot(n, row, e, s, k).x > 0.0 || (abs(off) > 0.28 && farDot(n + sign(off), row, e, s, k).x > 0.0);
}

// The lake at f1: the middle of the dot there, and its light. feet where the
// skater stands. Of a layer, only a dot that reaches f1 is looked at, the
// layers from the front.
vec3 lake(vec2 f1, vec2 res1, float time, float age, vec2 feet, float ps) {
    const float REACH = 3.0; // a large dot's radius and its soft edge
    float k = landScale(res1);
    float s = skated(time) * k; // in cells
    float shore = shoreRow(res1);
    float row = floor(f1.y / GRID), y = (row + 0.5) * GRID;
    float cx = f1.x / GRID;
    float e = (shore - row) / k; // above the shore, in units
    vec3 flake = vec3(0.0);
    if (e > 0.0) {
        flake = snow(f1, time, ps);
        flake.z *= smoothstep(1.0, 12.0, (shore - f1.y / GRID) / k); // gone before the ice
    }
    if (abs(f1.y - y) > REACH) return flake;

    // the firs' layer: its dot next to f1, with the land's own grain, which goes along
    float n = floor(cx + s), x = (n + 0.5 - s) * GRID;
    bool here = abs(f1.x - x) < REACH;
    float grain = hash(vec2(mod(n, 2160.0 * k), row) + 1.7);
    if (e > 0.0) {
        if (here) {
            float l = dotLight(f1, vec2(x, y), firDot(n, row, e, k), ps);
            if (l > 0.0) return vec3(x, y, l);
        }
        // the far tree line
        float s2 = 0.5 * s, n2 = floor(cx + s2), x2 = (n2 + 0.5 - s2) * GRID;
        if (abs(f1.x - x2) < REACH) {
            float l = dotLight(f1, vec2(x2, y), farDot(n2, row, e, s, k), ps);
            if (l > 0.0 && !firBy(x2 / GRID, row, e, s, k)) return vec3(x2, y, l);
        }
        if (flake.z > 0.0) return flake;
        // the mountains
        float s3 = 0.125 * s, n3 = floor(cx + s3), x3 = (n3 + 0.5 - s3) * GRID;
        if (abs(f1.x - x3) < REACH) {
            float u = (n3 + 0.5) / k, d = ridge(u) - e;
            if (d > -0.5) {
                float ink = slope(u, e, max(d, 0.0)) * min(d + 1.0, 1.0);
                if (ink > 0.05) ink *= farFirs((x3 / GRID + s2) / k, e).y * firs((x3 / GRID + s) / k, e, k).y;
                float l = dotLight(f1, vec2(x3, y), inkDot(ink, hash(vec2(mod(n3, 270.0 * k), row) + 4.3)), ps);
                if (l <= 0.0 || farBy(x3 / GRID, row, e, s, k) || firBy(x3 / GRID, row, e, s, k)) return vec3(0.0);
                return vec3(x3, y, l);
            }
        }
        // the sky: stars, one in three larger, and the big one
        vec2 c = vec2(floor(cx), row), at = (c + 0.5) * GRID;
        if (abs(f1.x - at.x) > REACH) return vec3(0.0);
        float cols = res1.x / GRID;
        vec2 star = vec2(floor(0.24 * cols), shore - floor(26.5 * k) - 8.0); // just above the peaks
        vec2 d = inkDot(northStar(c - star, time), 0.5);
        float shine = hash(c + 1.7);
        if (d.x <= 0.0 && shine > 0.993) {
            float tw = 0.55 + 0.45 * sin(TAU * (30.0 + floor(hash(c + 3.1) * 50.0)) * time / 600.0 + 40.0 * shine);
            d = vec2(shine > 0.9977 ? BIG.x * 0.85 : SMALL.x, 0.3 + 0.4 * tw);
        }
        float l = dotLight(f1, at, d, ps);
        if (l > 0.0 && ridge((at.x / GRID + s3) / k) < e - 0.5) return vec3(at, l * firs((at.x / GRID + s) / k, e, k).y);
        return vec3(0.0);
    }

    float i = row - shore; // rows below the shore
    if (i < 2.5) {
        // the shore, dimmer where firs stand in it
        if (!here) return vec3(0.0);
        return vec3(x, y, dotLight(f1, vec2(x, y), firs((n + 0.5) / k, 1.0, k).y < 0.3 ? SMALL : BIG, ps));
    }
    // the trail of the skates, bending as the skater's path did
    float behind = (feet.x - x) / GRID / k;
    if (behind > 0.0 && behind < TRAIL && abs(y - feet.y) < 12.0 * GRID) {
        float ago = behind / GLIDE;
        float line = floor(skaterAt(mod(time - ago, 600.0), age - ago, res1, ps).y / GRID - 0.15); // under its blades
        if (row == line && grain > smoothstep(0.7 * TRAIL, TRAIL, behind))
            return vec3(x, y, dotLight(f1, vec2(x, y), behind < 0.35 * TRAIL ? BIG : SMALL, ps));
        if (abs(row - line) < 1.5) return vec3(0.0);
    }
    // the streaks, over the firs upside down, squeezed and rippling: one of
    // their dots too close to a streak's gives way, so no two run together
    float xj = streak(cx, i, s, k) * GRID;
    if (abs(f1.x - xj) < REACH) {
        float l = dotLight(f1, vec2(xj, y), SMALL, ps);
        if (l > 0.0) return vec3(xj, y, l);
    }
    if (!here) return vec3(0.0);
    float u = (n + 0.5 + floor(0.7 * sin(1.9 * i + TAU * 57.0 * time / 600.0) + 0.5)) / k;
    vec2 d = inkDot(0.72 * firs(u, 1.0 + 1.5 * (i - 2.5) / k, k).x, grain);
    float l = dotLight(f1, vec2(x, y), d, ps);
    if (l <= 0.0 || abs(streak(x / GRID - 0.5, i, s, k) * GRID - x) < 0.72 * GRID
                 || abs(streak(x / GRID + 0.5, i, s, k) * GRID - x) < 0.72 * GRID) return vec3(0.0);
    return vec3(x, y, l);
}

// The skater at f1, its blades on feet: the frame of the moment, a pixel of
// it looked up in the tables above. rgb its color, a its cover.
vec4 skater(vec2 f1, vec2 feet, float time) {
    ivec2 g = ivec2(floor((f1 - feet) / SKATER_PIXEL + vec2(18.5, 33.0)));
    if (g.x < 0 || g.x > 36 || g.y < 0 || g.y > 32) return vec4(0.0);
    int step_ = int(mod(floor(time * 12.0), 720.0));
    int frame = int(SKATER_STEPS[step_ / 5] >> uint(6 * (step_ % 5)) & 63u);
    int line = frame * 33 + g.y;
    int row = int(SKATER_FRAMES[line / 3] >> uint(10 * (line % 3)) & 1023u);
    uint color = SKATER_ROWS[row * 5 + g.x / 8] >> uint(4 * (g.x % 8)) & 15u;
    return color == 15u ? vec4(0.0) : vec4(SKATER_COLORS[color], 1.0);
}

vec3 markInside(vec3 own, vec2 uv, vec2 f1, vec2 res1, float time) {
    return own * MARK_LIT;
}
vec3 markAround(vec3 own, vec2 uv, vec2 f1, vec2 res1, float time) {
    float breathe = 0.7 + 0.3 * sin(TAU * 75.0 * time / 600.0 + uv.x * 2.0);
    return SKIN * MARK_GLOW * breathe;
}

// Whether there is text around f1, 0..1: 5 by 5 points, the middle row first,
// each row shifted against the next so upright strokes do not slip through.
float wordsAt(vec2 f1, float ps) {
    float word = 0.0;
    for (int i = 0; i < 25 && word < 0.999; i++) {
        int row = i / 5; // 0, 1, -1, 2, -2 from the middle
        float y = float((row + 1) / 2) * (row % 2 == 0 ? -1.0 : 1.0);
        vec2 at = vec2(float(i % 5) - 2.0 + 0.2 * y, y) * 0.5;
        vec3 c = overBackground(markTexel((f1 + at * TEXT_REACH) * ps));
        word = max(word, smoothstep(0.15, 0.3, distance(c, iBackgroundColor))); // letters, dim ones too, but no panels
    }
    return word;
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
    vec2 cell = floor(f1 / GRID);
    float age = max(iTime - iTimeCursorChange, 0.0);
    vec2 feet = SCENE == 1 ? skaterAt(time, age, res1, ps) : vec2(0.0);
    vec2 pos = SCENE == 0 ? mascotAt(time, age, res1, ps) : vec2(0.0);
    vec2 middle = (cell + 0.5) * GRID; // of the dot here
    vec3 dots;
    if (SCENE == 1) {
        vec3 l = lake(f1, res1, time, age, feet, ps);
        middle = l.xy;
        dots = (DOT - SKY) * l.z;
    } else { // between the dots, two pixels in three, there is nothing to work out
        dots = distance(f1, middle) > DOT_MAX + 0.5 ? vec3(0.0) : halftone(f1, cell, cellDot(cell, res1, time, pos), ps);
    }
    // a dot with text around it steps back as a whole: a seam along the letters
    // would cut it to pieces. Only pixels in a dot look, so it costs little
    if (dots.r * dark * (1.0 - ink) * (1.0 - TEXT_DIM) > 1.0 / 255.0) dots *= mix(1.0, TEXT_DIM, wordsAt(middle, ps));
    vec3 sky = SKY + dots;
    vec3 col = col0 + (sky - bg) * (1.0 - ink) * dark;

    if (vis > 0.0 && SCENE == 1) {
        // on whole pixels of the screen, so every one of its own is as large
        vec4 m = skater(f1, floor(feet * ps + 0.5) / ps, time);
        col = mix(col, m.rgb, m.a * vis);
    } else if (vis > 0.0) {
        // leaning into its moves, at most 8 degrees, as there
        float vx = (pos.x - mascotAt(time - 0.25, age - 0.25, res1, ps).x) / 0.25;
        float tilt = clamp(vx / 900.0, -0.14, 0.14);
        // eyes on the cursor while it is away to one side
        float dx = cursorMid(iCurrentCursor, ps).x - pos.x;
        int look = abs(dx) > 12.0 * MASCOT_PIXEL ? int(sign(dx)) : 0;
        vec4 m = astronaut(f1, pos, tilt, heading(time), look, time, ps);
        float tw = twinkles(f1, pos, time);
        col = mix(col, m.rgb / max(m.a, 1e-3), m.a * vis);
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
