// ghostty-fx: Rain
// ghostty-fx-font: IBM Plex Mono; 2x 17 pt; 1x 22 pt; cask font-ibm-plex-mono
// ghostty-fx-theme: themes/rain
// ghostty-fx-accent: graphite
// ghostty-fx-cursor: cursor/raindrops.glsl
// Power (GPU over effects off; M5 Pro, December 2026; code f042c0f1; see fx/README.md, Battery cost):
// external 0.52 W; built-in 3.26 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external not measured; built-in not measured.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out. Marked text is
// a neon sign behind the wet pane: its strokes burn with a pale core, a soft
// halo in its color around it, and the drops just below it glow in its color.
// The cursor stage tags its stems (see "Marked text"): treat the two as a pair.
// The window as a pane on a rainy night (own shader):
// - the glass is fogged a deep night blue, a little clearer than Ghostty's
//   background-opacity, with the lights of a city far behind it, smeared by
//   the water running down the glass into tall soft streaks that waver a
//   little: sodium orange, warm windows, a few cool and red ones, breathing
//   slowly, more of them low down, where the city's glow warms the sky,
// - fine rain falls outside, slanting in the wind, faint, catching the lights,
// - drops cling to the glass: beads of every size land now and then, in
//   patches that drift slowly, and dry up, and bigger drops, flat teardrops,
//   run down in stops and quick runs, each wiping a clear trail through the
//   fog and the beads, leaving a few beads in it,
// - every drop is a lens: a dark rim, a highlight up left, light gathered at
//   its bottom, and in it the city behind, upside down and sharp, as points
//   (drawn from the same lights, no screen reads); the running drops are
//   flatter, with a thinner rim and less of the city,
// - now and then (a minute or two apart) lightning lights up the sky behind
//   the pane, one soft double pulse, so the drops stand out against it.
// Text never moves and keeps its colors; on it, drops show only their rim and
// highlight, faintly, never refracting it. The fog, the lights and the rain
// are only on empty background. The cursor (cursor/raindrops.glsl) is a small
// lamp-lit amber sign, with drops reacting to typing and jumps.
// Everything is analytic: one drop per cell of each layer's grid, so a pixel
// asks one cell per layer, no neighbours; the screen is read once, plus
// four tag reads for the neon's halo (twelve near marked text) and a few more
// on and below it.

// The parts, each on its own (tools/shader.py measure and bench time them
// one by one, as in "rain:LIGHTNING=false"); ACCENTS, the marked text, is below.
const bool CITY_LIGHTS = true;
const bool FALLING_RAIN = true;
const bool RUNNING_DROPS = true;
const bool BEADS = true;
const bool LIGHTNING = true;

// The glass (colors in Display P3, as Ghostty takes shader output)
const vec3 NIGHT = vec3(0.026, 0.038, 0.062); // the fog on the glass: night blue
const float GLASS = 0.9; // the glass's opacity against Ghostty's background-opacity: below 1 clearer
const float FOG = 0.12; // how far the fog makes it opaque again: 0 = as the glass, 1 = opaque
const float CLEAR = 0.75; // how much of the fog water wipes away (drops, trails)
const vec3 WATER = vec3(0.86, 0.93, 1.0); // light caught by the water
const float SHINE = 0.55; // a drop's highlight and the light at its bottom
const float RIM = 0.4; // how dark a drop's rim is
const float ON_TEXT = 0.3; // how much of a drop shows on text
const float CLEAR_WATER = 0.035; // a drop's own glow on the fogged glass (clearer water)

// The city behind the glass: the size of a light's cell (pixels of a 1x
// screen), the share of cells with a light (low down; high up a third of it),
// its brightness and a seed.
const vec4 CITY_FAR = vec4(70.0, 0.5, 0.085, 11.0);
const vec4 CITY_NEAR = vec4(150.0, 0.42, 0.12, 23.0);
const vec3 HAZE = vec3(0.07, 0.04, 0.02); // the city's glow in the low sky, strongest at the bottom
const float SCENE_VIEW = 110.0; // how much of the city a drop shows, its radius in 1x pixels
const float SHARP = 3.0; // the lights in a drop, against out of focus

// The rain outside: streaks in slanted columns.
const float RAIN = 0.05; // brightness of a streak
const float RAIN_GLINT = 2.5; // and how much brighter it gets in front of a light
const float RAIN_SLANT = 0.12; // the wind: sideways per pixel of fall
const float RAIN_SPEED = 1100.0; // in 1x pixels per second
const float RAIN_COLUMN = 6.0; // column width, in 1x pixels
const float RAIN_SHARE = 0.35; // share of columns with rain
const vec3 RAIN_COLOR = vec3(0.7, 0.78, 0.9);

// Drops running down: a cell's size (1x pixels: width, height), the share of
// cells with a drop and a seed; their radius as a share of the cell's width.
// Each column runs at its own pace, a run every 2 to 5 seconds that moves its
// drops a third of a cell.
const vec4 RUN_BIG = vec4(80.0, 260.0, 0.3, 3.0);
const vec2 RUN_BIG_SIZE = vec2(0.12, 0.17);
const vec4 RUN_SMALL = vec4(38.0, 150.0, 0.28, 7.0);
const vec2 RUN_SMALL_SIZE = vec2(0.11, 0.15);
const float TRAIL_BEAD_STEP = 7.0; // 1x pixels between the beads a drop leaves behind
const float RUN_DEPTH = 0.45; // a running drop is a flat film, not a bead (see lens())

// Beads clinging to the glass: a cell's size (1x pixels), the share of cells
// with a bead, its largest radius as a share of the cell and a seed. Each
// lands, then slowly dries up, and another lands somewhere else in the cell.
// The rows are staggered, and the share follows a slowly drifting noise, so
// the beads gather in patches and leave others nearly dry.
const vec4 BEAD_FINE = vec4(15.0, 0.5, 0.3, 5.0);
const vec4 BEAD_LARGE = vec4(37.0, 0.22, 0.3, 9.0);
const float BEAD_CLUSTER = 230.0; // the patches' size, in 1x pixels
const float BEAD_DEPTH = 0.85;

// Lightning: at most one strike every FLASH_EVERY seconds, in that share of them.
const float FLASH = 0.08; // how bright the sky gets
const float FLASH_EVERY = 40.0; // seconds, divides 600
const float FLASH_CHANCE = 0.35;
const vec3 SKY = vec3(0.55, 0.62, 0.9);

const float TAU = 6.2831853;

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height (1.32 em; an underline's from its
// width, 0.6 em), against a reference between the sizes Ghostty's windows get
// on each display: 29 pixels on a monitor at 22 pt, 45 on Retina at 17 pt (see
// Font size per display in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.6, 1.3); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

// "Hash without sine" (Dave Hoskins), three values from a point: stays
// random for large inputs, where fract(sin(x) * 43758.5) breaks down on the GPU.
vec3 hash3(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float lum(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

// ---------- Water on the glass ----------
// A drop is a lens: n is the pixel's offset from its center over its radius
// (1 on the outline), aa its edge's softness in those units. Returns how much
// of the pixel it covers, how dark its rim is there, and the light it catches:
// a highlight up left (the light is above) and, opposite, light gathered at
// its bottom.
// depth: 1 a round bead, less a flatter film of water (a thinner rim, a
// smaller highlight, less light gathered).
vec3 lens(vec2 n, float aa, float depth) {
    float l = length(n);
    float inside = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, l);
    if (inside <= 0.0) return vec3(0.0);
    float rim = smoothstep(mix(0.85, 0.45, depth), 1.0, l) * inside * mix(0.55, 1.0, depth);
    vec2 h = n - vec2(-0.32, -0.42); // y grows downward: up is negative
    float spec = exp(-dot(h, h) * mix(70.0, 28.0, depth)) * mix(0.6, 1.0, depth);
    float gathered = smoothstep(0.35, 0.95, l) * smoothstep(0.1, 0.8, n.y) * depth;
    return vec3(inside, rim * (1.0 - gathered), (spec + 0.45 * gathered) * inside);
}

// The drops found at a pixel: coverage, rim, light (as lens()) and radius in
// 1x pixels; the one covering most also gives its center and n, for what it
// shows of the scene.
struct Water {
    vec4 drop;
    vec2 center;
    vec2 n;
    float depth; // the covering drop's, as lens() takes it
    float wiped; // how clear a running drop's trail left the glass here
};

void addDrop(inout Water w, vec2 n, vec2 center, float r, float aa, float keep, float depth) {
    if (dot(n, n) > 1.3) return;
    vec3 l = lens(n, aa, depth) * keep;
    if (l.x <= 0.0) return;
    if (l.x > w.drop.x) {
        w.center = center;
        w.n = n;
        w.drop.w = r;
        w.depth = depth;
    }
    w.drop.xyz = max(w.drop.xyz, l);
}

// Drops running down the pane, one per cell of a grid that moves down with
// them. Each column runs at its own pace: a run every T = 600 / n seconds that
// moves its drops a third of a cell, quick in the middle, creeping between,
// so the 600 s clock wraps without a jump (after a wrap the grid is a whole
// number of cells further, and the cells repeat after that many). A drop
// starts somewhere on the pane (heavy enough to run), narrower at the top
// and stretched while it runs, and leaves a trail above it: the glass wiped
// clear, a few beads left in it, fading toward where it started.
void runningDrops(inout Water w, vec2 f, vec4 layer, vec2 size, float ps, float screenH) {
    float cw = layer.x, ch = layer.y;
    float col = floor(f.x / cw);
    vec3 hc = hash3(vec2(col, layer.w));
    float runsPerWrap = 3.0 * floor(mix(40.0, 100.0, hc.x)); // runs every 2 to 5 s
    float runs = mod(iTime, 600.0) * runsPerWrap / 600.0;
    float stride = ch / 3.0;
    float fall = runs * stride + hc.y * ch;
    float cy = floor((f.y - fall) / ch);
    vec2 id = vec2(col, mod(cy, runsPerWrap / 3.0)) + layer.w * 17.0;
    vec3 h = hash3(id);
    if (h.x > layer.z) return;
    vec3 g = hash3(id + 0.37);
    float top = cy * ch + fall; // the cell's top on the screen
    // stop and run: k is where in its run the drop is
    float k = fract(runs + h.y);
    float s = clamp((k - 0.7) / 0.3, 0.0, 1.0);
    float eased = 0.12 * k + 0.88 * s * s * (3.0 - 2.0 * s);
    float y = top + 0.78 * ch + stride * (eased - k);
    float running = 4.0 * s * (1.0 - s);
    // where it started running, and its size growing from there
    float birth = (g.x * 1.3 - 0.3) * screenH;
    float grown = smoothstep(birth, birth + 25.0, y);
    float r = cw * mix(size.x, size.y, h.z) * grown;
    if (r < 0.5) return;
    // its way: a little to the side, wavering as it runs
    float base = (col + 0.5 + 0.3 * (g.y - 0.5)) * cw;
    float waver = 0.06 * cw;
    float freq = 2.1 / cw;
    float pathHere = base + sin(f.y * freq + g.z * TAU) * waver;
    if (abs(f.x - pathHere) > 1.8 * r) return;
    // the drop
    vec2 center = vec2(base + sin(y * freq + g.z * TAU) * waver, y);
    vec2 d = f - center;
    vec2 n = vec2(d.x, d.y / (1.3 + 0.35 * running)) / r; // longer than wide
    n.x *= 1.0 + 0.8 * (1.0 - smoothstep(-1.0, 0.2, n.y)); // a teardrop: narrower toward the top
    addDrop(w, n, center, r, 1.0 / (r * ps), 1.0, RUN_DEPTH);
    // its trail
    float above = y - f.y;
    float start = max(top, birth);
    float len = y - start;
    if (above <= 0.0 || above >= len) return;
    float fade = 1.0 - above / len;
    float edge = smoothstep(top, top + 0.15 * ch, f.y); // fading out toward the cell's top
    float width = r * 0.5 * (0.35 + 0.65 * fade);
    float dx = abs(f.x - pathHere);
    w.wiped = max(w.wiped, (1.0 - smoothstep(width * 0.6, width, dx)) * sqrt(fade) * edge);
    // beads left in it, fixed on the glass: one in some steps of its height
    if (above < r * 1.6) return;
    float j = floor(f.y / TRAIL_BEAD_STEP);
    vec3 hb = hash3(vec2(j, col) + layer.w * 3.3);
    if (hb.x > 0.55) return;
    float by = (j + 0.5) * TRAIL_BEAD_STEP;
    float br = min(r * mix(0.12, 0.28, hb.z) * sqrt(fade), 0.4 * TRAIL_BEAD_STEP);
    if (br < 0.4) return;
    vec2 bc = vec2(base + sin(by * freq + g.z * TAU) * waver + (hb.y - 0.5) * r * 0.6, by);
    addDrop(w, (f - bc) / br, bc, br, 1.0 / (br * ps), edge, BEAD_DEPTH);
}

// Beads clinging to the glass, one per cell: each lands (a moment brighter),
// dries up slowly and vanishes, then another lands elsewhere in the cell.
// Lives per 600 s are whole numbers, so the clock wraps without a jump.
// Value noise, 0..1, smooth between whole-number points.
float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 u = fract(p);
    u = u * u * (3.0 - 2.0 * u);
    float a = hash3(i).x, b = hash3(i + vec2(1.0, 0.0)).x;
    float c = hash3(i + vec2(0.0, 1.0)).x, d = hash3(i + 1.0).x;
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void beads(inout Water w, vec2 f, vec4 layer, float ps, float time) {
    float s = layer.x;
    float row = floor(f.y / s);
    float shift = hash3(vec2(row, layer.w + 0.7)).x * s; // staggered rows
    vec2 cell = vec2(floor((f.x + shift) / s), row);
    vec2 origin = vec2(cell.x * s - shift, row * s);
    vec3 h = hash3(cell + layer.w);
    float lives = floor(mix(20.0, 60.0, h.x)); // each 10 to 30 s
    float life = time * lives / 600.0 + h.y;
    float k = floor(life);
    float l = life - k;
    vec3 g = hash3(cell + mod(k, lives) * 1.618 + layer.w);
    if (g.x > layer.y * 1.9) return; // more than the densest patch allows
    // anywhere in the cell, from tiny to the largest
    vec3 e = hash3(cell * 1.37 + mod(k, lives) * 0.71 + layer.w + 3.1);
    float rmax = s * layer.z * mix(0.2, 1.0, e.x * e.x);
    vec2 center = origin + mix(vec2(rmax), vec2(s - rmax), g.yz);
    float r = rmax * smoothstep(0.0, 0.015, l) * (1.0 - 0.35 * l) * (1.0 - smoothstep(0.8, 1.0, l));
    if (r * ps < 0.6) return;
    float keep = 1.0 - w.wiped;
    if (keep <= 0.0) return;
    vec2 n = (f - center) / vec2(r, r * mix(0.85, 1.15, e.y)); // not quite round
    if (dot(n, n) > 1.3) return; // not on this bead: before the patches' noise
    // the patches, drifting on a circle through the noise once per 600 s
    float turn = TAU * time / 600.0;
    float patches = valueNoise((origin + 0.5 * s) / BEAD_CLUSTER + 1.5 * vec2(cos(turn), sin(turn)) + layer.w);
    if (g.x > layer.y * mix(0.1, 1.9, smoothstep(0.25, 0.75, patches))) return;
    float before = w.drop.z;
    addDrop(w, n, center, r, 1.0 / (r * ps), keep, BEAD_DEPTH);
    // landing: brighter for a moment
    if (l < 0.03 && w.drop.z > before) w.drop.z = min(w.drop.z * (2.5 - 50.0 * l), 1.0);
}

// ---------- Behind the glass ----------
// The city behind the pane: its lights blurred into tall soft streaks by the
// water running down the glass, wavering a little, low and dim, over the
// street's warm glow; a drop shows them sharp, as small bright points.
vec3 cityColor(float h) {
    if (h < 0.5) return vec3(1.0, 0.64, 0.32); // sodium street lamps
    if (h < 0.8) return vec3(1.0, 0.84, 0.62); // warm windows
    if (h < 0.94) return vec3(0.72, 0.8, 0.95); // cool white
    return vec3(0.95, 0.32, 0.26); // tail lights
}

// A light per cell (cells twice as tall as wide), more of them low down:
// a tall soft streak, or a small bright point (sharp).
vec3 cityLight(vec2 f, vec4 layer, bool sharp, float screenH, float time) {
    vec2 size = vec2(layer.x, 2.0 * layer.x);
    vec2 cell = floor(f / size);
    vec3 h = hash3(cell + layer.w);
    float low = clamp(f.y / screenH, 0.0, 1.0);
    if (h.x > layer.y * mix(0.15, 1.0, low * low)) return vec3(0.0);
    vec3 g = hash3(cell + layer.w + 0.5);
    vec2 center = (cell + vec2(0.3 + 0.4 * g.x, 0.4 + 0.2 * g.y)) * size;
    float rx = layer.x * mix(0.08, 0.15, g.z);
    vec2 d = f - center;
    float shape;
    if (sharp) {
        float q = dot(d, d) / (rx * rx * 2.0);
        if (q >= 1.0) return vec3(0.0);
        shape = exp(-q * 30.0) * SHARP;
    } else {
        // wavering where the water runs over it: whole cycles per 600 s
        d.x += sin(f.y * 0.07 + time * TAU * 31.0 / 600.0 + g.x * TAU) * 1.5;
        float ry = rx * mix(3.0, 5.5, h.z);
        float q = dot(d / vec2(rx, ry), d / vec2(rx, ry));
        if (q >= 4.0) return vec3(0.0);
        shape = exp(-q * 1.6) * 0.8;
    }
    // breathing slowly: a whole number of times per 600 s
    float breath = 0.85 + 0.15 * sin(time * TAU * floor(mix(10.0, 40.0, g.x)) / 600.0 + h.z * TAU);
    return cityColor(h.y) * shape * breath * layer.z;
}

// The city at f (1x pixels): out of focus through the fogged glass, or as a drop shows it.
vec3 city(vec2 f, bool sharp, float screenH, float time) {
    vec3 glow = HAZE * pow(clamp(f.y / screenH, 0.0, 1.0), 2.0);
    return glow + cityLight(f, CITY_FAR, sharp, screenH, time) + cityLight(f, CITY_NEAR, sharp, screenH, time);
}

// The rain outside: in slanted columns, streaks falling fast, faint. Each
// column's clock wraps after its pattern repeats (64 cells), so seamlessly.
float fallingRain(vec2 f, float ps) {
    const float CELL = 160.0;
    const float REPEAT = 64.0;
    float x = f.x - f.y * RAIN_SLANT;
    float cx = floor(x / RAIN_COLUMN);
    vec3 h = hash3(vec2(cx, 41.0));
    if (h.x > RAIN_SHARE) return 0.0;
    float speed = RAIN_SPEED * mix(0.8, 1.2, h.y);
    float period = REPEAT * CELL / speed;
    float y = f.y - mod(iTime, period) * speed;
    float cy = floor(y / CELL);
    vec3 g = hash3(vec2(cx, mod(cy, REPEAT)) + 7.0);
    if (g.x > 0.45) return 0.0;
    float len = mix(25.0, 60.0, g.y);
    float along = (y - cy * CELL - g.z * (CELL - len)) / len;
    if (along < 0.0 || along > 1.0) return 0.0;
    float dx = abs(x - (cx + 0.5 + 0.4 * (g.y - 0.5)) * RAIN_COLUMN) * ps; // in screen pixels
    return (1.0 - smoothstep(0.3 * ps, 0.3 * ps + 1.0, dx)) * sin(along * 3.14159) * mix(0.4, 1.0, h.z);
}

// Lightning: some FLASH_EVERY seconds have a strike, somewhere in them: a
// quick soft rise, a decay, and a second, weaker pulse just after.
float lightning(float time) {
    float slot = floor(time / FLASH_EVERY);
    vec3 h = hash3(vec2(slot, 61.0));
    if (h.x > FLASH_CHANCE) return 0.0;
    float dt = time - (slot * FLASH_EVERY + 2.0 + h.y * (FLASH_EVERY - 6.0));
    if (dt < 0.0 || dt > 3.0) return 0.0;
    float first = smoothstep(0.0, 0.05, dt) * exp(-dt * 5.0);
    float second = smoothstep(0.2, 0.27, dt) * exp(-(dt - 0.2) * 3.0) * mix(0.4, 0.9, h.z);
    return max(first, second);
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Marked text" in
// fx/README.md. The cursor stage (cursor/raindrops.glsl, with the MARKERS table)
// tells marked stems once and tags them in alpha, 255, every other opaque
// pixel one level less, as Matrix's does: here a stem is one compare. A
// marked letter burns with a pale core and the pixels beside it in its light,
// a soft halo spreads around it (twelve taps of a spiral, turned for each
// pixel of a 2x2 block and shared over it, so 48 for the cost of 12, as in
// matrix.glsl; the far eight only where the near four find a stem), and the drops just below it glow in its color. ACCENTS false
// leaves all of it out (the cursor stage then tags nothing).
const bool ACCENTS = true;
const float NEON_CORE = 0.35; // how far a stem's color goes toward white: the tube's hot core
const float NEON_GAIN = 1.15; // how much brighter marked letters are
const float NEON_EDGE = 0.3; // the light of a stem on the pixel beside it
const float NEON_GLOW = 0.8; // the halo around marked letters
const float NEON_RADIUS = 2.2; // its size: the spiral's step, in 1x pixels
const float NEON_IN_DROP = 1.0; // how bright a drop below marked text shows it
const float NEON_FLICKER = 0.0008; // chance a row's neon dips, per row and twelfth of a second

// Every other point of a golden spiral, [x, y, weight] (from bloom.glsl's).
const vec3 SPIRAL[12] = vec3[](
    vec3(0.1693761725038636, 0.9855514761735895, 1.0),
    vec3(-0.8464394909806497, -1.51113870578065, 0.5773502691896258),
    vec3(1.681364377589461, 1.4741145918052656, 0.4472135954999579),
    vec3(-2.4575847530631187, -0.9799373355024756, 0.3779644730092272),
    vec3(2.997715703369726, 0.11704939884745152, 0.3333333333333333),
    vec3(-3.167149933769243, 0.9844599011770256, 0.30151134457776363),
    vec3(2.888202648340422, -2.1583061557896213, 0.2773500981126146),
    vec3(-2.1504069972377464, 3.2211410627650165, 0.2581988897471611),
    vec3(1.0130775986052671, -3.9967078676335834, 0.24253562503633297),
    vec3(0.40107790291173834, 4.340407413572593, 0.22941573387056174),
    vec3(-1.9209044802827355, -4.160543952132907, 0.2182178902359924),
    vec3(3.3486228404946234, 3.4331800232609, 0.20851441405707477)
);

// Only the stems carry the opaque endpoint: the rest of opaque reads back as opaque.
float coverage(float alpha) {
    return ACCENTS && alpha >= 253.99 / 255.0 ? 1.0 : alpha;
}

// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// The cursor stage tagged exact stems in its unfiltered alpha.
bool isMarker(vec4 pixel) {
    return pixel.a > 0.999;
}

// The marker on p (in pixels) or beside it: its color in rgb, a 1 on the
// stem itself, 0.5 beside it, 0 for none.
vec4 markerNear(vec2 p) {
    vec4 P = markTexel(p);
    if (isMarker(P)) return vec4(P.rgb, 1.0);
    const vec2 SIDES[4] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
    for (int i = 0; i < 4; i++) {
        P = markTexel(p + SIDES[i]);
        if (isMarker(P)) return vec4(P.rgb, 0.5);
    }
    return vec4(0.0);
}

// The four pixels of a 2x2 block share their work through the screen-space
// derivatives: which neighbour is after this pixel, per axis, and the sum of
// a value over the block (from matrix.glsl).
vec2 blockSide(vec2 fragCoord) {
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}

vec4 quadSum(vec4 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec4 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

// ---------- end of marked text ----------

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    vec2 res = iResolution.xy;
    vec2 uv = fragCoord / res;
    float ps = pixelScale();
    vec2 f = fragCoord / ps; // in pixels of a 1x screen
    float screenH = res.y / ps;
    float time = mod(iTime, 600.0);
    vec4 src = texture(iChannel0, uv);
    src.a = coverage(src.a);
    vec3 bg = iBackgroundColor;
    vec3 col = src.rgb + bg * (1.0 - src.a);
    float dark = 1.0 - smoothstep(0.35, 0.6, lum(bg));
    // how much text there is here: 0 = background (or a panel close to it), 1 = text
    float ink = smoothstep(0.06, 0.22, distance(col, bg));
    float empty = 1.0 - ink;

    // the water on the glass
    Water w = Water(vec4(0.0), vec2(0.0), vec2(0.0), 1.0, 0.0);
    if (RUNNING_DROPS) {
        runningDrops(w, f, RUN_BIG, RUN_BIG_SIZE, ps, screenH);
        runningDrops(w, f, RUN_SMALL, RUN_SMALL_SIZE, ps, screenH);
    }
    if (BEADS && w.wiped < 0.99) {
        beads(w, f, BEAD_FINE, ps, time);
        beads(w, f, BEAD_LARGE, ps, time);
    }
    float wet = max(w.wiped, w.drop.x);
    float flash = LIGHTNING ? lightning(time) : 0.0;

    // the fog: night blue, thinner where water wiped it; text and opaque
    // panels keep their own alpha
    col += (NIGHT - bg) * empty * dark;
    float fog = FOG * (1.0 - CLEAR * wet);
    float base = mix(mix(src.a * GLASS, 1.0, fog), src.a, max(ink, step(0.999, src.a)));
    vec4 pm = vec4(min(col, 1.0) * base, base);

    // the neon's halo: the share of the spiral's taps on marked stems, in
    // their colors (outside any branch: the 2x2 sum needs all four pixels)
    vec4 halo = vec4(0.0);
    if (ACCENTS) {
        vec2 cell = mod(floor(fragCoord), 2.0);
        float turn = (cell.x + 2.0 * cell.y) * 1.5708;
        mat2 rot = mat2(cos(turn), sin(turn), -sin(turn), cos(turn));
        // the four nearest taps first: where none of the 2x2 block's 16 finds
        // a marked stem, the far ones are skipped and the halo stays dark
        float hits = 0.0;
        for (int i = 0; i < 4; i++) {
            vec4 P = markTexel(fragCoord + rot * SPIRAL[i].xy * NEON_RADIUS * ps);
            halo += vec4(isMarker(P) ? P.rgb : vec3(0.0), 1.0) * SPIRAL[i].z;
            hits += isMarker(P) ? 1.0 : 0.0;
        }
        if (quadSum(vec4(hits), fragCoord).x > 0.0) {
            for (int i = 4; i < 12; i++) {
                vec4 P = markTexel(fragCoord + rot * SPIRAL[i].xy * NEON_RADIUS * ps);
                halo += vec4(isMarker(P) ? P.rgb : vec3(0.0), 1.0) * SPIRAL[i].z;
            }
        }
    }
    halo = quadSum(halo, fragCoord);

    // Added light (dark theme), premultiplied: it adds to the glass instead of
    // being mixed into the fog, so it glows on any wallpaper.
    vec3 light = vec3(0.0);
    if (empty > 0.001 && dark > 0.0) {
        vec3 behind = CITY_LIGHTS ? city(f, false, screenH, time) : HAZE * uv.y * uv.y;
        float rain = FALLING_RAIN ? fallingRain(f, ps) : 0.0;
        light += behind * (1.0 - 0.4 * wet)
               + RAIN_COLOR * rain * (RAIN + RAIN_GLINT * lum(behind))
               + SKY * flash * FLASH * (1.2 - 0.6 * uv.y) * (1.0 - 0.5 * wet);
        if (ACCENTS) light += halo.rgb / max(halo.w, 1e-6) * NEON_GLOW;
        light *= empty * dark;
    }

    // marked text: a neon sign behind the glass, its stems burning with a pale
    // core, the pixels beside them in its light; now and then a row dips
    if (ACCENTS && ink > 0.05 && dark > 0.5) {
        vec4 m = markerNear(fragCoord);
        if (m.a > 0.0) {
            float dip = hash3(vec2(floor(f.y / 30.0), floor(time * 12.0))).x < NEON_FLICKER ? 0.65 : 1.0;
            vec3 lit = m.a > 0.75 ? mix(m.rgb, vec3(1.0), NEON_CORE) : pm.rgb * NEON_GAIN + m.rgb * NEON_EDGE;
            pm.rgb = min(lit, 1.0) * dip;
        }
    }

    // the drops: in each, on the fogged glass, the city upside down and sharp,
    // and the neon above it; on text only their rim and highlight, faintly
    if (w.drop.x > 0.0) {
        float k = mix(1.0, ON_TEXT, ink);
        if (empty > 0.01 && dark > 0.0) {
            vec3 seen = WATER * CLEAR_WATER * (1.0 - length(w.n) * 0.5);
            if (CITY_LIGHTS) seen += city(w.center - w.n * SCENE_VIEW, true, screenH, time) * mix(0.35, 1.0, w.depth);
            if (ACCENTS) {
                // the neon above it: the same four reads for every pixel of the
                // drop, so it glows evenly, most at its bottom, where a lens
                // gathers the light from above
                vec3 neon = vec3(0.0);
                for (int i = 0; i < 4; i++) {
                    vec2 o = vec2(float(i) * 6.0 - 9.0, -w.drop.w - (i % 2 == 0 ? 5.0 : 11.0));
                    vec4 P = markTexel((w.center + o) * ps);
                    if (isMarker(P)) neon += P.rgb;
                }
                seen += neon * 0.25 * NEON_IN_DROP * (0.35 + 0.65 * smoothstep(-0.3, 0.8, w.n.y));
            }
            light += seen * w.drop.x * empty * dark;
        }
        float rim = RIM * w.drop.y * k;
        pm = pm * (1.0 - rim) + vec4(0.0, 0.0, 0.0, rim);
        light += WATER * w.drop.z * SHINE * k * (1.0 + 3.0 * flash);
    }

    light = clamp(light, 0.0, 1.0);
    pm.rgb = clamp(pm.rgb + light, 0.0, 1.0);
    pm.a = max(pm.a, max(pm.r, max(pm.g, pm.b)));
    fragColor = pm;
}
