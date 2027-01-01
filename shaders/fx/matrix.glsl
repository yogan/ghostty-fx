// ghostty-fx: Matrix
// ghostty-fx-config: cursor-style = block
// ghostty-fx-config: cursor-color = #cfffe6
// ghostty-fx-config: cursor-text = #010603
// ghostty-fx-cursor: cursor/glyphs.glsl
// ghostty-fx-theme: themes/matrix
// ghostty-fx-font: White Rabbit FX; 2x 20 pt; 1x 26 pt; file fonts/WhiteRabbitFX.ttf
// ghostty-fx-accent: green
// ghostty-fx-variants: Plain: ACCENTS=false, lighter
// Power (GPU over effects off; M5 Pro, December 2026; code 5bba777c; see fx/README.md, Battery cost):
// external 0.55 W, Plain 0.31 W; built-in 2.73 W, Plain 1.42 W.
// Power (GPU over effects off; M4 Pro, December 2026; see fx/README.md, Battery cost):
// external 0.66 W, Plain 0.33 W; built-in 7.15 W, Plain 3.54 W.
// Marked text: what the apps mark glows or stands out (see "Marked text"
// below); ACCENTS false leaves it out (its Plain variant). Marked text is in bright intensity, as on old terminals:
// brighter, in the pale green of the rain's leading glyphs, with more bloom.
// Original shader collected from: https://www.shadertoy.com/view/WsVSzV
// Licensed under Shadertoy's default since the original creator didn't provide any license. (CC BY NC SA 3.0)
// Slight modifications were made to give a green-ish effect.

// This shader was modified by April Hall (arithefirst)
// Sourced from https://github.com/m-ahdal/ghostty-shaders/blob/main/retro-terminal.glsl
// Matrix for ghostty-fx (formerly "Retro Terminal", then "Green Monochrome"):
// the Amber CRT shader with a green phosphor
// and a later, flatter tube: less curvature, finer scanlines, less bloom, and
// a little of the window's transparency left. Monochrome: luminance mapped to
// green; the theme (themes/matrix) gives every color its level, and a shade by
// its hue (phosphor()).
// Changes made (bettercrt):
// - Removed tint
// - Made the boundaries match ghostty's background color

// Trims (what was tried to make it cheaper, so nobody tries it twice; see /fx-trim).
// December 2026, M5 Pro, now 2.73 W built-in. Against the pushed version in the same
// run, the first trim below took about 8% off on monitors; built-in, 1%, lost in the
// spread between runs. Shares are of
// this preset's own GPU time, timed offline. The cursor stage (cursor/glyphs.glsl)
// is a good third of it: 40% of that for being a pass of its own, 60% for its rain.
// Marked-text tags, the resting cursor and the glyphs' strokes cost next to nothing.
// - in: the rain leaves a column's empty stretch, and a fragment's gap, before
//   the costly rest. 7% less, 10% in Plain, every frame identical.
// - in, earlier: the bloom's points shared by a 2x2 block (see mainImage).
// - no gain: skipping the rain behind text, sqrt for pow, and the waves of fill().
// - left, each a change to the look: a column's random values from one hash, so
//   another rain of the same kind, 1.5%; no short fragments in mid-screen, 5%.
//   The bloom and the marked text's glow, most of the rest, were not tried again.

float warp = 0.15; // simulate curvature of CRT monitor (crt-color: 0.25, crt-amber: 0.35)
float scan = 0.50; // simulate darkness between scanlines
const float SCAN_STRENGTH = 0.1; // very faint; crt-color: 0.25, crt-amber: 0.45
const float SCAN_SIZE = 0.9; // line thickness and spacing, 1.0 = crt-color (crt-amber: 8 to a text row)

// The film's colors (1999 opening, measured in sRGB stills), in Display P3,
// which Ghostty takes shader output as: sRGB values here would come out more
// saturated than the film's.
const vec3 PHOSPHOR = vec3(0.51, 1.0, 0.55); // its green, sRGB #37c164
const float BRIGHTNESS = 0.85; // crt-amber: 1.2
const float BLACK_LEVEL = 0.07; // in a light theme; in a dark one the background itself is black
const float TEXT_GAMMA = 0.65; // below 1 lifts dim text (comments) away from the background rain // input brightness that stays black: higher = more contrast

// Analog imperfections, all subtle:
const float ROLL_STRENGTH = 0.04; // brighter band slowly rolling down the screen
const float ROLL_SPEED = 0.08; // screens per second
const float FLICKER = 0.015; // brightness flicker
const float FLICKER_SPEED = 6.0; // random changes per second
const float VIGNETTE = 0.3; // how much darker the very edge is, following the curvature
const float VIGNETTE_WIDTH = 0.15; // fading band, as a fraction of the screen
const vec3 SCREEN = vec3(0.0, 0.003, 0.0015); // unlit phosphor
const float BG_ALPHA = 1.0; // how solid the background is; 1.0 = opaque (black, as in the film)
const float BLOOM_STRENGTH = 0.05; // glow around bright text (crt-amber: 0.06)
const float BLOOM_RADIUS = 2.2; // in pixels, scales the sample spiral
const float BLOOM_THRESHOLD = 0.1; // only brighter pixels glow (low enough for the glyph rain's lower ends)
// Shades of that green, so colored text stays apart: warm colors (red, peach,
// yellow: hashes, numbers) lean yellow-green, cool ones (blue, mauve, cyan:
// branches, functions, keywords) a darker, deeper green; plain text keeps the green.
const vec3 PHOSPHOR_WARM = vec3(0.78, 1.0, 0.42);
const vec3 PHOSPHOR_COOL = vec3(0.26, 0.84, 0.38);
const float TINT_FROM = 0.18; // saturation below which a cool color stays plain green (the theme's text, bluish: 0.16)
const float TINT_FULL = 0.4; // and from which it takes its shade in full
const float WARM_FROM = 0.08; // the same for warm colors, lower: pale ones (git's remote
const float WARM_FULL = 0.2; // branches, flamingo #f2cdcd: 0.15) should still stand apart
const vec3 PHOSPHOR_BRIGHT = vec3(0.72, 1.0, 0.85); // marked text: its pale mint leads, sRGB #9bf8cd
const float MARK_BOOST = 0.15; // how much brighter marked text is: more
// lifts it past full brightness, where the scanlines no longer show on it
const float MARK_BLOOM = 0.7; // its extra bloom, where all taps are marked
const float MARK_SCAN = 0.75; // how much of the scanlines marked text takes
const float MARK_KNEE = 0.8; // brightness where marked text starts easing into full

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
const bool ACCENTS = true;
// Only the lit cursor reserves the opaque endpoint for its marker tags.
float coverage(float alpha) {
    return ACCENTS && alpha >= 253.99 / 255.0 ? 1.0 : alpha;
}

vec3 screen(vec4 c) {
    return c.rgb + iBackgroundColor * (1.0 - coverage(c.a));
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

// The shade of green for a color: by its hue, as much as it is saturated.
vec3 phosphor(vec3 c) {
    float mx = max(c.r, max(c.g, c.b)), mn = min(c.r, min(c.g, c.b));
    float s = (mx - mn) / max(mx, 1e-4);
    if (s <= WARM_FROM) return PHOSPHOR;
    float h = atan(0.866 * (c.g - c.b), c.r - 0.5 * (c.g + c.b)); // 0 red, 2.1 green, -2.1 blue
    float warm = max(0.0, cos(h - 0.7)) * smoothstep(WARM_FROM, WARM_FULL, s);
    float cool = max(0.0, cos(h + 2.3)) * smoothstep(TINT_FROM, TINT_FULL, s);
    return PHOSPHOR + warm * (PHOSPHOR_WARM - PHOSPHOR) + cool * (PHOSPHOR_COOL - PHOSPHOR);
}

float lum(vec3 c) {
    return dot(c, vec3(0.2, 0.75, 0.05)); // green's own weights, so its full level is bright
}

// ---------- Marked text ----------
// Text the apps mark (tmux, fish, nvim, Claude's statusline): the theme draws
// it, and nothing else, in a pale mint, and the cursor stage tags it by that
// hue (see isMarker() there). Here a letter counts as marked where it or a
// pixel beside it is tagged. ACCENTS false leaves all of it out.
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
// cursor does, keeping the font's height (an underline's from its width),
// against a reference between the sizes Ghostty's windows get on each display:
// 26 pixels on a monitor at 26 pt, 40 on Retina at 20 pt (see A preset's own
// font in fx/README.md). Rounded, so a few steps larger or
// smaller change nothing; 2 while the cursor gives no size.
const vec2 FONT_EM = vec2(0.5714, 1.0); // a letter's width and line height, in em
const float CURSOR_HEIGHT_1X = 20.0 * FONT_EM.y;
float pixelScale() {
    // by the rectangle's shape: wider than tall is an underline (the style
    // switches before the rectangle does, as on nvim's r)
    float h = iCurrentCursor.z > iCurrentCursor.w ? iCurrentCursor.z * FONT_EM.y / FONT_EM.x : iCurrentCursor.w;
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

    // monochrome green: brightness of the original color
    vec4 src = texture(iChannel0, uv);
    float bgLum = lum(iBackgroundColor);
    float black = bgLum < 0.5 ? bgLum + 0.004 : BLACK_LEVEL; // a dark theme's background stays black
    float l = pow(max(lum(screen(src)) - black, 0.0) / (1.0 - black), TEXT_GAMMA) * BRIGHTNESS;

    float marked = ACCENTS && nearMarker(uv * iResolution.xy) ? 1.0 : 0.0;

    // bloom: add brightness of nearby bright pixels
    vec2 stepUV = vec2(BLOOM_RADIUS * ps) / iResolution.xy;
    float glow = 0.0;
    // The four pixels of a 2x2 block read a quarter of the points each, from
    // their own place in the block on, and the block adds them up: the glow
    // in 2-pixel steps, the same to the eye, for a quarter of the reads (half
    // of all the work here: -35% offline).
    vec2 bc = mod(floor(fragCoord), 2.0);
    int mine = int(bc.x + 2.0 * bc.y);
    for (int k = 0; k < 6; k++) {
        int i = 4 * k + mine;
        vec4 raw = texture(iChannel0, uv + samples[i].xy * stepUV);
        float sl = lum(screen(raw));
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
            markSum += vec2(isMarker(markTexel(uv * iResolution.xy + o)) ? 1.0 : 0.0, 1.0) * samples[i].z;
        }
    }
    markSum = quadSum(markSum, fragCoord);
    float markGlow = markSum.x / max(markSum.y, 1e-6);
    l *= 1.0 + MARK_BOOST * marked;

    // mix the amber color with the scanline intensity
    // rolling refresh band and flicker
    float band = 1.0 - fract(uv.y + iTime * ROLL_SPEED);
    l *= 1.0 + ROLL_STRENGTH * smoothstep(0.85, 1.0, band) + FLICKER * flickerNoise(mod(iTime, 600.0) * FLICKER_SPEED);

    // marked text: its brightness eased into full along a soft knee (rising
    // all the way, so letters keep their shape, and short of 1.0, so no
    // channel clips toward white); its glow added on top in its own color,
    // so the gaps between strokes stay as dark as the panel behind them
    // The glow: the share of the bloom taps on marked text,
    // behind the letters (a pixel shows as much of it as marked text leaves
    // uncovered), and weaker over a lighter panel such as tmux's tabs (surface
    // 0 and 1, from 0.1) than over the glass or nvim's base (0.02), as added
    // light there washes the gaps between strokes out instead of glowing.
    vec4 src0 = markTexel(uv * iResolution.xy); // this pixel, the panel where it is no text
    float panel = 1.0 - smoothstep(0.04, 0.09, lum(src0.rgb + iBackgroundColor * (1.0 - coverage(src0.a))));
    markGlow *= (1.0 - marked) * mix(0.1, 1.0, panel);
    float lm = mix(l, markKnee(l), marked);
    vec3 lit = SCREEN + mix(phosphor(screen(src)), PHOSPHOR_BRIGHT, marked) * lm + PHOSPHOR_BRIGHT * markGlow * MARK_BLOOM;
    lit = mix(lit, vec3(0.0), apply * (1.0 - (1.0 - MARK_SCAN) * marked));
    vec3 rgb = lit * vignette(uv, VIGNETTE);

    // a bit see-through where the terminal background is, solid where text and
    // glow are (premultiplied alpha)
    float a = max(mix(BG_ALPHA, 1.0, coverage(src.a)), clamp(max(rgb.r, max(rgb.g, rgb.b)), 0.0, 1.0));
    fragColor = vec4(rgb * a, a);
}
