// ghostty-fx: Amber CRT
// ghostty-fx-config: cursor-style = block
// ghostty-fx-cursor: cursor/power.glsl
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.28 W, with highlights 1.89 W; built-in 0.40 W, with highlights 21.3 W.
// Highlights: text the apps mark glows or stands out (see "Marked text"
// below); HIGHLIGHTS false leaves it out, as when running light. Marked text is in bright intensity, as on old terminals:
// brighter, in a hotter, yellower amber, with more bloom.
// Original shader collected from: https://www.shadertoy.com/view/WsVSzV
// Licensed under Shadertoy's default since the original creator didn't provide any license. (CC BY NC SA 3.0)
// Slight modifications were made to give a green-ish effect.

// This shader was modified by April Hall (arithefirst)
// Sourced from https://github.com/m-ahdal/ghostty-shaders/blob/main/retro-terminal.glsl
// Amber variant for ghostty-fx: monochrome amber phosphor, like an old
// amber terminal (luminance mapped to amber, so syntax colors become shades),
// with phosphor bloom (sampling pattern from bloom.glsl by qwerasd205),
// more curvature and stronger scanlines than crt-color.
// Changes made (bettercrt):
// - Removed tint
// - Made the boundaries match ghostty's background color

float warp = 0.35; // simulate curvature of CRT monitor (crt-color: 0.25)
float scan = 0.50; // simulate darkness between scanlines
const float SCAN_STRENGTH = 0.45; // crt-color: 0.25
const float SCAN_SIZE = 2.0; // line thickness and spacing, 1.0 = crt-color

const vec3 AMBER = vec3(1.0, 0.69, 0.0);
const vec3 SCREEN = vec3(0.035, 0.02, 0.0); // unlit phosphor; the effect is opaque on purpose
const float BLOOM_STRENGTH = 0.06; // glow around bright text
const float BLOOM_RADIUS = 2.0; // in pixels, scales the sample spiral
const float BLOOM_THRESHOLD = 0.2; // only brighter pixels glow
const vec3 AMBER_BRIGHT = vec3(1.0, 0.86, 0.5); // marked text
const float MARK_BOOST = 0.15; // how much brighter marked text is: more
// lifts it past full brightness, where the scanlines no longer show on it
const float MARK_BLOOM = 0.7; // its extra bloom, where all taps are marked
const float MARK_SCAN = 0.75; // how much of the scanlines marked text takes
const float MARK_KNEE = 0.8; // brightness where marked text starts easing into full

// Analog imperfections of an older tube than Green Monochrome's:
const float ROLL_STRENGTH = 0.05; // brighter band rolling down the screen
const float ROLL_SPEED = 0.05; // screens per second (green: 0.08)
const float HUM_STRENGTH = 0.06; // wide, darker mains-hum bar drifting up
const float HUM_SPEED = 0.02; // screens per second
const float SMEAR = 0.35; // limited bandwidth: bright text trails off to the right
const float SMEAR_PX = 3.0; // trail length in pixels
const float FLICKER = 0.02; // brightness flicker
const float FLICKER_SPEED = 6.0; // random changes per second
const float VIGNETTE = 0.4; // how much darker the very edge is, following the curvature
const float VIGNETTE_WIDTH = 0.15; // fading band, as a fraction of the screen

// Golden spiral samples, [x, y, weight], weight is inverse of distance (from bloom.glsl).
const vec3[24] samples = {
  vec3(0.1693761725038636, 0.9855514761735895, 1),
  vec3(-1.333070830962943, 0.4721463328627773, 0.7071067811865475),
  vec3(-0.8464394909806497, -1.51113870578065, 0.5773502691896258),
  vec3(1.554155680728463, -1.2588090085709776, 0.5),
  vec3(1.681364377589461, 1.4741145918052656, 0.4472135954999579),
  vec3(-1.2795157692199817, 2.088741103228784, 0.4082482904638631),
  vec3(-2.4575847530631187, -0.9799373355024756, 0.3779644730092272),
  vec3(0.5874641440200847, -2.7667464429345077, 0.35355339059327373),
  vec3(2.997715703369726, 0.11704939884745152, 0.3333333333333333),
  vec3(0.41360842451688395, 3.1351121305574803, 0.31622776601683794),
  vec3(-3.167149933769243, 0.9844599011770256, 0.30151134457776363),
  vec3(-1.5736713846521535, -3.0860263079123245, 0.2886751345948129),
  vec3(2.888202648340422, -2.1583061557896213, 0.2773500981126146),
  vec3(2.7150778983300325, 2.5745586041105715, 0.2672612419124244),
  vec3(-2.1504069972377464, 3.2211410627650165, 0.2581988897471611),
  vec3(-3.6548858794907493, -1.6253643308191343, 0.25),
  vec3(1.0130775986052671, -3.9967078676335834, 0.24253562503633297),
  vec3(4.229723673607257, 0.33081361055181563, 0.23570226039551587),
  vec3(0.40107790291173834, 4.340407413572593, 0.22941573387056174),
  vec3(-4.319124570236028, 1.159811599693438, 0.22360679774997896),
  vec3(-1.9209044802827355, -4.160543952132907, 0.2182178902359924),
  vec3(3.8639122286635708, -2.6589814382925123, 0.21320071635561041),
  vec3(3.3486228404946234, 3.4331800232609, 0.20851441405707477),
  vec3(-2.8769733643574344, 3.9652268864187157, 0.20412414523193154)
  };

// Terminal content over the terminal's background color: cells with the default
// background come through transparent, so without this they turn black,
// while apps that paint their own background (OpenCode, nvim) look lit.
vec4 screen(vec2 uv) {
    vec4 c = texture(iChannel0, uv);
    return vec4(c.rgb + iBackgroundColor * (1.0 - c.a), 1.0);
}

// Smooth random value in [-1, 1] over time, for an irregular flicker. The
// time must stay small (a clock that wraps): the hash falls apart for large ones.
float flickerNoise(float t) {
    float i = floor(t);
    float f = fract(t);
    float a = fract(sin(i * 12.9898) * 43758.5453);
    float b = fract(sin((i + 1.0) * 12.9898) * 43758.5453);
    return mix(a, b, f * f * (3.0 - 2.0 * f)) * 2.0 - 1.0;
}

// Darker toward the edges of the curved screen (uv is the warped position):
// full brightness inside, fading over the outer VIGNETTE_WIDTH to 1 - strength.
float vignette(vec2 uv, float strength) {
    vec2 e = min(clamp(uv, 0.0, 1.0), 1.0 - clamp(uv, 0.0, 1.0)); // distance to nearest edges
    float inside = smoothstep(0.0, VIGNETTE_WIDTH, e.x) * smoothstep(0.0, VIGNETTE_WIDTH, e.y);
    return mix(1.0 - strength, 1.0, inside);
}

float lum(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline) comes in a theme
// color moved a few steps in blue, which looks the same: see "Marked text" in
// aoc.glsl, where this comes from. tools/shader.py check keeps MARKERS in step
// with the hex in their comments. HIGHLIGHTS false leaves all of it out.
const bool HIGHLIGHTS = true;
const int MARKER_COUNT = 5;
const vec3 MARKERS[MARKER_COUNT] = vec3[](
    vec3(178.86, 225.31, 172.27), // #a6e3a7 = green #a6e3a1: tmux session, Claude's cost and context
    vec3(206.64, 213.71, 246.93), // #cdd6fa = text #cdd6f4: tmux's active tab, fish commands
    vec3(145.85, 178.78, 238.74), // #89b4f4 = blue #89b4fa: nvim functions
    vec3(245.12, 226.81, 186.16), // #f9e2b5 = yellow #f9e2af: nvim types
    vec3(182.47, 189.70, 242.92)  // #b4bef8 = lavender #b4befe: Claude's project directory
);
// the theme's colors (Catppuccin Mocha), as they arrive: a blend that one of
// them explains as well as a marker is plain text, not marked. Overlay 2, the
// tmux tab numbers, is nearly text #cdd6f4 dimmed, so its edges over the bar
// sit on the line to the text marker; the theme colors alone missed that.
const int THEME_COUNT = 26;
const vec3 THEMES[THEME_COUNT] = vec3[](
    vec3(241.45, 224.74, 220.75), // #f5e0dc rosewater
    vec3(235.98, 206.37, 205.71), // #f2cdcd flamingo
    vec3(236.99, 195.98, 228.83), // #f5c2e7 pink
    vec3(197.08, 167.40, 241.61), // #cba6f7 mauve
    vec3(228.93, 144.11, 167.80), // #f38ba8 red
    vec3(224.04, 163.24, 172.51), // #eba0ac maroon
    vec3(239.38, 181.96, 141.78), // #fab387 peach
    vec3(245.12, 226.81, 180.91), // #f9e2af yellow
    vec3(178.86, 225.31, 167.04), // #a6e3a1 green
    vec3(165.46, 223.96, 213.08), // #94e2d5 teal
    vec3(156.08, 217.88, 232.71), // #89dceb sky
    vec3(135.70, 196.94, 232.14), // #74c7ec sapphire
    vec3(145.85, 178.78, 244.37), // #89b4fa blue
    vec3(181.83, 189.68, 249.02), // #b4befe lavender
    vec3(206.64, 213.71, 241.39), // #cdd6f4 text
    vec3(187.45, 193.74, 219.57), // #bac2de subtext1
    vec3(167.27, 172.77, 197.68), // #a6adc8 subtext0
    vec3(148.09, 152.81, 175.86), // #9399b2 overlay2
    vec3(127.91, 131.84, 153.98), // #7f849c overlay1
    vec3(108.72, 111.87, 132.16), // #6c7086 overlay0
    vec3(88.54, 90.90, 110.28), // #585b70 surface2
    vec3(69.36, 70.93, 88.47), // #45475a surface1
    vec3(49.18, 49.97, 66.60), // #313244 surface0
    vec3(30.00, 30.00, 44.81), // #1e1e2e base
    vec3(24.00, 24.00, 36.02), // #181825 mantle
    vec3(17.00, 17.00, 26.24) // #11111b crust
);
const float MARK_FIT = 1.2; // how far off the line a pixel may be, in steps of 255
const float MARK_MIN = 0.3; // coverage below which a marker and its theme color look alike
// where markAt looks for a letter's background, in rows: along its own row,
// as the line the cursor is on (and other panels) can have another background
// than the rows above and below
const int MARK_TAPS = 12;
const vec2 MARK_RING[MARK_TAPS] = vec2[](
    vec2(0.3, 0.12), vec2(-0.3, -0.12), vec2(0.6, -0.12), vec2(-0.6, 0.12),
    vec2(0.9, 0.12), vec2(-0.9, -0.12), vec2(1.2, -0.12), vec2(-1.2, 0.12),
    vec2(1.5, 0.12), vec2(-1.5, -0.12), vec2(1.8, -0.12), vec2(-1.8, 0.12)
);

// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

bool markSame(vec4 a, vec4 b) {
    vec4 d = abs(a - b) * 255.0;
    return max(max(d.x, d.y), max(d.z, d.w)) < 0.5;
}

// A color as one number, its channels rounded to steps of 255: equal for
// two colors markSame takes as the same, short of rounding at a half step.
uint markKey(vec4 c) {
    uvec4 u = uvec4(clamp(c, 0.0, 1.0) * 255.0 + 0.5);
    return u.r | (u.g << 8) | (u.b << 16) | (u.a << 24);
}

// Whether a pixel is a marker's own color: fully covered by marked text.
bool isMarker(vec4 P) {
    if (P.a < 0.999) return false; // markers are opaque, glass is not
    uint k = markKey(P); // a key compare is cheaper than a color compare
    for (int i = 0; i < MARKER_COUNT; i++) {
        if (k == markKey(vec4(MARKERS[i] / 255.0, 1.0))) return true;
    }
    return false;
}

// How well the best theme color explains q, a pixel minus its background B,
// as a blend: the squared distance to its line, in steps of 255.
float themeFit(vec4 q, vec4 B) {
    float fit = 1e9;
    for (int i = 0; i < THEME_COUNT; i++) {
        vec4 t = vec4(THEMES[i] / 255.0, 1.0) - B;
        float c = clamp(dot(q, t) / max(dot(t, t), 1e-6), 0.0, 1.0);
        vec4 off = (q - c * t) * 255.0;
        fit = min(fit, dot(off, off));
    }
    return fit;
}

// Marked coverage of the pixel P over its background B: rgb is the marker's
// color times its coverage, a the coverage; zero where P is no blend of B and
// a marker. Ghostty blends a letter's edges into its background along a
// straight line, so edges and thin strokes count as much as stems.
// The lines from the background to each marker, and their scale for the
// coverage, for the background markAt found last: markOver takes that same
// background (a glow's taps use the B of the pixel they glow for), so they
// are worked out once per markAt instead of once per tap.
vec4 markLine[MARKER_COUNT];
vec4 markScale[MARKER_COUNT];

void markLines(vec4 B) {
    for (int i = 0; i < MARKER_COUNT; i++) {
        markLine[i] = vec4(MARKERS[i] / 255.0, 1.0) - B;
        markScale[i] = markLine[i] / max(dot(markLine[i], markLine[i]), 1e-6);
    }
}

vec4 markOver(vec4 P, vec4 B) {
    vec4 best = vec4(0.0);
    // the background itself, as most taps of a glow are: nothing to fit
    if (markSame(P, B)) return best;
    vec4 q = P - B;
    // over glass, alpha alone gives the coverage (markers are opaque)
    if (B.a < 0.999 && q.a < MARK_MIN * (1.0 - B.a)) return best;
    for (int i = 0; i < MARKER_COUNT; i++) {
        vec4 d = markLine[i];
        float c = dot(q, markScale[i]);
        if (c < MARK_MIN || c > 1.02 || c <= best.a) continue;
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) >= MARK_FIT * MARK_FIT || themeFit(q, B) <= dot(off, off)) continue;
        best = vec4(MARKERS[i] / 255.0 * min(c, 1.0), min(c, 1.0));
    }
    return best;
}

// Whether a pixel of a marker's own color lies within reach pixels of p:
// marked letters have solid stems, while a blend of two other colors (the
// bottom edge of a tmux tab over the pane below, say) can pass for a marker's
// edge but has none beside it. Nearest first, so stems return at once.
bool markAnchored(vec2 p, int reach) {
    for (int r = 0; r <= reach; r++) {
        for (int y = -r; y <= r; y++) {
            for (int x = -r; x <= r; x++) {
                if (max(abs(x), abs(y)) != r) continue;
                if (isMarker(markTexel(p + vec2(x, y)))) return true;
            }
        }
    }
    return false;
}

// markOver for a glow's or bloom's filtered tap at screen position p (in
// pixels), over the background B of the pixel it glows for. A tap that blurs
// into marked text is near its stems, so one pixel of reach keeps it cheap.
vec4 markTap(vec2 p, vec4 B) {
    vec4 m = markOver(texture(iChannel0, p / iResolution.xy), B);
    return m.a > 0.0 && markAnchored(p, 1) ? m : vec4(0.0);
}

// Marked text at screen position p (in pixels, any fraction), as markOver,
// and in B the background of the letters there: the color that most of the
// pixels left and right of p show, markers left out (the glass, or the panel
// an app paints). The most frequent one, not a majority: in dense text at 1x,
// fewer than half of them can be background.
// The coverage comes from the screen filtered at p, as a preset that warps
// the screen reads it, so marked letters line up with the rest and keep
// smooth edges: a filtered pixel of marked text is a blend of the marker and
// B too. An edge too faint to tell from the theme color (below MARK_MIN)
// counts when a pixel beside it is marked. A glow or bloom passes B to
// markTap for its own filtered taps, for the same reason.
vec4 markAt(vec2 p, out vec4 B) {
    float row = iCurrentCursor.w > 0.0 ? iCurrentCursor.w : 24.0;
    vec2 px = 1.0 / iResolution.xy;
    vec4 P = texture(iChannel0, p * px);
    // Most of the screen is background: where the pixel and the two nearest
    // taps of the vote show the same color, and it is no marker, that is the
    // background, and nothing is marked here. Three reads instead of twelve.
    B = P;
    if (markSame(P, markTexel(p + MARK_RING[0] * row)) && markSame(P, markTexel(p + MARK_RING[1] * row))
        && !isMarker(P)) {
        markLines(B);
        return vec4(0.0);
    }
    // The vote, in one pass and three slots (Misra-Gries): a tap of a slot's
    // color counts for it, another takes an empty slot, or else counts
    // against all three. A color on more than a quarter of the taps keeps
    // its slot, and the slot with the most wins. No arrays and no pairs: a
    // vote over all pairs spent most of markAt's time.
    uint k0 = 0u, k1 = 0u, k2 = 0u;
    int n0 = 0, n1 = 0, n2 = 0;
    vec4 c0 = vec4(0.0), c1 = vec4(0.0), c2 = vec4(0.0);
    for (int i = 0; i < MARK_TAPS; i++) {
        vec4 t = markTexel(p + MARK_RING[i] * row);
        if (isMarker(t)) continue;
        uint k = markKey(t);
        if (n0 > 0 && k == k0) n0++;
        else if (n1 > 0 && k == k1) n1++;
        else if (n2 > 0 && k == k2) n2++;
        else if (n0 == 0) { k0 = k; c0 = t; n0 = 1; }
        else if (n1 == 0) { k1 = k; c1 = t; n1 = 1; }
        else if (n2 == 0) { k2 = k; c2 = t; n2 = 1; }
        else { n0--; n1--; n2--; }
    }
    B = n0 >= n1 && n0 >= n2 ? c0 : (n1 >= n2 ? c1 : c2);
    markLines(B);
    if (markSame(P, B)) return vec4(0.0);
    vec4 m = markOver(P, B);
    if (m.a > 0.0) return markAnchored(p, 3) ? m : vec4(0.0);
    // a faint edge: how far P lies toward the marker of a marked neighbour.
    // Only a pixel near a marker's line at low coverage can be one, so
    // other text (most of it) skips reading the neighbours.
    vec4 q = P - B;
    bool faint = false;
    for (int i = 0; i < MARKER_COUNT; i++) {
        float c = clamp(dot(q, markScale[i]), 0.0, MARK_MIN);
        vec4 off = (q - c * markLine[i]) * 255.0;
        faint = faint || (c > 0.0 && dot(off, off) < 4.0 * MARK_FIT * MARK_FIT);
    }
    if (!faint) return vec4(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 o = vec2(i == 0 ? 1.0 : (i == 1 ? -1.0 : 0.0), i == 2 ? 1.0 : (i == 3 ? -1.0 : 0.0));
        vec4 n = markOver(texture(iChannel0, (p + o) * px), B);
        if (n.a <= 0.0) continue;
        vec4 d = vec4(n.rgb / n.a, 1.0) - B;
        float c = clamp(dot(q, d) / max(dot(d, d), 1e-6), 0.0, MARK_MIN);
        vec4 off = (q - c * d) * 255.0;
        if (dot(off, off) < 4.0 * MARK_FIT * MARK_FIT && c > m.a && themeFit(q, B) > dot(off, off)) m = vec4(n.rgb / n.a * c, c);
    }
    return m.a > 0.0 && markAnchored(p, 3) ? m : vec4(0.0);
}
// ---------- end of marked text ----------

// The four pixels of a 2x2 block share their work through the screen-space
// derivatives (as in aoc.glsl): which neighbour is after this pixel, per axis,
// and the sum of a value over the block.
vec2 blockSide(vec2 fragCoord) { // per axis: +1 if the neighbour is after this pixel
    vec2 p = mod(floor(fragCoord), 2.0);
    float sx = (p.x == (dFdx(p.x) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    float sy = (p.y == (dFdy(p.y) > 0.0 ? 0.0 : 1.0)) ? 1.0 : -1.0;
    return vec2(sx, sy);
}

vec2 quadSum(vec2 v, vec2 fragCoord) {
    vec2 s = blockSide(fragCoord);
    vec2 pair = 2.0 * v + s.x * dFdx(v);
    return 2.0 * pair + s.y * dFdy(pair);
}

float markKnee(float l) {
    return l < MARK_KNEE ? l : MARK_KNEE + (1.0 - MARK_KNEE) * (1.0 - exp(-(l - MARK_KNEE) / (1.0 - MARK_KNEE)));
}

// Screen pixels per point: 1 on a 1x monitor, 2 on Retina, so that sizes in
// pixels (given for 1x) look the same on both. Ghostty does not say; the
// cursor does, keeping the font's height: 1.32 em, 26.4 pixels at 1x for
// font-size 20 (an underline, from its width: 0.6 em). Rounded, so the font a
// step larger or smaller changes nothing; 2 while the cursor gives no size.
const float CURSOR_HEIGHT_1X = 26.4;
float pixelScale() {
    bool under = iCurrentCursorStyle == CURSORSTYLE_UNDERLINE;
    float h = under ? iCurrentCursor.z * 2.2 : iCurrentCursor.w;
    if (h < 8.0 || h > 300.0) return 2.0;
    return max(1.0, floor(h / CURSOR_HEIGHT_1X + 0.5));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    float ps = pixelScale();
    // squared distance from center
    vec2 uv = fragCoord / iResolution.xy;
    vec2 dc = abs(0.5 - uv);
    dc *= dc;

    // warp the fragment coordinates
    uv.x -= 0.5; uv.x *= 1.0 + (dc.y * (0.3 * warp)); uv.x += 0.5;
    uv.y -= 0.5; uv.y *= 1.0 + (dc.x * (0.4 * warp)); uv.y += 0.5;

    // determine if we are drawing in a scanline (from the warped position, so
    // the lines bend with the screen)
    float apply = abs(sin(uv.y * iResolution.y / (SCAN_SIZE * ps)) * SCAN_STRENGTH * scan);

    // monochrome amber: brightness of the original color
    vec4 src = screen(uv);
    float l = pow(lum(src.rgb), 0.8) * 1.2;

    vec4 markBack;
    float marked = HIGHLIGHTS ? markAt(uv * iResolution.xy, markBack).a : 0.0;

    // bloom: add brightness of nearby bright pixels
    vec2 stepUV = vec2(BLOOM_RADIUS * ps) / iResolution.xy;
    float glow = 0.0;
    for (int i = 0; i < 24; i++) {
        vec4 raw = texture(iChannel0, uv + samples[i].xy * stepUV);
        float sl = lum(raw.rgb + iBackgroundColor * (1.0 - raw.a));
        if (sl > BLOOM_THRESHOLD) glow += sl * samples[i].z;
    }
    l += glow * BLOOM_STRENGTH;

    // the glow of marked text: the share of taps on it, from every second
    // point of the same spiral, turned a quarter further for each pixel of a
    // 2x2 block and summed over the block: 48 taps for the cost of 12. From
    // one spiral alone, hard 2-pixel strokes moving across its taps step the
    // glow into dotted rings.
    vec2 markSum = vec2(0.0);
    if (HIGHLIGHTS) {
        vec2 cell = mod(floor(fragCoord), 2.0);
        float turn = (cell.x + 2.0 * cell.y) * 1.5708;
        mat2 rot = mat2(cos(turn), sin(turn), -sin(turn), cos(turn));
        for (int i = 0; i < 24; i += 2) {
            vec2 o = rot * samples[i].xy * BLOOM_RADIUS * ps;
            markSum += vec2(markTap(uv * iResolution.xy + o, markBack).a, 1.0) * samples[i].z;
        }
    }
    markSum = quadSum(markSum, fragCoord);
    float markGlow = markSum.x / max(markSum.y, 1e-6);
    l *= 1.0 + MARK_BOOST * marked;

    // smear: each pixel picks up a fading copy of what is left of it
    float trail = 0.0;
    for (int i = 1; i <= 3; i++) {
        vec2 o = vec2(float(i) * SMEAR_PX * ps / 3.0 / iResolution.x, 0.0);
        trail = max(trail, lum(screen(uv - o).rgb) * (1.0 - float(i) / 4.0));
    }
    l = max(l, trail * SMEAR * 1.2);

    // rolling refresh band, mains hum bar, flicker
    float band = 1.0 - fract(uv.y + iTime * ROLL_SPEED);
    float hum = 0.5 + 0.5 * sin((uv.y - iTime * HUM_SPEED) * 6.2832);
    l *= 1.0 + ROLL_STRENGTH * smoothstep(0.85, 1.0, band)
             - HUM_STRENGTH * hum
             + FLICKER * flickerNoise(mod(iTime, 600.0) * FLICKER_SPEED);

    // mix the amber color with the scanline intensity
    // marked text: its brightness eased into full along a soft knee (rising
    // all the way, so letters keep their shape, and short of 1.0, so no
    // channel clips toward white); its glow added on top in its own color,
    // so the gaps between strokes stay as dark as the panel behind them
    // The glow, as in aoc.glsl: the share of the bloom taps on marked text,
    // behind the letters (a pixel shows as much of it as marked text leaves
    // uncovered), and weaker over a lighter panel such as tmux's tabs (surface
    // 0 and 1, from 0.19) than over the glass or nvim's base (0.12), as added
    // light there washes the gaps between strokes out instead of glowing.
    float panel = 1.0 - smoothstep(0.13, 0.18, lum(markBack.rgb + iBackgroundColor * (1.0 - markBack.a)));
    markGlow *= (1.0 - marked) * mix(0.1, 1.0, panel);
    float lm = mix(l, markKnee(l), marked);
    vec3 lit = SCREEN + mix(AMBER, AMBER_BRIGHT, marked) * lm + AMBER_BRIGHT * markGlow * MARK_BLOOM;
    lit = mix(lit, vec3(0.0), apply * (1.0 - (1.0 - MARK_SCAN) * marked));
    fragColor = vec4(lit * vignette(uv, VIGNETTE), 1.0);
}
