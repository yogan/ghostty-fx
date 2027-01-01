// ghostty-fx: Singularity
// ghostty-fx-font: Space Mono; 2x 16.5 pt; 1x 21.5 pt; cask font-space-mono
// ghostty-fx-theme: themes/singularity
// ghostty-fx-accent: orange
// ghostty-fx-config: adjust-cell-height = 12%
// ghostty-fx-cursor: cursor/probe.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code 7ed0cb3f; see fx/README.md, Battery cost):
// external 0.49 W; built-in 2.76 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured; built-in not measured.
// No marked text: what the apps mark looks as any other. Instead the hole bends
// the text itself, a little, where it passes in front of it, and shifts its color
// toward the gas's, which drifts slowly, once around in ten minutes.
// A black hole behind the terminal, after Gargantua in Interstellar as it
// would truly look: figure 15c of James, von Tunzelmann, Franklin & Thorne,
// "Gravitational lensing by spinning black holes in astrophysics, and in the
// movie Interstellar" (2015, arXiv:1502.03808). A thin, cool disk seen from
// a few degrees above its plane: light from its far side
// is bent over the shadow into an arch, light from its underside into a
// smaller one below, and the near side passes in front. Its left side comes
// toward us, so it is brighter and bluer; the right recedes into a dim ember.
// The film left that asymmetry out and added glare; here it keeps the disk
// dark enough to read on. Far galaxies and stars drift by behind, and stretch
// into arcs and rings around the hole. The disk's images are fits to light
// rays traced around a Schwarzschild hole (see directB and underB). The gas turns
// far too fast for a hole this size, so that it shows. The scene
// is opaque and darkens behind text. The cursor is a probe (cursor/probe.glsl)
// that bends the starlight near it and sends out pings.

const bool DISK = true; // the accretion disk and its lensed images
const bool DEBRIS = true; // the soft, torn fleece of gas beyond the disk's rim
const bool CORE = true; // the glowing thickness of the disk, seen from its side
const bool PHOTON_RING = true; // the hairline of light that circled the hole
const bool CLUMPS = true; // hot clumps that orbit, spiral in and go out with a flash
const bool SPIRAL = true; // a two-armed wave turning through the disk
const bool OUTBURST = true; // now and then a flare running outward through the disk
const bool EINSTEIN_RING = true; // a star passing right behind the hole, for a moment a ring
const bool GALAXIES = true; // the galaxies drifting by, bent around the hole
const bool LENSED_STARS = true; // the starfield behind
const bool TEXT_BEND = true; // text bent by the hole
const bool TEXT_SHIFT = true; // and shifted in color and brightness, as the gas is
const bool CURSOR_LENS = true; // the probe's miniature lens and pings

const float LOOP = 600.0;
const float TAU = 6.2831853;
const float EINSTEIN2 = 1.9 * 1.9; // the Einstein ring, squared, in shadow radii
const float BEND = 0.125; // how far text bends: its magnification at the center
const float BEND_REACH2 = 2.5 * 2.5; // where the bending of text ends, squared
const float FLOW = 0.65; // how evenly the far side's motion spreads along the arches
const float ORBIT = 16.0; // turns in LOOP at radius 1: the gas's speed
const float R_IN = 0.885; // the disk's edges, 4.6 M and 19.5 M, in shadow radii
const float R_OUT = 3.753;
const float EXPOSURE = 0.60; // the disk's: text over it stays readable
const vec3 BLACK = vec3(0.0016, 0.0019, 0.0032);
const vec3 PROBE = vec3(0.28, 0.78, 1.0);

// As in the other presets; both axes use the scale of the cursor's font.
// A letter's width and line height, in em.
const vec2 FONT_EM = vec2(0.612, 1.481);
const float CURSOR_HEIGHT_1X = 18.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

const float SIDE_MAX = 0.5; // most text to both sides the cursor pass hands on
const float SHADE = 12.0; // the darkness along words: enough to read, and the disk still shines
const float THIN = 0.015; // less text around than this darkens nothing

// Hash without sine (Dave Hoskins).
vec3 hash3(vec2 p) {
    vec3 n = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
    n += dot(n, n.yxz + 33.33);
    return fract((n.xxy + n.yzz) * n.zyx);
}

float sq(float x) { return x * x; }
float gauss(float x) { return exp(-x * x); }

// The sky's cells repeat every `period` columns, so its drift can wrap. (Half
// a cell in: a GPU's mod of an exact multiple can give the period, not 0.)
vec3 skyCell(vec2 id, float period) {
    return hash3(vec2(floor(mod(id.x + 0.5, period)), id.y + 40.0));
}

vec3 stars(vec2 p, float aa, float turn) {
    const float CELL = 0.17;
    vec2 grid = p / CELL;
    vec3 h = skyCell(floor(grid), 180.0);
    if (h.x > 0.64) return vec3(0.0);
    vec2 v = (fract(grid) - mix(vec2(0.23), vec2(0.77), h.yz)) * CELL;
    float d2 = dot(v, v);
    if (d2 > 0.037 * 0.037) return vec3(0.0);
    float bright = sq(1.0 - h.x / 0.64);
    float w2 = sq(0.0034 + 0.006 * bright) + aa * aa * 0.42;
    float twinkle = 0.87 + 0.13 * cos(turn * floor(55.0 + 29.0 * h.z) + TAU * h.y);
    vec3 tint = mix(vec3(0.50, 0.69, 1.0), vec3(1.0, 0.69, 0.41), smoothstep(0.62, 1.0, h.z));
    return tint * twinkle * (0.045 + 0.50 * bright * bright)
         * exp(-d2 / w2) * (1.0 - smoothstep(0.00090, 0.00136, d2));
}

// One galaxy to a cell at most, gathered in clusters with voids between; most
// are small and faint. Ellipticals, edge-on disks and ragged spirals. Where
// the lens squeezes the sky, it does the stretching.
vec3 galaxies(vec2 p, float cell, float period, float aa) {
    vec2 grid = p / cell;
    vec2 id = floor(grid);
    vec3 h = skyCell(id + 7.0, period);
    float cluster = skyCell(floor(id / 3.0) + 70.0, period / 3.0).x;
    if (h.x > 0.16 + 0.70 * cluster * cluster) return vec3(0.0);
    vec2 v = fract(grid) - 0.5 - 0.45 * (h.zy - 0.5);
    float d2 = dot(v, v);
    if (d2 > 0.075) return vec3(0.0);
    vec3 k = skyCell(id + 31.0, period);
    float size = 0.018 + 0.056 * k.z * k.z * k.z;
    if (d2 > 25.0 * size * size) return vec3(0.0);
    float th = TAU * k.x;
    vec2 a = vec2(cos(th), sin(th));
    v = vec2(dot(v, a), dot(v, vec2(-a.y, a.x)));
    float kind = fract(k.x * 7.0 + k.y * 3.0);
    float flatness = kind < 0.35 ? 0.55 + 0.4 * k.y : kind < 0.60 ? 0.13 : 0.35 + 0.6 * k.y;
    float blur = aa / cell; // keeps the small ones from flickering
    vec2 w = vec2(size, size * flatness);
    vec2 wide = sqrt(w * w + blur * blur);
    vec2 q = v / wide;
    float rho = length(q);
    float fade = (w.x * w.y) / (wide.x * wide.y) * (1.0 - smoothstep(0.035, 0.075, d2)) * smoothstep(5.0, 3.0, rho);
    float bright = fade * (0.45 + 0.95 * h.y * h.y);
    vec3 warm = mix(vec3(1.0, 0.80, 0.58), vec3(1.0, 0.60, 0.38), k.y);
    if (kind < 0.35) return warm * (bright * 0.75 * exp(-2.2 * sqrt(rho * rho + 0.04)));
    vec3 young = mix(vec3(0.38, 0.58, 1.0), vec3(0.88, 0.70, 0.86), fract(h.y * 5.0));
    float light = exp(-1.3 * rho);
    if (kind > 0.60) {
        // arms of uneven length and width, broken into knots
        float turn = atan(q.y, q.x);
        float ragged = sin(3.0 * turn + 9.0 * h.x + 2.0 * rho) + sin(5.0 * turn - 3.7 * rho + th);
        float arms = 0.5 + 0.5 * cos(2.0 * turn + (k.y > 0.5 ? 4.6 : -3.6) * log(rho + 0.5) + 0.22 * ragged);
        arms *= 0.75 + 0.25 * cos(turn + th) + 0.10 * ragged;
        light *= mix(0.28 + 1.2 * max(arms, 0.0), 0.75, smoothstep(0.15, 0.6, blur / size));
    }
    return bright * (young * light + warm * 0.75 * exp(-4.0 * dot(v, v) / (size * size * 0.30 + blur * blur)));
}

// Where the disk's edges (x inner, y outer) appear, in shadow radii from the
// center: the impact parameter of the ray that meets that radius after an
// angle psi around the hole (c and s its cosine and sine), fitted to traced
// rays within 2%. directB for the first half turn, the disk's top face, and
// underB for the second, its underside; in between, radius grows almost
// evenly with the impact parameter.
vec2 directB(float c, float s) {
    float k = 1.0 - c;
    return s * (vec2(0.6694, 3.0206) + c * (vec2(0.3457, 1.0349) - c * vec2(0.1122, 0.2480)))
         + k * k * (vec2(0.5087, 1.3659) - k * vec2(0.1143, 0.4378));
}

vec2 underB(float c, float s) {
    return 1.0 + exp(vec2(-2.6359, -0.5862) - c * vec2(1.1232, 1.3666)
                     - c * c * vec2(0.5016, 0.7724) + s * vec2(0.7727, 1.5100));
}

// Where the gas of a turn a around the disk is seen: the direction from the
// center, y up. Seen this flat, the arch is a sliver of the far side, hugely
// magnified: what orbits there would cross it in a blink. Spread the far side
// along it instead (FLOW), so that the gas visibly streams over the hole, and
// ever less toward the tips, where it rounds them as it should. The arch's
// shape stays as traced.
vec2 orbitDir(float a, float tilt) {
    float c = -cos(TAU * a);
    return normalize(vec2(sin(TAU * a), tilt * c + (FLOW - tilt) * c * c * max(c, 0.0)));
}

// And back: the turn seen at a point, by Newton's method on its tangent, and,
// in y, how many turns a step up the screen covers: many at the tips.
vec2 orbitTurn(vec2 p, float tilt) {
    float x = tilt * p.x;
    if (p.y <= 0.0) return vec2(atan(x, -p.y), abs(x) / (x * x + p.y * p.y)) / TAU;
    float y = max(p.y, 1e-3);
    x = abs(p.x) / y;
    float n = max(tilt * x, sqrt(max(pow((FLOW - tilt) * x, 0.6667) - 1.0, 0.0)));
    for (int i = 0; i < 4; i++) {
        float m = 1.0 + n * n;
        n -= (n * m - x * (tilt * m + FLOW - tilt)) / (m + 2.0 * n * (n - x * tilt));
    }
    float m = 1.0 + n * n;
    float rate = x * (tilt * m + FLOW - tilt) / (m * y * (m + 2.0 * n * (n - x * tilt)));
    return vec2(atan(p.x < 0.0 ? -n : n, -1.0), rate) / TAU;
}

// How closely the orbits beyond the rim are drawn together: over the hole they
// join the arch's strands, toward the tips they fan out.
float gather(float a) { return 1.0 - 0.82 * smoothstep(0.0, 0.70, -cos(TAU * a)); }

// The gas's streaks: rings of their own, each with lumps along it that travel
// at the ring's orbital speed. Whole turns in LOOP, so they survive its wrap.
float ring(float id, float a, float lumps, float t) {
    float turns = floor(ORBIT / id + 0.5);
    vec2 h = hash3(vec2(floor(id * 97.0 + 0.5), lumps)).xy;
    float x = (a + h.x - turns * t / LOOP) * lumps;
    float i = floor(x);
    float f = x - i;
    vec2 n = fract(sin(mod(vec2(i, i + 1.0) + 0.5, lumps) * 12.9898 + h.y * 78.233) * 437.5453);
    return mix(n.x, n.y, f * f * (3.0 - 2.0 * f)) * (0.45 + 0.55 * h.y);
}

float streaks(float rho, float a, float rings, float lumps, float t) {
    float x = rho * rings;
    float i = floor(x);
    float f = x - i;
    return mix(ring(i / rings, a, lumps, t), ring((i + 1.0) / rings, a, lumps, t),
               f * f * (3.0 - 2.0 * f));
}

// Soft noise, repeating every `period` cells in x.
float fluff(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    vec2 x = mod(vec2(i.x, i.x + 1.0) + 0.5, period);
    vec4 h = fract(sin(x.xyxy * 12.9898 + (i.y + vec4(0.0, 0.0, 1.0, 1.0)) * 78.233) * 437.5453);
    return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// The gas's two colors, receding and approaching. They drift once in LOOP, out
// of step: ember from rose to gold, blue from violet to teal.
vec3 ember, azure;
void tune(float turn) {
    ember = vec3(1.0, 0.57 + 0.10 * sin(turn), 0.35 - 0.12 * sin(turn));
    azure = vec3(0.56 - 0.07 * cos(turn), 0.76 + 0.05 * cos(turn), 1.0 - 0.04 * max(cos(turn), 0.0));
}

// The gas's color by its shift: an ember receding, blue-white approaching.
vec3 warmth(float g) {
    vec3 heat = mix(ember, vec3(1.0, 0.85, 0.71), smoothstep(0.45, 0.85, g));
    return mix(heat, azure, smoothstep(0.80, 1.12, g));
}

// The disk is made of grains: short dashes along the orbit, each in a ring of
// its own. Where the gas is thin only the odd one is left.
float grains(float rho, float a, float rings, float lumps, float share, vec2 footprint, float t) {
    float x = rho * rings;
    float i = floor(x);
    float f = 2.0 * (x - i) - 1.0;
    float n = ring(i / rings, a, lumps, t) * (1.0 - 0.8 * f * f);
    float cut = 0.62 * (1.0 - share);
    float dash = smoothstep(cut - 0.05, cut + 0.34, n) * (0.50 + 1.9 * n);
    return mix(dash, 0.85 * share, max(smoothstep(0.30, 0.80, footprint.x * 1.6 * rings),
                                         smoothstep(0.20, 0.60, footprint.y * lumps)));
}

// Two hot clumps at a time, each with a tail of sheared gas: born far out,
// they orbit ever faster as they sink, and flash as they go over the edge.
// Such flares are seen circling the Milky Way's own black hole.
float clumps(float rho, float a, float t) {
    float light = 0.0;
    for (int i = 0; i < 2; i++) {
        float x = t / 60.0 + 0.5 * float(i);
        float u = fract(x);
        float at = mix(2.75, 0.98, u * (0.45 + 0.55 * u));
        float d = (rho - at) / (0.08 + 0.07 * at);
        if (abs(d) > 2.6) continue;
        float born = hash3(vec2(mod(floor(x) + 0.5, 10.0), float(i) + 3.0)).x;
        float lag = fract(born + u * (1.2 + 1.5 * u) - a + 0.5) - 0.5;
        float trail = lag > 0.0 ? exp(-11.0 * lag) * smoothstep(0.5, 0.3, lag) : exp(-sq(lag * 32.0));
        light += gauss(d) * trail * smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.95, u)
               * (1.0 + 1.2 * smoothstep(0.80, 0.94, u));
    }
    return light;
}

// The gas at a radius (f from 0 to 1 across the disk) and turn a around it:
// its light and, in w, its cover. x is the screen's, for the Doppler shift;
// footprint is what a pixel spans, across and around.
vec4 gas(float f, float a, float x, vec2 footprint, float t) {
    float rho = mix(R_IN, R_OUT, f);
    float broad = streaks(rho, a, 4.0, 9.0, t);
    // strands wander, meet and part, and waver
    float waver = fluff(vec2((a - 8.0 * t / LOOP) * 38.0, rho * 5.0), 38.0);
    float strand = rho + 0.20 * (broad - 0.35) + 0.12 * (waver - 0.5);
    float fine = mix(streaks(strand, a, 19.0, 37.0, t), 0.36, smoothstep(0.02, 0.07, footprint.x));
    // dense inside; outward it thins into strands, then into loose grains
    float share = clamp(0.95 + 0.45 * broad + 0.55 * fine - 0.35 * f - 0.95 * f * f, 0.0, 1.0);
    share *= smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.93, f);
    float grain = 0.55 * grains(strand, a, 34.0, 170.0, share, footprint, t)
                + 0.55 * grains(strand + 0.37, a, 67.0, 310.0, share, footprint, t);
    float density = grain * (0.20 + 0.70 * broad + 1.5 * fine * fine);
    if (SPIRAL) density *= 0.40 + 1.5 * sq(0.5 + 0.5 * cos(2.0 * TAU * (a + 0.24 * rho - 14.0 * t / LOOP)));
    float hot = CLUMPS ? clumps(rho, a, t) : 0.0;
    if (OUTBURST) {
        // every 75 s, over 14 s, with a glow left behind the front
        float u = mod(t + 45.0, 75.0) / 14.0;
        float d = f - 1.15 * u;
        if (u < 1.0) density *= 1.0 + 1.5 * (1.0 - u) * exp(d > 0.0 ? -sq(d * 14.0) : 3.5 * d);
    }
    // Doppler and gravitational shift of gas on a circular orbit, and the
    // brightness that comes with it (Liouville: nu cubed)
    float g = sqrt(1.0 - 0.57735 / rho) / (1.0 + 0.43869 * x / (rho * sqrt(rho)));
    vec3 heat = warmth(g);
    vec3 light = heat * (density * g * g * g * (1.25 - 0.75 * f));
    // a clump's shift is softened, to follow it all the way around
    light += mix(heat, vec3(1.0, 0.93, 0.84), 0.45) * (hot * (0.15 + 1.25 * grain) * g * sqrt(g));
    return vec4(EXPOSURE * light, min(1.0, 1.4 * (density + hot * grain)));
}

// The gas beyond the disk's rim, a fleece of soft, torn flecks, and the glow of
// the disk's own thickness along its plane. Both ride the disk's orbits: noise
// is carried along the traced image of each orbit (f across the disk, a around
// it), so it leaves the arch, rounds the tip, crosses in front and returns
// over the hole with the strands beside it. Two carries take turns, each
// fading out before it is stretched too far. rgb and, in w, cover. y up.
vec4 fleece(vec2 p, float f, float a, float tilt, float t) {
    float wide = abs(p.x);
    float beyond = max(f - 1.0, 0.0) / gather(a); // stays the same along an orbit
    float rho = mix(R_IN, R_OUT, clamp(f, 0.0, 1.0) + beyond);
    float around = a - 4.0 * t / LOOP; // as the strands at the rim turn
    float wave = 0.65 * fluff(vec2(around * 13.0, rho * 1.5 + 5.0), 13.0)
               + 0.35 * fluff(vec2(around * 37.0, rho * 3.1), 37.0);
    float rim = 3.75 + 1.9 * wave; // torn
    float share = DEBRIS ? smoothstep(2.2, 3.5, rho) * smoothstep(rim, rim - 1.1, rho) : 0.0;
    float band = 0.0;
    if (CORE && wide > 1.0) {
        float thick = 0.050 + 0.045 * smoothstep(1.0, 3.2, wide) * (0.5 + wave);
        band = gauss((p.y + 0.035 + 0.05 * (wave - 0.5)) / thick)
             * smoothstep(1.0, 1.3, wide) * smoothstep(4.5, 2.2, wide + 0.9 * (0.5 - wave));
    }
    if (share < 0.01 && band < 0.01) return vec4(0.0);

    // Flecks lie along the stream: from the shoulders up over the hole in the
    // orbits' own coordinates; at the tips, where those fold, and in front level
    // and carried along.
    const float CARRY = 8.0; // seconds
    float over = smoothstep(0.06, 0.24, p.y / length(p));
    float level = 0.0, silk = 0.0, power = 0.0;
    if (over < 1.0) {
        for (int i = 0; i < 2; i++) {
            float x = t / CARRY + 0.5 * float(i);
            float u = fract(x);
            float w = 1.0 - abs(2.0 * u - 1.0);
            float was = a - ORBIT / (rho * LOOP) * CARRY * (u - 0.5);
            vec2 dir = orbitDir(was, tilt);
            float n = 1.0 / sqrt(dir.y * dir.y + tilt * tilt);
            vec2 b = directB(-dir.y * n, tilt * n);
            vec2 q = dir * mix(b.x, b.y, min(f, 1.0) + beyond * gather(was)) + 10.0
                   + 30.0 * hash3(vec2(floor(mod(floor(x) + 0.5, LOOP / CARRY)), 5.0 + float(i))).xy;
            level += w * (0.62 * fluff(q * vec2(15.0, 66.0), 4096.0) + 0.38 * fluff(q * vec2(34.0, 125.0), 4096.0) - 0.5);
            silk += w * fluff(q * vec2(6.0, 31.0), 4096.0);
            power += w * w;
        }
        level /= sqrt(power); // as lively in between as at either end
    }
    float along = 0.0;
    if (over > 0.0) {
        float lane = 34.0 * min(f, 1.0) + 17.0 * beyond + 1.2 * wave;
        along = 0.62 * fluff(vec2(around * 89.0, lane), 89.0) + 0.38 * fluff(vec2(around * 199.0, 2.1 * lane + 7.0), 199.0) - 0.5;
    }
    float flecks = 0.5 + mix(level, along, over);

    float strand = sq(sq(1.0 - abs(2.0 * fluff(vec2(around * 29.0, rho * 4.3 + 2.0 * wave), 29.0) - 1.0))) * share;
    float cut = 0.80 - 0.56 * share - 0.12 * strand;
    float light = (smoothstep(cut - 0.06, cut + 0.50, flecks) * (0.36 + 0.40 * wave) + strand * (0.25 + 0.75 * flecks)) * smoothstep(0.0, 0.45, share);
    // thinner over the hole, where the lens spreads it out
    light *= mix(1.0, 0.45, smoothstep(0.25, 1.1, p.y));
    float cover = 0.6 * light;
    band *= 0.72 + 0.42 * silk;
    light = light * (1.0 - 0.6 * min(band, 1.0)) + band * (1.05 + 1.5 * exp(-1.5 * (wide - 1.0)));
    cover += 0.85 * band;

    float g = sqrt(1.0 - 0.57735 / rho) / (1.0 + 0.43869 * p.x / (rho * sqrt(rho)));
    float heart = min(band, 1.0) * exp(-1.1 * max(wide - 1.0, 0.0)) * smoothstep(0.8, 1.1, g);
    return vec4(mix(warmth(g), vec3(0.90, 0.95, 1.0), 0.6 * heart) * (EXPOSURE * light * g * g * g), min(cover, 1.0));
}

vec3 disk(vec3 behind, vec2 p, float r, float tilt, float aa, float t) {
    float up = p.y * (1.0 - 0.5 * tilt * tilt);
    float n = 1.0 / sqrt(up * up + r * r * tilt * tilt);
    float c = -up * n;
    float s = r * tilt * n;
    vec2 top = orbitTurn(p, tilt);
    if (r > 1.0 && r < 2.0) {
        vec2 b = underB(-c, -s);
        float f = (r - b.x) / (b.y - b.x);
        if (f > 0.0 && f < 1.0) {
            f -= (0.85 - 0.45 * max(c, 0.0)) * f * (1.0 - f);
            vec2 low = orbitTurn(vec2(p.x, -p.y), tilt);
            vec4 under = gas(f, -low.x, p.x, aa * vec2(1.8 / (b.y - b.x), low.y), t);
            behind = behind * (1.0 - under.w) + under.rgb * 0.8;
        }
    }
    vec2 b = directB(c, s);
    float f = (r - b.x) / (b.y - b.x);
    float across = f;
    if (f > 0.0 && f < 1.0) {
        f -= 0.28 * c * c * c * c * f * (1.0 - f) * step(c, 0.0);
        // along the band in front, a pixel spans more of the disk upward
        float span = aa * 1.8 / (b.y - b.x) * (1.0 + abs(p.x) * max(c, 0.0) / (r * tilt + abs(up)));
        vec4 near = gas(f, top.x, p.x, vec2(span, aa * top.y), t);
        behind = behind * (1.0 - near.w) + near.rgb;
    }
    if ((DEBRIS || CORE) && across > -0.1 && across < 1.67) {
        vec4 soft = fleece(p, across, top.x, tilt, t);
        behind = behind * (1.0 - soft.w) + soft.rgb;
    }
    if (CORE) {
        // light scattered around the hottest gas; the shadow stays black
        vec2 d = (p - vec2(-1.30, 0.06)) * vec2(0.75, 1.0);
        behind += azure * azure * vec3(1.4, 1.15, 1.0) * (0.34 * EXPOSURE * exp(-3.0 * length(d)) * smoothstep(1.0, 1.0 + 2.0 * aa, r));
    }
    return behind;
}

// The probe wraps its own tiny lens around the sky sample and pings as it
// types. q is the text's own coordinate, so the lens bends along with it.
vec3 probeLens(inout vec2 sky, vec2 q, vec2 at, float aa) {
    vec4 c = iCurrentCursor;
    if (iCursorVisible == 0 || min(c.z, c.w) <= 0.0) return vec3(0.0);
    vec2 delta = q - (c.xy + vec2(c.z, -c.w) * 0.5 - at) * aa;
    float d2 = dot(delta, delta);
    float fh = (c.z > c.w ? c.z * FONT_EM.y / FONT_EM.x : c.w) * aa;
    if (d2 > 9.0 * fh * fh) return vec3(0.0);
    float d = sqrt(d2);
    float miniR = fh * 0.32;
    sky -= delta * (miniR * miniR / max(d2, sq(0.13 * fh))) * (1.0 - smoothstep(0.23 * fh, 1.30 * fh, d));
    float light = 0.038 * gauss(d / (0.52 * fh));
    float age = iTime - iTimeCursorChange;
    vec4 prev = iPreviousCursor;
    vec2 move = abs(c.xy - prev.xy) * aa;
    if (age >= 0.0 && age < 0.86 && move.x + move.y > aa && min(prev.z, prev.w) > 0.0
        && move.x < 1.9 * fh && move.y < 1.3 * fh) {
        float u = age / 0.86;
        float edge = d - fh * (0.26 + 2.20 * u);
        light += smoothstep(0.0, 0.12, u) * sq(1.0 - u) * (1.0 - smoothstep(2.3 * fh, 3.0 * fh, d))
               * (0.40 * gauss(edge / max(aa, 0.035 * fh)) + 0.10 * gauss(edge / (0.12 * fh)));
    }
    return PROBE * light;
}

// A shoulder that compresses the exposure without clipping. For Display P3.
vec3 filmic(vec3 c) {
    return c * (1.32 + 0.48 * c) / (1.0 + c * (1.75 + 0.80 * c));
}

vec3 scene(vec2 p, vec2 q, vec2 at, float aa) {
    float t = mod(iTime, LOOP);
    float turn = TAU * t / LOOP;
    float r2 = dot(p, p);
    float r = sqrt(r2);
    // Point lens: it reverses the sky inside the Einstein ring and stretches
    // it along the ring, a galaxy right behind the hole into a whole one.
    vec2 sky = p * (1.0 - EINSTEIN2 / max(r2, 0.7));
    vec3 probe = vec3(0.0);
    if (CURSOR_LENS) probe = probeLens(sky, q, at, aa);
    float open = smoothstep(1.0 - aa, 1.0 + aa, r);
    vec3 light = BLACK * open; // the shadow itself is black, all of it
    if (open > 0.0) {
        vec2 source = sky;
        sky += vec2(30.6 * t / LOOP, 0.35 * sin(turn)); // 180 cells of stars, 30 and 90 of galaxies
        float footprint = aa * (1.0 + EINSTEIN2 / max(r2, 0.7));
        vec3 far = vec3(0.0);
        if (LENSED_STARS) far += stars(sky, footprint, turn);
        if (GALAXIES) {
            far += 0.95 * galaxies(sky, 1.02, 30.0, footprint);
            far += 0.85 * galaxies(sky + 0.31, 0.34, 90.0, footprint);
        }
        if (EINSTEIN_RING) {
            // every 100 s; it drifts with the sky, so its two images swing
            // around the hole to meet in a ring and part again
            float dt = mod(t + 32.0, 100.0) - 50.0;
            vec2 d = source + vec2(0.051 * dt, 0.02);
            float d2 = dot(d, d);
            if (d2 < 0.12) far += (vec3(0.80, 0.90, 1.0) * exp(-d2 / (0.0007 + footprint * footprint))
                + vec3(0.24, 0.42, 0.90) * 0.22 * exp(-75.0 * d2)) * smoothstep(30.0, 22.0, abs(dt));
        }
        light += far * open;
    }
    const float roll = -0.10; // the disk leans; the camera holds still
    vec2 b = vec2(p.x - roll * p.y, p.y + roll * p.x);
    if (DISK && r < 5.75) light = disk(light, vec2(b.x, -b.y), r, 0.072, aa, t);
    if (PHOTON_RING && r < 1.12) {
        float d = r - 1.012;
        float width = max(0.0045, 0.6 * aa);
        light += mix(azure, ember, smoothstep(-0.9, 0.6, b.x))
               * ((0.30 - 0.20 * b.x) * (1.0 + 0.6 * dot(b, vec2(sin(24.0 * turn), cos(24.0 * turn)))) * gauss(d / width) * 0.0045 / width + 0.05 * exp(-abs(d) * (d < 0.0 ? 110.0 : 45.0)));
    }
    // a static dither hides the steps of the faint glow
    float dither = (hash3(floor(q / aa) + 4096.0).x - 0.5) * 0.0045 * open;
    return max(filmic(light + probe) + dither, 0.0);
}

// The cursor pass's layer: premultiplied text and its cover. Alpha's low four bits
// hold how much text is to both sides (see packed() in cursor/probe.glsl): next to
// nothing in the cover, so that the layer can be read filtered; words() takes them apart.
vec4 cover(vec4 c) {
    return vec4(c.rgb, min(c.a * 255.0 / 240.0, 1.0));
}

// The four pixels of a 2x2 block share the reads of a blur: each reads every eighth
// pixel along, from its own start, and between two pixels, so that together they miss
// none. A gap would show a thin line (an indent guide) as a row of copies.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    return vec2(p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0, p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0) ? 1.0 : -1.0);
}
float blockMean(float v, vec2 side) {
    v += 0.5 * side.x * dFdx(v);
    return v + 0.5 * side.y * dFdy(v);
}
float blockStart(vec2 side) { // -3, -1, 1 or 3 pixels from the block's middle
    return -side.x - 2.0 * side.y;
}

// How much text is around p, 0 to about 0.3 amid a word: the cursor pass's blur
// finished up and down, the same way. p is the text's own place, bent as it is, so the
// darkness along the words bends with them. One pixel's share: see blockMean().
float words(vec2 p, float ps, vec2 side) {
    int n = ps < 1.5 ? 1 : 2;
    float wide = 8.0 * float(n + 1), sum = 0.0;
    p.y += 0.5 * side.y;
    for (int i = -n; i <= n; i++) {
        float y = 8.0 * float(i) + blockStart(side);
        ivec2 at = clamp(ivec2(p + vec2(0.0, y)), ivec2(0), ivec2(iResolution.xy) - 1);
        sum += mod(floor(texelFetch(iChannel0, at, 0).a * 255.0 + 0.5), 16.0) * (1.0 - abs(y) / wide);
    }
    return sum * SIDE_MAX / (15.0 * float(n + 1));
}

// Where the gas is bright enough to darken it along words: 1 there, 0 away from it;
// p from the hole's middle, in its shadow's radii. Alike in singularity.glsl and here.
float nearGas(vec2 p) {
    float x = p.x / 2.2, x4 = x * x * x * x;
    float high = min(0.5 + 1.5 / (1.0 + x4), 2.0 * (4.9 - abs(p.x)));
    float dark = smoothstep(0.92, 0.85, length(p)) * smoothstep(0.32, 0.45, abs(p.y - 0.17)); // the hole itself
    return smoothstep(0.0, 0.25, high - abs(p.y + 0.08)) * (1.0 - dark);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 res = iResolution.xy;
    float radius = min(res.y * 0.175, res.x * 0.2); // of the shadow; as in cursor/probe.glsl
    vec2 at = res * vec2(mix(0.60, 0.66, smoothstep(1.0, 2.2, res.x / res.y)), 0.52);
    float aa = 1.0 / radius;
    vec2 p = (fragCoord - at) * aa;

    tune(TAU * mod(iTime, LOOP) / LOOP);

    // The text (premultiplied, from the cursor pass), bent around the hole
    vec2 q = p;
    float bend = 1.0 - dot(p, p) / BEND_REACH2;
    vec4 text;
    if (TEXT_BEND && bend > 0.0) {
        q -= p * BEND * bend * bend;
        text = cover(texture(iChannel0, (at + q * radius) / res));
        if (TEXT_SHIFT) {
            // toward the gas's own colors, but less than it, to stand out
            // from it; dimmer where it recedes, redder in front of the hole
            float side = clamp(0.75 * p.x, -1.0, 1.0);
            const vec3 LUMA = vec3(0.25, 0.65, 0.10);
            vec3 shift = side < 0.0 ? mix(vec3(1.0), azure / dot(azure, LUMA), -0.28 * side)
                                    : mix(vec3(1.0), ember / dot(ember, LUMA), 0.20 * side) * (1.0 - 0.06 * side);
            shift *= mix(vec3(1.0), vec3(1.0, 0.94, 0.88), smoothstep(1.2, 0.0, dot(p, p)));
            text.rgb *= mix(vec3(1.0), shift, smoothstep(0.0, 0.55, bend));
        }
    } else {
        text = cover(texelFetch(iChannel0, ivec2(fragCoord), 0));
    }

    // darkness along the words, so that no bright gas shows between their letters
    float ps = pixelScale(), near = nearGas(p);
    vec2 own = at + q * radius, side = blockSide(fragCoord);
    float shadow = near * max(blockMean(near > 0.0 ? words(own, ps, side) : 0.0, side) - THIN, 0.0);

    vec3 back = iBackgroundColor;
    float dark = 1.0 - smoothstep(0.32, 0.59, dot(back, vec3(0.25, 0.65, 0.10)));
    if (text.a < 0.999 && dark > 0.0) {
        vec3 image = scene(p, q, at, aa);
        if (max(image.r, max(image.g, image.b)) > 0.05) {
            // a soft dark plate around letters
            vec2 d = vec2(1.5 * ps), e = vec2(d.x, -d.y);
            vec4 ink = vec4(texture(iChannel0, (own + d) / res).a, texture(iChannel0, (own - d) / res).a,
                            texture(iChannel0, (own + e) / res).a, texture(iChannel0, (own - e) / res).a);
            ink = smoothstep(0.77, 0.92, ink); // not around a faint line, whose rim would show as two more
            float plate = max(max(ink.x, ink.y), max(ink.z, ink.w)) * 0.75 + dot(ink, vec4(0.10));
            image *= 1.0 - 0.9 * smoothstep(0.0, 0.8, plate);
            image /= 1.0 + SHADE * shadow * (1.0 + 3.0 * shadow);
        }
        back = mix(back, image, dark);
    }
    fragColor = vec4(clamp(back * (1.0 - text.a) + text.rgb, 0.0, 1.0), 1.0);
}
