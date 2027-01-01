// ghostty-fx: Amber CRT
// ghostty-fx-font: IBM 3270 FX; 2x 22 pt; 1x 28.5 pt; file fonts/IBM3270FX.otf
// ghostty-fx-config: cursor-style = block
// ghostty-fx-config: cursor-color = #ffb52e
// ghostty-fx-config: cursor-text = #160e02
// ghostty-fx-cursor: cursor/power.glsl
// ghostty-fx-theme: themes/crt-amber
// ghostty-fx-wallpaper: wallpapers/crt-amber
// ghostty-fx-accent: orange
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code e71cfded; see fx/README.md, Battery cost):
// external 0.39 W, Plain 0.17 W; built-in 1.89 W, Plain 0.71 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.26 W, Plain 0.41 W; built-in 3.07 W, Plain 1.54 W.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out (its Plain variant). Marked text is in bright intensity, as on old terminals:
// brighter, in a hotter, yellower amber, with more bloom.
// Original shader collected from: https://www.shadertoy.com/view/WsVSzV
// Licensed under Shadertoy's default since the original creator didn't provide any license. (CC BY NC SA 3.0)
// Slight modifications were made to give a green-ish effect.

// This shader was modified by April Hall (arithefirst)
// Sourced from https://github.com/m-ahdal/ghostty-shaders/blob/main/retro-terminal.glsl
// Amber variant for ghostty-fx: monochrome amber phosphor, like an old
// amber terminal (brightness alone is kept: the theme, themes/crt-amber, gives
// every color its level),
// with phosphor bloom (sampling pattern from bloom.glsl by qwerasd205),
// more curvature and stronger scanlines than crt-color.
// Changes made (bettercrt):
// - Removed tint
// - Made the boundaries match ghostty's background color

float warp = 0.35; // simulate curvature of CRT monitor (crt-color: 0.25)
float scan = 0.50; // simulate darkness between scanlines
const float SCAN_STRENGTH = 0.45; // crt-color: 0.25
// Scanlines per text row, sized by the rows (scanRow()): every row and every
// display shows the same lines, whatever the font size. Fewer, taller ones
// cut thin strokes, which a 1x monitor's few pixels per row cannot spare.
const float SCAN_LINES = 8.0;
const float FALLBACK_ROW = 57.0; // row height in pixels while the cursor gives none (Retina)
// Ghostty's adjust-cell-height (8% in the Ghostty config), as in aoc.glsl:
// tools/shader.py check compares the two.
const float CELL_HEIGHT = 1.08;

const vec3 AMBER = vec3(1.0, 0.69, 0.0);
const vec3 SCREEN = vec3(0.035, 0.02, 0.0); // unlit phosphor; the effect is opaque on purpose
const float TEXT_LUM = 0.16; // brightness above which a pixel is worth the sharper filter: over the glass (0.07) and surface 0 (0.14)
const float BLOOM_STRENGTH = 0.06; // glow around bright text
const float BLOOM_RADIUS = 2.0; // in pixels, scales the sample spiral
const float BLOOM_THRESHOLD = 0.2; // only brighter pixels glow
const vec3 AMBER_BRIGHT = vec3(1.0, 0.86, 0.5); // marked text
const float MARK_BOOST = 0.15; // how much brighter marked text is: more
// lifts it past full brightness, where the scanlines no longer show on it
const float MARK_BLOOM = 0.7; // its extra bloom, where all taps are marked
const float MARK_SCAN = 0.75; // how much of the scanlines marked text takes
const float MARK_KNEE = 0.8; // brightness where marked text starts easing into full
const float MARK_TAPS = 17.8864; // the weight of all taps of its glow, over a 2x2 block
const vec3 PANEL_BRIGHT = vec3(1.0, 0.77, 0.22); // marked text on a lighter panel: pale, it looks washed out there
// Green of a lighter panel, such as tmux's tabs: the theme's surface 0 to 2
// (0.12 to 0.24), above its base (0.06)
const float PANEL_MIN = 0.1;
const float PANEL_MAX = 0.26;
const float PANEL_DIM = 0.15; // how much darker the panel gets right around marked letters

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
    return vec4(c.rgb, 1.0);
}

float lum(vec3 c) {
    return dot(c, vec3(0.5, 0.45, 0.05)); // amber's own weights, so its full level is bright
}

// Brightness at uv through a sharper filter than the GPU's own, which smears a
// thin stroke over two pixels wherever the curvature puts it between them:
// Catmull-Rom, its 16 points in five filtered reads (the four corners, all
// next to nothing, left out). Where uv is a pixel's middle, that pixel.
float sharpLum(vec2 uv) {
    vec2 p = uv * iResolution.xy;
    vec2 c = floor(p - 0.5) + 0.5;
    vec2 f = p - c;
    vec2 before = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 right = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 after = f * f * (0.5 * f - 0.5);
    vec2 mid = 1.0 - before - after;
    vec2 px = 1.0 / iResolution.xy;
    vec2 at = (c + right / mid) * px;
    vec2 a = (c - 1.0) * px;
    vec2 b = (c + 2.0) * px;
    vec4 side = vec4(before.x * mid.y, after.x * mid.y, before.y * mid.x, after.y * mid.x);
    vec4 l = vec4(lum(texture(iChannel0, vec2(a.x, at.y)).rgb), lum(texture(iChannel0, vec2(b.x, at.y)).rgb),
        lum(texture(iChannel0, vec2(at.x, a.y)).rgb), lum(texture(iChannel0, vec2(at.x, b.y)).rgb));
    float m = lum(texture(iChannel0, at).rgb);
    float sharp = (m * mid.x * mid.y + dot(l, side)) / (mid.x * mid.y + dot(side, vec4(1.0)));
    // no darker than what is around, so no dark ring shows beside a letter
    return max(sharp, min(m, min(min(l.x, l.y), min(l.z, l.w))));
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

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline): the theme draws
// it, and nothing else, in a hot, nearly white amber, and the cursor stage
// tags it by that hue (see isMarked() there). Here a letter counts as marked
// where it or a pixel beside it is tagged. ACCENTS false leaves all of it out.
const bool ACCENTS = true;
// One pixel of the screen, unfiltered, as Ghostty drew it (premultiplied).
vec4 markTexel(vec2 p) {
    ivec2 size = ivec2(iResolution.xy) - 1;
    return texelFetch(iChannel0, clamp(ivec2(floor(p)), ivec2(0), size), 0);
}

// The preceding cursor stage tagged exact stems in its unfiltered alpha.
bool isMarker(vec4 pixel) {
    return pixel.a > 0.999;
}

// Whether p (in pixels) is on marked text or beside it: a marker's own color
// there or one pixel to a side.
bool nearMarker(vec2 p) {
    return isMarker(markTexel(p)) || isMarker(markTexel(p + vec2(1.0, 0.0))) || isMarker(markTexel(p - vec2(1.0, 0.0)))
        || isMarker(markTexel(p + vec2(0.0, 1.0))) || isMarker(markTexel(p - vec2(0.0, 1.0)));
}

// ---------- end of marked text ----------

// The four pixels of a 2x2 block share their work through the screen-space
// derivatives: which neighbour is after this pixel, per axis,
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

// Height of one terminal row, from the cursor's size only, never its position
// or style, as Ghostty gets it: the font's height rounded to whole pixels, then
// adjust-cell-height, rounded again (17 pt on Retina: 44.88, 45, 48.6, 49). A
// block or bar is that rounded height, whatever the font. An underline has
// only the font's width (underlineHeight()). A row a pixel off would shift
// every line on nvim's r. The lines start at the window's edge, not at the
// cursor: rows sit at a fixed offset from it, so every row still gets the
// same lines.

// A letter's width and line height in em, of the font this preset brings;
// ghostty-fx puts JetBrains Mono's (0.6, 1.32) here when it runs without.
const vec2 FONT_EM = vec2(0.54, 1.0);
// Its sizes in pixels per em: 22 pt on Retina, 28.5 on a 1x monitor, 30 on a projector.
const vec3 FONT_PX = vec3(44.0, 28.5, 30.0);

float roundPx(float x) {
    return floor(x + 0.5);
}

// The font's height for an underline as wide as a letter. Several heights
// share a width in whole pixels, so the cursor it was before tells (nvim's r
// comes from a block), if it is of that size, else the sizes above, else the
// nearest whole font size.
float underlineHeight(float width) {
    vec2 before = iPreviousCursor.zw;
    if (before.y > before.x && abs(before.y / FONT_EM.y * FONT_EM.x - width) < 1.0) return before.y;
    for (int i = 0; i < 3; i++) {
        if (roundPx(FONT_PX[i] * FONT_EM.x) == width) return roundPx(FONT_PX[i] * FONT_EM.y);
    }
    float point = pixelScale();
    return roundPx(roundPx(width / FONT_EM.x / point) * point * FONT_EM.y);
}

float scanRow() {
    vec2 c = iCurrentCursor.zw;
    float h = c.x > c.y ? underlineHeight(c.x) : c.y; // by shape, not style: see pixelScale()
    if (h < 8.0 || h > 300.0) return FALLBACK_ROW;
    return roundPx(h * CELL_HEIGHT);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    float ps = pixelScale();
    float row = scanRow();
    // squared distance from center
    vec2 uv = fragCoord / iResolution.xy;
    vec2 dc = abs(0.5 - uv);
    dc *= dc;

    // warp the fragment coordinates
    uv.x -= 0.5; uv.x *= 1.0 + (dc.y * (0.3 * warp)); uv.x += 0.5;
    uv.y -= 0.5; uv.y *= 1.0 + (dc.x * (0.4 * warp)); uv.y += 0.5;

    // determine if we are drawing in a scanline (from the warped position, so
    // the lines bend with the screen), SCAN_LINES to a row, brightest at its edges
    float apply = abs(sin(uv.y * iResolution.y / row * SCAN_LINES * 3.14159265)) * SCAN_STRENGTH * scan;

    // monochrome amber: brightness of the original color
    vec4 src = screen(uv);
    float ink = lum(src.rgb);
    // the sharper filter only where something is drawn: the glass has nothing to sharpen
    if (ink > TEXT_LUM) ink = sharpLum(uv);
    float l = pow(ink, 0.8) * 1.2;

    float marked = ACCENTS && nearMarker(uv * iResolution.xy) ? 1.0 : 0.0;

    // bloom: add brightness of nearby bright pixels
    vec2 stepUV = vec2(BLOOM_RADIUS * ps) / iResolution.xy;
    float glow = 0.0;
    // The four pixels of a 2x2 block read a quarter of the points each, from
    // their own place in the block on, and the block adds them up: the glow
    // in 2-pixel steps, the same to the eye, for a quarter of the reads
    // (-42% plain offline).
    vec2 bc = mod(floor(fragCoord), 2.0);
    int mine = int(bc.x + 2.0 * bc.y);
    for (int k = 0; k < 6; k++) {
        int i = 4 * k + mine;
        vec4 raw = texture(iChannel0, uv + samples[i].xy * stepUV);
        float sl = lum(raw.rgb);
        if (sl > BLOOM_THRESHOLD) glow += sl * samples[i].z;
    }
    glow = quadSum(vec2(glow, 0.0), fragCoord).x;
    l += glow * BLOOM_STRENGTH;

    // the glow of marked text: the share of taps on it, from every second
    // point of the same spiral, turned a quarter further for each pixel of a
    // 2x2 block and summed over the block: 48 taps for the cost of 12. From
    // one spiral alone, hard 2-pixel strokes moving across its taps step the
    // glow into dotted rings.
    vec2 markSum = vec2(0.0);
    if (ACCENTS) {
        vec2 cell = mod(floor(fragCoord), 2.0);
        float turn = (cell.x + 2.0 * cell.y) * 1.5708;
        mat2 rot = mat2(cos(turn), sin(turn), -sin(turn), cos(turn));
        for (int i = 0; i < 24; i += 2) {
            vec2 o = rot * samples[i].xy * BLOOM_RADIUS * ps;
            vec4 tap = markTexel(uv * iResolution.xy + o);
            // x: marked; y: beside it, more panel than glass
            float side = tap.g < PANEL_MIN ? -1.0 : tap.g < PANEL_MAX ? 1.0 : 0.0;
            markSum += (isMarker(tap) ? vec2(1.0, 0.0) : vec2(0.0, side)) * samples[i].z;
        }
    }
    markSum = quadSum(markSum, fragCoord);
    float markGlow = markSum.x / MARK_TAPS;
    // On a lighter panel the pixel around the letters stays the panel's: pale,
    // it filled the gaps of bold letters.
    float onPanel = 0.0;
    if (ACCENTS && markGlow > 0.0) {
        onPanel = smoothstep(0.0, 0.1, markSum.y / MARK_TAPS);
        marked *= mix(1.0, smoothstep(0.34, 0.6, ink), onPanel);
        l *= 1.0 - PANEL_DIM * onPanel * smoothstep(0.0, 0.25, markGlow) * (1.0 - marked);
    }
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
    // The glow: the share of the bloom taps on marked text,
    // behind the letters (a pixel shows as much of it as marked text leaves
    // uncovered), and weaker over a lighter panel such as tmux's tabs (surface
    // 0 and 1, from 0.14) than over the glass or nvim's base (0.07), as added
    // light there washes the gaps between strokes out instead of glowing.
    vec4 src0 = markTexel(uv * iResolution.xy); // this pixel, the panel where it is no text
    float panel = 1.0 - smoothstep(0.08, 0.13, lum(src0.rgb));
    markGlow *= (1.0 - marked) * mix(0.1, 1.0, panel);
    // On a panel the knee comes after the vignette: eased first and dimmed
    // then, letters near the edge ended barely brighter than their panel, while
    // ordinary text, brighter than full there, kept its contrast.
    float edge = vignette(uv, VIGNETTE);
    float lm = l;
    if (marked > 0.0) {
        float before = mix(1.0, edge, onPanel);
        lm = mix(l, markKnee(l * before) / before, marked);
    }
    vec3 lit = SCREEN + mix(AMBER, mix(AMBER_BRIGHT, PANEL_BRIGHT, onPanel), marked) * lm + AMBER_BRIGHT * markGlow * MARK_BLOOM;
    lit = mix(lit, vec3(0.0), apply * (1.0 - (1.0 - MARK_SCAN) * marked));
    fragColor = vec4(lit * edge, 1.0);
}
