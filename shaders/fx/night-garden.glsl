// ghostty-fx: Night Garden
// ghostty-fx-font: Rec Mono Casual; 2x 17 pt; 1x 22 pt; cask font-recursive-code
// ghostty-fx-theme: themes/night-garden
// ghostty-fx-accent: purple
// ghostty-fx-config: cursor-color = #f5c2e7
// ghostty-fx-config: cursor-text = #1e1e2e
// ghostty-fx-cursor: cursor/sprout.glsl
// ghostty-fx-variants: Clearing: GLADE=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code a5600808; see fx/README.md, Battery cost):
// external 0.56 W, Clearing 0.37 W; built-in 3.86 W, Clearing 2.44 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured, Clearing not measured; built-in not measured, Clearing not measured.
// No marked text: what the apps mark looks as any other.
// A living, bioluminescent night garden behind the terminal, opaque (own shader):
// - the garden goes on upward as a misty glade, out of focus: moonlight falls
//   in shafts through the canopy, giant mushrooms with glowing undersides stand
//   in loose groups, parasols, domes, bells and cones, the ground dark behind
//   the plants,
// - in front of it all dark leafy boughs hang in from the upper corners, bowing
//   in the wind,
// - along the bottom bed, six distinct plant species grow, bloom and go over
//   staggered 50 to 100 second cycles so something is always sprouting or
//   opening, some of them much larger than the rest: paired fern fronds
//   whose spiral fiddleheads unroll as they grow,
//   analytically branching luminous shrubs, weeping arches of glowing drooping
//   bellflowers, night-blooming lotuses unfolding layered petals beside a
//   curving bud, clusters of curved bioluminescent mushrooms, their caps round
//   with raised spots that wrap around them and glowing gills below, and
//   sweeping broad leaves with arching starburst seed plumes,
// - nothing fades out: blossoms close and seeds blow off, then a plant either
//   grows back into the ground the way it came (a fern rolls up again) or turns
//   brown, slumps over and shrivels away,
// - every 100 s a great blue swallowtail with a pearled hem crosses the garden,
//   sometimes two or three, their wings beating toward us and away, dim until a
//   shaft of moonlight falls on them,
// - every five minutes a large shadow passes far back in the mist, in turn: a
//   strider on stilt legs, then a spider let down on its thread,
// - twisting double-helical vines with curling spiral tendrils climb both side
//   margins, while airy wisteria strands grow and sway from the upper corners,
// - two layers of swaying grass with arching feathery seed plumes line the
//   bottom edge,
// - travelling gusts roll across the garden, bowing grasses, fronds, shrubs
//   and hanging clusters in turn; petals fall, glowing spores drift upward
//   far back behind the giant mushrooms, fireflies and small moths wander and
//   blink, some of them and of the petals in front of the mushrooms, some
//   behind, and dew glints briefly,
// - all of it behind text, never over it, with a dark seam around every
//   letter, so text stays as readable as without the effect.
// Text never moves and keeps its colors.

// The parts, each on its own (for measuring, as in "night-garden:FIREFLIES=false").
const bool FLORA = true; // ferns, branching shrubs, bellflowers, lotus and mushrooms
const bool VINES = true; // twisting margin vines and hanging wisteria strands
const bool GRASS = true; // swaying tall grasses, feathery seed plumes
const bool PETALS = true; // falling petals
const bool FIREFLIES = true; // rising spores, fireflies, small moths and dew glints
const bool MOTHS = true; // great blue swallowtails crossing now and then
const bool GLADE = true; // the misty glade behind it all, with the three below
const bool CREATURES = true; // large shadows passing far back, one at a time
const bool GIANTS = true; // giant mushrooms far back, softer than the plants
const bool SHAFTS = true; // moonlight falling through the canopy
const bool BOUGHS = true; // dark leafy boughs from the upper corners, in front of it all

const vec3 DUSK_TOP = vec3(0.024, 0.036, 0.088); // deep moonlit indigo at the top
const vec3 DUSK_MID = vec3(0.026, 0.070, 0.106); // blue mist in the middle
const vec3 DUSK_LOW = vec3(0.020, 0.072, 0.080); // cool mossy teal at the bottom
const float PLANTS = 0.94; // how solid stems, leaves and flowers are
const float SEAM = 2.0; // the dark seam around letters, in pixels of a 1x screen
const float SEAM_FADE = 3.6; // how far its softer outer edge reaches
const float SEAM_DARK = 0.06; // the brightest the garden gets in it
const vec2 SEAM_FROM = vec2(0.09, 0.15); // garden this bright steps back, more and more, beside letters
const float SEAM_OUTER = 0.2; // only garden this bright, the bright plants, gets the diagonals and the softer outer edge

// Master loop clock: every cycle, drift and wind wave divides LOOP
// cleanly so wrapping at 600 s never jumps and iTime never loses precision.
const float LOOP = 600.0;
const float TAU = 6.2831853;
const float PI = 3.14159265;

// Garden sizes in pixels of a 1x screen.
const float SLOT = 112.0; // bottom bed spacing
const float LARGE = 0.30; // how many of the bed's plants grow large
const vec2 LARGE_SIZE = vec2(1.15, 1.45); // how large those get, from and to, flowers and all
const float SMALLEST = 0.58; // the others, from this to 1
const float SIDE_X = 15.0; // margin vine root inset from edge
const float VINE_IN = 16.0; // the line they swing around, further in than the root
const float VINE_RISE = 90.0; // how high they are once there
const float WIND_SWAY = 11.0; // how far tall plants lean in a gust
const float GRASS_HIGH = 30.0; // tallest regular grass blade
const float GRASS_STEP = 4.2; // between blades
const float CAP_VIEW = 0.24; // how far the mushroom caps are seen from below: the height of the rim's ellipse, in cap radii

// Cohesive bioluminescent palette: moonlit teals & blues with warm/magenta accents.
const vec3 STEM_DARK = vec3(0.07, 0.19, 0.21);
const vec3 STEM_LIT = vec3(0.16, 0.43, 0.42);
const vec3 LEAF_DEEP = vec3(0.07, 0.27, 0.30);
const vec3 LEAF_TEAL = vec3(0.14, 0.53, 0.49);
const vec3 LEAF_YOUNG = vec3(0.32, 0.79, 0.69);
const vec3 BIO_CYAN = vec3(0.34, 0.94, 0.90);
const vec3 BIO_MINT = vec3(0.50, 0.98, 0.78);
const vec3 LEAF_GOLD = vec3(0.62, 0.44, 0.20); // withering leaves
const vec3 WITHERED = vec3(0.34, 0.25, 0.17); // withered mushrooms
const vec3 GOLD = vec3(1.00, 0.84, 0.44); // warm hearts, stamens, fireflies
const vec3 FIREFLY = vec3(0.78, 1.00, 0.48);
const vec3 BLOSSOM_PINK = vec3(0.96, 0.68, 0.86);
const vec3 BLOSSOM_MAG = vec3(0.90, 0.42, 0.82);
const vec3 BLOSSOM_ORCHID = vec3(0.70, 0.54, 0.98);
const vec3 BLOSSOM_PEACH = vec3(1.00, 0.66, 0.56);

// Blossom accent palette, cohesive with moonlit teals: pink, orchid, magenta, warm peach, cyan-pearl.
vec3 blossomPalette(float h) {
    if (h < 0.25) return BLOSSOM_PINK;
    if (h < 0.50) return BLOSSOM_ORCHID;
    if (h < 0.72) return BLOSSOM_MAG;
    if (h < 0.88) return BLOSSOM_PEACH;
    return vec3(0.62, 0.94, 0.98);
}

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6, 1.2); // a letter's width and line height, in em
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

float pow2(float x) { return x * x; }

// mod() for whole numbers, exact: the GPU's may give almost n for 0, and hashes
// of that differ, so things would jump as the clock wraps.
float wrap(float i, float n) { return i - n * floor((i + 0.5) / n); }

// Another number from the further digits of h, for less than another hash().
float more(float h, float k) { return fract(h * k); }

// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 texel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// How much of a color is text rather than background or a panel close to it.
float inkOf(vec3 c) {
    return smoothstep(0.06, 0.22, distance(c, iBackgroundColor));
}
vec3 overBackground(vec4 c) {
    return c.rgb + iBackgroundColor * (1.0 - c.a);
}

// Premultiplied "over": paint color c with coverage a on top of pm.
vec4 over(vec4 pm, vec3 c, float a) {
    return pm * (1.0 - a) + vec4(c * a, a);
}
vec4 overPm(vec4 pm, vec4 src) {
    return pm * (1.0 - src.a) + src;
}

// Smooth, strictly bounded radial glow: reaches exact 0 at maxR with zero slope,
// so bounding boxes and cull circles never leave visible edges.
float softGlow(float dist, float falloff, float maxR) {
    if (dist >= maxR) return 0.0;
    float w = 1.0 - smoothstep(0.28 * maxR, maxR, dist);
    return exp(-dist / falloff) * w * w;
}

// ---------- Analytic curve & botanical primitives ----------

// Fast conservative bounding box reject for quadratic Bezier (A, B, C).
bool outsideBox(vec2 p, vec2 A, vec2 B, vec2 C, float pad) {
    vec2 lo = min(A, min(B, C)) - pad;
    vec2 hi = max(A, max(B, C)) + pad;
    return p.x < lo.x || p.x > hi.x || p.y < lo.y || p.y > hi.y;
}
// The tighter reject for long slanted curves: beside the line from A to C the
// curve strays to one side only, by half of what B does.
bool besideCurve(vec2 p, vec2 A, vec2 B, vec2 C, float pad) {
    vec2 ac = C - A, b = B - A, d = p - A;
    float s = ac.x * d.y - ac.y * d.x, h = 0.5 * (ac.x * b.y - ac.y * b.x);
    return abs(s - 0.5 * h) > 0.5 * abs(h) + pad * length(ac);
}

// De Casteljau prefix of quadratic Bezier (A, B, C) from 0 to g in (0, 1].
void subBezier(vec2 A, vec2 B, vec2 C, float g, out vec2 B1, out vec2 C1) {
    B1 = mix(A, B, g);
    C1 = mix(B1, mix(B, C, g), g);
}

vec2 evalBezier(vec2 A, vec2 B, vec2 C, float t) {
    return mix(mix(A, B, t), mix(B, C, t), t);
}

vec2 tangBezier(vec2 A, vec2 B, vec2 C, float t) {
    vec2 v = mix(B - A, C - B, t);
    float l = length(v);
    return l > 1e-4 ? v / l : vec2(0.0, 1.0);
}

// Exact distance to quadratic Bezier (A, B, C), returning curve parameter t
// and closest point. Safe when control points are nearly collinear.
float sdBezier(vec2 pos, vec2 A, vec2 B, vec2 C, out float outT, out vec2 closest) {
    vec2 a = B - A;
    vec2 b = A - 2.0 * B + C;
    vec2 c = a * 2.0;
    vec2 d = A - pos;
    float bb = dot(b, b);
    if (bb < 1e-4) {
        vec2 ac = C - A;
        outT = clamp(dot(pos - A, ac) / max(dot(ac, ac), 1e-4), 0.0, 1.0);
        closest = mix(A, C, outT);
        return length(pos - closest);
    }
    float kk = 1.0 / bb;
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(d, b)) / 3.0;
    float kz = kk * dot(d, a);
    float res = 0.0;
    float p = ky - kx * kx;
    float p3 = p * p * p;
    float q = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h = q * q + 4.0 * p3;
    if (h >= 0.0) {
        h = sqrt(h);
        vec2 x = (vec2(h, -h) - q) * 0.5;
        vec2 uv = sign(x) * pow(abs(x), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        outT = t;
        closest = A + (c + b * t) * t;
        res = dot(closest - pos, closest - pos);
    } else {
        float z = sqrt(-p);
        float v = acos(clamp(q / (p * z * 2.0), -1.0, 1.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.7320508;
        vec2 t = clamp(vec2(m + m, -n - m) * z - kx, 0.0, 1.0);
        vec2 q0 = A + (c + b * t.x) * t.x;
        vec2 q1 = A + (c + b * t.y) * t.y;
        float d0 = dot(q0 - pos, q0 - pos);
        float d1 = dot(q1 - pos, q1 - pos);
        if (d0 < d1) { res = d0; outT = t.x; closest = q0; }
        else { res = d1; outT = t.y; closest = q1; }
    }
    return sqrt(res);
}

// Segment distance with parameter along in [0, 1].
float sdSeg(vec2 p, vec2 a, vec2 b, out float along) {
    vec2 pa = p - a, ba = b - a;
    along = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
    return length(pa - ba * along);
}

// Coiled Archimedean spiral attached smoothly at `tip` along `tang`, curling
// toward side `curlSide` (+1 left of tang, -1 right), starting at radius R0
// and winding inward for `turns` revolutions down to rMin.
float sdSpiral(vec2 p, vec2 tip, vec2 tang, float curlSide, float R0, float rMin, float turns, out float outU) {
    vec2 nrm = vec2(-tang.y, tang.x) * curlSide;
    vec2 ctr = tip + nrm * R0;
    vec2 d = p - ctr;
    outU = 0.0;
    float rBound = R0 + 4.0;
    if (dot(d, d) > rBound * rBound) return 1e4;
    vec2 eX = -nrm;
    vec2 eY = tang;
    vec2 loc = vec2(dot(d, eX), dot(d, eY));
    float ang = mod(atan(loc.y, loc.x), TAU);
    float phiMax = max(turns * TAU, 0.25);
    float pitch = (R0 - rMin) / phiMax;
    float best = 1e4;
    for (int k = 0; k < 3; k++) {
        float phi = clamp(ang + float(k) * TAU, 0.0, phiMax);
        float sr = R0 - pitch * phi;
        vec2 sp = vec2(cos(phi), sin(phi)) * sr;
        float dd = length(loc - sp);
        if (dd < best) {
            best = dd;
            outU = phi / phiMax;
        }
    }
    return best;
}

// Paint a tapered curved stem along Bezier (A, B, C), lit along one edge with
// subtle bioluminescent vein sheen.
void drawStemBezier(inout vec4 col, vec2 p, vec2 A, vec2 B, vec2 C, float w0, float w1,
                    float autumn, float bioPulse, float aa) {
    float pad = 0.5 * max(w0, w1) + 1.5;
    if (outsideBox(p, A, B, C, pad) || besideCurve(p, A, B, C, pad)) return;
    float t;
    vec2 cl;
    float d = sdBezier(p, A, B, C, t, cl);
    float w = mix(w0, w1, t);
    float cov = 1.0 - smoothstep(0.5 * w - aa, 0.5 * w + aa, d);
    if (cov <= 0.0) return;
    vec2 tg = tangBezier(A, B, C, t);
    float side = dot(p - cl, vec2(-tg.y, tg.x));
    vec3 sc = mix(STEM_DARK, STEM_LIT, smoothstep(-0.6 * w, 0.6 * w, side));
    sc = mix(sc, LEAF_GOLD * 0.65, autumn * 0.5);
    sc += BIO_CYAN * (0.11 * bioPulse * smoothstep(0.35, 1.0, t));
    col = over(col, sc, cov);
}

// Pointed bioluminescent leaf from origin along `dir`, length `len`, width ratio `wRatio`,
// curving gently by `curve` (in pixels at mid-leaf). Returns premultiplied color.
vec4 drawLeaf(vec2 d, vec2 dir, float len, float wRatio, float curve, float young, float autumn, float bio, float aa) {
    if (len < 1.5) return vec4(0.0);
    float along = dot(d, dir);
    if (along < -aa || along > len + aa) return vec4(0.0);
    vec2 perp = vec2(-dir.y, dir.x);
    float t = clamp(along / len, 0.0, 1.0);
    float across = dot(d, perp) - curve * 4.0 * t * (1.0 - t);
    float hw = len * wRatio * pow(max(t, 1e-4), 0.56) * (1.0 - t);
    if (abs(across) > hw + aa + 1.0) return vec4(0.0);
    float cov = 1.0 - smoothstep(hw - aa, hw + aa, abs(across));
    if (cov <= 0.0) return vec4(0.0);
    vec3 c = mix(LEAF_DEEP, LEAF_TEAL, smoothstep(0.05, 0.85, t));
    c = mix(LEAF_YOUNG, c, smoothstep(0.15, 0.9, young));
    c = mix(c, LEAF_GOLD, autumn * 0.72);
    // luminous cyan midrib and angled veins
    float midrib = 1.0 - smoothstep(0.25, 0.9 + aa, abs(across));
    float veins = 0.5 + 0.5 * sin(along * 0.85 - abs(across) * 1.5);
    c += BIO_CYAN * (midrib * 0.36 * bio + veins * 0.07 * bio * t);
    // moonlit rim
    float rim = smoothstep(hw - 1.6, hw, abs(across));
    c += vec3(0.14, 0.28, 0.32) * rim * (0.6 + 0.4 * bio);
    return vec4(c * cov, cov);
}

// Starry 5-petal night blossom with strictly bounded smooth glow.
vec4 drawStarBlossom(vec2 d, float r, float open, vec3 petal, float rot, float aa, out float glow) {
    float rr = r * mix(0.32, 1.0, open);
    vec2 q = d / vec2(mix(0.68, 1.0, open), 1.0);
    float dist = length(q);
    glow = open * open * softGlow(dist, rr * 0.75 + 2.5, rr * 2.2 + 7.0);
    if (dist > rr + 2.0) return vec4(0.0);
    float th = atan(q.y, q.x) - rot;
    float k = abs(cos(2.5 * th));
    float edge = rr * mix(1.0, 0.36 + 0.64 * pow(k, 0.65), open);
    float cov = 1.0 - smoothstep(edge - aa, edge + aa, dist);
    if (cov <= 0.0) return vec4(0.0);
    float rel = dist / max(edge, 1e-3);
    vec3 c = mix(petal * 0.62, mix(petal, vec3(1.0), 0.44), smoothstep(0.15, 0.92, rel));
    c *= 0.92 + 0.08 * cos(th * 20.0);
    vec3 bud = mix(LEAF_TEAL, petal * 0.85, smoothstep(-0.4, 0.5, q.y / max(rr, 1e-3)));
    c = mix(bud, c, smoothstep(0.0, 0.5, open));
    float heart = rr * 0.25 * open;
    c = mix(c, GOLD * 1.05, 1.0 - smoothstep(heart - aa, heart + aa, dist));
    return vec4(c, cov);
}

// ---------- Wind field (travelling gusts across the garden) ----------
// Waves of several lengths moving left to right at about 78 1x px/s, each a whole
// number of times in LOOP. It runs for every plant at every pixel, hence sines,
// not noise.
// 0 calm to 1 a full gust, at x (1x pixels).
float windAt(float x, float time) {
    float k = TAU * time / LOOP;
    float g = 0.5 + 0.30 * sin(53.0 * k - x * 0.0071) + 0.22 * sin(31.0 * k - x * 0.0042 + 1.7 + 0.9 * sin(87.0 * k - x * 0.0117));
    return 0.18 + 0.82 * smoothstep(0.42, 0.98, g);
}
// Plant sway displacement factor (-1..1.2), travelling with gusts + gentle own rock.
float plantSway(float x, float time) {
    return (windAt(x, time) - 0.30) * 1.35 + 0.30 * sin(TAU * 10.0 * time / LOOP + x * 0.015);
}

// ---------- Life cycle timing (staggered 50..100 s cycles, all divide LOOP) ----------
// One draw of chance for the slot and one for the plant (`luck`), no more, as
// this runs for three slots at every pixel.
float slotCycle(float id, float time, out vec2 seed, out float gen, out float luck) {
    float h = hash(vec2(id, 0.37));
    float cycle = h < 0.25 ? 50.0 : (h < 0.55 ? 60.0 : (h < 0.82 ? 75.0 : 100.0));
    float gens = floor(LOOP / cycle + 0.5); // exact integer: 12, 10, 8 or 6
    float t = time + more(h, 61.7) * cycle;
    gen = wrap(floor(t / cycle), gens);
    seed = vec2(id * 7.13, gen * 5.31 + 1.7);
    luck = hash(seed + 3.9);
    return fract(t / cycle);
}

// Growth curve from phase in [0, 1]: sprouts promptly, extends steadily over ~44% of life.
float growCurve(float phase) {
    float g = clamp((phase - 0.01) / 0.44, 0.0, 1.0);
    g = 1.0 - g;
    return 1.0 - g * mix(1.0, g, 0.8);
}

// Where a plant is in its life: x how far it has grown, y how withered its
// color is, z how much its blossoms still hold, w how far it has slumped.
// Nothing fades at the end: the blossoms close, then about half the plants
// grow back into the ground the way they came, the others turn brown, slump
// and shrivel away.
vec4 lifeAt(float phase, float luck) {
    float withers = more(luck, 23.3) < 0.5 ? 1.0 : 0.0;
    float back = smoothstep(mix(0.82, 0.88, withers), 0.995, phase);
    return vec4(growCurve(phase) * (1.0 - back), withers * smoothstep(0.78, 0.90, phase),
                1.0 - smoothstep(0.78, 0.90, phase), withers * smoothstep(0.82, 0.97, phase));
}

// ---------- Six distinct garden species ----------

// Helper: one arching fern frond with unrolling spiral fiddlehead and unfurling pinnae.
vec4 fernFrond(vec2 q, float fullH, float dirSign, float grow, float h2, float h3,
               float autumn, float bio, float sway, float aa, inout vec3 light) {
    if (grow < 0.03) return vec4(0.0);
    float archX = dirSign * fullH * mix(0.48, 0.85, h2) + sway * WIND_SWAY * 0.9;
    vec2 A = vec2(0.0, 0.0);
    vec2 B = vec2(archX * 0.26 + sway * 4.0, fullH * mix(0.72, 0.88, h3));
    vec2 C = vec2(archX, fullH * mix(0.74, 0.94, h2) - abs(sway) * 4.0);

    float g = clamp(grow, 0.05, 1.0);
    vec2 Bg, Cg;
    subBezier(A, B, C, g, Bg, Cg);
    float maxPinna = fullH * 0.22;
    float curl = 1.0 - smoothstep(0.45, 0.98, g);
    float R0 = mix(3.2, 11.5, curl) * (0.85 + 0.15 * h2) * smoothstep(0.0, 0.22, g);
    float glowMaxR = R0 * 2.8 + 12.0;
    if (outsideBox(q, A, Bg, Cg, max(maxPinna + 8.0, glowMaxR)) || besideCurve(q, A, Bg, Cg, max(maxPinna + 8.0, glowMaxR + R0))) return vec4(0.0);

    vec4 col = vec4(0.0);
    float t;
    vec2 cl;
    float dRachis = sdBezier(q, A, Bg, Cg, t, cl);
    float uFull = t * g;

    // Curved rachis stem
    float rw = mix(2.7, 0.85, uFull);
    float rCov = 1.0 - smoothstep(0.5 * rw - aa, 0.5 * rw + aa, dRachis);
    if (rCov > 0.0) {
        vec3 rc = mix(STEM_DARK, STEM_LIT, 0.55) + BIO_CYAN * (0.14 * bio * uFull);
        rc = mix(rc, LEAF_GOLD * 0.7, autumn * 0.6);
        col = over(col, rc, rCov);
    }

    // Paired serrated pinnae fanning out along the unrolled rachis (skip when far from rachis)
    if (dRachis < maxPinna + 5.0) {
        float numPairs = floor(mix(10.0, 15.0, h3));
        float k0 = floor(uFull * numPairs);
        for (int i = -1; i <= 1; i++) {
            float k = k0 + float(i);
            float uk = (k + 0.5) / numPairs;
            if (k < 1.0 || uk > g - 0.03) continue;
            float unfold = smoothstep(0.0, 0.15, g - uk);
            vec2 pt = evalBezier(A, B, C, uk);
            vec2 tg = tangBezier(A, B, C, uk);
            vec2 nm = vec2(-tg.y, tg.x);
            float profile = smoothstep(0.04, 0.22, uk) * (1.0 - 0.72 * pow(uk, 1.15));
            float pLen = maxPinna * profile * unfold;
            if (pLen < 2.0) continue;

            for (int s = 0; s < 2; s++) {
                float side = s == 0 ? 1.0 : -1.0;
                float splay = mix(0.32, 0.90, unfold);
                vec2 pDir = normalize(tg * cos(splay) + nm * side * sin(splay));
                vec2 dq = q - pt;
                float along = dot(dq, pDir);
                if (along < -aa || along > pLen + aa) continue;
                float ptFrac = clamp(along / pLen, 0.0, 1.0);
                float across = dot(dq, vec2(-pDir.y, pDir.x)) - side * 2.0 * ptFrac * ptFrac;
                float notch = 1.0 + 0.17 * sin(ptFrac * 18.0);
                float hw = pLen * 0.27 * pow(max(ptFrac, 1e-4), 0.45) * (1.0 - ptFrac) * notch;
                float cov = 1.0 - smoothstep(hw - aa, hw + aa, abs(across));
                if (cov <= 0.0) continue;
                vec3 pc = mix(LEAF_DEEP, LEAF_TEAL, 0.35 + 0.65 * ptFrac);
                pc = mix(LEAF_YOUNG, pc, unfold);
                pc = mix(pc, LEAF_GOLD, autumn * 0.7);
                pc += BIO_MINT * (0.28 * bio * (1.0 - smoothstep(0.2, 1.2, abs(across))) * (0.4 + 0.6 * uk));
                col = over(col, pc, cov);
            }
        }
    }

    // Coiled spiral fiddlehead at tip, visibly unrolling as grow progresses
    float turns = mix(0.32, 1.95, curl);
    vec2 tipPos = Cg;
    vec2 tipTan = tangBezier(A, Bg, Cg, 1.0);
    float spiralU;
    float dSp = sdSpiral(q, tipPos, tipTan, -dirSign, R0, 1.0, turns, spiralU);
    float sw = mix(1.9, 0.9, spiralU) * mix(0.75, 1.15, curl);
    float spCov = 1.0 - smoothstep(0.5 * sw - aa, 0.5 * sw + aa, dSp);
    if (spCov > 0.0) {
        vec3 fc = mix(LEAF_YOUNG, BIO_MINT, 0.35 + 0.55 * spiralU);
        fc = mix(fc, LEAF_GOLD, autumn * 0.5);
        col = over(col, fc, spCov);
    }
    vec2 spCtr = tipPos + vec2(-tipTan.y, tipTan.x) * (-dirSign * R0);
    float fDist = length(q - spCtr);
    light += BIO_CYAN * (0.28 * (0.32 + 0.68 * curl) * bio * softGlow(fDist, R0 * 0.95 + 3.0, glowMaxR) * (1.0 - autumn));
    return col;
}

// Species 0: Paired Fern Clump — tall arching main frond + younger companion fiddlehead.
vec4 speciesFern(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float dirSign = h1 < 0.5 ? -1.0 : 1.0;
    float grow = life.x;
    if (grow < 0.02) return vec4(0.0);
    float autumn = life.y;
    float bio = 0.72 + 0.28 * sin(TAU * 15.0 * time / LOOP + h2 * TAU);

    vec4 col = fernFrond(q, fullH, dirSign, grow, h2, h3, autumn, bio, sway, aa, light);
    // Companion younger frond arching the opposite way, keeping a curling fiddlehead visible longer
    float grow2 = clamp((phase - 0.16) / 0.56, 0.0, 1.0);
    grow2 = min(grow2, grow); // and goes with the first
    if (grow2 > 0.03) {
        vec4 f2 = fernFrond(q - vec2(-dirSign * 4.0, 0.0), fullH * 0.68, -dirSign, grow2,
                            fract(h2 * 3.7), fract(h3 * 5.1), autumn, bio, sway * 0.85, aa, light);
        col = overPm(col, f2);
    }
    return col;
}

// Species 1: Gnarled Branching Bioluminescent Shrub (3 asymmetric curving boughs,
// 6 curved twigs, lush leaf sprays and starry night blossoms).
vec4 speciesShrub(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float grow = life.x;
    if (grow < 0.02) return vec4(0.0);
    float autumn = life.y;
    float wilt = life.z;
    float open = smoothstep(0.32, 0.58, phase);
    float bio = 0.72 + 0.28 * sin(TAU * 12.0 * time / LOOP + h1 * TAU);
    vec3 petal = blossomPalette(hash(seed + 5.7));

    // Conservative AABB generously encloses all branches AND their blossom softGlow radii
    float spread = fullH * 0.72;
    if (q.y < -4.0 || q.y > fullH * 1.38 || abs(q.x - sway * 6.0) > spread + 42.0) return vec4(0.0);

    vec4 col = vec4(0.0);
    float lean = (h1 - 0.5) * fullH * 0.42 + sway * WIND_SWAY * 0.65;
    // Level 0: curved gnarled trunk (strong S-lean)
    vec2 T0 = vec2(0.0, 0.0);
    vec2 T1 = vec2(-lean * 0.35 + (h2 - 0.5) * 26.0, fullH * 0.26);
    vec2 T2 = vec2(lean, fullH * 0.50);
    float g0 = clamp(grow / 0.34, 0.0, 1.0);
    vec2 T1g, T2g;
    subBezier(T0, T1, T2, g0, T1g, T2g);
    drawStemBezier(col, q, T0, T1g, T2g, 4.8, 2.5, autumn, bio, aa);

    // Level 1: 3 asymmetric curving primary boughs (left low, right mid, crown arching)
    for (int b = 0; b < 3; b++) {
        float fb = float(b);
        float side = b == 0 ? -1.0 : (b == 1 ? 1.0 : (h3 < 0.5 ? -0.35 : 0.35));
        float forkU = b == 0 ? mix(0.42, 0.58, h2) : (b == 1 ? mix(0.68, 0.84, h3) : 0.98);
        float g1 = clamp((grow - forkU * 0.28) / 0.34, 0.0, 1.0);
        if (g1 < 0.02) continue;

        vec2 B0 = evalBezier(T0, T1, T2, forkU);
        // Quick per-bough cull before drawing bough, leaves and sub-twigs
        // (its twigs reach outward and up, little inward, never down)
        vec2 bq = (q - B0) / fullH;
        float out_ = b == 2 ? abs(bq.x) : bq.x * side, pad = 34.0 / fullH;
        if (out_ > 0.84 + pad || bq.y < -0.10 - pad || bq.y > 0.70 + pad || (b < 2 && out_ < -0.24 - pad)) continue;
        float bh1 = hash(seed + 7.1 + fb * 3.1);
        float bh2 = hash(seed + 8.9 + fb * 2.7);
        float bReach = fullH * (b == 2 ? mix(0.18, 0.30, bh1) : mix(0.32, 0.48, bh1));
        float bRise = fullH * (b == 2 ? mix(0.30, 0.42, bh2) : mix(0.22, 0.36, bh2));
        // Strong organic arch (control point lifted above chord for natural bough curve)
        vec2 B1 = B0 + vec2(side * bReach * 0.35 + sway * 5.0, bRise * 0.92);
        vec2 B2 = B0 + vec2(side * bReach + sway * WIND_SWAY * 0.85, bRise);

        // and its own: from where it forks off to its twigs' ends
        vec2 nb = q - B0;
        float ahead = (b == 2 ? abs(nb.x) : nb.x * side);
        if (ahead > bReach + 0.25 * fullH + 50.0 || nb.y > bRise + 0.25 * fullH + 34.0 || nb.y < -36.0
            || (b < 2 && ahead < -0.14 * fullH - 36.0)) continue;
        vec2 B1g, B2g;
        subBezier(B0, B1, B2, g1, B1g, B2g);
        drawStemBezier(col, q, B0, B1g, B2g, 2.4, 1.2, autumn, bio, aa);

        // Leaf cluster along the primary bough
        if (g1 > 0.32) {
            vec2 lp = evalBezier(B0, B1g, B2g, 0.48);
            vec2 lt = tangBezier(B0, B1g, B2g, 0.48);
            vec2 dL = q - lp;
            float lLen = fullH * 0.14 * smoothstep(0.32, 0.9, g1);
            if (dot(dL, dL) < (lLen + 5.0) * (lLen + 5.0)) {
                vec2 nm = vec2(-lt.y, lt.x);
                col = overPm(col, drawLeaf(dL, normalize(lt * 0.5 + nm * 0.86), lLen, 0.72, 2.4, g1, autumn, bio, aa));
                col = overPm(col, drawLeaf(dL, normalize(lt * 0.5 - nm * 0.86), lLen * 0.85, 0.70, -2.2, g1, autumn, bio, aa));
            }
        }

        // Level 2: 2 curved twigs per bough (6 tips total)
        for (int tw = 0; tw < 2; tw++) {
            float ftw = float(tw);
            float tFork = tw == 0 ? 0.52 : 0.97;
            float g2 = clamp((grow - (forkU * 0.28 + tFork * 0.28)) / 0.32, 0.0, 1.0);
            if (g2 < 0.02) continue;
            float tSide = tw == 0 ? (side >= 0.0 ? -0.85 : 0.85) : (side >= 0.0 ? 1.0 : -1.0);
            vec2 W0 = evalBezier(B0, B1, B2, tFork);
            vec2 near = q - W0;
            float reach = fullH * 0.34 + 32.0;
            if (dot(near, near) > reach * reach || near.y < -38.0 || near.x * tSide < -52.0) continue;
            float th1 = hash(seed + 11.3 + fb * 5.0 + ftw * 1.9);
            float wSpan = fullH * mix(0.14, 0.24, th1);
            float wUp = fullH * mix(0.12, 0.24, fract(th1 * 7.3));
            // (a blossom's glow or a leaf around its end, at most 33 beyond)
            vec2 half_ = 0.5 * vec2(tSide * wSpan + sway * WIND_SWAY * 0.95, wUp);
            vec2 off = abs(near - half_) - abs(half_);
            if (max(off.x, off.y) > 34.0) continue;
            vec2 W1 = W0 + vec2(tSide * wSpan * 0.45 + sway * 4.0, wUp * 0.98);
            vec2 W2 = W0 + vec2(tSide * wSpan + sway * WIND_SWAY * 0.95, wUp * 0.85);
            vec2 W1g, W2g;
            subBezier(W0, W1, W2, g2, W1g, W2g);
            drawStemBezier(col, q, W0, W1g, W2g, 1.3, 0.65, autumn, bio, aa);

            // Lush paired leaves cradling each blossom
            if (g2 > 0.35) {
                vec2 midPt = evalBezier(W0, W1g, W2g, 0.65);
                vec2 midTg = tangBezier(W0, W1g, W2g, 0.65);
                float lLen = fullH * 0.13 * smoothstep(0.35, 0.95, g2);
                vec2 dL = q - midPt;
                if (dot(dL, dL) < (lLen + 5.0) * (lLen + 5.0)) {
                    vec2 nm = vec2(-midTg.y, midTg.x);
                    col = overPm(col, drawLeaf(dL, normalize(midTg * 0.48 + nm * 0.88), lLen, 0.74, 2.0, g2, autumn, bio, aa));
                    col = overPm(col, drawLeaf(dL, normalize(midTg * 0.48 - nm * 0.88), lLen * 0.9, 0.74, -2.0, g2, autumn, bio, aa));
                }
            }
            if (g2 > 0.50) {
                // Mix of full starry blossoms and smaller glowing buds
                float bScale = (tw == 0 && b == 2) ? 0.68 : mix(0.75, 1.15, th1);
                float bSize = 9.5 * bScale * smoothstep(0.50, 1.0, g2) * mix(0.3, 1.0, wilt);
                float glow;
                vec4 bl = drawStarBlossom(q - W2g, bSize, open * mix(0.55, 1.0, wilt),
                                          petal, th1 * TAU + sway * 0.12, aa, glow);
                col = over(col, bl.rgb, bl.a);
                light += petal * glow * 0.32 * bio * wilt;
            }
        }
    }
    return col;
}

// Species 2: Drooping Bellflower Arch — tall weeping curve draped with 5 glowing
// fairy-lantern bells hanging on fine pedicels and swinging gently in the wind.
vec4 speciesBellflower(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float dirSign = h1 < 0.5 ? -1.0 : 1.0;
    float grow = life.x;
    if (grow < 0.02) return vec4(0.0);
    float autumn = life.y;
    float wilt = life.z;
    float open = smoothstep(0.24, 0.54, phase);
    float bio = 0.74 + 0.26 * sin(TAU * 14.0 * time / LOOP + h2 * TAU);

    // Translucent fairy-lantern bell colors: glowing orchid-violet, rose-pink, or moonlit sky-cyan
    vec3 bellCol = h3 < 0.38 ? BLOSSOM_ORCHID : (h3 < 0.72 ? BLOSSOM_PINK : vec3(0.46, 0.86, 1.0));

    // Dramatic tall weeping arch: rises high then bends gracefully downward
    float spanX = dirSign * fullH * mix(0.62, 0.88, h2) + sway * WIND_SWAY * 0.85;
    vec2 A = vec2(0.0, 0.0);
    vec2 B = vec2(spanX * 0.22 + sway * 3.0, fullH * 1.24);
    vec2 C = vec2(spanX, fullH * mix(0.46, 0.64, h1) - abs(sway) * 3.0);

    vec2 Bg, Cg;
    subBezier(A, B, C, clamp(grow, 0.04, 1.0), Bg, Cg);
    // Generous padding so hanging bells & their softGlow never clip
    if (outsideBox(q, A, Bg, Cg, 48.0) || besideCurve(q, A, Bg, Cg, 70.0)) return vec4(0.0);

    vec4 col = vec4(0.0);
    // Asymmetric sweeping basal leaves framing the root
    float basalGrow = smoothstep(0.04, 0.35, grow);
    if (q.y < fullH * 0.42 && abs(q.x) < 48.0 && basalGrow > 0.02) {
        float lLen = fullH * 0.30 * basalGrow;
        col = overPm(col, drawLeaf(q, normalize(vec2(-dirSign * 0.72, 0.70)), lLen, 0.62, -dirSign * 5.0, basalGrow, autumn, bio, aa));
        col = overPm(col, drawLeaf(q, normalize(vec2(dirSign * 0.45, 0.89)), lLen * 0.80, 0.56, dirSign * 4.0, basalGrow, autumn, bio, aa));
    }

    // Main weeping arch stem
    drawStemBezier(col, q, A, Bg, Cg, 2.9, 0.9, autumn, bio, aa);

    // 5 glowing hanging lantern bells spaced gracefully along the weeping arch
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float uk = 0.30 + fi * 0.165;
        if (grow < uk + 0.02) continue;
        float bGrow = smoothstep(0.0, 0.16, grow - uk);
        float bOpen = smoothstep(0.0, 0.22, open - fi * 0.03) * bGrow * wilt;
        vec2 anchor = evalBezier(A, B, C, uk);
        float swing = sway * 0.17 + 0.09 * sin(TAU * (18.0 + fi * 3.0) * time / LOOP + h1 * TAU);
        float pedLen = mix(11.0, 6.5, fi / 4.0) * bGrow;
        vec2 hangDir = normalize(vec2(swing + dirSign * 0.10, -1.0));
        vec2 bellTop = anchor + hangDir * pedLen;

        float bellH = mix(17.5, 11.0, fi / 4.0) * mix(0.45, 1.0, bGrow) * smoothstep(0.0, 0.10, grow - uk - 0.02) * mix(0.6, 1.0, wilt);
        float bellW = bellH * mix(0.42, 0.72, bOpen);
        float glowMaxR = bellH * 1.85 + 10.0;
        vec2 bd = q - bellTop;
        if (dot(bd, bd) > (glowMaxR + bellH) * (glowMaxR + bellH)) continue;

        // Curved pedicel
        float pAlong;
        float pd = sdSeg(q, anchor, bellTop, pAlong);
        float pCov = 1.0 - smoothstep(0.5 - aa, 0.5 + aa, pd);
        if (pCov > 0.0) col = over(col, STEM_LIT, pCov);

        // Bell local coords: along hangDir (downward) and across
        float along = dot(bd, hangDir);
        float across = dot(bd, vec2(-hangDir.y, hangDir.x));
        float v = along / max(bellH, 1.0);

        // Glowing golden stamen pearl dangling below the bell mouth
        if (bOpen > 0.15) {
            vec2 stamenPos = bellTop + hangDir * (bellH * 1.06);
            float sd = length(q - stamenPos);
            float sCov = 1.0 - smoothstep(1.45 - aa, 1.45 + aa, sd);
            if (sCov > 0.0) col = over(col, GOLD * 1.1, sCov * bOpen);
        }

        if (v >= -0.05 && v <= 1.16) {
            float flare = 0.24 + 0.56 * smoothstep(0.0, 0.78, v) + 0.28 * pow(max(v, 0.0), 2.6);
            float hw = bellW * flare;
            float scallop = 1.0 + 0.11 * bOpen * cos(across / max(bellW, 1.0) * 7.5);
            float dSide = abs(across) - hw;
            float dRim = along - bellH * scallop;
            float dTop = -along;
            float dBell = max(max(dSide, dRim), dTop);
            float bCov = 1.0 - smoothstep(-aa, aa, dBell);
            if (bCov > 0.0) {
                float innerGlow = exp(-abs(across) / max(hw * 0.56, 1.0)) * smoothstep(0.14, 0.88, v);
                vec3 bc = mix(bellCol * 0.48, mix(bellCol, vec3(1.0), 0.22), smoothstep(0.12, 0.95, v));
                bc = mix(bc, mix(GOLD, vec3(1.0), 0.20), innerGlow * 0.52 * bOpen);
                bc = mix(LEAF_TEAL, bc, smoothstep(0.08, 0.24, v));
                float rimHi = smoothstep(0.76, 1.0, v) * (1.0 - smoothstep(0.0, 2.0, abs(dRim)));
                bc += mix(bellCol, BIO_CYAN, 0.25) * rimHi * 0.28;
                col = over(col, bc, bCov * 0.94);
            }
        }
        float gDist = length(q - (bellTop + hangDir * bellH * 0.74));
        light += mix(bellCol, GOLD, 0.24) * (0.22 * bOpen * bio * softGlow(gDist, bellH * 0.75 + 2.5, glowMaxR));
    }
    return col;
}

// Species 3: Night-Blooming Lotus — 3 asymmetric cupped basal leaves cradling a
// sinuous S-curved main lotus (unfolding layered 3/4 petals) and a curving companion bud.
vec4 speciesLotus(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float grow = life.x;
    if (grow < 0.02) return vec4(0.0);
    float autumn = life.y;
    float wilt = life.z;
    float open = smoothstep(0.28, 0.56, phase) * wilt;
    float bio = 0.74 + 0.26 * sin(TAU * 11.0 * time / LOOP + h1 * TAU);
    float dirSign = h3 < 0.5 ? -1.0 : 1.0;

    vec3 lotusCol = h2 < 0.35 ? BLOSSOM_PINK : (h2 < 0.68 ? BLOSSOM_MAG : (h2 < 0.88 ? BLOSSOM_PEACH : vec3(0.65, 0.95, 1.0)));

    float stalkH = fullH * mix(0.72, 0.98, h1);
    float rMax = mix(17.5, 23.5, h1) * smoothstep(0.14, 0.72, grow);
    float glowMaxR = rMax * 2.5 + 14.0;
    float sweep = dirSign * mix(22.0, 38.0, h3) + sway * WIND_SWAY * 0.75;
    // Generous AABB encloses stalk, companion bud AND full lotus softGlow
    if (q.y < -4.0 || q.y > stalkH + glowMaxR + 12.0 || abs(q.x - sweep * 0.4) > abs(sweep) + glowMaxR + 30.0) return vec4(0.0);

    vec4 col = vec4(0.0);
    // 3 asymmetric broad cupped basal lily leaves
    float lGrow = smoothstep(0.02, 0.38, grow);
    if (q.y < 58.0 && lGrow > 0.02) {
        float lLen = mix(35.0, 48.0, h2) * lGrow;
        col = overPm(col, drawLeaf(q - vec2(-4.0, 0.0), normalize(vec2(-0.84, 0.54)), lLen * 1.05, 0.84, 6.5, lGrow, autumn, bio, aa));
        col = overPm(col, drawLeaf(q - vec2(4.0, 0.0), normalize(vec2(0.74, 0.67)), lLen * 0.86, 0.84, -5.0, lGrow, autumn, bio, aa));
        col = overPm(col, drawLeaf(q - vec2(dirSign * 2.0, 0.0), normalize(vec2(-dirSign * 0.25, 0.97)), lLen * 0.68, 0.76, dirSign * 4.0, lGrow, autumn, bio, aa));
    }

    // Companion curving bud stalk leaning the opposite way
    float budGrow = clamp((grow - 0.14) / 0.72, 0.0, 1.0);
    if (budGrow > 0.04) {
        float budH = stalkH * 0.64;
        float budX = -dirSign * mix(22.0, 34.0, h2) + sway * WIND_SWAY * 0.55;
        vec2 BA = vec2(0.0, 0.0);
        vec2 BB = vec2(budX * 0.25, budH * 0.68);
        vec2 BC = vec2(budX, budH);
        vec2 BBg, BCg;
        subBezier(BA, BB, BC, budGrow, BBg, BCg);
        drawStemBezier(col, q, BA, BBg, BCg, 2.0, 1.1, autumn, bio, aa);
        vec2 bt = tangBezier(BA, BBg, BCg, 1.0);
        vec2 bp = q - BCg;
        float bR = 8.5 * smoothstep(0.25, 0.9, budGrow) * mix(0.5, 1.0, wilt);
        if (dot(bp, bp) < (bR + 4.0) * (bR + 4.0) && bR > 1.5) {
            float along = dot(bp, bt);
            float across = dot(bp, vec2(-bt.y, bt.x));
            float t = clamp(along / max(bR * 1.35, 1.0), 0.0, 1.0);
            float hw = bR * 0.55 * sin(pow(t, 0.68) * PI);
            float cov = 1.0 - smoothstep(hw - aa, hw + aa, abs(across));
            if (cov > 0.0 && along >= -aa && along <= bR * 1.35 + aa) {
                vec3 bc = mix(LEAF_TEAL, mix(lotusCol, vec3(1.0), 0.25), smoothstep(0.12, 0.85, t));
                col = over(col, bc, cov);
            }
        }
    }

    // Bold gracefully curved main lotus stalk
    vec2 A = vec2(0.0, 0.0);
    vec2 B = vec2(-sweep * 0.32 + sway * 3.0, stalkH * 0.54);
    vec2 C = vec2(sweep, stalkH);
    vec2 Bg, Cg;
    subBezier(A, B, C, clamp(grow, 0.04, 1.0), Bg, Cg);
    drawStemBezier(col, q, A, Bg, Cg, 2.9, 1.5, autumn, bio, aa);

    // 3/4 side-profile unfolding multi-layered lotus at tip Cg
    vec2 tip = Cg;
    vec2 bd = q - tip;
    if (dot(bd, bd) < (glowMaxR + rMax) * (glowMaxR + rMax) && rMax > 2.0) {
        float tilt = clamp(sweep * 0.008 + sway * 0.06, -0.35, 0.35);
        float cs = cos(tilt), sn = sin(tilt);
        vec2 lp = vec2(bd.x * cs + bd.y * sn, -bd.x * sn + bd.y * cs);

        // Incandescent golden-cream lotus heart visible inside the open cup
        if (open > 0.14) {
            float hd = length((lp - vec2(0.0, rMax * 0.34)) / vec2(1.15, 0.72));
            float hr = rMax * 0.33 * open;
            float hCov = 1.0 - smoothstep(hr - aa, hr + aa, hd);
            if (hCov > 0.0) {
                vec3 hc = mix(vec3(1.0, 0.98, 0.86), GOLD, smoothstep(0.0, hr, hd));
                col = over(col, hc, hCov);
            }
        }

        // Layered unfolding petals (back row + front cradling row)
        for (int layer = 0; layer < 2; layer++) {
            float pLen = rMax * (layer == 0 ? 1.04 : 0.88);
            float pWid = pLen * (layer == 0 ? 0.58 : 0.52);
            for (int k = -1; k <= 1; k++) {
                float fk = float(k);
                float maxAng = (layer == 0 ? 0.94 : 0.58) * fk;
                float ang = maxAng * mix(0.14, 1.0, open);
                vec2 pDir = vec2(sin(ang), cos(ang));
                vec2 pPerp = vec2(pDir.y, -pDir.x);
                float along = dot(lp, pDir);
                if (along < -aa || along > pLen + aa) continue;
                float t = clamp(along / pLen, 0.0, 1.0);
                float across = dot(lp, pPerp) - fk * open * 3.5 * t * t;
                float hw = pWid * sin(pow(t, 0.72) * PI) * (1.0 - 0.15 * t);
                float cov = 1.0 - smoothstep(hw - aa, hw + aa, abs(across));
                if (cov <= 0.0) continue;
                vec3 pc = mix(lotusCol * 0.42, lotusCol, smoothstep(0.05, 0.65, t));
                pc = mix(pc, vec3(1.0, 0.96, 0.98), smoothstep(0.68, 1.0, t) * (0.45 + 0.35 * open));
                if (layer == 0) pc *= 0.82;
                pc += GOLD * (0.36 * open * (1.0 - smoothstep(0.0, 0.55, t)));
                pc *= 0.93 + 0.07 * cos(across * 1.4);
                vec3 budTint = mix(LEAF_TEAL, lotusCol * 0.85, smoothstep(0.15, 0.75, t));
                pc = mix(budTint, pc, smoothstep(0.0, 0.45, open));
                col = over(col, pc, cov);
            }
        }
        float gDist = length(lp - vec2(0.0, rMax * 0.45));
        light += mix(lotusCol, GOLD, 0.26) * (0.44 * open * bio * softGlow(gDist, rMax * 0.95 + 3.0, glowMaxR));
    }
    return col;
}

// Species 4: Bioluminescent Mushroom Cluster — 3 curved leaning stalks with glowing
// spotted parasol caps and illuminated ribbed underside gills (seamless glow, zero clip).
vec4 speciesMushrooms(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7);
    float grow = life.x;
    if (grow < 0.02) return vec4(0.0);
    float autumn = life.y, wilt = life.z;
    float bio = 0.70 + 0.30 * sin(TAU * 10.0 * time / LOOP + h1 * TAU);

    vec3 capCol = h1 < 0.46 ? BIO_CYAN : (h1 < 0.76 ? vec3(0.56, 0.64, 1.0) : BLOSSOM_PEACH);
    vec3 gillCol = h1 < 0.46 ? BIO_MINT : (h1 < 0.76 ? BLOSSOM_PINK : GOLD);

    float maxH = min(fullH * 0.64, 88.0);
    // Generous AABB encloses tallest cap AND its full bounded softGlow radius
    if (q.y < -4.0 || q.y > maxH * 1.15 + 64.0 || abs(q.x) > 90.0) return vec4(0.0);

    vec4 col = vec4(0.0);
    for (int m = 0; m < 3; m++) {
        float fm = float(m);
        float delay = m == 1 ? 0.0 : (m == 0 ? 0.14 : 0.25);
        float mg = clamp((grow - delay) / 0.55, 0.0, 1.0);
        if (mg < 0.03) continue;
        float mh = hash(seed + 6.3 + fm * 2.1);
        float mHeight = maxH * (m == 1 ? 1.0 : (m == 0 ? 0.68 : 0.48)) * mix(0.84, 1.12, mh);
        float baseX = m == 1 ? 0.0 : (m == 0 ? -mix(14.0, 22.0, mh) : mix(13.0, 20.0, mh));
        float leanDir = m == 0 ? -1.0 : (m == 2 ? 1.0 : (h2 < 0.5 ? -1.0 : 1.0));
        float lean = leanDir * mix(10.0, 19.0, mh) + sway * WIND_SWAY * 0.25 * (mHeight / 70.0);

        // Crooked organic Bezier stalk (bows gently the opposite way mid-stalk)
        vec2 S0 = vec2(baseX, 0.0);
        vec2 S1 = vec2(baseX - lean * 0.22, mHeight * 0.52);
        vec2 S2 = vec2(baseX + lean, mHeight);
        vec2 S1g, S2g;
        subBezier(S0, S1, S2, mg, S1g, S2g);

        float capExpand = smoothstep(0.18, 0.92, mg);
        float capR = mHeight * mix(0.24, 0.46, capExpand) * mix(0.85, 1.12, fract(mh * 5.7)) * smoothstep(0.0, 0.3, mg) * (1.0 - 0.3 * life.w);
        float capH = capR * mix(1.05, 0.68, capExpand);
        float glowMaxR = min(capR * 1.85 + 12.0, 56.0);
        if (q.y > S2g.y + glowMaxR + capH || abs(q.x - S2g.x) > glowMaxR + capR) continue;

        // Cap, seen a little from below: the upper half of an ellipsoid, so its
        // rim is an ellipse, the gills inside it, the dome rising over its near edge
        vec2 cd = q - S2g;
        float tilt = clamp(lean * 0.018, -0.38, 0.38);
        float cs = cos(tilt), sn = sin(tilt);
        vec2 cp = vec2(cd.x * cs + cd.y * sn, -cd.x * sn + cd.y * cs) / max(capR, 1.0);
        float pa = aa / max(capR, 1.0); // a soft edge, in cap radii
        float ch = capH / max(capR, 1.0), L = length(vec2(ch, CAP_VIEW));
        bool cap = capR > 1.0 && abs(cp.x) < 1.0 + pa && cp.y > -CAP_VIEW - pa && cp.y < L + pa;

        float gills = length(vec2(cp.x, cp.y / CAP_VIEW));
        if (cap && gills < 1.0 + 4.0 * pa) {
            float gCov = 1.0 - smoothstep(1.0 - 2.5 * pa, 1.0 + 2.5 * pa, gills);
            // gills run from the stalk out to the rim, in perspective
            float ribs = 0.80 + 0.20 * cos(atan(cp.y / CAP_VIEW, cp.x) * 24.0);
            vec3 gc = mix(mix(gillCol, vec3(1.0, 0.98, 0.92), 0.35), gillCol * 0.5, smoothstep(0.1, 1.0, gills)) * mix(1.0, ribs, smoothstep(0.15, 0.5, gills));
            col = over(col, gc * mix(1.0, 0.45, autumn), gCov);
        }

        // Pale translucent stalk, round, in front of the gills
        if (!outsideBox(q, S0, S1g, S2g, 4.0) && !besideCurve(q, S0, S1g, S2g, 4.0)) {
            float st;
            vec2 cl;
            float sd = sdBezier(q, S0, S1g, S2g, st, cl);
            float sw = mix(5.2, 2.7, st) * (m == 1 ? 1.0 : 0.80) * smoothstep(0.0, 0.2, mg);
            float sCov = 1.0 - smoothstep(0.5 * sw - aa, 0.5 * sw + aa, sd);
            if (sCov > 0.0) {
                float round_ = (q.x - cl.x) / max(0.5 * sw, 0.5);
                vec3 sc = mix(vec3(0.14, 0.29, 0.33), vec3(0.40, 0.66, 0.70), st) * (0.82 + 0.34 * round_);
                sc += gillCol * (0.30 * smoothstep(0.55, 1.0, st) * capExpand * bio);
                col = over(col, mix(sc, WITHERED * 0.7, 0.7 * autumn), sCov);
            }
        }

        // The dome: from the pixel to the point on the ellipsoid, so light and
        // spots wrap around it
        if (cap) {
            float u = cp.y / L;
            float r2 = cp.x * cp.x + u * u;
            float w = sqrt(max(0.0, 1.0 - r2));
            vec3 n = vec3(cp.x, (u * ch - w * CAP_VIEW) / L, (u * CAP_VIEW + w * ch) / L); // up is y, toward us z
            float edge = CAP_VIEW * sqrt(max(0.0, 1.0 - cp.x * cp.x)); // the rim's near half
            float cCov = (1.0 - smoothstep(1.0 - 1.5 * pa, 1.0 + 1.5 * pa, sqrt(r2))) * smoothstep(-pa, pa, cp.y - edge);
            if (cCov > 0.0) {
                // light from above, on the right, and from within near the rim
                float sun = max(0.0, dot(n, vec3(0.46, 0.76, 0.46)));
                float low = 1.0 - smoothstep(0.0, 0.42, n.y);
                vec3 dc = capCol * (0.20 + 0.66 * sun + 0.34 * low * capExpand * bio);
                dc += mix(capCol, vec3(1.0), 0.5) * 0.34 * pow(sun, 14.0); // a sheen
                dc += capCol * 0.30 * pow(1.0 - n.z, 3.0) * (0.4 + 0.6 * smoothstep(-0.4, 0.8, n.x)); // rim light
                // Spots: raised warts in rings around the top, round on the cap,
                // so they narrow toward its edges
                float lat = asin(clamp(n.y, 0.0, 1.0));
                const float RING = 0.36;
                float ring = floor(lat / RING + 0.15);
                float cLat = (ring + 0.35) * RING;
                float around = max(1.0, floor(TAU * cos(cLat) / 0.50));
                float turn = hash(vec2(ring, mh * 91.0));
                float lon = atan(n.x, n.z) / TAU + turn;
                float cell = floor(lon * around);
                float sh = hash(vec2(cell, ring * 7.0 + mh * 50.0));
                float sLon = ((cell + 0.5 + 0.3 * (sh - 0.5)) / around - turn) * TAU;
                vec3 at = vec3(cos(cLat) * sin(sLon), sin(cLat), cos(cLat) * cos(sLon));
                vec3 off = n - at;
                float sr = mix(0.10, 0.17, fract(sh * 9.7));
                float sd = length(off) / sr;
                if (sd < 1.6) {
                    float wart = 1.0 - smoothstep(0.82, 1.0 + 1.5 * pa / sr, sd);
                    dc *= 1.0 - 0.38 * (1.0 - wart) * smoothstep(1.6, 1.0, sd) * smoothstep(0.3, -0.9, (off.x * 0.5 + off.y) / sr); // its shadow
                    float lit = 0.62 + 0.30 * sun + 0.26 * clamp((off.x * 0.5 + off.y) / sr, -1.0, 1.0);
                    dc = mix(dc, mix(capCol, vec3(1.0), 0.62) * lit, 0.92 * wart);
                }
                col = over(col, mix(dc, WITHERED * (0.35 + 0.6 * sun), 0.75 * autumn), cCov);
            }
        }
        // Strictly bounded smooth bioluminescent glow (zero square box edges!)
        float gd = length(q - (S2g + vec2(0.0, capH * 0.15)));
        light += mix(capCol, gillCol, 0.42) * (0.34 * capExpand * bio * wilt * softGlow(gd, capR * 0.95 + 3.0, glowMaxR));
    }
    return col;
}

// Species 5: Asymmetric Sweeping Broad-Leaf Cluster with arching starburst seed umbel.
vec4 speciesBroadleaf(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float grow = life.x;
    if (grow < 0.02) return vec4(0.0);
    float autumn = life.y;
    float wilt = life.z;
    float open = smoothstep(0.28, 0.56, phase) * wilt;
    float bio = 0.72 + 0.28 * sin(TAU * 13.0 * time / LOOP + h2 * TAU);
    float dirSign = h1 < 0.5 ? -1.0 : 1.0;

    float plumeH = fullH * mix(0.82, 1.08, h2);
    float umbR = mix(12.0, 17.5, h1) * smoothstep(0.22, 0.92, grow) * mix(0.45, 1.0, smoothstep(0.28, 0.56, phase));
    float glowMaxR = umbR * 2.2 + 12.0;
    if (q.y < -4.0 || q.y > plumeH + glowMaxR + 10.0 || abs(q.x - sway * 6.0) > fullH * 0.72 + glowMaxR) return vec4(0.0);

    vec4 col = vec4(0.0);
    // 3 asymmetric sweeping broad leaves (varied tilt, length and curve)
    float lGrow = smoothstep(0.02, 0.48, grow);
    if (q.y < fullH * 0.68 && lGrow > 0.02) {
        float l1 = fullH * mix(0.42, 0.54, h1) * lGrow;
        float l2 = fullH * mix(0.32, 0.44, h3) * lGrow;
        float l3 = fullH * mix(0.26, 0.36, h2) * lGrow;
        float a1 = -dirSign * mix(0.85, 1.12, h2) + sway * 0.08;
        float a2 = dirSign * mix(0.62, 0.95, h3) + sway * 0.08;
        float a3 = -dirSign * mix(0.18, 0.42, h1) + sway * 0.06;
        col = overPm(col, drawLeaf(q - vec2(-dirSign * 3.0, 0.0), vec2(sin(a1), cos(a1)), l1, 0.86, -dirSign * 11.0 + sway * 3.0, lGrow, autumn, bio, aa));
        col = overPm(col, drawLeaf(q - vec2(dirSign * 3.0, 0.0), vec2(sin(a2), cos(a2)), l2, 0.82, dirSign * 9.0 + sway * 3.0, lGrow, autumn, bio, aa));
        col = overPm(col, drawLeaf(q, vec2(sin(a3), cos(a3)), l3, 0.78, -dirSign * 5.0 + sway * 2.0, lGrow, autumn, bio, aa));
    }

    // Arching slender stalk rising above the leaves with a glowing starburst seed umbel
    float pGrow = clamp((grow - 0.10) / 0.78, 0.0, 1.0);
    if (pGrow > 0.04) {
        float archX = dirSign * fullH * mix(0.36, 0.60, h3) + sway * WIND_SWAY;
        vec2 A = vec2(0.0, 0.0);
        vec2 B = vec2(archX * 0.22 + sway * 3.0, plumeH * 0.86);
        vec2 C = vec2(archX, plumeH - abs(sway) * 3.0);
        vec2 Bg, Cg;
        subBezier(A, B, C, pGrow, Bg, Cg);
        drawStemBezier(col, q, A, Bg, Cg, 1.9, 0.75, autumn, bio, aa);

        vec2 sd = q - Cg;
        float dist = length(sd);
        if (dist < glowMaxR && umbR > 2.0) {
            float ang = atan(sd.y, sd.x) - sway * 0.14;
            float spokes = 11.0;
            float sector = mod(ang + PI / spokes, TAU / spokes) - PI / spokes;
            float filDist = abs(sector) * dist;
            float fil = (1.0 - smoothstep(0.32 - aa * 0.5, 0.32 + aa * 0.5, filDist))
                      * smoothstep(umbR, umbR * 0.86, dist);
            // as it wilts, its seeds let go and drift outward
            float tipR = umbR * (0.92 + 1.1 * (1.0 - wilt));
            vec2 tipLoc = vec2(dist - tipR, sector * tipR);
            float dotCov = 1.0 - smoothstep(1.35 - aa, 1.35 + aa, length(tipLoc));
            vec3 seedCol = h3 < 0.5 ? BIO_CYAN : GOLD;
            if (fil > 0.0) col = over(col, mix(LEAF_YOUNG, seedCol, 0.65), fil * 0.75 * wilt);
            if (dotCov > 0.0) col = over(col, mix(seedCol, vec3(1.0), 0.48), dotCov * wilt);
            float ctr = 1.0 - smoothstep(1.9 - aa, 1.9 + aa, dist);
            if (ctr > 0.0) col = over(col, GOLD, ctr * wilt);
            light += seedCol * (0.34 * open * bio * softGlow(dist, umbR * 0.85 + 2.5, glowMaxR));
        }
    }
    return col;
}

// ---------- Twisting Climbing Margin Vines & Airy Hanging Wisteria (VINES) ----------

// Double-helical twisting vine climbing a side margin with curling spiral tendrils,
// curved leaves and glowing blossoms.
vec4 marginVine(vec2 q, float fullH, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float grow = life.x;
    float len = fullH * grow;
    if (len < 4.0 || q.y < -4.0 || q.y > len + 38.0) return vec4(0.0);

    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float a1 = mix(16.0, 26.0, h1), l1 = mix(54.0, 88.0, h2), f1 = h3 * TAU;
    float a2 = mix(5.0, 10.0, h2), l2 = mix(22.0, 34.0, h1), f2 = h1 * TAU;
    float sw = sway * WIND_SWAY * 0.75 / max(fullH * fullH, 1.0);
    float v = clamp(q.y, 0.0, len);
    // from its root it swings out to both sides of a line a little further in,
    // so it leaves the screen now and then only
    float e = min(v / VINE_RISE, 1.0), out_ = e * e * (3.0 - 2.0 * e);
    float swing = VINE_IN + a1 * sin(v / l1 + f1) + a2 * sin(v / l2 + f2);
    float xMain = out_ * swing + sw * v * v;
    float slopeMain = 6.0 * e * (1.0 - e) / VINE_RISE * swing
                    + out_ * (a1 / l1 * cos(v / l1 + f1) + a2 / l2 * cos(v / l2 + f2)) + 2.0 * sw * v;
    if (abs(q.x - xMain) > 54.0) return vec4(0.0);

    float autumn = life.y;
    float wilt = life.z;
    float open = smoothstep(0.30, 0.56, phase) * wilt;
    float bio = 0.72 + 0.28 * sin(TAU * 12.0 * time / LOOP + h2 * TAU);
    vec3 petal = blossomPalette(hash(seed + 5.3));

    vec4 col = vec4(0.0);

    // Secondary twining runner spiraling around the main stem in a helix
    float hFreq = 0.095;
    float hPhase = v * hFreq + h2 * TAU;
    float xTwin = xMain + sin(hPhase) * 7.5 * smoothstep(0.0, 36.0, v);
    float slopeTwin = slopeMain + cos(hPhase) * hFreq * 7.5;
    bool twinFront = cos(hPhase) > 0.0;

    float wMain = mix(3.2, 1.1, v / max(fullH, 1.0));
    float sideMain = (q.x - xMain) / sqrt(1.0 + slopeMain * slopeMain);
    float dMain = q.y > len ? length(vec2(sideMain, q.y - len)) : abs(sideMain);
    float covMain = 1.0 - smoothstep(0.5 * wMain - aa, 0.5 * wMain + aa, dMain);

    float wTwin = mix(1.5, 0.7, v / max(fullH, 1.0));
    float sideTwin = (q.x - xTwin) / sqrt(1.0 + slopeTwin * slopeTwin);
    float dTwin = q.y > len ? length(vec2(sideTwin, q.y - len)) : abs(sideTwin);
    float covTwin = 1.0 - smoothstep(0.5 * wTwin - aa, 0.5 * wTwin + aa, dTwin);

    vec3 cMain = mix(STEM_DARK, STEM_LIT, smoothstep(-wMain, wMain, sideMain));
    vec3 cTwin = mix(STEM_LIT * 0.85, LEAF_YOUNG * 0.8, 0.5 + 0.5 * sin(hPhase));
    if (!twinFront && covTwin > 0.0) col = over(col, cTwin * 0.72, covTwin);
    if (covMain > 0.0) col = over(col, cMain, covMain);
    if (twinFront && covTwin > 0.0) col = over(col, cTwin, covTwin);

    // Nodes: curling spiral tendrils, curved leaves and glowing blossoms
    float nodeStep = 28.0;
    float k0 = floor(q.y / nodeStep);
    for (int i = -1; i <= 1; i++) {
        float k = k0 + float(i);
        float vk = (k + 0.5) * nodeStep;
        if (k < 0.0 || vk > len - 6.0) continue;
        float s = mod(k, 2.0) < 1.0 ? 1.0 : -1.0;
        float ek = min(vk / VINE_RISE, 1.0);
        float xk = ek * ek * (3.0 - 2.0 * ek) * (VINE_IN + a1 * sin(vk / l1 + f1) + a2 * sin(vk / l2 + f2)) + sw * vk * vk;
        float nGrow = clamp((len - vk) / 52.0, 0.0, 1.0);
        vec2 dq = q - vec2(xk, vk);
        if (dq.x * s < -28.0) continue; // they all grow to the one side
        vec2 ks = seed + k * 1.71;
        float hk = hash(ks), hk2 = hash(ks + 0.37);

        if (hk2 < 0.32) {
            float ang = s * mix(0.75, 1.25, hk) + sway * 0.08;
            vec2 tDir = vec2(sin(ang), cos(ang));
            float reach = mix(11.0, 17.0, hk) * nGrow;
            vec2 tTip = tDir * reach;
            float along;
            float sd = sdSeg(dq, vec2(0.0), tTip, along);
            float tCov = 1.0 - smoothstep(0.55 - aa, 0.55 + aa, sd);
            if (tCov > 0.0) col = over(col, LEAF_TEAL, tCov);
            float breath = 0.22 * sin(TAU * 18.0 * time / LOOP + hk * TAU);
            float spU;
            float dSp = sdSpiral(dq, tTip, tDir, s, mix(4.2, 6.2, hk) * nGrow, 0.7, (1.35 + breath) * nGrow, spU);
            float spCov = 1.0 - smoothstep(0.55 - aa, 0.55 + aa, dSp);
            if (spCov > 0.0) col = over(col, mix(LEAF_YOUNG, BIO_MINT, spU * 0.6), spCov);
        } else if (hk2 < 0.56) {
            float ang = s * mix(0.65, 1.15, hk) + sway * 0.08;
            vec2 dir = vec2(sin(ang), cos(ang));
            float stalk = 13.0 * nGrow;
            float along;
            float sd = sdSeg(dq, vec2(0.0), dir * stalk, along);
            float stCov = 1.0 - smoothstep(0.45 - aa, 0.45 + aa, sd);
            if (stCov > 0.0) col = over(col, STEM_LIT, stCov);
            float bR = mix(8.5, 12.0, hk) * smoothstep(0.0, 1.0, nGrow) * mix(0.4, 1.0, wilt);
            float glow;
            vec4 b = drawStarBlossom(dq - dir * stalk, bR, open, petal, hk * TAU + sway * 0.1, aa, glow);
            col = over(col, b.rgb, b.a);
            light += petal * glow * 0.22 * bio * wilt;
        } else {
            float ang = s * mix(0.58, 1.18, hk) + sway * 0.07;
            vec2 dir = vec2(sin(ang), cos(ang));
            float lLen = mix(17.0, 26.0, hk) * nGrow;
            col = overPm(col, drawLeaf(dq, dir, lLen, 0.78, s * 3.5, nGrow, autumn, bio, aa));
        }
    }

    vec2 tipPos = vec2(xMain, len);
    float tipR = 11.5 * smoothstep(0.0, 50.0, len) * mix(0.4, 1.0, wilt);
    float glow;
    vec4 tb = drawStarBlossom(q - tipPos, tipR, open, petal, h2 * TAU, aa, glow);
    col = over(col, tb.rgb, tb.a);
    light += petal * glow * 0.24 * bio * wilt;
    return col;
}

// Airy Hanging Wisteria Strand descending gracefully from the upper corners (q.y DOWN).
// Curved slender willow-vine draped with alternating luminous drooping florets and
// small canopy leaves at the top edge.
vec4 hangingWisteria(vec2 q, float fullLen, vec2 seed, float phase, vec4 life, float sway, float time, float aa, inout vec3 light) {
    float grow = life.x;
    float len = fullLen * grow;
    if (len < 8.0 || q.y < -4.0 || q.y > len + 34.0) return vec4(0.0);

    float h1 = hash(seed + 1.1), h2 = more(h1, 37.7), h3 = more(h1, 83.9);
    float wilt = life.z;
    float open = smoothstep(0.20, 0.54, phase) * wilt;
    float bio = 0.72 + 0.28 * sin(TAU * 10.0 * time / LOOP + h1 * TAU);
    vec3 wCol = h1 < 0.44 ? BLOSSOM_ORCHID : (h1 < 0.78 ? BLOSSOM_PINK : vec3(0.56, 0.88, 1.0));

    // Graceful curved drooping Bezier swaying lazily in gusts
    float arch = (h2 - 0.5) * 28.0 + sway * WIND_SWAY * 1.1;
    vec2 A = vec2(0.0, 0.0);
    vec2 B = vec2(arch * 0.28 + (h3 - 0.5) * 14.0, len * 0.48);
    vec2 C = vec2(arch, len);
    if (outsideBox(q, A, B, C, 32.0) || besideCurve(q, A, B, C, 40.0)) return vec4(0.0);

    vec4 col = vec4(0.0);
    // Two small overarching teal leaves sprouting with the strand at the top anchor
    float capLeaf = smoothstep(0.06, 0.38, grow);
    if (q.y < 24.0 && abs(q.x) < 26.0 && capLeaf > 0.02) {
        col = overPm(col, drawLeaf(q, normalize(vec2(-0.82, 0.57)), 17.0 * capLeaf, 0.62, -2.5, grow, 0.0, bio, aa));
        col = overPm(col, drawLeaf(q, normalize(vec2(0.84, 0.54)), 15.0 * capLeaf, 0.62, 2.5, grow, 0.0, bio, aa));
    }

    float t;
    vec2 cl;
    float dStem = sdBezier(q, A, B, C, t, cl);
    float sCov = 1.0 - smoothstep(0.65 - aa, 0.65 + aa, dStem);
    if (sCov > 0.0) col = over(col, mix(STEM_DARK, STEM_LIT, 0.5), sCov);

    // Airy alternating drooping florets on fine pedicels (spaced so the stem breathes)
    float tiers = floor(mix(7.0, 11.0, h2));
    float k0 = floor(t * tiers);
    for (int i = -1; i <= 1; i++) {
        float k = k0 + float(i);
        float uk = (k + 0.5) / tiers;
        if (k < 0.0 || uk > 0.98) continue;
        float fOpen = smoothstep(0.0, 0.28, open - uk * 0.22);
        vec2 pt = evalBezier(A, B, C, uk);
        float side = mod(k, 2.0) < 1.0 ? 1.0 : -1.0;
        float fh = hash(seed + vec2(k * 2.3, 3.0));
        // Tapered reach: wider wispy pairs near top, delicate single buds near tip
        float pedReach = mix(9.5, 3.2, uk) * (0.75 + 0.25 * fh) * (0.55 + 0.45 * fOpen);
        vec2 fPos = pt + vec2(side * pedReach, 4.2);

        // Fine curved pedicel to the hanging floret
        float pAlong;
        float pd = sdSeg(q, pt, fPos, pAlong);
        float pCov = 1.0 - smoothstep(0.38 - aa, 0.38 + aa, pd);
        if (pCov > 0.0) col = over(col, STEM_LIT * 0.85, pCov);

        // Delicate glowing pea-blossom / lantern floret (wing + drooping keel petal)
        float rFloret = mix(4.8, 2.4, uk) * mix(0.55, 1.0, fOpen) * smoothstep(0.0, 0.3, grow);
        vec2 fd = q - (fPos + vec2(side * 1.2, rFloret * 0.5));
        float rot = side * -0.28;
        float cs = cos(rot), sn = sin(rot);
        vec2 rp = vec2(fd.x * cs - fd.y * sn, fd.x * sn + fd.y * cs);
        vec2 eq = vec2(rp.x / max(rFloret * 0.72, 1.0), rp.y / max(rFloret * 1.28, 1.0));
        float dist = length(eq);
        float cov = 1.0 - smoothstep(1.0 - aa / max(rFloret * 0.5, 1.0), 1.0 + aa / max(rFloret * 0.5, 1.0), dist);
        if (cov > 0.0) {
            vec3 fc = mix(wCol * 0.55, mix(wCol, vec3(1.0), 0.48), smoothstep(-0.7, 0.7, eq.y) * (0.4 + 0.6 * fOpen));
            fc += GOLD * (0.22 * fOpen * exp(-length(eq - vec2(0.0, 0.2)) * 2.2));
            col = over(col, fc, cov * 0.90);
        }
        // Soft strictly-bounded glow per floret cluster
        light += wCol * (0.14 * fOpen * bio * softGlow(length(q - fPos), 9.0, 26.0));
    }
    return col;
}

// ---------- Grass, arching feathery seed plumes (GRASS) ----------

vec4 grass(vec2 f1, float y1, float time, float aa, inout vec3 light) {
    vec4 col = vec4(0.0);
    float wind = windAt(f1.x - 8.0, time);

    // Tall graceful arching grass stalks with wispy feathery seed plumes
    if (y1 < 64.0) {
        float pStep = 34.0;
        float c0 = floor(f1.x / pStep);
        for (int i = -2; i <= 1; i++) {
            float c = c0 + float(i);
            vec2 hc = vec2(c, 51.3);
            float h2 = hash(hc) / 0.42, h3 = more(h2, 37.7);
            if (h2 > 1.0) continue;
            float baseX = (c + 0.2 + 0.6 * h2) * pStep;
            float tall = mix(34.0, 56.0, h3);
            // Arch strongly over in the wind so plumes bend like wild oat/reed grasses
            float lean = mix(10.0, 22.0, h2) * (h3 < 0.3 ? -0.6 : 1.0) + wind * tall * 0.68;
            vec2 A = vec2(baseX, 0.0);
            vec2 B = vec2(baseX + lean * 0.25, tall * 0.82);
            vec2 C = vec2(baseX + lean, tall * (0.94 - 0.24 * min(abs(lean) / tall, 1.0)));
            if (outsideBox(vec2(f1.x, y1), A, B, C, 12.0) || besideCurve(vec2(f1.x, y1), A, B, C, 12.0)) continue;
            float t;
            vec2 cl;
            float d = sdBezier(vec2(f1.x, y1), A, B, C, t, cl);
            float stalkW = mix(1.0, 0.4, t);
            float sCov = 1.0 - smoothstep(0.5 * stalkW - aa, 0.5 * stalkW + aa, d);
            if (sCov > 0.0) col = over(col, mix(STEM_DARK, STEM_LIT, t), sCov);
            // Wispy tapering feathery plume along top 32% of the arching stalk
            if (t > 0.64) {
                float pt = (t - 0.64) / 0.36;
                float feather = 0.72 + 0.28 * sin(pt * 34.0);
                float plW = 2.6 * sin(pt * PI) * (1.0 - 0.35 * pt) * feather;
                float pCov = 1.0 - smoothstep(plW - aa, plW + aa, d);
                if (pCov > 0.0) {
                    vec3 pc = mix(vec3(0.28, 0.62, 0.62), vec3(0.84, 0.96, 0.94), pt);
                    col = over(col, pc, pCov * 0.78);
                }
                light += BIO_CYAN * (0.045 * softGlow(d, 4.0, 11.0) * sin(pt * PI));
            }
        }
    }

    // Two layers of swaying curved grass blades
    for (int layer = 0; layer < 2; layer++) {
        float fl = float(layer);
        float stepX = GRASS_STEP * mix(1.45, 1.0, fl);
        float high = GRASS_HIGH * mix(1.25, 0.82, fl);
        if (y1 > high) continue;
        float c0 = floor(f1.x / stepX);
        for (int i = -4; i <= 1; i++) {
            float c = c0 + float(i);
            vec2 hc = vec2(c, fl * 17.0);
            float h = hash(hc + 3.3);
            float u = c * stepX / 130.0 + fl * 9.0;
            float patchy = 0.5 + 0.3 * sin(2.1 * u) + 0.2 * sin(4.7 * u + 1.0);
            float tall = high * mix(0.25, 1.0, h * h) * mix(0.32, 1.0, patchy);
            if (y1 > tall) continue;
            float base = (c + 0.5 + (more(h, 37.7) - 0.5) * 0.8) * stepX;
            float h5 = more(h, 83.9);
            float flutter = sin(TAU * (600.0 + floor(h5 * 240.0)) * time / LOOP + h5 * TAU);
            float lean = (h5 - 0.5) * 9.0 + wind * tall * 0.62 + flutter * wind * 1.5;
            tall *= 1.0 - 0.3 * min(abs(lean) / tall, 1.0);
            if (y1 > tall) continue;
            float t = y1 / tall;
            float w = 0.3 + 1.35 * (1.0 - t);
            float x = base + lean * t * t;
            float slope = 2.0 * lean * t / tall;
            float cov = 1.0 - smoothstep(0.5 * w - aa, 0.5 * w + aa, abs(f1.x - x) / sqrt(1.0 + slope * slope));
            vec3 c3 = mix(STEM_DARK, LEAF_TEAL * 1.1, t) * (0.68 + 0.32 * h);
            c3 *= mix(0.60, 1.12, fl) * (1.0 + 0.28 * wind * t);
            c3 += vec3(0.08, 0.22, 0.24) * t * t * fl;
            col = over(col, c3, cov);
        }
    }
    return col;
}

// ---------- Falling petals (PETALS) ----------

const float PETAL_CELL = 80.0; // one petal at most in each
const float PETAL_FALL = 16.0; // 1x pixels a second
const float PETAL_SHARE = 0.11; // of the cells have one
const float PETAL_ROWS = 60.0;
const float PETALS_FAR = 0.4; // the share behind the giant mushrooms

// far: the smaller ones, which fall behind the giant mushrooms.
vec4 petals(vec2 f, float time, float aa, out bool far) {
    far = false;
    float fall = PETAL_FALL * time; // 120 cells in LOOP, twice PETAL_ROWS
    vec2 q = vec2(f.x, f.y - fall);
    vec2 cell = floor(q / PETAL_CELL);
    vec2 id = vec2(cell.x, wrap(cell.y, PETAL_ROWS)) + 13.7;
    float h = hash(id) / PETAL_SHARE;
    if (h > 1.0) return vec4(0.0);
    vec2 center = (cell + 0.3 + 0.4 * vec2(h, more(h, 41.3))) * PETAL_CELL;
    float onScreen = center.y + fall;
    center.x += sin(onScreen / (PETAL_CELL * 1.25) + more(h, 87.9) * TAU) * PETAL_CELL * 0.26;
    vec2 d = q - center;
    if (dot(d, d) > 49.0) return vec4(0.0);
    float near = hash(id + 6.1);
    far = near < PETALS_FAR;
    float turn = onScreen / (PETAL_CELL * 0.9) * (hash(id + 2.2) < 0.5 ? 1.0 : -1.0) + hash(id + 3.3) * TAU;
    float flip = 0.2 + 0.8 * abs(cos(onScreen / (PETAL_CELL * 0.6) + hash(id + 5.5) * TAU));
    d = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * d;
    float r = mix(2.2, 4.8, near);
    vec2 e = d / vec2(r, r * 0.55 * flip * (1.0 - 0.35 * clamp(d.x / r, -1.0, 1.0)));
    float cov = 1.0 - smoothstep(1.0 - 2.0 * aa / r, 1.0 + 2.0 * aa / r, length(e));
    vec3 pc = blossomPalette(hash(id + 6.6));
    vec3 c = mix(pc, vec3(1.0, 0.96, 0.98), 0.32) * (0.65 + 0.35 * flip);
    return vec4(c * (far ? 0.7 : 1.0), 1.0) * (cov * mix(0.6, 1.0, near));
}

// ---------- Spores, fireflies, small moths & dew glints (FIREFLIES) ----------

// One grid of cells drifting slowly up, each with one of them at most: a spore,
// a firefly or a small moth (one draw of chance instead of three).
const float DRIFT_CELL = 104.0;
const float DRIFT_ROWS = 54.0; // cells it rises in LOOP
const float SPORES = 0.38; // the share of cells with a spore,
const float FLIES = 0.14; // a firefly,
const float SMALL_MOTHS = 0.07; // a small moth
const float FLIES_FAR = 0.5; // the share of fireflies and small moths behind the giant mushrooms

// The light in front of the garden; in far what is behind the giant mushrooms:
// every spore, and some of the fireflies and small moths, dimmer.

vec3 drifters(vec2 f1, vec2 res1, float y1, float time, float aa, out vec3 far) {
    vec3 outLight = vec3(0.0);
    far = vec3(0.0);
    vec2 g = vec2(f1.x, f1.y + DRIFT_CELL * DRIFT_ROWS * time / LOOP) / DRIFT_CELL;
    vec2 id = floor(g);
    vec2 at = (g - id - 0.5) * DRIFT_CELL; // from the cell's middle
    float h = hash(vec2(id.x, wrap(id.y, DRIFT_ROWS)) + 21.1);
    float k = TAU * time / LOOP;
    if (h < SPORES) {
        h /= SPORES;
        float h2 = more(h, 41.3);
        vec2 d = at - vec2((h - 0.5) * 50.0 + 12.0 * sin((4.0 + floor(h2 * 5.0)) * k + h * TAU), (h2 - 0.5) * 70.0);
        float r = dot(d, d);
        if (r < 144.0) {
            r = sqrt(r);
            float pulse = 0.45 + 0.55 * sin((15.0 + floor(h * 15.0)) * k + h2 * TAU);
            vec3 sc = h < 0.58 ? BIO_CYAN : (h < 0.84 ? GOLD : BLOSSOM_PINK);
            far = sc * pulse * smoothstep(0.06, 0.35, f1.y / res1.y) * (0.55 * softGlow(r, 1.1, 6.0) + 0.16 * softGlow(r, 4.0, 12.0));
        }
    } else if (h < SPORES + FLIES) {
        h = (h - SPORES) / FLIES;
        vec2 d = at - 27.0 * vec2(sin((3.0 + floor(h * 4.0)) * k + h * TAU), sin((4.0 + floor(h * 4.0)) * k + h * 9.0));
        float r = dot(d, d);
        if (r < 576.0) {
            r = sqrt(r);
            float period = 3.0 + floor(more(h, 61.7) * 4.0); // 3..6 s, all divide LOOP
            float blink = pow(max(0.0, sin(TAU * time / period + h * TAU)), 8.0);
            vec3 fc = h < 0.72 ? mix(FIREFLY, GOLD, 0.35 * h) : BIO_CYAN;
            outLight = fc * blink * smoothstep(0.06, 0.35, f1.y / res1.y) * (0.48 * softGlow(r, 5.5, 24.0) + 0.95 * softGlow(r, 1.3, 8.0));
            if (more(h, 23.7) < FLIES_FAR) {
                far = 0.6 * outLight;
                outLight = vec3(0.0);
            }
        }
    } else if (h < SPORES + FLIES + SMALL_MOTHS) {
        // Delicate glowing small moths in slow figure-8s
        float mh = (h - SPORES - FLIES) / SMALL_MOTHS;
        float th = (14.0 + floor(mh * 8.0)) * k + mh * TAU;
        vec2 md = at - vec2(sin(th) * 30.0, sin(2.0 * th) * 14.0);
        float mDist = length(md);
        if (mDist < 22.0) {
            vec2 vel = normalize(vec2(cos(th) * 30.0, 2.0 * cos(2.0 * th) * 14.0) + 1e-3);
            vec2 mp = vec2(dot(md, vel), md.y * vel.x - md.x * vel.y);
            // Slowly flapping wings (3..4 Hz, exact integer per LOOP)
            float flap = 0.24 + 0.76 * abs(sin((1800.0 + floor(mh * 600.0)) * k + mh * 9.0));
            float ay = abs(mp.y);
            // Swept forewing (angled slightly forward & wide)
            vec2 fw = vec2((mp.x - 1.4 - ay * 0.22) / 3.4, (ay - 2.6 * flap) / max(3.6 * flap, 0.6));
            float fore = 1.0 - smoothstep(1.0 - aa * 0.35, 1.0 + aa * 0.35, length(fw));
            // Smaller trailing hindwing lobe
            vec2 hw = vec2((mp.x + 2.4) / 2.4, (ay - 1.5 * flap) / max(2.2 * flap, 0.5));
            float hind = 1.0 - smoothstep(1.0 - aa * 0.4, 1.0 + aa * 0.4, length(hw));
            float body = exp(-length(mp / vec2(3.0, 0.75)));
            vec3 wingCol = mh < 0.5 ? vec3(0.76, 0.98, 0.96) : vec3(0.98, 0.84, 0.94);
            outLight = (wingCol * (0.62 * max(fore, hind * 0.85) + 0.14 * softGlow(mDist, 7.0, 22.0)) + GOLD * (0.48 * body)) * smoothstep(0.06, 0.35, f1.y / res1.y);
            if (more(mh, 23.7) < FLIES_FAR) {
                far = 0.6 * outLight;
                outLight = vec3(0.0);
            }
        }
    }

    // Occasional moonlight dew glints sparkling briefly in the lower garden foliage
    if (y1 < 130.0) {
        float dCell = 52.0;
        vec2 dc = floor(vec2(f1.x, y1) / dCell);
        float dh = hash(dc + 91.5) / 0.25;
        if (dh < 1.0) {
            vec2 dp = (dc + 0.2 + 0.6 * vec2(more(dh, 41.3), more(dh, 87.9))) * dCell;
            vec2 dd = vec2(f1.x, y1) - dp;
            float dLen = length(dd);
            if (dLen < 9.0) {
                float per = dh < 0.5 ? 12.0 : 20.0;
                float glint = pow(max(0.0, sin(TAU * time / per + dh * TAU)), 28.0);
                if (glint > 0.01) {
                    float star = (exp(-abs(dd.x) / 0.7) * exp(-abs(dd.y) / 4.2)
                                + exp(-abs(dd.y) / 0.7) * exp(-abs(dd.x) / 4.2))
                                * (1.0 - smoothstep(4.5, 9.0, dLen));
                    outLight += vec3(0.82, 0.98, 1.0) * glint * (0.75 * softGlow(dLen, 1.1, 6.0) + 0.45 * star);
                }
            }
        }
    }

    return outLight;
}

// ---------- The glade behind the text (GLADE) ----------
// The garden goes on upward, out of focus: moonlight falls through a canopy
// into mist, giant mushrooms stand in it.
const vec3 HAZE = vec3(0.50, 0.72, 0.95); // moonlight in the mist
// Where the light comes in from above.
vec2 lightCenter(vec2 res1) {
    return vec2(0.8 * res1.x, 0.15 * res1.y);
}

// How much moonlight falls at f1 in the shafts through the canopy, 0 to 1.
float shaft(vec2 f1, vec2 res1, float time) {
    float H = res1.y, v = f1.y / H;
    vec2 r = f1 - vec2(0.88 * res1.x, -0.45 * H);
    float fall = 1.0 - dot(r, r) / (3.2 * H * H);
    if (fall <= 0.0) return 0.0;
    float s = r.x / r.y;
    float k = TAU * time / LOOP;
    // a few broad ones, uneven, with dark between them
    float beam = pow2(0.5 + 0.5 * sin(s * 7.5 + 2.0 * k + 0.6)) * (0.55 + 0.45 * sin(s * 17.0 - 3.0 * k + 1.3));
    return beam * fall * fall * (1.0 - v * v);
}

// The giant mushrooms, placed by hand, from far back to near, in loose groups
// with gaps between; no two alike, and no two stems close together.
// STAND: where its stem stands (of the width), then, of the screen's height,
// how tall it is and its cap's radius, and how high the cap is (of the radius).
// BUILD: how pointed the cap is (below 0 blunter than a dome), how far it leans
// (of its height), its stem's half width (of the radius), how near it is.
const int GIANT_COUNT = 10;
const vec4 STAND[GIANT_COUNT] = vec4[](
    vec4(0.265, 0.235, 0.048, 0.50), vec4(0.605, 0.190, 0.038, 1.25), vec4(0.975, 0.215, 0.060, 0.40),
    vec4(0.452, 0.345, 0.043, 1.45), vec4(0.185, 0.295, 0.046, 1.15), vec4(0.395, 0.170, 0.066, 0.80),
    vec4(0.885, 0.385, 0.072, 0.95), vec4(0.775, 0.270, 0.098, 0.36), vec4(0.085, 0.410, 0.135, 0.44),
    vec4(0.680, 0.500, 0.150, 0.66)
);
const vec4 BUILD[GIANT_COUNT] = vec4[](
    vec4(0.10, 0.10, 0.13, 0.00), vec4(0.95, -0.12, 0.14, 0.05), vec4(0.00, -0.16, 0.11, 0.15),
    vec4(0.55, 0.14, 0.13, 0.30), vec4(0.80, 0.20, 0.15, 0.40), vec4(-0.22, -0.10, 0.27, 0.50),
    vec4(0.35, 0.09, 0.15, 0.60), vec4(0.05, 0.24, 0.09, 0.75), vec4(0.12, 0.07, 0.10, 0.90),
    vec4(0.02, -0.11, 0.15, 1.00)
);
// teal, violet or rose
const vec3 GIANT_GLOW[GIANT_COUNT] = vec3[](
    vec3(0.16, 0.50, 0.52), vec3(0.34, 0.30, 0.62), vec3(0.16, 0.50, 0.52),
    vec3(0.50, 0.30, 0.46), vec3(0.34, 0.30, 0.62), vec3(0.18, 0.40, 0.58),
    vec3(0.34, 0.30, 0.62), vec3(0.50, 0.30, 0.46), vec3(0.16, 0.50, 0.52),
    vec3(0.16, 0.50, 0.48)
);

// One bough's leaves at q (from where it enters, x along the screen's edge
// inward, y down), `len` long, its tip pressed down by `sway`: how much they cover.
float bough(vec2 q, float len, float seed, float sway, float time) {
    float u = q.x / len;
    float sag = len * (0.03 + 0.24 * u * u) + sway * u * u;
    if (abs(q.y - sag) > 92.0) return 0.0; // the longest leaf's reach
    float wood = (1.0 - smoothstep(0.0, 5.0, abs(q.y - sag) - mix(5.0, 0.5, u))) * (1.0 - smoothstep(0.9, 1.0, u));
    const float STEP = 34.0;
    float c0 = floor(q.x / STEP), cover = wood;
    for (int i = -1; i <= 1; i++) {
        float c = c0 + float(i);
        float x = (c + 0.5) * STEP, v = x / len;
        if (c < 0.0 || v > 0.94) continue;
        float h = hash(vec2(c, seed));
        float side = mod(c, 2.0) < 1.0 ? 1.0 : -0.75;
        float l = mix(62.0, 30.0, v) * (0.75 + 0.5 * h);
        // along the leaf, from the bough outward and down; each flutters a little
        float flutter = 0.10 * sin(TAU * (130.0 + floor(h * 60.0)) * time / LOOP + h * 40.0) + 0.012 * sway;
        vec2 d = q - vec2(x, len * (0.03 + 0.24 * v * v) + sway * v * v);
        vec2 dir = normalize(vec2(0.75 + 0.3 * h - 0.5 * flutter, side + flutter));
        float t = dot(d, dir) / l, w = abs(dot(d, vec2(-dir.y, dir.x)));
        float wide = 0.9 * l * max(t, 0.0) * max(1.0 - t, 0.0);
        cover = max(cover, (1.0 - smoothstep(-3.5, 3.5, w - wide)) * smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.9, t));
    }
    return cover;
}
// Both boughs, from the upper corners, bowing in the gusts as the plants do.
float boughs(vec2 f1, vec2 res1, float time) {
    bool left = f1.x < 0.5 * res1.x;
    float len = (left ? 0.44 : 0.30) * res1.x;
    if (f1.y > 0.36 * len + 95.0 || (left ? f1.x : res1.x - f1.x) > 1.1 * len) return 0.0;
    float sway = 20.0 * plantSway(left ? 0.6 * len : res1.x - 0.6 * len, time);
    return bough(vec2(left ? f1.x : res1.x - f1.x, f1.y), len, left ? 3.1 : 8.6, sway, time);
}

// ---------- The creatures in the mist (CREATURES) ----------
// Large shadows far behind the garden, one at a time, slow: a strider on
// stilt legs, then a spider let down on its thread.
const float CREATURE_EVERY = 75.0; // seconds, divides LOOP
// Only every so many of those turns has one; 1 (always one there), 2 or 4 (one
// in five minutes). A measurement can miss them: its cost is a quarter
// CREATURE_REST=1.0, the rest CREATURES=false.
const float CREATURE_REST = 4.0;

// A limb from a to b, ra and rb thick there.
float limb(vec2 p, vec2 a, vec2 b, float ra, float rb) {
    float u;
    float d = sdSeg(p, a, b, u);
    return d - mix(ra, rb, u);
}
// Two shapes grown together, over a width of k.
float join(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - 0.25 * h * h * k;
}
// A foot that stays where it is put until its next step, seen from the body:
// x ahead, y lifted, for a walker at x, in strides.
vec2 footStep(float x) {
    float f = fract(x), m = clamp((f - 0.62) / 0.38, 0.0, 1.0);
    return vec2(0.5 - f + m * m * (3.0 - 2.0 * m), sin(m * PI));
}

// The one passing at f1, premultiplied; its faint glow in the mist is added to c.
vec4 creatures(inout vec3 c, vec2 f1, vec2 res1, float y1, float unit, float time) {
    float slot = floor(time / CREATURE_EVERY), s = time / CREATURE_EVERY - slot;
    if (wrap(slot, CREATURE_REST) > 0.5) return vec4(0.0);
    float kind = wrap(slot / CREATURE_REST, 2.0), h = hash(vec2(slot, 41.3));
    float way = hash(vec2(slot, 8.9)) < 0.5 ? 1.0 : -1.0;
    float W = res1.x / unit;
    float open = h < 0.5 ? 0.30 : 0.47; // of the width: gaps between the giant mushrooms
    // all in heights of the screen: x the way it goes, y up from the ground
    vec2 p = vec2(way > 0.0 ? f1.x : res1.x - f1.x, y1) / unit;
    float size = kind < 0.5 ? mix(0.55, 1.0, more(h, 53.7)) : mix(0.38, 0.68, more(h, 53.7));
    float d = 1.0, halo = 0.0, eyes = 0.0, sparks = 0.0;

    if (kind < 0.5) { // the strider
        float x = mix(-0.5 * size, W + 0.5 * size, s);
        p.x -= x;
        p /= size;
        x /= size;
        if (p.y > 0.99) return vec4(0.0);
        if (abs(p.x) > 0.5) return vec4(0.0);
        const float STRIDE = 0.20;
        float bh = 0.50 + 0.012 * sin(TAU * x / STRIDE * 2.0);
        vec2 b = p - vec2(0.0, bh);
        halo = 1.0 - dot(b, b) * 4.5;
        if (p.y < bh + 0.20 && abs(p.x) < 0.46) for (int i = 0; i < 6; i++) {
            float fi = float(i), o = (fi - 2.5) * 0.4; // from behind to the front
            vec2 st = footStep(x / STRIDE + fract(fi * 0.381));
            vec2 foot = vec2(o * 0.34 + STRIDE * st.x, 0.02 + 0.07 * st.y);
            vec2 hip = vec2(o * 0.05, bh);
            if (abs(p.x - 0.5 * (hip.x + foot.x)) > 0.5 * abs(hip.x - foot.x) + 0.05) continue;
            vec2 knee = vec2(mix(hip.x, foot.x, 0.60) + 0.05 * o, bh + 0.17 - 0.06 * abs(o) + 0.03 * st.y);
            if (p.y > bh - 0.01) d = min(d, limb(p, hip, knee, 0.0050, 0.0045));
            d = min(d, limb(p, knee, foot, 0.0055, 0.0016));
        }
        if (dot(b, b) < 0.02) {
        float hull = (length(b / vec2(0.072, 0.044)) - 1.0) * 0.044;
        hull = join(hull, length(b - vec2(0.066, -0.012)) - 0.024, 0.02);
        d = min(d, hull);
        // moss hanging from its belly
        float strand = floor(b.x / 0.012);
        if (abs(b.x) < 0.06 && b.y < 0.0)
            d = min(d, max(abs(b.x - (strand + 0.5) * 0.012 - 0.004 * sin(b.y * 40.0 + time * 0.9 + strand)) - 0.0016,
                           -b.y - 0.05 - 0.06 * hash(vec2(strand, 3.0))));
        eyes = max(0.0, 1.0 - length(b - vec2(0.078, -0.008)) / 0.0045)
             + max(0.0, 1.0 - length(b - vec2(0.064, -0.004)) / 0.0035);
        }
    } else { // the spider
        float H = res1.y / unit;
        p.x -= W * (way > 0.0 ? open : 1.0 - open) + 0.010 * sin(time * 0.55);
        float drop = 0.52 * size + mix(0.10, 0.34, more(h, 91.3)) + 0.015 * sin(time * 0.7);
        float hang = H + 0.26 * size - drop * (smoothstep(0.02, 0.34, s) - smoothstep(0.74, 0.98, s));
        p.y -= hang;
        p /= size;
        if (abs(p.x) > 0.27 || p.y < -0.26) return vec4(0.0);
        halo = 1.0 - 14.0 * dot(p, p);
        d = p.y > 0.0 ? abs(p.x) - 0.0013 / size : 1.0; // the thread
        if (p.y < 0.26) {
            // head down; it turns a little on its thread
            p.x /= 0.86 + 0.14 * cos(time * 0.31);
            vec2 m = vec2(abs(p.x), p.y);
            float sd = p.x < 0.0 ? 0.0 : 1.7;
            d = min(d, (length((m - vec2(0.0, 0.055)) / vec2(0.046, 0.060)) - 1.0) * 0.046);
            d = join(d, length(m - vec2(0.0, -0.018)) - 0.026, 0.014);
            for (int i = 0; i < 4; i++) {
                if (i < 2 ? m.y > 0.02 : m.y < -0.03) continue;
                float fi = float(i), o = fi / 3.0; // from the front pair to the last
                float tw = 0.010 * sin(time * (0.7 + 0.23 * fi) + fi * 2.1 + sd);
                vec2 knee = vec2(mix(0.085, 0.105, sin(o * PI)) + tw, mix(-0.105, 0.125, o) + tw);
                vec2 tip = vec2(mix(0.060, 0.120, sin(o * PI)) + 0.04 * o + 2.0 * tw, mix(-0.225, 0.225, o) - tw);
                if (i == 1 || i == 2) tip.x += 0.060;
                d = min(d, min(limb(m, vec2(0.014, -0.022 + 0.012 * o), knee, 0.0065, 0.0050), limb(m, knee, tip, 0.0050, 0.0012)));
            }
            eyes = max(0.0, 1.0 - length(m - vec2(0.008, -0.034)) / 0.0062) + 0.7 * max(0.0, 1.0 - length(m - vec2(0.016, -0.026)) / 0.0046);
            sparks = max(0.0, 1.0 - length((m - vec2(0.0, 0.060)) * vec2(1.0, 0.5 + 8.0 * m.x)) / 0.010);
        }
    }
    // a shadow against the mist that glows faintly around it
    c += HAZE * 0.075 * pow2(clamp(halo, 0.0, 1.0));
    // a little out of focus, the spider more
    float soft = (kind > 0.5 ? 0.0042 : 0.0028) * unit;
    d *= unit * size;
    float cover = 1.0 - smoothstep(-soft, soft, d);
    float rising = smoothstep(0.0, 0.16, y1 / unit); // its feet lost in the mist
    vec3 shade = vec3(0.005, 0.014, 0.024) + HAZE * 0.045 * smoothstep(-5.0, 0.0, d);
    cover *= 0.40 + 0.48 * rising;
    return vec4(shade * cover + vec3(0.62, 0.95, 0.80) * min(eyes * 1.5, 0.75) + vec3(0.12, 0.42, 0.44) * sparks * 0.5, cover);
}

// far: what drifts behind the giant mushrooms (premultiplied; lights with no
// coverage), hidden by them as the creature is.
vec3 glade(vec2 f1, vec2 res1, float y1, float time, vec4 far) {
    vec2 uv = f1 / res1;
    float H = res1.y;
    // through the three colors, at the top, the middle and the bottom
    vec3 c = mix(mix(DUSK_TOP, DUSK_MID, 2.0 * uv.y), mix(DUSK_MID, DUSK_LOW, 2.0 * uv.y - 1.0), uv.y);
    vec2 dm = f1 - lightCenter(res1);
    c += HAZE * 0.13 * pow2(1.0 / (1.0 + 4.0 * dot(dm, dm) / (H * H)));

    float unit = min(H, 0.8 * res1.x); // their size, in a narrow window by its width
    // the creature is drawn last, where no giant mushroom hides it: these let
    // the mist through, but nothing that stands behind them
    vec4 beast = CREATURES ? creatures(c, f1, res1, y1, unit, time) : vec4(0.0);
    float seen = 1.0;
    if (GIANTS && y1 < 0.69 * unit) {
        // mist along the ground, around their feet
        c = mix(c, vec3(0.036, 0.118, 0.138), 0.42 * pow2(1.0 - y1 / (0.69 * unit)));
        for (int i = 0; i < GIANT_COUNT; i++) {
            vec4 G = STAND[i];
            float gx = f1.x - G.x * res1.x;
            if (abs(gx) > (1.2 * G.z + 0.25 * G.y) * unit || y1 > (G.y + G.z * max(G.w + 0.2, 1.2)) * unit) continue;
            vec4 B = BUILD[i];
            float tall = G.y * unit, R = G.z * unit;
            vec2 e = vec2(gx, y1 - tall) / R; // from the cap, in its radii
            float v = min(y1 / tall, 1.0);
            e.x -= B.y * tall / R * v * v; // the stem bends as it rises
            float ax = abs(e.x);
            if (ax > (e.y < -1.2 ? 0.6 : 1.2) || e.y > max(G.w + 0.2, 1.2)) continue;
            float near = B.w, fi = float(i);
            vec3 glow = GIANT_GLOW[i];
            vec3 body = mix(vec3(0.034, 0.086, 0.110), vec3(0.016, 0.046, 0.062), near);
            float solid = mix(0.60, 0.94, near) * min(1.0, 0.1 + 2.2 * v); // out of the mist
            float soft = mix(6.0, 15.0, near); // how sharp, the near ones more
            vec3 behind = c;
            float pulse = 0.75 + 0.25 * sin(TAU * (9.0 + 2.0 * fi) * time / LOOP + fi * 2.1);
            // the taller, the more from below it is seen: the underside an
            // ellipse, the cap over its near edge, drawn in toward its top
            float view = 0.06 + 0.36 * G.y;
            if (e.y > -1.2) {
                float round1 = length(vec2(e.x, e.y / view));
                float under = smoothstep(0.0, 1.0, 0.5 + (1.0 - round1) * 0.6 * soft);
                float up = max(e.y, 0.0) / G.w;
                // the cap takes over exactly where the underside lets go along
                // the rim, so the two are one surface with no seam to see through
                float cap = smoothstep(0.0, 1.0, 0.5 + (1.0 - length(vec2(e.x * (1.0 + B.x * up), up))) * soft)
                          * (1.0 - under) * smoothstep(0.0, 1.0, 0.5 + e.y * soft);
                float head = under + cap;
                if (head > 0.0) {
                    // darker around the stem, where it grows in
                    float shut = 1.0 - 0.60 * smoothstep(3.4 * B.z, 0.8 * B.z, round1);
                    vec3 below = body + glow * (pulse * (0.56 - 0.36 * ax) * shut);
                    vec3 above = body + glow * (0.09 + 0.22 * up + 0.10 * e.x * up);
                    c = mix(c, mix(below, above, cap / head), head * solid);
                    seen *= 1.0 - head;
                }
            }
            // The stem stands before the underside's far half and grows into
            // its middle, so it hides what is drawn there already.
            if (e.y < 0.1) {
                float wide = B.z * (0.72 + 0.28 * v * v + 0.7 * pow2(1.0 - v) // thicker at its foot
                                    + 0.35 * smoothstep(-0.22, 0.0, e.y)); // and where it meets the cap
                float top = 0.35 * view * sqrt(max(0.0, 1.0 - pow2(min(ax / wide, 1.0)))); // round
                float stem = smoothstep(0.0, 1.0, 0.5 + (wide - ax) * soft) * smoothstep(0.0, 1.0, 0.5 + (top - e.y) * 2.0 * soft);
                // lit by the cap above, less right below it
                float lit = (0.10 + 0.26 * v * v) * (0.8 + 0.22 * e.x / wide) * (1.0 - 0.35 * smoothstep(-0.30, 0.0, e.y));
                c = mix(c, mix(behind, body + glow * lit, solid), stem);
                seen *= 1.0 - stem * min(1.0, 4.0 * v);
            }
            if (e.y < -1.2) continue; // down here only the stem
            // its light in the mist around
            c += glow * 0.10 * pulse * solid * pow2(max(0.0, 1.0 - 0.7 * dot(e, e)));
        }
    }

    c = c * (1.0 - beast.a * seen) + beast.rgb * seen;
    c = c * (1.0 - far.a * seen) + far.rgb * seen;

    if (SHAFTS) c += HAZE * 0.26 * shaft(f1, res1, time);

    // darker toward the floor, so that the plants there stand out
    return c * (1.0 - 0.47 * smoothstep(0.45, 0.97, uv.y));
}

// ---------- The great swallowtails (MOTHS) ----------
// Every now and then a blue one crosses the garden, sometimes two or three.
const float FLIGHT_EVERY = 100.0; // seconds, divides LOOP
const float FLIGHT = 27.0; // seconds one takes across

// A wing spread flat, seen at p, in wing lengths: x out from the body, y toward
// the head. Returns coverage, the wing's color in c.
float mothWing(vec2 p, float trail, float aa, out vec3 c) {
    c = vec3(0.0);
    float v = p.x;
    if (v < 0.0 || v > 1.05 || p.y > 0.8 || p.y < -1.05) return 0.0;
    // forewing: leading edge bowed forward, trailing edge hollow
    float lead = 0.08 + 0.66 * pow(v, 0.62) - 0.14 * v * v * v;
    float back = -0.05 + 0.62 * v * v - 0.06 * sin(v * 9.0) * v;
    float fore = min(lead - p.y, p.y - back) * 0.85;
    fore = min(fore, 1.0 - v);
    // hindwing: a rounded lobe, drawn out into a tail that trails behind
    vec2 q = p - vec2(0.30, -0.26);
    float hind = 0.34 - length(q * vec2(1.0, 0.92));
    float t = clamp((-p.y - 0.35) / 0.63, 0.0, 1.0);
    float mid = 0.36 + 0.10 * t + trail * t * t;
    float tail = mix(0.16, 0.035, smoothstep(0.0, 0.55, t)) + 0.035 * smoothstep(0.7, 0.95, t) - abs(v - mid);
    tail = min(tail, min(0.98 + p.y, -0.2 - p.y));
    float lobe = max(hind, tail);
    float cover = smoothstep(-aa, aa, max(fore, lobe));
    if (cover <= 0.0) return 0.0;

    bool front = fore > -aa;
    float edge = front ? fore : lobe;
    // veins fan out from the wing's root
    float a = front ? p.y / max(v, 0.05) : q.x / min(q.y - 0.30, -0.05);
    float vein = smoothstep(0.80, 1.0, abs(cos(a * (front ? 11.0 : 8.0)))) * smoothstep(0.1, 0.4, length(p));
    c = mix(vec3(0.20, 0.52, 0.98), vec3(0.40, 0.92, 0.98), smoothstep(0.1, 0.8, length(p)));
    c = mix(c, vec3(0.05, 0.08, 0.20), smoothstep(0.10, 0.05, edge) * 0.85);
    // pearls along the dark hem
    float pearl = smoothstep(0.55, 0.9, sin((front ? p.y * 1.5 + v : v * 1.4 - p.y) * 26.0));
    c += vec3(0.75, 0.90, 1.0) * pearl * smoothstep(0.015, 0.03, edge) * smoothstep(0.065, 0.045, edge) * 0.7;
    // the hindwing lies under the forewing, in its shade
    c *= (1.0 - 0.28 * vein) * (front ? 1.0 : 0.70 + 0.30 * smoothstep(0.0, 0.16, -fore));
    return cover;
}

vec4 greatMoths(vec2 f1, vec2 res1, float time, float aa) {
    float slot = floor(time / FLIGHT_EVERY), age = time - slot * FLIGHT_EVERY - 12.0;
    vec4 col = vec4(0.0);
    if (age < 0.0 || age > FLIGHT + 5.0) return col;
    float h = hash(vec2(slot, 77.1)), way = hash(vec2(slot, 5.3)) < 0.5 ? 1.0 : -1.0;
    float company = wrap(slot, 3.0); // one, two, one, one, three, one
    int count = company > 0.5 && company < 1.5 ? (slot < 3.0 ? 2 : 3) : 1;
    for (int i = 0; i < count; i++) {
        float fi = float(i), hi = hash(vec2(slot * 3.0 + fi, 12.9));
        float s = age - fi * 1.9; // the others follow
        float size = (i == 0 ? 46.0 : mix(24.0, 34.0, hi));
        float u = s / FLIGHT;
        if (u < 0.0 || u > 1.0) continue;
        // wandering across; every wing beat lifts it a little
        float run = (res1.x + 280.0) / FLIGHT;
        float k1 = 0.62 + 0.2 * hi, k2 = 1.43;
        float x = -140.0 + run * s + 46.0 * sin(k1 * s + hi * TAU);
        vec2 d = vec2(way > 0.0 ? f1.x - x : res1.x - f1.x - x, f1.y);
        float far = size * 2.0;
        if (abs(d.x) > far) continue;
        float beat = TAU * mix(0.95, 1.25, hi) * s + 1.4 * sin(0.9 * s);
        float y = res1.y * mix(0.24, 0.50, fract(h * 7.7 + fi * 0.21)) + 58.0 * sin(k2 * 0.5 * s + hi * 9.0) + 17.0 * sin(k2 * s)
                - size * 0.10 * cos(beat);
        d.y -= y;
        float dist = length(d);
        if (dist > far) continue;
        // the body points up and ahead, rocking as it flies
        float turn = 0.62 + 0.28 * cos(k1 * s + hi * TAU) + 0.12 * sin(k2 * s);
        vec2 ahead = vec2(sin(turn), -cos(turn)), side = vec2(ahead.y, -ahead.x);
        vec2 p = vec2(dot(d, side), dot(d, ahead)) / size;

        // Each wing is a plane hinged at the body, raised toward us by its
        // angle. We look from a little aside and behind, so a raised wing shows
        // shifted, the two unlike each other, and what is near us is larger.
        float lift = 0.42 + 0.78 * sin(beat) * (0.70 + 0.30 * sin(0.7 * s));
        float roll = 0.42 + 0.20 * sin(k1 * s + hi * 5.0); // how far aside
        for (int w = 0; w < 2; w++) {
            float sgn = w == 0 ? 1.0 : -1.0; // the one leaning away from us first
            float v = 0.5, up = 0.0, wide = 1.0, ang = lift;
            // the tips lag behind the beat: the angle changes along the wing
            for (int k = 0; k < 2; k++) {
                ang = lift - 0.34 * cos(beat) * v * v;
                up = sin(ang);
                wide = sgn * cos(ang) - roll * up;
                wide = (wide < 0.0 ? -1.0 : 1.0) * max(abs(wide), 0.05);
                v = clamp(p.x / (wide + 0.28 * p.x * up), -0.1, 1.2);
            }
            if (v <= 0.0 || v > 1.05) continue;
            float z = v * up;
            vec3 wc;
            float cover = mothWing(vec2(v, p.y * (1.0 - 0.28 * z) - 0.30 * z), 0.10 * sin(beat - 1.2) - 0.05,
                                   1.4 * aa / (size * mix(abs(wide), 1.0, 0.5)), wc);
            if (cover <= 0.0) continue;
            // moonlight from the upper right; a glint as the scales catch it
            float lit = 0.5 + 0.5 * dot(vec2(-sgn * up, cos(ang)), vec2(0.60, 0.80) * vec2(way * side.x < 0.0 ? -1.0 : 1.0, 1.0));
            wc *= 0.30 + 0.66 * lit * lit;
            wc *= 1.0 + 0.45 * pow2(max(0.0, 1.0 - 4.0 * abs(lit - 0.90 - 0.10 * (v - 0.5))));
            // its underside, duller
            if (wide * sgn < 0.0) wc = mix(wc, vec3(0.09, 0.15, 0.27), 0.6);
            // darker toward the body, between the raised wings
            wc *= 1.0 - 0.45 * max(up, 0.0) * smoothstep(0.45, 0.0, v);
            col = over(col, wc, cover * 0.96);
        }
        // furry round body, feathered antennae
        float bx = p.x / 0.075;
        float body = length(vec2(bx, (p.y + 0.06) / 0.30));
        float ap = p.y - 0.22, ax = abs(p.x) - 0.04 - 0.55 * ap * ap - 0.32 * ap;
        float ant = ap > 0.0 && ap < 0.26 ? 1.0 - smoothstep(0.010, 0.010 + 2.0 * aa / size, abs(ax) - 0.03 * sin(ap / 0.26 * PI) * (0.5 + 0.5 * sin(ap * 150.0))) : 0.0;
        const vec3 FUR = vec3(0.30, 0.42, 0.70);
        col = over(col, FUR * 0.8, ant * 0.8);
        col = over(col, FUR * (0.35 + 0.85 * sqrt(max(0.0, 1.0 - pow2(0.8 * bx - 0.3)))) * (0.86 + 0.14 * sin(p.y * 60.0)),
                   1.0 - smoothstep(0.85, 1.15, body));
    }
    // no light of their own: dim in the dark, bright where a shaft falls on them
    if (col.a > 0.0) col.rgb *= SHAFTS ? 0.63 + 1.05 * smoothstep(0.02, 0.38, shaft(f1, res1, time)) : 0.75;
    return col;
}

// The whole scene at f1, opaque.
vec3 garden(vec2 f1, vec2 res1, float time, float aa) {
    float y1 = res1.y - f1.y; // 1x pixels above the bottom edge
    // The boughs, dark in front of everything: where they cover it nothing else shows
    const vec3 BOUGH = vec3(0.005, 0.013, 0.021);
    float shade = BOUGHS ? boughs(f1, res1, time) : 0.0;
    if (shade > 0.995) return BOUGH;

    vec4 plant = vec4(0.0);
    vec3 light = vec3(0.025, 0.075, 0.070) * pow2(max(0.0, 1.0 - y1 / 130.0)); // mossy ground mist

    // 1. The great swallowtails, behind the plants
    if (MOTHS) plant = greatMoths(f1, res1, time, aa);

    // 2. Bottom garden bed: six distinct species, each growing, blooming and going
    float hScale = clamp(res1.y / 500.0, 0.76, 1.0); // larger plants cost more: they cover more
    if (FLORA && y1 < 246.0 * LARGE_SIZE.y * hScale) {
        float s0 = floor(f1.x / SLOT);
        // the slots beside this one, and the next on the nearer side: only a
        // large plant reaches over from there
        float first = fract(f1.x / SLOT) < 0.5 ? -2.0 : -1.0;
        for (int i = 0; i < 4; i++) {
            float s = s0 + first + float(i);
            vec2 seed;
            float gen, luck;
            float phase = slotCycle(s, time, seed, gen, luck);
            // the whole plant larger or smaller, by drawing it in its own pixels
            float z = more(luck, 137.3) - (1.0 - LARGE);
            float size = z < 0.0 ? mix(1.0, SMALLEST, -z / (1.0 - LARGE)) : mix(LARGE_SIZE.x, LARGE_SIZE.y, z / LARGE);
            if (abs(s - s0) > 1.5 && size < 1.001) continue;
            float yp = y1 / size;
            float fullH = mix(110.0, 178.0, luck) * hScale;
            // Not above what its species reaches, nor, with its glow, above
            // what it has grown so far: before any other math
            int sp = int(wrap(s + gen, 6.0) + 0.5);
            float maxY = sp == 4 ? (min(fullH * 0.64, 88.0) * 1.15 + 64.0)
                       : (sp == 3 ? fullH * 0.84 + 62.0
                       : (sp == 1 ? fullH * 1.35 : fullH * 1.12 + 38.0));
            if (yp > maxY) continue;
            vec4 life = lifeAt(phase, luck);
            if (life.x < 0.02 || yp > 2.6 * life.x * fullH + 46.0) continue;
            // near its slot's middle, as no plant shows past the slots looked at here
            float rootX = (s + 0.34 + 0.32 * more(luck, 47.9)) * SLOT;
            vec2 q = vec2((f1.x - rootX) / size, yp);
            // a withering plant slumps: lower, and over to one side
            q.y /= 1.0 - 0.45 * life.w;
            q.x -= (more(luck, 71.3) < 0.5 ? -0.55 : 0.55) * life.w * q.y * q.y / fullH;
            // no higher than it has grown so far, with its glow
            if (q.y > min(maxY, 2.6 * life.x * fullH + 46.0)) continue;
            float maxX = sp == 4 ? 90.0 : (sp == 3 ? fullH * 0.72 + 46.0 : fullH * 0.98 + 44.0);
            if (abs(q.x) > maxX) continue;

            float sway = plantSway(rootX, time);
            vec4 pCol;
            if (sp == 0) pCol = speciesFern(q, fullH, seed, phase, life, sway, time, aa / size, light);
            else if (sp == 1) pCol = speciesShrub(q, fullH * 1.05, seed, phase, life, sway, time, aa / size, light);
            else if (sp == 2) pCol = speciesBellflower(q, fullH * 1.02, seed, phase, life, sway, time, aa / size, light);
            else if (sp == 3) pCol = speciesLotus(q, fullH * 0.82, seed, phase, life, sway, time, aa / size, light);
            else if (sp == 4) pCol = speciesMushrooms(q, fullH, seed, phase, life, sway, time, aa / size, light);
            else pCol = speciesBroadleaf(q, fullH * 0.90, seed, phase, life, sway, time, aa / size, light);
            plant = overPm(plant, pCol);
        }
    }

    // 3. Twisting climbing vines up both side margins + airy wisteria in upper corners
    if (VINES) {
        if (f1.x < 124.0 || f1.x > res1.x - 124.0) {
            float right = f1.x > 0.5 * res1.x ? 1.0 : 0.0;
            vec2 seed;
            float gen, luck;
            float phase = slotCycle(-10.0 - right, time, seed, gen, luck);
            float fullH = res1.y * mix(0.68, 0.88, luck);
            float xIn = right > 0.5 ? res1.x - SIDE_X - f1.x : f1.x - SIDE_X;
            vec4 life = lifeAt(phase, luck);
            if (y1 < fullH * life.x + 38.0) {
                float sway = plantSway(right > 0.5 ? res1.x - SIDE_X : SIDE_X, time) * (right > 0.5 ? -1.0 : 1.0);
                plant = overPm(plant, marginVine(vec2(xIn, y1), fullH, seed, phase, life, sway, time, aa, light));
            }
        }
        // Airy wisteria strands framing the upper-left and upper-right corners
        if (f1.y < 185.0 * hScale && (f1.x < 0.16 * res1.x + 58.0 || f1.x > 0.86 * res1.x - 58.0)) {
            for (int w = 0; w < 4; w++) {
                float axFrac = w == 0 ? 0.035 : (w == 1 ? 0.095 : (w == 2 ? 0.925 : 0.975));
                float ax = axFrac * res1.x;
                if (abs(f1.x - ax) > 58.0) continue;
                vec2 seed;
                float gen, luck;
                float phase = slotCycle(-30.0 - float(w), time, seed, gen, luck);
                float fullL = mix(72.0, 142.0, luck) * hScale * ((w == 1 || w == 2) ? 0.78 : 1.0);
                vec4 life = lifeAt(phase, luck);
                if (f1.y > fullL * life.x + 34.0) continue;
                plant = overPm(plant, hangingWisteria(vec2(f1.x - ax, f1.y), fullL, seed, phase, life,
                                                      plantSway(ax, time), time, aa, light));
            }
        }
    }

    // 4. Foreground swaying grass, feathery seed plumes along bottom edge
    if (GRASS && y1 < 66.0) plant = overPm(plant, grass(f1, y1, time, aa, light));

    // 5. Falling petals, the far ones behind the giant mushrooms
    vec4 far = vec4(0.0);
    if (PETALS) {
        bool behind;
        vec4 petal = petals(f1, time, aa, behind);
        if (behind) far = petal;
        else plant = overPm(plant, petal);
    }

    // 6. Rising spores (far back), fireflies, small moths & dew glints
    if (FIREFLIES) {
        vec3 farLight;
        light += drifters(f1, res1, y1, time, aa, farLight);
        far.rgb += farLight;
    }

    // The glade behind it all
    vec3 back = GLADE ? glade(f1, res1, y1, time, far)
                      : mix(DUSK_TOP, DUSK_LOW, f1.y / res1.y) * (1.0 - far.a) + far.rgb;
    return mix(back * (1.0 - PLANTS * plant.a) + plant.rgb * PLANTS + light, BOUGH, shade);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec4 src = texel(fragCoord);
    vec3 col0 = overBackground(src);
    float ink = inkOf(col0);
    float dark = 1.0 - smoothstep(0.35, 0.6, dot(iBackgroundColor, vec3(0.299, 0.587, 0.114)));
    // what shows of the garden here: all of it behind empty cells, behind
    // letters' soft edges what they leave; opaque panels close to the
    // background's color count as background
    float share = (src.a > 0.999 ? 1.0 - ink : 1.0 - src.a) * dark;
    if (share <= 0.0) {
        fragColor = vec4(col0, 1.0);
        return;
    }

    vec2 res = iResolution.xy;
    float ps = pixelScale();
    vec2 f1 = fragCoord / ps; // sizes are in pixels of a 1x screen
    vec2 res1 = res / ps;
    float aa = 0.7 / ps; // edges as sharp as the screen allows
    float time = mod(iTime, LOOP);

    vec3 col = garden(f1, res1, time, aa);
    // beside letters (eight pixels a seam's width away, and fainter eight
    // further out) the garden steps back; where it is dark anyway there is
    // nothing to hide. Short of the bright plants, where the seam shows
    // little, four pixels and no outer edge, and none where it would change
    // less than a level: the same look for a fraction of the reads.
    float bright = max(col.r, max(col.g, col.b));
    float fade = smoothstep(SEAM_FROM.x, SEAM_FROM.y, bright);
    if (bright > SEAM_FROM.x && (bright - SEAM_DARK) * fade > 1.0 / 255.0) {
        bool diagonals = bright > SEAM_OUTER;
        int rings = bright > SEAM_OUTER ? 2 : 1;
        float seam = ink;
        for (int ring = 0; ring < rings; ring++) {
            float sd = max(1.0, floor((ring == 0 ? SEAM : SEAM_FADE) * ps + 0.5));
            float near = max(max(inkOf(overBackground(texel(fragCoord + vec2(sd, 0.0)))),
                                 inkOf(overBackground(texel(fragCoord - vec2(sd, 0.0))))),
                             max(inkOf(overBackground(texel(fragCoord + vec2(0.0, sd)))),
                                 inkOf(overBackground(texel(fragCoord - vec2(0.0, sd))))));
            if (diagonals && near < 0.999) {
                float dg = max(1.0, floor(0.72 * sd + 0.5)); // the diagonals, about as far
                near = max(near, max(max(inkOf(overBackground(texel(fragCoord + vec2(dg, dg)))),
                                         inkOf(overBackground(texel(fragCoord - vec2(dg, dg))))),
                                     max(inkOf(overBackground(texel(fragCoord + vec2(dg, -dg)))),
                                         inkOf(overBackground(texel(fragCoord - vec2(dg, -dg)))))));
            }
            seam = max(seam, ring == 0 ? near : 0.6 * near);
            if (seam > 0.999) break;
        }
        col *= mix(1.0, min(1.0, SEAM_DARK / bright), seam * fade);
    }
    col += (fract(52.9829189 * fract(dot(fragCoord, vec2(0.06711056, 0.00583715)))) - 0.5) / 255.0; // against banding in the mist
    // letters as they were drawn; what is left of the pixel the garden
    vec3 text = src.a > 0.999 ? col0 * (1.0 - share) : src.rgb + iBackgroundColor * (1.0 - src.a) * (1.0 - dark);
    fragColor = vec4(clamp(text + col * share, 0.0, 1.0), 1.0);
}
